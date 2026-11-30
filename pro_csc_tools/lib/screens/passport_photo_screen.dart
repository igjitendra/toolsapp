import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

class _PhotoSlot {
  final String name;
  final Uint8List sourceBytes;
  PassportEditOptions opts;
  int copies; // 0 = max fit
  Uint8List? previewJpg;
  Uint8List? originalCropJpg;

  _PhotoSlot({
    required this.name,
    required this.sourceBytes,
    required this.opts,
    this.copies = 0,
    this.previewJpg,
    this.originalCropJpg,
  });
}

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

  PrintPaper _paper = printPapers.first; // 4x6
  String _orientation = 'auto';
  double _gapMm = 3.0;
  CutMarksStyle _cutMarks = CutMarksStyle.ticks;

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
    _nameCtrl.dispose();
    _dateCtrl.dispose();
    _customWCtrl.dispose();
    _customHCtrl.dispose();
    super.dispose();
  }

  _PhotoSlot? get _current =>
      _slots.isEmpty ? null : _slots[_activeSlot.clamp(0, _slots.length - 1)];

  void _syncControllers(_PhotoSlot slot) {
    _nameCtrl.text = slot.opts.personName;
    _dateCtrl.text = slot.opts.photoDate.isNotEmpty
        ? slot.opts.photoDate
        : 'DOP: ${formatDay(DateTime.now().millisecondsSinceEpoch)}';
  }

  void _refreshPreview(_PhotoSlot slot) {
    try {
      final rendered = renderPassportPhotoImage(
        slot.sourceBytes,
        slot.opts,
        targetWidthPx: 420,
      );
      slot.previewJpg = Uint8List.fromList(img.encodeJpg(rendered, quality: 88));

      final orig = renderPassportPhotoImage(
        slot.sourceBytes,
        PassportEditOptions(
          widthMm: slot.opts.widthMm,
          heightMm: slot.opts.heightMm,
          zoom: slot.opts.zoom,
          panX: slot.opts.panX,
          panY: slot.opts.panY,
          straightenDeg: slot.opts.straightenDeg,
          rotateTurns: slot.opts.rotateTurns,
          flipH: slot.opts.flipH,
          borderMm: 0,
        ),
        targetWidthPx: 420,
      );
      slot.originalCropJpg = Uint8List.fromList(img.encodeJpg(orig, quality: 88));
    } catch (_) {}
  }

  void _updateOpts(PassportEditOptions Function(PassportEditOptions) fn) {
    final slot = _current;
    if (slot == null) return;
    slot.opts = fn(slot.opts);
    _refreshPreview(slot);
    setState(() {});
  }

  Future<void> _pickPhotos({bool camera = false}) async {
    final added = <_PhotoSlot>[];
    if (camera && (Platform.isAndroid || Platform.isIOS)) {
      final x = await ImagePicker().pickImage(source: ImageSource.camera);
      if (x != null) {
        final bytes = await File(x.path).readAsBytes();
        added.add(
          _PhotoSlot(
            name: p.basename(x.path),
            sourceBytes: bytes,
            opts: PassportEditOptions(
              photoDate: 'DOP: ${formatDay(DateTime.now().millisecondsSinceEpoch)}',
            ),
          ),
        );
      }
    } else {
      final picked = await PlatformFiles.pickImages(multi: true);
      for (final f in picked) {
        final bytes = await File(f.path).readAsBytes();
        added.add(
          _PhotoSlot(
            name: f.name,
            sourceBytes: bytes,
            opts: PassportEditOptions(
              photoDate: 'DOP: ${formatDay(DateTime.now().millisecondsSinceEpoch)}',
            ),
          ),
        );
      }
    }

    if (added.isEmpty) return;
    for (final s in added) {
      if (_slots.isNotEmpty) {
        s.opts = s.opts.copyWith(
          widthMm: _slots.first.opts.widthMm,
          heightMm: _slots.first.opts.heightMm,
        );
      }
      _refreshPreview(s);
    }

    setState(() {
      _slots.addAll(added);
      _activeSlot = _slots.length - 1;
      if (_slots.length > 1) {
        for (final s in _slots) {
          if (s.copies == 0) s.copies = 4;
        }
      }
      _syncControllers(_slots[_activeSlot]);
      if (_stage == 0) _stage = 1;
    });
  }

  Future<void> _exportPrintPdf() async {
    if (_slots.isEmpty || _exporting) return;
    setState(() {
      _exporting = true;
      _statusMsg = '';
    });
    try {
      final pdfBytes = await buildPassportSheetPdf(
        slots: [
          for (final s in _slots)
            PassportPrintSlot(
              sourceBytes: s.sourceBytes,
              opts: s.opts,
              copies: s.copies,
            ),
        ],
        paper: _paper,
        orientation: _orientation,
        gapMm: _gapMm,
        cutMarks: _cutMarks,
      );
      if (!mounted) return;
      final base =
          'Passport-${_slots.first.opts.widthMm.round()}x${_slots.first.opts.heightMm.round()}mm-${_paper.id}';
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
      setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportSheetJpg() async {
    if (_slots.isEmpty || _exporting) return;
    setState(() {
      _exporting = true;
      _statusMsg = '';
    });
    try {
      final jpgBytes = buildPassportSheetJpeg(
        slots: [
          for (final s in _slots)
            PassportPrintSlot(
              sourceBytes: s.sourceBytes,
              opts: s.opts,
              copies: s.copies,
            ),
        ],
        paper: _paper,
        orientation: _orientation,
        gapMm: _gapMm,
        cutMarks: _cutMarks,
        dpi: 300,
      );
      final saved = widget.appState.storage.saveBytes(
        'Passport-Sheet-${_paper.id}',
        'jpg',
        jpgBytes,
      );
      setState(() {
        _lastSaved = saved;
        _statusMsg = 'Saved ${saved.name} (${formatSize(saved.size)})';
      });
    } catch (e) {
      setState(() => _statusMsg = e.toString());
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
      final rendered = renderPassportPhotoImage(slot.sourceBytes, slot.opts);
      final jpg = encodeSinglePassportJpeg(
        rendered,
        maxKb: maxKb == 0 ? null : maxKb,
      );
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
      setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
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
                  if (_slots.isNotEmpty)
                    TapBounce(
                      onTap: () => _pickPhotos(),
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: EmptyState(
          graphic: const ToolArtTile('passportPhoto', size: 84),
          title: 'Passport Photo Studio',
          subtitle:
              'Crop to exact 35×45 mm or 2×2 in, erase/change background, adjust lighting, add Name+DOP, and print 4×6 or A4 sheets.',
          actions: [
            AppBtn(
              'Choose Photo from Device',
              icon: Mdi.imageMultipleOutline,
              kind: BtnKind.accent,
              onTap: () => _pickPhotos(camera: false),
            ),
            if (Platform.isAndroid || Platform.isIOS)
              AppBtn(
                'Take Photo with Camera',
                icon: Mdi.cameraOutline,
                kind: BtnKind.secondary,
                onTap: () => _pickPhotos(camera: true),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewPane(AppPalette c) {
    final slot = _current!;
    if (_stage == 3) {
      return _buildSheetPreview(c);
    }

    final aspect = slot.opts.widthMm / math.max(10.0, slot.opts.heightMm);
    final shownBytes =
        _holdOriginal ? (slot.originalCropJpg ?? slot.previewJpg) : slot.previewJpg;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.group),
      ),
      child: Column(
        children: [
          if (_slots.length > 1)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _slots.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => FilterChipPill(
                  'Person ${i + 1}',
                  i == _activeSlot,
                  onTap: () => setState(() {
                    _activeSlot = i;
                    _syncControllers(_slots[i]);
                  }),
                ),
              ),
            ),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: aspect,
                child: LayoutBuilder(
                  builder: (_, box) {
                    return GestureDetector(
                      onPanStart: _stage == 1 && _brushMode
                          ? (d) {
                              final nx = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                              final ny = (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
                              setState(() => _liveStrokePts = [nx, ny]);
                            }
                          : null,
                      onPanUpdate: (d) {
                        if (_stage == 1 && _brushMode) {
                          final nx = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                          final ny = (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
                          setState(() {
                            _liveStrokePts = [...?_liveStrokePts, nx, ny];
                          });
                        } else if (_stage == 1 && !_brushMode) {
                          _updateOpts(
                            (o) => o.copyWith(
                              panX: (o.panX + d.delta.dx / box.maxWidth * 1.6)
                                  .clamp(-1.0, 1.0),
                              panY: (o.panY + d.delta.dy / box.maxHeight * 1.6)
                                  .clamp(-1.0, 1.0),
                            ),
                          );
                        }
                      },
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
                              }
                            }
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
                            if (shownBytes != null)
                              Image.memory(
                                shownBytes,
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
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
                  onTapDown: (_) => setState(() => _holdOriginal = true),
                  onTapUp: (_) => setState(() => _holdOriginal = false),
                  onTapCancel: () => setState(() => _holdOriginal = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

  Widget _buildSheetPreview(AppPalette c) {
    final primary = _slots.first.opts;
    final plan = computePrintSheetPlan(
      paper: _paper,
      orientation: _orientation,
      photoWmm: primary.widthMm,
      photoHmm: primary.heightMm,
      gapMm: _gapMm,
      marginMm: 5.0,
      slotCopies: [for (final s in _slots) s.copies],
    );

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
                          for (final pl in plan.placements)
                            Positioned(
                              left: pl.xMm * kx,
                              top: pl.yMm * ky,
                              width: pl.wMm * kx,
                              height: pl.hMm * ky,
                              child: Container(
                                decoration: BoxDecoration(
                                  border: _cutMarks == CutMarksStyle.none
                                      ? null
                                      : Border.all(
                                          color: Colors.grey.shade400,
                                          width: 0.6,
                                        ),
                                ),
                                child: _slots[pl.slotIndex].previewJpg != null
                                    ? Image.memory(
                                        _slots[pl.slotIndex].previewJpg!,
                                        fit: BoxFit.fill,
                                      )
                                    : const SizedBox(),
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
          Text(
            '${_paper.label} (${plan.sheetWidthMm.round()}×${plan.sheetHeightMm.round()} mm) · ${plan.placements.length} of ${plan.maxCapacity} slots filled',
            style: AppType.num(c.sub),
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
              title: 'Person ${i + 1}: ${_slots[i].name}',
              subtitle:
                  '${_slots[i].opts.widthMm.round()}×${_slots[i].opts.heightMm.round()} mm',
              leading: _slots[i].previewJpg != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _slots[i].previewJpg!,
                        width: 34,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    )
                  : const DocGlyph(DocKind.jpg),
              onTap: () => setState(() {
                _activeSlot = i;
                _syncControllers(_slots[i]);
              }),
              trailing: IconButton(
                icon: MdiIcon(Mdi.deleteOutline, size: 18, color: c.accent),
                onPressed: () {
                  setState(() {
                    _slots.removeAt(i);
                    if (_activeSlot >= _slots.length) {
                      _activeSlot = math.max(0, _slots.length - 1);
                    }
                  });
                },
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: AppBtn(
              'Pick Photos',
              icon: Mdi.imageMultipleOutline,
              kind: BtnKind.secondary,
              height: 46,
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
                    _updateOpts(
                      (cur) => cur.copyWith(
                        widthMm: pr.widthMm,
                        heightMm: pr.heightMm,
                      ),
                    );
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
                    _updateOpts((cur) => cur.copyWith(widthMm: val));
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
                    _updateOpts((cur) => cur.copyWith(heightMm: val));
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
          'Zoom',
          '${o.zoom.toStringAsFixed(2)}×',
          o.zoom,
          1.0,
          4.0,
          (v) => _updateOpts((cur) => cur.copyWith(zoom: v)),
        ),
        _sliderRow(
          c,
          'Straighten',
          '${o.straightenDeg.toStringAsFixed(1)}°',
          o.straightenDeg,
          -15.0,
          15.0,
          (v) => _updateOpts((cur) => cur.copyWith(straightenDeg: v)),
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
                onTap: () => _updateOpts((cur) => cur.copyWith(flipH: !cur.flipH)),
              ),
            ),
          ],
        ),
      ] else ...[
        Text('BACKGROUND COLOR', style: AppType.caption(c.sub)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final sw in _bgSwatches) ...[
                TapBounce(
                  scaleTo: 0.9,
                  onTap: () => _updateOpts(
                    (cur) => sw.$1 == null
                        ? cur.copyWith(clearBgColor: true)
                        : cur.copyWith(bgColorHex: sw.$1),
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
                      Text(sw.$2, style: AppType.num(c.sub).copyWith(fontSize: 10.5)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        GroupCard(
          children: [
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
        if (o.autoBgClean)
          _sliderRow(
            c,
            'BG Tolerance',
            '${(o.bgTolerance * 100).round()}%',
            o.bgTolerance,
            0.06,
            0.55,
            (v) => _updateOpts((cur) => cur.copyWith(bgTolerance: v)),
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
                    bgStrokes: cur.bgStrokes.sublist(0, cur.bgStrokes.length - 1),
                  ),
                ),
                child: Text('Undo', style: AppType.label(c.accent)),
              ),
              TextButton(
                onPressed: () => _updateOpts((cur) => cur.copyWith(bgStrokes: const [])),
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
        'Next: Enhance & Name/Date',
        kind: BtnKind.accent,
        onTap: () => setState(() => _stage = 2),
      ),
    ];
  }

  List<Widget> _buildStage2Controls(AppPalette c) {
    final o = _current!.opts;
    return [
      Row(
        children: [
          FilterChipPill(
            'Auto Enhance',
            o.autoEnhance,
            onTap: () => _updateOpts((cur) => cur.copyWith(autoEnhance: !cur.autoEnhance)),
          ),
          const SizedBox(width: 8),
          FilterChipPill(
            'B&W',
            o.grayscale,
            onTap: () => _updateOpts((cur) => cur.copyWith(grayscale: !cur.grayscale)),
          ),
          const Spacer(),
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
        ],
      ),
      _sliderRow(c, 'Brightness', '${(o.brightness * 100).round()}', o.brightness, -0.8, 0.8, (v) => _updateOpts((cur) => cur.copyWith(brightness: v))),
      _sliderRow(c, 'Contrast', '${(o.contrast * 100).round()}', o.contrast, -0.8, 0.8, (v) => _updateOpts((cur) => cur.copyWith(contrast: v))),
      _sliderRow(c, 'Warmth', '${(o.warmth * 100).round()}', o.warmth, -1.0, 1.0, (v) => _updateOpts((cur) => cur.copyWith(warmth: v))),
      _sliderRow(c, 'Saturation', '${(o.saturation * 100).round()}', o.saturation, -1.0, 1.0, (v) => _updateOpts((cur) => cur.copyWith(saturation: v))),
      _sliderRow(c, 'Sharpness', '${(o.sharpness * 100).round()}', o.sharpness, 0.0, 1.0, (v) => _updateOpts((cur) => cur.copyWith(sharpness: v))),
      _sliderRow(c, 'Shadow Lift', '${(o.shadowLift * 100).round()}', o.shadowLift, 0.0, 1.0, (v) => _updateOpts((cur) => cur.copyWith(shadowLift: v))),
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
          onChanged: (v) => _updateOpts((cur) => cur.copyWith(personName: v)),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _dateCtrl,
          decoration: const InputDecoration(
            labelText: 'Date of Photo',
            hintText: 'DOP: 30/11/2026',
          ),
          onChanged: (v) => _updateOpts((cur) => cur.copyWith(photoDate: v)),
        ),
      ],
      const SizedBox(height: 12),
      Text('BORDER', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      Row(
        children: [
          for (final b in [
            (0.0, '#CBD5E1', 'None'),
            (0.4, '#CBD5E1', 'Thin Grey'),
            (0.7, '#111827', 'Black'),
          ]) ...[
            FilterChipPill(
              b.$3,
              (o.borderMm - b.$1).abs() < 0.05 && o.borderColorHex == b.$2,
              onTap: () => _updateOpts(
                (cur) => cur.copyWith(borderMm: b.$1, borderColorHex: b.$2),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: 14),
      AppBtn(
        'Next: Print Sheet & Export',
        kind: BtnKind.accent,
        onTap: () => setState(() => _stage = 3),
      ),
    ];
  }

  List<Widget> _buildStage3Controls(AppPalette c) {
    return [
      Text('PAPER SIZE', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final p in printPapers) ...[
              FilterChipPill(
                p.label,
                _paper.id == p.id,
                onTap: () => setState(() => _paper = p),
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
        items: const [('auto', 'Auto'), ('portrait', 'Portrait'), ('landscape', 'Landscape')],
        value: _orientation,
        onChanged: (v) => setState(() => _orientation = v),
      ),
      const SizedBox(height: 12),
      Text('COPIES PER PHOTO', style: AppType.caption(c.sub)),
      const SizedBox(height: 6),
      for (var i = 0; i < _slots.length; i++) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _slots.length > 1 ? 'Person ${i + 1}' : 'Copies on sheet',
                  style: AppType.med(c.ink),
                ),
              ),
              for (final count in [4, 6, 8, 12, 0]) ...[
                FilterChipPill(
                  count == 0 ? 'Max' : '$count',
                  _slots[i].copies == count,
                  onTap: () => setState(() => _slots[i].copies = count),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
      ],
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
      Row(
        children: [
          for (final cm in [
            (CutMarksStyle.ticks, 'Corner Ticks'),
            (CutMarksStyle.dashedGrid, 'Box Outline'),
            (CutMarksStyle.none, 'None'),
          ]) ...[
            FilterChipPill(
              cm.$2,
              _cutMarks == cm.$1,
              onTap: () => setState(() => _cutMarks = cm.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: 16),
      AppBtn(
        _exporting ? 'Building Print PDF…' : 'Save Print PDF (300 DPI)',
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
                      icon: MdiIcon(Mdi.shareVariantOutline, size: 18, color: c.ink),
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

  Widget _sliderRow(
    AppPalette c,
    String label,
    String valText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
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
      ..color = const Color(0xFFFF5C34).withValues(alpha: 0.75)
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
