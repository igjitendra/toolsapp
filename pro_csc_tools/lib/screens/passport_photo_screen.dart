import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/native_bridge.dart';
import '../engine/platform_services.dart';

class _PhotoSlot {
  final String name;
  final Uint8List sourceBytes;
  final PassportWorkingImage working;
  PassportEditOptions opts;
  PassportEditOptions? renderedOpts;
  List<double>? personBox;
  bool aiSegmenting = false;
  int copies; // 0 = Max remaining, -1 = Skip, >0 = exact count
  ui.Image? previewImage;
  ui.Image? originalCropImage;
  bool rendering = false;
  bool dirty = false;
  bool needsOrigRefresh = true;
  int? pendingWidthPx;

  _PhotoSlot({
    required this.name,
    required this.sourceBytes,
    required this.working,
    required this.opts,
    this.personBox,
    this.copies = 0,
  });

  void disposeImages() {
    previewImage?.dispose();
    previewImage = null;
    originalCropImage?.dispose();
    originalCropImage = null;
  }
}

class _PreparedSlotPayload {
  final String name;
  final Uint8List sourceBytes;
  final PassportWorkingImage working;
  final Uint8List previewRgba;
  final int previewW;
  final int previewH;

  const _PreparedSlotPayload({
    required this.name,
    required this.sourceBytes,
    required this.working,
    required this.previewRgba,
    required this.previewW,
    required this.previewH,
  });
}

class _RenderedRgba {
  final Uint8List rgba;
  final int width;
  final int height;

  const _RenderedRgba(this.rgba, this.width, this.height);
}

// Top-level Isolate workers: keeping closures out of State instance methods prevents
// capturing `this` / `BuildContext` / `WidgetsFlutterBinding` in release AOT builds.
Future<List<_PreparedSlotPayload>> _isolatePrepareSlots(
  List<(String, Uint8List)> rawFiles,
  PassportEditOptions baseOpts,
) =>
    Isolate.run(() {
      final out = <_PreparedSlotPayload>[];
      for (final item in rawFiles) {
        final working = preparePassportWorkingImage(item.$2, maxEdgePx: 900);
        final preview = renderPassportPhotoFromWorking(
          working,
          baseOpts,
          targetWidthPx: 400,
        );
        out.add(
          _PreparedSlotPayload(
            name: item.$1,
            sourceBytes: item.$2,
            working: working,
            previewRgba: imageToRgbaBytes(preview),
            previewW: preview.width,
            previewH: preview.height,
          ),
        );
      }
      return out;
    });

Future<_RenderedRgba> _isolateRenderFromWorking(
  PassportWorkingImage working,
  PassportEditOptions opts,
  int targetWidthPx,
) =>
    Isolate.run(() {
      final im = renderPassportPhotoFromWorking(
        working,
        opts,
        targetWidthPx: targetWidthPx,
      );
      return _RenderedRgba(imageToRgbaBytes(im), im.width, im.height);
    });

Future<Uint8List> _isolateEncodeWorkingJpg(
  PassportWorkingImage working,
  int maxEdgePx,
) =>
    Isolate.run(() => encodeWorkingImageJpg(working, maxEdgePx: maxEdgePx));

Future<Uint8List> _isolateBuildSheetPdf(
  List<PassportPrintSlot> slots,
  PrintPaper paper,
  String orientation,
  double gapMm,
  CutMarksStyle cutMarks,
) =>
    Isolate.run(
      () => buildPassportSheetPdf(
        slots: slots,
        paper: paper,
        orientation: orientation,
        gapMm: gapMm,
        cutMarks: cutMarks,
      ),
    );

Future<List<Uint8List>> _isolateBuildSheetJpegs(
  List<PassportPrintSlot> slots,
  PrintPaper paper,
  String orientation,
  double gapMm,
  CutMarksStyle cutMarks,
) =>
    Isolate.run(
      () => buildPassportSheetJpegs(
        slots: slots,
        paper: paper,
        orientation: orientation,
        gapMm: gapMm,
        cutMarks: cutMarks,
        dpi: 300,
      ),
    );

Future<Uint8List> _isolateRenderSinglePassport(
  Uint8List sourceBytes,
  PassportEditOptions opts,
  int maxKb,
) =>
    Isolate.run(() {
      final rendered = renderPassportPhotoImage(sourceBytes, opts);
      return encodeSinglePassportJpeg(
        rendered,
        maxKb: maxKb == 0 ? null : maxKb,
      );
    });

class PassportPhotoScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const PassportPhotoScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<PassportPhotoScreen> createState() => _PassportPhotoScreenState();
}

class _PassportPhotoScreenState extends State<PassportPhotoScreen> {
  final List<_PhotoSlot> _slots = [];
  int _activeSlot = 0;
  int _stage = 0; // 0=Photo, 1=Crop&BG, 2=Enhance, 3=Sheet

  String _presetId = 'india_35x45';
  bool _brushMode = false; // false = Move/Crop, true = Manual BG Eraser/Restore
  bool _brushErase = true;
  double _brushRadius = 0.065;
  List<double>? _liveStrokePts;
  bool _holdOriginal = false;

  // Pinch-to-zoom state on Stage 1 canvas.
  double _gestureStartZoom = 1.0;

  // Debounce timer for color slider commits.
  Timer? _colorCommitTimer;

  PrintPaper _paper = printPapers.first; // 4x6
  String _orientation = 'auto';
  double _gapMm = 3.0;
  CutMarksStyle _cutMarks = CutMarksStyle.ticks;
  int _sheetPage = 0;

  bool _loadingPhotos = false;
  bool _exporting = false;
  String _statusMsg = '';
  SavedFile? _lastSaved;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _customWCtrl;
  late final TextEditingController _customHCtrl;

  static const _bgSwatches = <(String?, String, Color)>[
    (null, 'Original', Color(0xFFE5E7EB)),
    ('#FFFFFF', 'White', Color(0xFFFFFFFF)),
    ('#DBEAFE', 'Ice Blue', Color(0xFFDBEAFE)),
    ('#93C5FD', 'Sky Blue', Color(0xFF93C5FD)),
    ('#E5E7EB', 'Light Grey', Color(0xFFE5E7EB)),
    ('#FEF3C7', 'Cream', Color(0xFFFEF3C7)),
    ('#1E3A8A', 'Navy', Color(0xFF1E3A8A)),
  ];

  static const _borderSwatches = <(String, String, Color)>[
    ('#111827', 'Black', Color(0xFF111827)),
    ('#475569', 'Slate', Color(0xFF475569)),
    ('#CBD5E1', 'Light Grey', Color(0xFFCBD5E1)),
    ('#FFFFFF', 'White', Color(0xFFFFFFFF)),
    ('#1E3A8A', 'Navy', Color(0xFF1E3A8A)),
  ];

  static const _customPaletteColors = <String>[
    '#FFFFFF',
    '#F8FAFC',
    '#DBEAFE',
    '#BFDBFE',
    '#93C5FD',
    '#60A5FA',
    '#2563EB',
    '#1E3A8A',
    '#E5E7EB',
    '#9CA3AF',
    '#FEF3C7',
    '#FDE68A',
    '#DCFCE7',
    '#FCE7F3',
    '#FEE2E2',
    '#111827',
  ];

  @override
  void initState() {
    super.initState();
    final today = formatDay(DateTime.now().millisecondsSinceEpoch);
    _nameCtrl = TextEditingController();
    _dateCtrl = TextEditingController(text: 'DOP: $today');
    _customWCtrl = TextEditingController(text: '35');
    _customHCtrl = TextEditingController(text: '45');
  }

  @override
  void dispose() {
    _colorCommitTimer?.cancel();
    for (final s in _slots) {
      s.disposeImages();
    }
    _nameCtrl.dispose();
    _dateCtrl.dispose();
    _customWCtrl.dispose();
    _customHCtrl.dispose();
    super.dispose();
  }

  _PhotoSlot? get _current =>
      _slots.isEmpty ? null : _slots[_activeSlot.clamp(0, _slots.length - 1).toInt()];

  void _syncControllers(_PhotoSlot slot) {
    _nameCtrl.text = slot.opts.personName;
    _dateCtrl.text = slot.opts.photoDate.isNotEmpty
        ? slot.opts.photoDate
        : 'DOP: ${formatDay(DateTime.now().millisecondsSinceEpoch)}';
    _customWCtrl.text = slot.opts.widthMm.toStringAsFixed(0);
    _customHCtrl.text = slot.opts.heightMm.toStringAsFixed(0);
  }

  String _slotDisplayName(int index) {
    final name = _slots[index].opts.personName.trim();
    return name.isNotEmpty ? name : 'Person ${index + 1}';
  }

  Future<ui.Image> _rgbaToUiImage(Uint8List rgba, int w, int h) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      c.complete,
    );
    return c.future;
  }

  void _disposePostFrame(ui.Image? old) {
    if (old == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        old.dispose();
      } catch (_) {}
    });
  }

  void _scheduleSlotRender(_PhotoSlot slot, {int targetWidthPx = 400}) {
    slot.pendingWidthPx = targetWidthPx;
    if (slot.rendering) {
      slot.dirty = true;
      return;
    }
    _runSlotRender(slot);
  }

  Future<void> _runSlotRender(_PhotoSlot slot) async {
    slot.rendering = true;
    while (mounted && _slots.contains(slot)) {
      slot.dirty = false;
      final optsSnapshot = slot.opts;
      final widthPx = slot.pendingWidthPx ?? 400;
      final working = slot.working;

      try {
        final res = await _isolateRenderFromWorking(working, optsSnapshot, widthPx);
        if (!mounted || !_slots.contains(slot)) break;

        final imgUi = await _rgbaToUiImage(res.rgba, res.width, res.height);
        if (!mounted || !_slots.contains(slot)) {
          imgUi.dispose();
          break;
        }
        final old = slot.previewImage;
        setState(() {
          slot.previewImage = imgUi;
          slot.renderedOpts = optsSnapshot;
        });
        _disposePostFrame(old);
      } catch (_) {}

      if (!slot.dirty) break;
    }
    slot.rendering = false;
  }

  Future<void> _ensureOriginalComparisonImage(_PhotoSlot slot) async {
    if (!slot.needsOrigRefresh && slot.originalCropImage != null) return;
    final opts = slot.opts;
    final working = slot.working;
    try {
      final res = await _isolateRenderFromWorking(
        working,
        PassportEditOptions(
          widthMm: opts.widthMm,
          heightMm: opts.heightMm,
          zoom: opts.zoom,
          panX: opts.panX,
          panY: opts.panY,
          straightenDeg: opts.straightenDeg,
          rotateTurns: opts.rotateTurns,
          flipH: opts.flipH,
          borderMm: 0,
        ),
        400,
      );
      if (!mounted || !_slots.contains(slot)) return;
      final imgUi = await _rgbaToUiImage(res.rgba, res.width, res.height);
      if (!mounted || !_slots.contains(slot)) {
        imgUi.dispose();
        return;
      }
      final old = slot.originalCropImage;
      setState(() {
        slot.originalCropImage = imgUi;
        slot.needsOrigRefresh = false;
      });
      _disposePostFrame(old);
    } catch (_) {}
  }

  void _updateOpts(
    PassportEditOptions Function(PassportEditOptions) fn, {
    bool isLiveColor = false,
    bool isLiveCrop = false,
    bool applyToAll = false,
  }) {
    if (applyToAll) {
      for (final s in _slots) {
        s.opts = fn(s.opts);
        s.needsOrigRefresh = true;
      }
      setState(() {});
      for (final s in _slots) {
        _scheduleSlotRender(s, targetWidthPx: 400);
      }
      return;
    }

    final slot = _current;
    if (slot == null) return;
    slot.opts = fn(slot.opts);
    slot.needsOrigRefresh = true;
    setState(() {});

    if (isLiveColor) {
      _colorCommitTimer?.cancel();
      _colorCommitTimer = Timer(const Duration(milliseconds: 90), () {
        if (mounted && _slots.contains(slot)) {
          _scheduleSlotRender(slot, targetWidthPx: 400);
        }
      });
      return;
    }

    _scheduleSlotRender(slot, targetWidthPx: isLiveCrop ? 260 : 400);
  }

  void _commitHighResPreview() {
    final slot = _current;
    if (slot == null) return;
    _colorCommitTimer?.cancel();
    _scheduleSlotRender(slot, targetWidthPx: 420);
  }

  Future<void> _pickPhotos({
    bool camera = false,
    bool useFileBrowser = false,
  }) async {
    if (_loadingPhotos) return;
    setState(() {
      _loadingPhotos = true;
      _statusMsg = '';
    });
    try {
      final rawFiles = <(String name, Uint8List bytes)>[];

      if (camera && (Platform.isAndroid || Platform.isIOS)) {
        final x = await ImagePicker().pickImage(source: ImageSource.camera);
        if (x != null) {
          final bytes = await x.readAsBytes();
          if (bytes.isNotEmpty) {
            rawFiles.add((
              x.name.isNotEmpty ? x.name : p.basename(x.path),
              bytes,
            ));
          }
        }
      } else {
        final picked = useFileBrowser
            ? await PlatformFiles.pickImageFiles(multi: true)
            : await PlatformFiles.pickImages(multi: true);
        for (final f in picked) {
          final file = File(f.path);
          if (file.existsSync()) {
            final bytes = await file.readAsBytes();
            if (bytes.isNotEmpty) {
              rawFiles.add((f.name, bytes));
            }
          }
        }
      }
      if (rawFiles.isEmpty) return;

      final today = formatDay(DateTime.now().millisecondsSinceEpoch);
      final baseW = _slots.isNotEmpty ? _slots.first.opts.widthMm : 35.0;
      final baseH = _slots.isNotEmpty ? _slots.first.opts.heightMm : 45.0;
      final baseOpts = PassportEditOptions(
        widthMm: baseW,
        heightMm: baseH,
        photoDate: 'DOP: $today',
      );

      final prepared = await _isolatePrepareSlots(rawFiles, baseOpts);

      if (!mounted) return;
      final newSlots = <_PhotoSlot>[];
      for (final pItem in prepared) {
        final slot = _PhotoSlot(
          name: pItem.name,
          sourceBytes: pItem.sourceBytes,
          working: pItem.working,
          opts: baseOpts,
        );
        slot.previewImage = await _rgbaToUiImage(
          pItem.previewRgba,
          pItem.previewW,
          pItem.previewH,
        );
        slot.renderedOpts = baseOpts;
        newSlots.add(slot);
      }

      if (!mounted) {
        for (final s in newSlots) {
          s.disposeImages();
        }
        return;
      }

      setState(() {
        _slots.addAll(newSlots);
        _activeSlot = _slots.length - 1;
        if (_slots.length > 1) {
          for (final s in _slots) {
            if (s.copies == 0) s.copies = 4;
          }
        }
        _syncControllers(_slots[_activeSlot]);
        if (_stage == 0) _stage = 1;
      });

      if (NativeAndroid.available) {
        for (final s in newSlots) {
          unawaited(_runAiSegmentation(s));
        }
      }
    } catch (e) {
      if (mounted) {
        final rawErr = e.toString().split('\n').first.trim();
        final msg = 'Could not load photo: ${rawErr.isEmpty ? e : rawErr}';
        setState(() => _statusMsg = msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingPhotos = false);
    }
  }

  Future<void> _runAiSegmentation(_PhotoSlot slot) async {
    if (!NativeAndroid.available || slot.aiSegmenting) return;
    if (mounted && _slots.contains(slot)) {
      setState(() => slot.aiSegmenting = true);
    }
    try {
      final working = slot.working;
      final jpg = await _isolateEncodeWorkingJpg(working, 448);
      final seg = await NativeAndroid.segmentPortrait(jpg);
      if (!mounted || !_slots.contains(slot) || seg == null) return;

      final maskPlane = PassportMaskPlane(
        width: seg.width,
        height: seg.height,
        alphaBytes: seg.alphaBytes,
      );
      slot.personBox = seg.personBox;
      slot.opts = slot.opts.copyWith(
        aiMask: maskPlane,
        aiBgClean: slot.opts.bgColorHex != null ? true : slot.opts.aiBgClean,
      );
      setState(() {});
      if (slot.opts.aiBgClean) {
        _scheduleSlotRender(slot, targetWidthPx: 400);
      }
    } catch (_) {
    } finally {
      if (mounted && _slots.contains(slot)) {
        setState(() => slot.aiSegmenting = false);
      }
    }
  }

  void _autoFitFace() {
    final slot = _current;
    final box = slot?.personBox;
    if (slot == null || box == null) return;
    final fit = computeAutoFaceCrop(
      personBox: box,
      sourceWidth: slot.working.width,
      sourceHeight: slot.working.height,
      widthMm: slot.opts.widthMm,
      heightMm: slot.opts.heightMm,
      rotateTurns: slot.opts.rotateTurns,
      flipH: slot.opts.flipH,
    );
    _updateOpts(
      (cur) => cur.copyWith(
        zoom: fit.zoom,
        panX: fit.panX,
        panY: fit.panY,
      ),
    );
  }

  Future<void> _showAddPersonMenu() async {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      await _pickPhotos(camera: false);
      return;
    }
    final c = PaletteScope.of(context);
    final src = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: c.surface,
        title: Text('Add Person Photo', style: AppType.bold(c.ink)),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('gallery'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Choose from Gallery', style: AppType.item(c.ink)),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('files'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Browse Device Files (JPG/PNG)', style: AppType.item(c.ink)),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('camera'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Take Photo with Camera', style: AppType.item(c.ink)),
            ),
          ),
        ],
      ),
    );
    if (src == 'gallery') {
      await _pickPhotos(camera: false);
    } else if (src == 'files') {
      await _pickPhotos(useFileBrowser: true);
    } else if (src == 'camera') {
      await _pickPhotos(camera: true);
    }
  }

  Future<void> _duplicateSlot(int index) async {
    final src = _slots[index];
    final copyOpts = src.opts.copyWith(bgStrokes: List.of(src.opts.bgStrokes));
    final dup = _PhotoSlot(
      name: '${src.name} (copy)',
      sourceBytes: src.sourceBytes,
      working: src.working,
      opts: copyOpts,
      personBox: src.personBox,
      copies: src.copies == 0 ? 4 : src.copies,
    );
    setState(() {
      if (_slots.length == 1 && _slots.first.copies == 0) {
        _slots.first.copies = 4;
      }
      _slots.insert(index + 1, dup);
      _activeSlot = index + 1;
      _syncControllers(dup);
    });
    _scheduleSlotRender(dup, targetWidthPx: 400);
  }

  void _applySizeToAll(double wMm, double hMm) {
    _updateOpts(
      (cur) => cur.copyWith(widthMm: wMm, heightMm: hMm),
      applyToAll: true,
    );
  }

  void _applyBgToAll() {
    final cur = _current;
    if (cur == null || _slots.length <= 1) return;
    final src = cur.opts;
    _updateOpts(
      (o) => src.bgColorHex == null
          ? o.copyWith(
              clearBgColor: true,
              aiBgClean: src.aiBgClean,
              autoBgClean: src.autoBgClean,
              bgTolerance: src.bgTolerance,
            )
          : o.copyWith(
              bgColorHex: src.bgColorHex,
              aiBgClean: src.aiBgClean,
              autoBgClean: src.autoBgClean,
              bgTolerance: src.bgTolerance,
            ),
      applyToAll: true,
    );
    setState(() => _statusMsg = 'Applied background settings to all people.');
  }

  void _applyEnhanceAndBorderToAll() {
    final cur = _current;
    if (cur == null || _slots.length <= 1) return;
    final src = cur.opts;
    _updateOpts(
      (o) => o.copyWith(
        autoEnhance: src.autoEnhance,
        brightness: src.brightness,
        contrast: src.contrast,
        warmth: src.warmth,
        saturation: src.saturation,
        sharpness: src.sharpness,
        shadowLift: src.shadowLift,
        grayscale: src.grayscale,
        borderMm: src.borderMm,
        borderColorHex: src.borderColorHex,
      ),
      applyToAll: true,
    );
    setState(() => _statusMsg = 'Applied enhance & border to all people.');
  }

  void _applyBorderToAll() {
    final cur = _current;
    if (cur == null || _slots.length <= 1) return;
    final src = cur.opts;
    _updateOpts(
      (o) => o.copyWith(
        borderMm: src.borderMm,
        borderColorHex: src.borderColorHex,
      ),
      applyToAll: true,
    );
    setState(() => _statusMsg = 'Applied border to all people.');
  }

  Future<void> _exportPrintPdf() async {
    if (_slots.isEmpty || _exporting) return;
    final activeSlots = _slots.where((s) => s.copies >= 0).toList();
    if (activeSlots.isEmpty) {
      setState(() => _statusMsg = 'Select at least 1 copy for a person.');
      return;
    }
    setState(() {
      _exporting = true;
      _statusMsg = '';
    });
    try {
      final slotList = [
        for (final s in activeSlots)
          PassportPrintSlot(
            sourceBytes: s.sourceBytes,
            opts: s.opts,
            copies: s.copies,
          ),
      ];
      final paper = _paper;
      final orientation = _orientation;
      final gapMm = _gapMm;
      final cutMarks = _cutMarks;

      final pdfBytes = await _isolateBuildSheetPdf(
        slotList,
        paper,
        orientation,
        gapMm,
        cutMarks,
      );
      if (!mounted) return;
      final base =
          'Passport-${activeSlots.first.opts.widthMm.round()}x${activeSlots.first.opts.heightMm.round()}mm-${_paper.id}';
      final typed = await showPromptDialog(
        context,
        title: 'Save Print PDF',
        initial: base,
        subtitle: '300 DPI print-ready PDF saved in Files.',
        submitLabel: 'Save',
      );
      if (typed != null && typed.trim().isNotEmpty) {
        final saved = widget.appState.storage.saveBytes(
          stripPdfExt(typed.trim()),
          'pdf',
          pdfBytes,
        );
        setState(() {
          _lastSaved = saved;
          _statusMsg = 'Saved ${saved.name} (${formatSize(saved.size)})';
        });
        if (mounted) widget.onOpenViewer(saved.path, saved.name);
      }
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportSheetJpg() async {
    if (_slots.isEmpty || _exporting) return;
    final activeSlots = _slots.where((s) => s.copies >= 0).toList();
    if (activeSlots.isEmpty) {
      setState(() => _statusMsg = 'Select at least 1 copy for a person.');
      return;
    }
    setState(() {
      _exporting = true;
      _statusMsg = '';
    });
    try {
      final slotList = [
        for (final s in activeSlots)
          PassportPrintSlot(
            sourceBytes: s.sourceBytes,
            opts: s.opts,
            copies: s.copies,
          ),
      ];
      final paper = _paper;
      final orientation = _orientation;
      final gapMm = _gapMm;
      final cutMarks = _cutMarks;

      final jpgPages = await _isolateBuildSheetJpegs(
        slotList,
        paper,
        orientation,
        gapMm,
        cutMarks,
      );
      if (!mounted) return;

      SavedFile? last;
      for (var i = 0; i < jpgPages.length; i++) {
        final suffix = jpgPages.length > 1 ? '-p${i + 1}' : '';
        last = widget.appState.storage.saveBytes(
          'Passport-Sheet-${_paper.id}$suffix',
          'jpg',
          jpgPages[i],
        );
      }
      setState(() {
        _lastSaved = last;
        _statusMsg = jpgPages.length > 1
            ? 'Saved ${jpgPages.length} sheet JPGs (last: ${last!.name})'
            : 'Saved ${last!.name} (${formatSize(last.size)})';
      });
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportSingleFormJpg() async {
    final slot = _current;
    if (slot == null || _exporting) return;
    final c = PaletteScope.of(context);
    final maxKb = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: c.surface,
        title: Text('Target File Size (Online Form)', style: AppType.bold(c.ink)),
        children: [
          for (final opt in [
            (20, 'Under 20 KB (SSC / Govt Mini)'),
            (50, 'Under 50 KB (Most Indian Forms)'),
            (100, 'Under 100 KB (Passport / Visa)'),
            (0, 'Full 300 DPI Quality'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(opt.$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(opt.$2, style: AppType.item(c.ink)),
              ),
            ),
        ],
      ),
    );
    if (maxKb == null) return;

    setState(() {
      _exporting = true;
      _statusMsg = '';
    });
    try {
      final srcBytes = slot.sourceBytes;
      final opts = slot.opts;
      final jpg = await _isolateRenderSinglePassport(srcBytes, opts, maxKb);
      if (!mounted) return;
      final saved = widget.appState.storage.saveBytes(
        'Passport-Form-${maxKb == 0 ? 'HQ' : '${maxKb}KB'}',
        'jpg',
        jpg,
      );
      setState(() {
        _lastSaved = saved;
        _statusMsg = 'Saved ${saved.name} (${formatSize(saved.size)})';
      });
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _promptCustomCount(int slotIndex) async {
    final c = PaletteScope.of(context);
    final slot = _slots[slotIndex];
    final ctrl = TextEditingController(
      text: slot.copies > 0 ? '${slot.copies}' : '',
    );
    final res = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(
          'Copies for ${_slotDisplayName(slotIndex)}',
          style: AppType.bold(c.ink),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Enter number of photos (e.g. 1, 2, 5, 12)',
            hintText: '0 = Skip',
          ),
          onSubmitted: (v) {
            final n = int.tryParse(v.trim());
            Navigator.of(ctx).pop(n == null ? null : (n <= 0 ? -1 : n.clamp(1, 200).toInt()));
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: AppType.label(c.sub)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(0),
            child: Text('Max Fit', style: AppType.label(c.sub)),
          ),
          TextButton(
            onPressed: () {
              final n = int.tryParse(ctrl.text.trim());
              if (n == null) {
                Navigator.of(ctx).pop();
              } else {
                Navigator.of(ctx).pop(n <= 0 ? -1 : n.clamp(1, 200).toInt());
              }
            },
            child: Text('Apply', style: AppType.label(c.accent)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (res != null && mounted) {
      setState(() {
        slot.copies = res;
        _sheetPage = 0;
      });
    }
  }

  Future<void> _pickCustomBgColor() async {
    final c = PaletteScope.of(context);
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Choose Background Color', style: AppType.bold(c.ink)),
        content: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final hex in _customPaletteColors)
              GestureDetector(
                onTap: () => Navigator.of(ctx).pop(hex),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _colorFromHex(hex),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _current?.opts.bgColorHex == hex
                          ? c.accent
                          : c.lineStrong,
                      width: _current?.opts.bgColorHex == hex ? 2.5 : 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Close', style: AppType.label(c.sub)),
          ),
        ],
      ),
    );
    if (picked != null && mounted) {
      _updateOpts(
        (cur) {
          final hasAi = cur.aiMask != null;
          final needEnable = !cur.aiBgClean && !cur.autoBgClean && cur.bgStrokes.isEmpty;
          return cur.copyWith(
            bgColorHex: picked,
            aiBgClean: needEnable && hasAi ? true : cur.aiBgClean,
            autoBgClean: needEnable && !hasAi ? true : cur.autoBgClean,
          );
        },
      );
    }
  }

  Color _colorFromHex(String hex) {
    final clean = hex.replaceFirst('#', '');
    final v = int.tryParse(clean, radix: 16) ?? 0xFFFFFF;
    return Color(0xFF000000 | v);
  }

  ColorFilter? _liveColorDeltaFilter(
    PassportEditOptions target,
    PassportEditOptions? rendered,
  ) {
    if (rendered == null) return null;
    final dB = target.brightness - rendered.brightness;
    final dC = target.contrast - rendered.contrast;
    final dW = target.warmth - rendered.warmth;
    final dS = target.saturation - rendered.saturation;
    final dShadow = target.shadowLift - rendered.shadowLift;
    final grayChanged = target.grayscale != rendered.grayscale;

    if (dB.abs() < 0.002 &&
        dC.abs() < 0.002 &&
        dW.abs() < 0.002 &&
        dS.abs() < 0.002 &&
        dShadow.abs() < 0.002 &&
        !grayChanged) {
      return null;
    }

    final cAlpha = (1.0 + dC * 0.75).clamp(0.2, 2.2);
    final bOffset = dB * 75.0 + dShadow * 28.0;
    final wShift = dW * 26.0;
    final s = target.grayscale
        ? 0.0
        : (1.0 + dS * 0.85).clamp(0.0, 2.2);

    const rw = 0.299;
    const gw = 0.587;
    const bw = 0.114;
    final invS = 1.0 - s;

    final m00 = cAlpha * (invS * rw + s);
    final m01 = cAlpha * (invS * gw);
    final m02 = cAlpha * (invS * bw);
    final m10 = cAlpha * (invS * rw);
    final m11 = cAlpha * (invS * gw + s);
    final m12 = cAlpha * (invS * bw);
    final m20 = cAlpha * (invS * rw);
    final m21 = cAlpha * (invS * gw);
    final m22 = cAlpha * (invS * bw + s);

    final baseOffset = 128.0 * (1.0 - cAlpha) + bOffset;

    return ColorFilter.matrix(<double>[
      m00, m01, m02, 0, baseOffset + wShift,
      m10, m11, m12, 0, baseOffset,
      m20, m21, m22, 0, baseOffset - wShift,
      0, 0, 0, 1, 0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final wide = MediaQuery.of(context).size.width >= 820;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 14, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: MdiIcon(Mdi.arrowLeft, color: c.ink),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      'Passport Photo Print',
                      style: AppType.bold(c.ink).copyWith(fontSize: 17),
                    ),
                  ),
                  if (_loadingPhotos)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.accent,
                        ),
                      ),
                    ),
                  if (_slots.isNotEmpty)
                    TapBounce(
                      onTap: _showAddPersonMenu,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MdiIcon(Mdi.plus, size: 16, color: c.accent),
                            const SizedBox(width: 4),
                            Text('Add person', style: AppType.label(c.accent)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _buildStageBar(c),
            Expanded(
              child: _slots.isEmpty
                  ? _buildEmptySource(c)
                  : (wide
                      ? Row(
                          children: [
                            Expanded(flex: 5, child: _buildPreviewPane(c)),
                            Container(width: 0.7, color: c.line),
                            Expanded(flex: 5, child: _buildControlsPane(c)),
                          ],
                        )
                      : Column(
                          children: [
                            Expanded(flex: 5, child: _buildPreviewPane(c)),
                            Expanded(flex: 6, child: _buildControlsPane(c)),
                          ],
                        )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageBar(AppPalette c) {
    const labels = ['1. Photo', '2. Crop & BG', '3. Enhance', '4. Print Sheet'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            FilterChipPill(
              labels[i],
              _stage == i,
              onTap: () {
                if (i > 0 && _slots.isEmpty) return;
                setState(() => _stage = i);
              },
            ),
            if (i < labels.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptySource(AppPalette c) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EmptyState(
                graphic: const ToolArtTile('passportPhoto', size: 84),
                title: 'Passport Photo Studio',
                subtitle:
                    'Crop to exact 35×45 mm or 2×2 in, change background, add border & Name+DOP, and print multiple people on 4×6 or A4 sheets.',
                actions: [
                  AppBtn(
                    _loadingPhotos
                        ? 'Loading Photos…'
                        : 'Choose Photos from Gallery',
                    icon: Mdi.imageMultipleOutline,
                    kind: BtnKind.accent,
                    busy: _loadingPhotos,
                    onTap: () => _pickPhotos(camera: false),
                  ),
                  AppBtn(
                    'Browse Device Files',
                    icon: Mdi.folderOutline,
                    kind: BtnKind.secondary,
                    busy: _loadingPhotos,
                    onTap: () => _pickPhotos(useFileBrowser: true),
                  ),
                  if (Platform.isAndroid || Platform.isIOS)
                    AppBtn(
                      'Take Photo with Camera',
                      icon: Mdi.cameraOutline,
                      kind: BtnKind.secondary,
                      busy: _loadingPhotos,
                      onTap: () => _pickPhotos(camera: true),
                    ),
                ],
              ),
              if (_statusMsg.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _statusMsg,
                    style: AppType.small(c.accent),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPersonStrip(AppPalette c) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _slots.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          if (i == _slots.length) {
            return TapBounce(
              onTap: _showAddPersonMenu,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.lineStrong),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MdiIcon(Mdi.plus, size: 16, color: c.accent),
                    const SizedBox(width: 4),
                    Text('Add', style: AppType.label(c.accent)),
                  ],
                ),
              ),
            );
          }
          final s = _slots[i];
          final active = i == _activeSlot;
          final badge = s.copies < 0
              ? 'Skip'
              : (s.copies == 0 ? 'Max' : '×${s.copies}');
          return TapBounce(
            onTap: () => setState(() {
              _activeSlot = i;
              _syncControllers(s);
            }),
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
              decoration: BoxDecoration(
                color: active ? c.accentSoft : c.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: active ? c.accent : c.lineStrong,
                  width: active ? 1.4 : 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 28,
                      height: 36,
                      child: s.previewImage != null
                          ? RawImage(image: s.previewImage, fit: BoxFit.cover)
                          : Container(color: c.sunken),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _slotDisplayName(i),
                        style: AppType.small(active ? c.accent : c.ink)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        badge,
                        style: AppType.num(c.sub).copyWith(fontSize: 10.5),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPreviewPane(AppPalette c) {
    final slot = _current!;
    if (_stage == 3) {
      return _buildSheetPreview(c);
    }

    final aspect = slot.opts.widthMm / math.max(10.0, slot.opts.heightMm);
    final shownImage = _holdOriginal
        ? (slot.originalCropImage ?? slot.previewImage)
        : slot.previewImage;
    final colorFilter = _holdOriginal
        ? null
        : _liveColorDeltaFilter(slot.opts, slot.renderedOpts);

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.group),
      ),
      child: Column(
        children: [
          if (_slots.length > 1) ...[
            _buildPersonStrip(c),
            const SizedBox(height: 8),
          ],
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: aspect,
                child: LayoutBuilder(
                  builder: (_, box) {
                    return GestureDetector(
                      onPanStart: _stage == 1 && _brushMode
                          ? (d) {
                              final nx = (d.localPosition.dx / box.maxWidth)
                                  .clamp(0.0, 1.0);
                              final ny = (d.localPosition.dy / box.maxHeight)
                                  .clamp(0.0, 1.0);
                              setState(() => _liveStrokePts = [nx, ny]);
                            }
                          : null,
                      onPanUpdate: _stage == 1 && _brushMode
                          ? (d) {
                              final nx = (d.localPosition.dx / box.maxWidth)
                                  .clamp(0.0, 1.0);
                              final ny = (d.localPosition.dy / box.maxHeight)
                                  .clamp(0.0, 1.0);
                              setState(() {
                                _liveStrokePts = [...?_liveStrokePts, nx, ny];
                              });
                            }
                          : null,
                      onPanEnd: _stage == 1 && _brushMode
                          ? (_) {
                              final pts = _liveStrokePts;
                              _liveStrokePts = null;
                              if (pts != null && pts.length >= 2) {
                                _updateOpts(
                                  (o) => o.copyWith(
                                    bgColorHex: o.bgColorHex ?? '#FFFFFF',
                                    bgStrokes: [
                                      ...o.bgStrokes,
                                      BgBrushStroke(
                                        erase: _brushErase,
                                        radius: _brushRadius,
                                        points: pts,
                                      ),
                                    ],
                                  ),
                                );
                              } else {
                                setState(() {});
                              }
                            }
                          : null,
                      onScaleStart: _stage == 1 && !_brushMode
                          ? (_) {
                              _gestureStartZoom = slot.opts.zoom;
                            }
                          : null,
                      onScaleUpdate: _stage == 1 && !_brushMode
                          ? (d) {
                              final nextZoom = d.pointerCount >= 2
                                  ? (_gestureStartZoom * d.scale).clamp(1.0, 4.0)
                                  : slot.opts.zoom;
                              _updateOpts(
                                (o) => o.copyWith(
                                  zoom: nextZoom,
                                  panX: (o.panX +
                                          d.focalPointDelta.dx /
                                              box.maxWidth *
                                              1.6)
                                      .clamp(-1.0, 1.0),
                                  panY: (o.panY +
                                          d.focalPointDelta.dy /
                                              box.maxHeight *
                                              1.6)
                                      .clamp(-1.0, 1.0),
                                ),
                                isLiveCrop: true,
                              );
                            }
                          : null,
                      onScaleEnd: _stage == 1 && !_brushMode
                          ? (_) => _commitHighResPreview()
                          : null,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (shownImage != null)
                              colorFilter != null
                                  ? ColorFiltered(
                                      colorFilter: colorFilter,
                                      child: RawImage(
                                        image: shownImage,
                                        fit: BoxFit.fill,
                                      ),
                                    )
                                  : RawImage(
                                      image: shownImage,
                                      fit: BoxFit.fill,
                                    ),
                            if (_stage == 1 && !_brushMode)
                              IgnorePointer(
                                child: CustomPaint(painter: _HeadGuidePainter()),
                              ),
                            if (_liveStrokePts != null)
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: _LiveBrushPainter(
                                    points: _liveStrokePts!,
                                    radius: _brushRadius,
                                    color: _brushErase
                                        ? c.accent.withValues(alpha: 0.55)
                                        : Colors.green.withValues(alpha: 0.55),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${slot.opts.widthMm.toStringAsFixed(0)}×${slot.opts.heightMm.toStringAsFixed(0)} mm · 300 DPI',
                style: AppType.num(c.sub),
              ),
              const Spacer(),
              if (_stage == 2)
                GestureDetector(
                  onTapDown: (_) {
                    _ensureOriginalComparisonImage(slot);
                    setState(() => _holdOriginal = true);
                  },
                  onTapUp: (_) => setState(() => _holdOriginal = false),
                  onTapCancel: () => setState(() => _holdOriginal = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _holdOriginal ? c.accent : c.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.lineStrong),
                    ),
                    child: Text(
                      _holdOriginal ? 'Showing Original' : 'Hold to Compare',
                      style: AppType.small(_holdOriginal ? Colors.white : c.ink),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  PrintSheetPlan _currentSheetPlan() {
    final activeSlots = _slots.where((s) => s.copies >= 0).toList();
    final primary = _slots.first.opts;
    return computePrintSheetPlan(
      paper: _paper,
      orientation: _orientation,
      photoWmm: primary.widthMm,
      photoHmm: primary.heightMm,
      gapMm: _gapMm,
      marginMm: 5.0,
      slotCopies: [for (final s in activeSlots) s.copies],
    );
  }

  Widget _buildSheetPreview(AppPalette c) {
    final activeSlots = _slots.where((s) => s.copies >= 0).toList();
    final primary = _slots.first.opts;
    final plan = computePrintSheetPlan(
      paper: _paper,
      orientation: _orientation,
      photoWmm: primary.widthMm,
      photoHmm: primary.heightMm,
      gapMm: _gapMm,
      marginMm: 5.0,
      slotCopies: [for (final s in activeSlots) s.copies],
    );
    final pageIdx = _sheetPage.clamp(0, math.max(0, plan.pageCount - 1)).toInt();
    final pagePlacements =
        plan.pages.isEmpty ? const <PrintSheetPlacement>[] : plan.pages[pageIdx];

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.group),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: plan.sheetWidthMm / plan.sheetHeightMm,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  child: LayoutBuilder(
                    builder: (_, box) {
                      final kx = box.maxWidth / plan.sheetWidthMm;
                      final ky = box.maxHeight / plan.sheetHeightMm;
                      return Stack(
                        children: [
                          for (final pl in pagePlacements)
                            Positioned(
                              left: pl.xMm * kx,
                              top: pl.yMm * ky,
                              width: pl.wMm * kx,
                              height: pl.hMm * ky,
                              child: activeSlots[pl.slotIndex].previewImage != null
                                  ? RawImage(
                                      image: activeSlots[pl.slotIndex].previewImage,
                                      fit: BoxFit.fill,
                                    )
                                  : const SizedBox(),
                            ),
                          if (_cutMarks != CutMarksStyle.none)
                            IgnorePointer(
                              child: CustomPaint(
                                size: Size(box.maxWidth, box.maxHeight),
                                painter: _SheetCutMarksPainter(
                                  placements: pagePlacements,
                                  kx: kx,
                                  ky: ky,
                                  style: _cutMarks,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (plan.pageCount > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: MdiIcon(
                    Mdi.chevronLeft,
                    size: 18,
                    color: pageIdx > 0 ? c.ink : c.sub,
                  ),
                  onPressed: pageIdx > 0
                      ? () => setState(() => _sheetPage = pageIdx - 1)
                      : null,
                ),
              Flexible(
                child: Text(
                  '${_paper.label} (${plan.sheetWidthMm.round()}×${plan.sheetHeightMm.round()} mm) · '
                  '${pagePlacements.length}/${plan.maxCapacity} on page'
                  '${plan.pageCount > 1 ? ' · Page ${pageIdx + 1}/${plan.pageCount} (${plan.totalPlaced} total)' : ''}',
                  style: AppType.num(c.sub),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (plan.pageCount > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: MdiIcon(
                    Mdi.chevronRight,
                    size: 18,
                    color: pageIdx + 1 < plan.pageCount ? c.ink : c.sub,
                  ),
                  onPressed: pageIdx + 1 < plan.pageCount
                      ? () => setState(() => _sheetPage = pageIdx + 1)
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildControlsPane(AppPalette c) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: switch (_stage) {
        0 => _buildStage0Controls(c),
        1 => _buildStage1Controls(c),
        2 => _buildStage2Controls(c),
        _ => _buildStage3Controls(c),
      },
    );
  }

  List<Widget> _buildStage0Controls(AppPalette c) {
    return [
      GroupCard(
        children: [
          for (var i = 0; i < _slots.length; i++)
            ListRow(
              title: _slotDisplayName(i),
              subtitle:
                  '${_slots[i].opts.widthMm.round()}×${_slots[i].opts.heightMm.round()} mm · ${_copiesLabel(_slots[i].copies)}',
              leading: _slots[i].previewImage != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: 34,
                        height: 44,
                        child: RawImage(
                          image: _slots[i].previewImage,
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                  : const DocGlyph(DocKind.jpg),
              onTap: () => setState(() {
                _activeSlot = i;
                _syncControllers(_slots[i]);
              }),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Crop & BG',
                    icon: MdiIcon(
                      Mdi.crop,
                      size: 18,
                      color: c.ink,
                    ),
                    onPressed: () => setState(() {
                      _activeSlot = i;
                      _syncControllers(_slots[i]);
                      _stage = 1;
                    }),
                  ),
                  IconButton(
                    tooltip: 'Duplicate person',
                    icon: MdiIcon(
                      Mdi.plusBoxMultipleOutline,
                      size: 18,
                      color: c.sub,
                    ),
                    onPressed: () => _duplicateSlot(i),
                  ),
                  IconButton(
                    tooltip: 'Remove person',
                    icon: MdiIcon(Mdi.deleteOutline, size: 18, color: c.accent),
                    onPressed: () {
                      final removed = _slots[i];
                      setState(() {
                        _slots.removeAt(i);
                        if (_activeSlot >= _slots.length) {
                          _activeSlot = math.max(0, _slots.length - 1);
                        }
                        if (_slots.isNotEmpty) {
                          _syncControllers(_slots[_activeSlot]);
                        }
                      });
                      removed.disposeImages();
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: AppBtn(
              'Add Photos',
              icon: Mdi.imageMultipleOutline,
              kind: BtnKind.secondary,
              height: 46,
              busy: _loadingPhotos,
              onTap: () => _pickPhotos(camera: false),
            ),
          ),
          if (Platform.isAndroid || Platform.isIOS) ...[
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'Camera',
                icon: Mdi.cameraOutline,
                kind: BtnKind.secondary,
                height: 46,
                busy: _loadingPhotos,
                onTap: () => _pickPhotos(camera: true),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 14),
      AppBtn(
        'Next: Crop & Background',
        kind: BtnKind.accent,
        onTap: () => setState(() => _stage = 1),
      ),
    ];
  }

  String _copiesLabel(int copies) {
    if (copies < 0) return 'Skipped';
    if (copies == 0) return 'Max fit';
    return '$copies ${copies == 1 ? 'photo' : 'photos'}';
  }

  List<Widget> _buildStage1Controls(AppPalette c) {
    final slot = _current!;
    final o = slot.opts;

    return [
      Text('PASSPORT SIZE PRESET', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final pr in passportPresets) ...[
              FilterChipPill(
                '${pr.label} (${pr.subtitle})',
                _presetId == pr.id,
                onTap: () {
                  setState(() => _presetId = pr.id);
                  if (pr.id != 'custom') {
                    _customWCtrl.text = pr.widthMm.toStringAsFixed(0);
                    _customHCtrl.text = pr.heightMm.toStringAsFixed(0);
                    _applySizeToAll(pr.widthMm, pr.heightMm);
                  }
                },
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      if (_presetId == 'custom') ...[
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customWCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Width (mm)'),
                onChanged: (v) {
                  final val = double.tryParse(v);
                  if (val != null && val >= 10 && val <= 150) {
                    _updateOpts(
                      (cur) => cur.copyWith(widthMm: val),
                      applyToAll: true,
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _customHCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Height (mm)'),
                onChanged: (v) {
                  final val = double.tryParse(v);
                  if (val != null && val >= 10 && val <= 180) {
                    _updateOpts(
                      (cur) => cur.copyWith(heightMm: val),
                      applyToAll: true,
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      SegmentedPill<bool>(
        items: const [(false, 'Move & Crop'), (true, 'BG & Eraser')],
        value: _brushMode,
        onChanged: (v) => setState(() => _brushMode = v),
      ),
      const SizedBox(height: 12),
      if (!_brushMode) ...[
        _sliderRow(
          c,
          'Zoom (or pinch photo)',
          '${o.zoom.toStringAsFixed(2)}×',
          o.zoom,
          1.0,
          4.0,
          (v) => _updateOpts(
            (cur) => cur.copyWith(zoom: v),
            isLiveCrop: true,
          ),
          onChangeEnd: (_) => _commitHighResPreview(),
        ),
        _sliderRow(
          c,
          'Straighten',
          '${o.straightenDeg.toStringAsFixed(1)}°',
          o.straightenDeg,
          -15.0,
          15.0,
          (v) => _updateOpts(
            (cur) => cur.copyWith(straightenDeg: v),
            isLiveCrop: true,
          ),
          onChangeEnd: (_) => _commitHighResPreview(),
        ),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Rotate 90°',
                icon: Mdi.rotateRight,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () => _updateOpts(
                  (cur) => cur.copyWith(rotateTurns: (cur.rotateTurns + 1) % 4),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'Mirror Flip',
                icon: Mdi.swapHorizontal,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () =>
                    _updateOpts((cur) => cur.copyWith(flipH: !cur.flipH)),
              ),
            ),
          ],
        ),
        if (slot.personBox != null) ...[
          const SizedBox(height: 10),
          AppBtn(
            'Auto Fit Face to Oval',
            icon: Mdi.autoFix,
            kind: BtnKind.secondary,
            height: 42,
            onTap: _autoFitFace,
          ),
        ],
      ] else ...[
        Row(
          children: [
            Expanded(
              child: Text('BACKGROUND COLOR', style: AppType.caption(c.sub)),
            ),
            if (_slots.length > 1)
              TextButton(
                onPressed: _applyBgToAll,
                child: Text('Apply BG to All', style: AppType.label(c.accent)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final sw in _bgSwatches) ...[
                TapBounce(
                  scaleTo: 0.9,
                  onTap: () => _updateOpts(
                    (cur) {
                      if (sw.$1 == null) {
                        return cur.copyWith(
                          clearBgColor: true,
                          aiBgClean: false,
                          autoBgClean: false,
                        );
                      }
                      final hasAi = cur.aiMask != null;
                      final needEnable = !cur.aiBgClean &&
                          !cur.autoBgClean &&
                          cur.bgStrokes.isEmpty;
                      return cur.copyWith(
                        bgColorHex: sw.$1,
                        aiBgClean: needEnable && hasAi ? true : cur.aiBgClean,
                        autoBgClean:
                            needEnable && !hasAi ? true : cur.autoBgClean,
                      );
                    },
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: sw.$3,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: o.bgColorHex == sw.$1 ? c.accent : c.lineStrong,
                            width: o.bgColorHex == sw.$1 ? 2.5 : 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sw.$2,
                        style: AppType.num(c.sub).copyWith(fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
              ],
              TapBounce(
                scaleTo: 0.9,
                onTap: _pickCustomBgColor,
                child: Column(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: const SweepGradient(
                          colors: [
                            Color(0xFFEF4444),
                            Color(0xFFF59E0B),
                            Color(0xFF10B981),
                            Color(0xFF3B82F6),
                            Color(0xFF8B5CF6),
                            Color(0xFFEF4444),
                          ],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(color: c.lineStrong, width: 1),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Custom',
                      style: AppType.num(c.sub).copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GroupCard(
          children: [
            if (NativeAndroid.available)
              ListRow(
                title: 'AI Portrait Cutout (Offline)',
                subtitle: slot.aiSegmenting
                    ? 'Detecting person silhouette…'
                    : (o.aiMask != null
                        ? 'Removes any outdoor, room, or busy background'
                        : 'Tap to run AI person cutout'),
                onTap: () {
                  if (o.aiMask == null) {
                    _updateOpts(
                      (cur) => cur.copyWith(
                        aiBgClean: true,
                        bgColorHex: cur.bgColorHex ?? '#FFFFFF',
                      ),
                    );
                    _runAiSegmentation(slot);
                  } else {
                    _updateOpts(
                      (cur) => cur.copyWith(
                        aiBgClean: !cur.aiBgClean,
                        bgColorHex: cur.bgColorHex ?? '#FFFFFF',
                      ),
                    );
                  }
                },
                trailing: slot.aiSegmenting
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.accent,
                        ),
                      )
                    : Switch(
                        value: o.aiBgClean,
                        activeThumbColor: c.accent,
                        onChanged: (v) {
                          _updateOpts(
                            (cur) => cur.copyWith(
                              aiBgClean: v,
                              bgColorHex: cur.bgColorHex ?? '#FFFFFF',
                            ),
                          );
                          if (v && o.aiMask == null) {
                            _runAiSegmentation(slot);
                          }
                        },
                      ),
              ),
            ListRow(
              title: 'Auto Clean Plain Wall BG',
              subtitle: 'Removes uniform wall color around edges',
              onTap: () => _updateOpts(
                (cur) => cur.copyWith(
                  autoBgClean: !cur.autoBgClean,
                  bgColorHex: cur.bgColorHex ?? '#FFFFFF',
                ),
              ),
              trailing: Switch(
                value: o.autoBgClean,
                activeThumbColor: c.accent,
                onChanged: (v) => _updateOpts(
                  (cur) => cur.copyWith(
                    autoBgClean: v,
                    bgColorHex: cur.bgColorHex ?? '#FFFFFF',
                  ),
                ),
              ),
            ),
          ],
        ),
        if (o.aiBgClean || o.autoBgClean)
          _sliderRow(
            c,
            o.aiBgClean ? 'Cutout Edge / Tolerance' : 'BG Tolerance',
            '${(o.bgTolerance * 100).round()}%',
            o.bgTolerance,
            0.06,
            0.55,
            (v) => _updateOpts(
              (cur) => cur.copyWith(bgTolerance: v),
              isLiveCrop: true,
            ),
            onChangeEnd: (_) => _commitHighResPreview(),
          ),
        const SizedBox(height: 8),
        Text(
          'MANUAL BRUSH (DRAG ON PHOTO ABOVE)',
          style: AppType.caption(c.sub),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            FilterChipPill(
              'Erase BG',
              _brushErase,
              onTap: () => setState(() => _brushErase = true),
            ),
            const SizedBox(width: 8),
            FilterChipPill(
              'Restore Photo',
              !_brushErase,
              onTap: () => setState(() => _brushErase = false),
            ),
            const Spacer(),
            if (o.bgStrokes.isNotEmpty) ...[
              TextButton(
                onPressed: () => _updateOpts(
                  (cur) => cur.copyWith(
                    bgStrokes:
                        cur.bgStrokes.sublist(0, cur.bgStrokes.length - 1),
                  ),
                ),
                child: Text('Undo', style: AppType.label(c.accent)),
              ),
              TextButton(
                onPressed: () =>
                    _updateOpts((cur) => cur.copyWith(bgStrokes: const [])),
                child: Text('Clear', style: AppType.label(c.sub)),
              ),
            ],
          ],
        ),
        _sliderRow(
          c,
          'Brush Size',
          '${(_brushRadius * 100).round()}',
          _brushRadius,
          0.02,
          0.16,
          (v) => setState(() => _brushRadius = v),
        ),
      ],
      const SizedBox(height: 12),
      AppBtn(
        'Next: Enhance, Border & Name',
        kind: BtnKind.accent,
        onTap: () => setState(() => _stage = 2),
      ),
    ];
  }

  List<Widget> _buildStage2Controls(AppPalette c) {
    final o = _current!.opts;
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilterChipPill(
            'Auto Enhance',
            o.autoEnhance,
            onTap: () =>
                _updateOpts((cur) => cur.copyWith(autoEnhance: !cur.autoEnhance)),
          ),
          FilterChipPill(
            'B&W',
            o.grayscale,
            onTap: () =>
                _updateOpts((cur) => cur.copyWith(grayscale: !cur.grayscale)),
          ),
          TextButton(
            onPressed: () => _updateOpts(
              (cur) => cur.copyWith(
                autoEnhance: false,
                brightness: 0,
                contrast: 0,
                warmth: 0,
                saturation: 0,
                sharpness: 0,
                shadowLift: 0,
                grayscale: false,
              ),
            ),
            child: Text('Reset', style: AppType.label(c.accent)),
          ),
          if (_slots.length > 1)
            TextButton(
              onPressed: _applyEnhanceAndBorderToAll,
              child: Text('Apply All', style: AppType.label(c.accent)),
            ),
        ],
      ),
      _sliderRow(
        c,
        'Brightness',
        '${(o.brightness * 100).round()}',
        o.brightness,
        -0.8,
        0.8,
        (v) => _updateOpts(
          (cur) => cur.copyWith(brightness: v),
          isLiveColor: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      _sliderRow(
        c,
        'Contrast',
        '${(o.contrast * 100).round()}',
        o.contrast,
        -0.8,
        0.8,
        (v) => _updateOpts(
          (cur) => cur.copyWith(contrast: v),
          isLiveColor: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      _sliderRow(
        c,
        'Warmth',
        '${(o.warmth * 100).round()}',
        o.warmth,
        -1.0,
        1.0,
        (v) => _updateOpts(
          (cur) => cur.copyWith(warmth: v),
          isLiveColor: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      _sliderRow(
        c,
        'Saturation',
        '${(o.saturation * 100).round()}',
        o.saturation,
        -1.0,
        1.0,
        (v) => _updateOpts(
          (cur) => cur.copyWith(saturation: v),
          isLiveColor: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      _sliderRow(
        c,
        'Sharpness',
        '${(o.sharpness * 100).round()}',
        o.sharpness,
        0.0,
        1.0,
        (v) => _updateOpts(
          (cur) => cur.copyWith(sharpness: v),
          isLiveCrop: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      _sliderRow(
        c,
        'Shadow Lift',
        '${(o.shadowLift * 100).round()}',
        o.shadowLift,
        0.0,
        1.0,
        (v) => _updateOpts(
          (cur) => cur.copyWith(shadowLift: v),
          isLiveColor: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      const SizedBox(height: 8),
      GroupCard(
        children: [
          ListRow(
            title: 'Name & Date (DOP) Strip',
            subtitle: 'For SSC / Govt exam forms',
            onTap: () => _updateOpts(
              (cur) => cur.copyWith(
                showNameDate: !cur.showNameDate,
                photoDate: _dateCtrl.text,
              ),
            ),
            trailing: Switch(
              value: o.showNameDate,
              activeThumbColor: c.accent,
              onChanged: (v) => _updateOpts(
                (cur) => cur.copyWith(
                  showNameDate: v,
                  photoDate: _dateCtrl.text,
                ),
              ),
            ),
          ),
        ],
      ),
      if (o.showNameDate) ...[
        const SizedBox(height: 10),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Full Name',
            hintText: 'e.g. RAHUL KUMAR',
          ),
          onChanged: (v) => _updateOpts(
            (cur) => cur.copyWith(personName: v),
            isLiveColor: true,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _dateCtrl,
          decoration: const InputDecoration(
            labelText: 'Date of Photo',
            hintText: 'DOP: 30/11/2026',
          ),
          onChanged: (v) => _updateOpts(
            (cur) => cur.copyWith(photoDate: v),
            isLiveColor: true,
          ),
        ),
      ],
      const SizedBox(height: 12),
      ..._buildBorderControls(c, o),
      const SizedBox(height: 14),
      AppBtn(
        'Next: Print Sheet & Export',
        kind: BtnKind.accent,
        onTap: () => setState(() => _stage = 3),
      ),
    ];
  }

  List<Widget> _buildBorderControls(AppPalette c, PassportEditOptions o) {
    return [
      Row(
        children: [
          Expanded(child: Text('PHOTO BORDER', style: AppType.caption(c.sub))),
          if (_slots.length > 1)
            TextButton(
              onPressed: _applyBorderToAll,
              child: Text('Apply to All', style: AppType.label(c.accent)),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final b in [
            (0.0, 'None'),
            (0.4, 'Thin'),
            (0.8, 'Medium'),
            (1.2, 'Thick'),
          ])
            FilterChipPill(
              b.$2,
              (o.borderMm - b.$1).abs() < 0.05,
              onTap: () => _updateOpts((cur) => cur.copyWith(borderMm: b.$1)),
            ),
        ],
      ),
      _sliderRow(
        c,
        'Border Thickness',
        o.borderMm <= 0.03 ? 'None' : '${o.borderMm.toStringAsFixed(1)} mm',
        o.borderMm,
        0.0,
        2.0,
        (v) => _updateOpts(
          (cur) => cur.copyWith(borderMm: v),
          isLiveCrop: true,
        ),
        onChangeEnd: (_) => _commitHighResPreview(),
      ),
      if (o.borderMm > 0.03) ...[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final b in _borderSwatches) ...[
                TapBounce(
                  scaleTo: 0.9,
                  onTap: () => _updateOpts(
                    (cur) => cur.copyWith(borderColorHex: b.$1),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: b.$3,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: o.borderColorHex == b.$1
                                ? c.accent
                                : c.lineStrong,
                            width: o.borderColorHex == b.$1 ? 2.5 : 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        b.$2,
                        style: AppType.num(c.sub).copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
      ],
    ];
  }

  List<Widget> _buildStage3Controls(AppPalette c) {
    final plan = _currentSheetPlan();
    final curOpts = _current!.opts;

    return [
      Text('PAPER SIZE', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final pr in printPapers) ...[
              FilterChipPill(
                pr.label,
                _paper.id == pr.id,
                onTap: () => setState(() {
                  _paper = pr;
                  _sheetPage = 0;
                }),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text('ORIENTATION', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      SegmentedPill<String>(
        items: const [
          ('auto', 'Auto'),
          ('portrait', 'Portrait'),
          ('landscape', 'Landscape'),
        ],
        value: _orientation,
        onChanged: (v) => setState(() {
          _orientation = v;
          _sheetPage = 0;
        }),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: Text(
              'PHOTOS PER PERSON (TOTAL: ${plan.totalPlaced})',
              style: AppType.caption(c.sub),
            ),
          ),
          TapBounce(
            onTap: _showAddPersonMenu,
            child: Text('+ Add Person', style: AppType.label(c.accent)),
          ),
        ],
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < _slots.length; i++) ...[
        _buildPersonCountCard(c, i, plan.maxCapacity),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 4),
      ..._buildBorderControls(c, curOpts),
      _sliderRow(
        c,
        'Photo Gap',
        '${_gapMm.toStringAsFixed(1)} mm',
        _gapMm,
        0.0,
        6.0,
        (v) => setState(() => _gapMm = v),
      ),
      Text('CUT MARKS', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final cm in [
            (CutMarksStyle.ticks, 'Corner Ticks'),
            (CutMarksStyle.dashedGrid, 'Box Outline'),
            (CutMarksStyle.none, 'None'),
          ])
            FilterChipPill(
              cm.$2,
              _cutMarks == cm.$1,
              onTap: () => setState(() => _cutMarks = cm.$1),
            ),
        ],
      ),
      const SizedBox(height: 16),
      AppBtn(
        _exporting
            ? 'Building Print PDF…'
            : 'Save Print PDF (300 DPI${plan.pageCount > 1 ? ' · ${plan.pageCount} pages' : ''})',
        icon: Mdi.filePdfBox,
        kind: BtnKind.accent,
        busy: _exporting,
        onTap: _exportPrintPdf,
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: AppBtn(
              'Sheet JPG',
              icon: Mdi.fileImageOutline,
              kind: BtnKind.secondary,
              height: 46,
              busy: _exporting,
              onTap: _exportSheetJpg,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppBtn(
              'Form Photo (KB)',
              icon: Mdi.resize,
              kind: BtnKind.secondary,
              height: 46,
              busy: _exporting,
              onTap: _exportSingleFormJpg,
            ),
          ),
        ],
      ),
      if (_statusMsg.isNotEmpty) ...[
        const SizedBox(height: 12),
        GroupCard(
          children: [
            ListRow(
              title: _statusMsg,
              trailing: _lastSaved != null
                  ? IconButton(
                      icon: MdiIcon(
                        Mdi.shareVariantOutline,
                        size: 18,
                        color: c.ink,
                      ),
                      onPressed: () => PlatformFiles.shareFile(
                        _lastSaved!.path,
                        title: _lastSaved!.name,
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ],
    ];
  }

  Widget _buildPersonCountCard(AppPalette c, int i, int maxPerSheet) {
    final slot = _slots[i];
    final active = i == _activeSlot;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadii.group),
        border: Border.all(
          color: active ? c.accent : c.lineStrong,
          width: active ? 1.2 : 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() {
                  _activeSlot = i;
                  _syncControllers(slot);
                }),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 34,
                    height: 44,
                    child: slot.previewImage != null
                        ? RawImage(image: slot.previewImage, fit: BoxFit.cover)
                        : Container(color: c.sunken),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _slotDisplayName(i),
                      style: AppType.med(c.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _copiesLabel(slot.copies),
                      style: AppType.small(c.sub),
                    ),
                  ],
                ),
              ),
              _stepperBtn(
                c,
                '−',
                () => setState(() {
                  if (slot.copies == 0) {
                    slot.copies = math.max(1, maxPerSheet - 1);
                  } else if (slot.copies > 1) {
                    slot.copies -= 1;
                  } else {
                    slot.copies = -1;
                  }
                  _sheetPage = 0;
                }),
              ),
              const SizedBox(width: 6),
              TapBounce(
                onTap: () => _promptCustomCount(i),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.accent.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    slot.copies < 0
                        ? '0'
                        : (slot.copies == 0 ? 'Max' : '${slot.copies}'),
                    style: AppType.label(c.accent),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _stepperBtn(
                c,
                '+',
                () => setState(() {
                  if (slot.copies < 0) {
                    slot.copies = 1;
                  } else if (slot.copies == 0) {
                    slot.copies = maxPerSheet + 1;
                  } else {
                    slot.copies = (slot.copies + 1).clamp(1, 200).toInt();
                  }
                  _sheetPage = 0;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final count in [1, 2, 4, 6, 8, 0, -1])
                FilterChipPill(
                  count == 0 ? 'Max' : (count < 0 ? 'Skip' : '$count'),
                  slot.copies == count,
                  onTap: () => setState(() {
                    slot.copies = count;
                    _sheetPage = 0;
                  }),
                ),
              FilterChipPill(
                'Custom…',
                slot.copies > 0 && ![1, 2, 4, 6, 8].contains(slot.copies),
                onTap: () => _promptCustomCount(i),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepperBtn(AppPalette c, String label, VoidCallback onTap) {
    return TapBounce(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.sunken,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.lineStrong),
        ),
        child: Text(
          label,
          style: AppType.bold(c.ink).copyWith(fontSize: 16),
        ),
      ),
    );
  }

  Widget _sliderRow(
    AppPalette c,
    String label,
    String valText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    ValueChanged<double>? onChangeEnd,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: AppType.small(c.ink))),
            Text(valText, style: AppType.num(c.sub)),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          activeColor: c.accent,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ],
    );
  }
}

class _HeadGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final ovalRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.42),
      width: size.width * 0.56,
      height: size.height * 0.54,
    );
    canvas.drawOval(ovalRect, p);

    final dash = Paint()
      ..color = const Color(0xFFB91C1C).withValues(alpha: 0.75)
      ..strokeWidth = 1.2;
    // Crown & chin alignment guides.
    canvas.drawLine(
      Offset(size.width * 0.14, size.height * 0.14),
      Offset(size.width * 0.86, size.height * 0.14),
      dash,
    );
    canvas.drawLine(
      Offset(size.width * 0.14, size.height * 0.69),
      Offset(size.width * 0.86, size.height * 0.69),
      dash,
    );
  }

  @override
  bool shouldRepaint(_HeadGuidePainter oldDelegate) => false;
}

class _LiveBrushPainter extends CustomPainter {
  final List<double> points;
  final double radius;
  final Color color;

  _LiveBrushPainter({
    required this.points,
    required this.radius,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(4.0, radius * size.width * 2);
    final path = Path()..moveTo(points[0] * size.width, points[1] * size.height);
    for (var i = 2; i + 1 < points.length; i += 2) {
      path.lineTo(points[i] * size.width, points[i + 1] * size.height);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_LiveBrushPainter oldDelegate) => true;
}

class _SheetCutMarksPainter extends CustomPainter {
  final List<PrintSheetPlacement> placements;
  final double kx;
  final double ky;
  final CutMarksStyle style;

  const _SheetCutMarksPainter({
    required this.placements,
    required this.kx,
    required this.ky,
    required this.style,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (style == CutMarksStyle.none) return;
    final paint = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    for (final pl in placements) {
      final x = pl.xMm * kx;
      final y = pl.yMm * ky;
      final w = pl.wMm * kx;
      final h = pl.hMm * ky;

      if (style == CutMarksStyle.dashedGrid) {
        _drawDashedRect(canvas, Rect.fromLTWH(x, y, w, h), paint);
      } else if (style == CutMarksStyle.ticks) {
        const t = 5.0;
        // Top-left
        canvas.drawLine(Offset(x - t, y), Offset(x, y), paint);
        canvas.drawLine(Offset(x, y - t), Offset(x, y), paint);
        // Top-right
        canvas.drawLine(Offset(x + w, y), Offset(x + w + t, y), paint);
        canvas.drawLine(Offset(x + w, y - t), Offset(x + w, y), paint);
        // Bottom-left
        canvas.drawLine(Offset(x - t, y + h), Offset(x, y + h), paint);
        canvas.drawLine(Offset(x, y + h), Offset(x, y + h + t), paint);
        // Bottom-right
        canvas.drawLine(Offset(x + w, y + h), Offset(x + w + t, y + h), paint);
        canvas.drawLine(Offset(x + w, y + h), Offset(x + w, y + h + t), paint);
      }
    }
  }

  void _drawDashedRect(Canvas canvas, Rect rect, Paint paint) {
    const dash = 4.0;
    const gap = 3.0;
    void drawDashedLine(Offset a, Offset b) {
      final total = (b - a).distance;
      if (total <= 0) return;
      final dir = (b - a) / total;
      var dist = 0.0;
      while (dist < total) {
        final end = math.min(total, dist + dash);
        canvas.drawLine(a + dir * dist, a + dir * end, paint);
        dist += dash + gap;
      }
    }

    drawDashedLine(rect.topLeft, rect.topRight);
    drawDashedLine(rect.topRight, rect.bottomRight);
    drawDashedLine(rect.bottomRight, rect.bottomLeft);
    drawDashedLine(rect.bottomLeft, rect.topLeft);
  }

  @override
  bool shouldRepaint(_SheetCutMarksPainter old) =>
      old.placements != placements ||
      old.kx != kx ||
      old.ky != ky ||
      old.style != style;
}
