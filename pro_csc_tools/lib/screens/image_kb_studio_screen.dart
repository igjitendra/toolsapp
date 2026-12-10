import 'dart:async';
import 'dart:io';
import 'dart:isolate';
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

class _ImageKbWorkerArgs {
  final Uint8List bytes;
  final ImageKbOptions opts;

  const _ImageKbWorkerArgs(this.bytes, this.opts);
}

Future<ProcessedImageResult> _isolateProcessImageKb(_ImageKbWorkerArgs args) =>
    processImageForKbAndPreset(args.bytes, opts: args.opts);

class _QueuedImageItem {
  final String name;
  final Uint8List bytes;
  final int origWidth;
  final int origHeight;
  final ImageKbOptions opts;
  ProcessedImageResult? result;

  _QueuedImageItem({
    required this.name,
    required this.bytes,
    required this.origWidth,
    required this.origHeight,
    required this.opts,
    this.result,
  });

  _QueuedImageItem copyWith({
    ImageKbOptions? opts,
    ProcessedImageResult? result,
    bool clearResult = false,
  }) =>
      _QueuedImageItem(
        name: name,
        bytes: bytes,
        origWidth: origWidth,
        origHeight: origHeight,
        opts: opts ?? this.opts,
        result: clearResult ? null : (result ?? this.result),
      );
}

class ImageKbStudioScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const ImageKbStudioScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<ImageKbStudioScreen> createState() => _ImageKbStudioScreenState();
}

class _ImageKbStudioScreenState extends State<ImageKbStudioScreen> {
  final List<_QueuedImageItem> _items = [];
  int _activeIndex = 0;
  int _tab = 0; // 0 = Size & KB, 1 = Crop & Clean, 2 = Convert & Save
  String _selectedPresetId = 'nsdl_photo';
  ImageUnit _unit = ImageUnit.px;
  bool _aspectLock = true;
  bool _kbCapEnabled = true;

  bool _rendering = false;
  bool _saving = false;
  int _renderTicket = 0;
  Timer? _debounce;
  String? _savedPath;
  String? _savedName;

  late final TextEditingController _wCtrl;
  late final TextEditingController _hCtrl;
  late final TextEditingController _kbCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _dopCtrl;

  @override
  void initState() {
    super.initState();
    final preset = examImagePresets.first;
    _wCtrl = TextEditingController(text: '${preset.widthPx}');
    _hCtrl = TextEditingController(text: '${preset.heightPx}');
    _kbCtrl = TextEditingController(text: '${preset.targetMaxKb}');
    _nameCtrl = TextEditingController();
    _dopCtrl = TextEditingController(text: _todayText());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _wCtrl.dispose();
    _hCtrl.dispose();
    _kbCtrl.dispose();
    _nameCtrl.dispose();
    _dopCtrl.dispose();
    super.dispose();
  }

  static String _todayText() {
    final now = DateTime.now();
    final d = now.day.toString().padLeft(2, '0');
    final m = now.month.toString().padLeft(2, '0');
    return '$d-$m-${now.year}';
  }

  Directory get _outDir {
    final d = Directory(p.join(widget.appState.storage.rootFolder.path, 'Image Studio'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  _QueuedImageItem? get _current =>
      (_items.isEmpty || _activeIndex < 0 || _activeIndex >= _items.length)
          ? null
          : _items[_activeIndex];

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = PaletteScope.of(context);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: AppType.small(Colors.white)),
          backgroundColor: error ? c.accent : c.ink,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  ImageKbOptions _optionsFromPreset(ExamImagePreset pr, _QueuedImageItem? existing) {
    final base = existing?.opts ?? const ImageKbOptions();
    return base.copyWith(
      targetWidthPx: pr.widthPx,
      targetHeightPx: pr.heightPx,
      dpi: pr.dpi,
      targetMaxKb: _kbCapEnabled ? pr.targetMaxKb : 0,
      fitMode: pr.fitMode,
      outputFormat: pr.format,
      whitenSignature: pr.whitenSignature,
      allowDownscaleForKb: pr.allowDownscaleForKb,
      showNameDop: pr.suggestNameDop ? base.showNameDop : false,
    );
  }

  void _syncTextFieldsFromOpts(ImageKbOptions opts, int origW, int origH) {
    final wPx = opts.targetWidthPx > 0 ? opts.targetWidthPx : origW;
    final hPx = opts.targetHeightPx > 0 ? opts.targetHeightPx : origH;
    String fmt(int px) {
      if (_unit == ImageUnit.px) return '$px';
      final v = pxToUnit(px, _unit, dpi: opts.dpi);
      return v.toStringAsFixed(2);
    }

    _wCtrl.text = fmt(wPx);
    _hCtrl.text = fmt(hPx);
    if (opts.targetMaxKb > 0) {
      _kbCtrl.text = '${opts.targetMaxKb}';
    }
    _nameCtrl.text = opts.personName;
    if (opts.dopText.isNotEmpty) _dopCtrl.text = opts.dopText;
  }

  Future<void> _pickImages(String mode) async {
    try {
      final rawList = <({String name, Uint8List bytes})>[];
      if (mode == 'camera') {
        final shot = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 95,
        );
        if (shot != null) {
          final b = await shot.readAsBytes();
          if (b.isNotEmpty) {
            rawList.add((name: p.basename(shot.path), bytes: b));
          }
        }
      } else {
        final picked = mode == 'files'
            ? await PlatformFiles.pickImageFiles(multi: true)
            : await PlatformFiles.pickImages(multi: true);
        for (final pf in picked) {
          final f = File(pf.path);
          if (f.existsSync()) {
            final b = await f.readAsBytes();
            if (b.isNotEmpty) {
              rawList.add((name: pf.name, bytes: b));
            }
          }
        }
      }
      if (rawList.isEmpty) return;

      final pr = examImagePresets.firstWhere(
        (e) => e.id == _selectedPresetId,
        orElse: () => examImagePresets.first,
      );

      final added = <_QueuedImageItem>[];
      for (final item in rawList) {
        final decoded = img.decodeImage(item.bytes);
        if (decoded == null) continue;
        final baked = img.bakeOrientation(decoded);
        var opts = _optionsFromPreset(pr, null).copyWith(
          personName: _nameCtrl.text.trim(),
          dopText: _dopCtrl.text.trim(),
        );
        added.add(
          _QueuedImageItem(
            name: item.name,
            bytes: item.bytes,
            origWidth: baked.width,
            origHeight: baked.height,
            opts: opts,
          ),
        );
      }
      if (added.isEmpty) {
        _toast('Could not decode selected image(s).', error: true);
        return;
      }

      setState(() {
        _items.addAll(added);
        _activeIndex = _items.length - added.length;
        _savedPath = null;
        _savedName = null;
        final cur = _items[_activeIndex];
        _syncTextFieldsFromOpts(cur.opts, cur.origWidth, cur.origHeight);
      });
      await _renderCurrent();
    } catch (e) {
      _toast('Could not pick image: $e', error: true);
    }
  }

  void _updateCurrentOpts(
    ImageKbOptions Function(ImageKbOptions cur) fn, {
    bool immediate = false,
  }) {
    final cur = _current;
    if (cur == null) return;
    final nextOpts = fn(cur.opts);
    setState(() {
      _items[_activeIndex] = cur.copyWith(opts: nextOpts);
      _savedPath = null;
      _savedName = null;
    });
    _debounce?.cancel();
    if (immediate) {
      _renderCurrent();
    } else {
      _debounce = Timer(const Duration(milliseconds: 240), _renderCurrent);
    }
  }

  Future<void> _renderCurrent() async {
    final idx = _activeIndex;
    if (idx < 0 || idx >= _items.length) return;
    final item = _items[idx];
    final ticket = ++_renderTicket;
    setState(() => _rendering = true);
    try {
      final res = await Isolate.run(
        () => _isolateProcessImageKb(_ImageKbWorkerArgs(item.bytes, item.opts)),
      );
      if (!mounted || ticket != _renderTicket || idx >= _items.length) return;
      setState(() {
        _items[idx] = _items[idx].copyWith(result: res);
        _rendering = false;
      });
    } catch (e) {
      if (!mounted || ticket != _renderTicket) return;
      setState(() => _rendering = false);
      _toast('Processing error: $e', error: true);
    }
  }

  void _applyPreset(ExamImagePreset pr) {
    final cur = _current;
    setState(() {
      _selectedPresetId = pr.id;
      _kbCapEnabled = pr.targetMaxKb > 0;
      if (cur != null) {
        final next = _optionsFromPreset(pr, cur);
        _items[_activeIndex] = cur.copyWith(opts: next);
        _syncTextFieldsFromOpts(next, cur.origWidth, cur.origHeight);
        _savedPath = null;
        _savedName = null;
      } else {
        _wCtrl.text = pr.widthPx > 0 ? '${pr.widthPx}' : '';
        _hCtrl.text = pr.heightPx > 0 ? '${pr.heightPx}' : '';
        _kbCtrl.text = '${pr.targetMaxKb}';
      }
    });
    if (cur != null) _renderCurrent();
  }

  void _onUnitChanged(ImageUnit nextUnit) {
    final cur = _current;
    setState(() {
      _unit = nextUnit;
      if (cur != null) {
        _syncTextFieldsFromOpts(cur.opts, cur.origWidth, cur.origHeight);
      }
    });
  }

  void _onDimensionTextChanged({required bool editedWidth}) {
    final cur = _current;
    if (cur == null) return;
    final val = double.tryParse((editedWidth ? _wCtrl : _hCtrl).text.trim());
    if (val == null || val <= 0) return;
    final px = unitToPx(val, _unit, dpi: cur.opts.dpi);

    var nextW = cur.opts.targetWidthPx > 0 ? cur.opts.targetWidthPx : cur.origWidth;
    var nextH = cur.opts.targetHeightPx > 0 ? cur.opts.targetHeightPx : cur.origHeight;
    final baseAspect = math.max(0.1, cur.origWidth / math.max(1, cur.origHeight));

    if (editedWidth) {
      nextW = px;
      if (_aspectLock) {
        nextH = math.max(16, (nextW / baseAspect).round());
        final converted = _unit == ImageUnit.px
            ? '$nextH'
            : pxToUnit(nextH, _unit, dpi: cur.opts.dpi).toStringAsFixed(2);
        _hCtrl.text = converted;
      }
    } else {
      nextH = px;
      if (_aspectLock) {
        nextW = math.max(16, (nextH * baseAspect).round());
        final converted = _unit == ImageUnit.px
            ? '$nextW'
            : pxToUnit(nextW, _unit, dpi: cur.opts.dpi).toStringAsFixed(2);
        _wCtrl.text = converted;
      }
    }

    setState(() => _selectedPresetId = 'custom');
    _updateCurrentOpts(
      (o) => o.copyWith(targetWidthPx: nextW, targetHeightPx: nextH),
    );
  }

  void _onKbTextChanged(String txt) {
    final kb = int.tryParse(txt.trim());
    if (kb == null || kb < 1) return;
    final safeKb = kb.clamp(1, 5120).toInt();
    _kbCapEnabled = true;
    _updateCurrentOpts((o) => o.copyWith(targetMaxKb: safeKb));
  }

  Future<void> _openCropDialog() async {
    final cur = _current;
    if (cur == null) return;
    final updated = await showDialog<ImageKbOptions>(
      context: context,
      builder: (_) => _KbImageCropDialog(
        sourceBytes: cur.bytes,
        initialOpts: cur.opts,
      ),
    );
    if (updated == null || !mounted) return;
    _updateCurrentOpts((_) => updated, immediate: true);
  }

  Future<void> _saveCurrent({bool shareAfter = false}) async {
    final cur = _current;
    if (cur == null) return;
    setState(() => _saving = true);
    try {
      final ProcessedImageResult res = cur.result ??
          await Isolate.run(
            () => _isolateProcessImageKb(_ImageKbWorkerArgs(cur.bytes, cur.opts)),
          );
      final base = p.basenameWithoutExtension(cur.name);
      final stem = '${base}_${res.widthPx}x${res.heightPx}_${res.sizeKb.round()}kb';
      final file = widget.appState.storage.freeFile(stem, res.ext, _outDir);
      await file.writeAsBytes(res.bytes, flush: true);
      widget.appState.storage.notifyChanged();
      if (!mounted) return;
      final outName = p.basename(file.path);
      setState(() {
        _items[_activeIndex] = _items[_activeIndex].copyWith(result: res);
        _savedPath = file.path;
        _savedName = outName;
        _saving = false;
      });
      if (shareAfter) {
        await PlatformFiles.shareFile(file.path, title: outName);
      } else if (res.ext == 'pdf') {
        widget.onOpenViewer(file.path, outName);
      } else {
        _toast('Saved $outName (${res.sizeKb.toStringAsFixed(1)} KB)');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _toast('Save failed: $e', error: true);
      }
    }
  }

  Future<void> _saveAllBatch() async {
    if (_items.isEmpty) return;
    setState(() => _saving = true);
    var savedCount = 0;
    String? lastPath;
    try {
      for (var i = 0; i < _items.length; i++) {
        final item = _items[i];
        final res = await Isolate.run(
          () => _isolateProcessImageKb(_ImageKbWorkerArgs(item.bytes, item.opts)),
        );
        final stem = '${p.basenameWithoutExtension(item.name)}_${res.widthPx}x${res.heightPx}';
        final file = widget.appState.storage.freeFile(stem, res.ext, _outDir);
        await file.writeAsBytes(res.bytes, flush: true);
        _items[i] = item.copyWith(result: res);
        lastPath = file.path;
        savedCount++;
      }
      widget.appState.storage.notifyChanged();
      if (!mounted) return;
      setState(() {
        _saving = false;
        _savedPath = lastPath;
        _savedName = lastPath != null ? p.basename(lastPath) : null;
      });
      _toast('Saved $savedCount file(s) to Image Studio folder');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _toast('Batch save error: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final cur = _current;
    final res = cur?.result;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(
                children: [
                  BackHeader('Back', onBack: () => Navigator.of(context).pop()),
                  const Spacer(),
                  if (res != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: res.hitTargetKb ? c.accentSoft : c.sunken,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: res.hitTargetKb ? c.accent : c.lineStrong,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        '${res.widthPx}×${res.heightPx} px · ${res.sizeKb.toStringAsFixed(1)} KB',
                        style: AppType.label(res.hitTargetKb ? c.accent : c.ink),
                      ),
                    ),
                ],
              ),
            ),
            if (cur == null)
              Expanded(child: _buildEmptyHero(c))
            else ...[
              _buildStickyPreview(c, cur, res),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: SegmentedPill<int>(
                  items: const [
                    (0, '1. Size & KB'),
                    (1, '2. Crop & Clean'),
                    (2, '3. Save / Convert'),
                  ],
                  value: _tab,
                  onChanged: (v) => setState(() => _tab = v),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    if (_tab == 0) _buildSizeKbTab(c, cur),
                    if (_tab == 1) _buildCropEnhanceTab(c, cur),
                    if (_tab == 2) _buildExportTab(c, cur, res),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyHero(AppPalette c) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        GlowSurface(
          colors: c.hero,
          radius: 22,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const MdiIcon(Mdi.resize, size: 22, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PAN & Image KB Studio',
                          style: AppType.title(Colors.white).copyWith(fontSize: 20),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'NSDL/UTI PAN · SSC Name+DOP · Exact KB Compress · Crop & Convert',
                          style: AppType.small(Colors.white.withValues(alpha: 0.86)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              AppBtn(
                'Choose Photos from Gallery',
                icon: Mdi.imageMultipleOutline,
                kind: BtnKind.primary,
                onTap: () => _pickImages('gallery'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppBtn(
                      'Browse Files',
                      icon: Mdi.folderOutline,
                      kind: BtnKind.secondary,
                      onTap: () => _pickImages('files'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppBtn(
                      'Camera',
                      icon: Mdi.cameraPlusOutline,
                      kind: BtnKind.secondary,
                      onTap: () => _pickImages('camera'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          ),
        ),
        const GroupLabel('Popular CSC Portal Presets'),
        GroupCard(
          children: [
            for (final pr in examImagePresets.take(6))
              ListRow(
                title: pr.title,
                subtitle: pr.subtitle,
                leading: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: MdiIcon(
                    pr.whitenSignature ? Mdi.drawPen : Mdi.imageOutline,
                    size: 18,
                    color: c.accent,
                  ),
                ),
                trailing: FilterChipPill(
                  _selectedPresetId == pr.id ? 'Selected' : 'Use',
                  _selectedPresetId == pr.id,
                  onTap: () {
                    _applyPreset(pr);
                    _pickImages('gallery');
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStickyPreview(AppPalette c, _QueuedImageItem cur, ProcessedImageResult? res) {
    final inKb = (cur.bytes.length / 1024.0).toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GroupCard(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    // Processed preview thumbnail with white/dark grid frame
                    GestureDetector(
                      onTap: _openCropDialog,
                      child: Container(
                        width: 108,
                        height: 108,
                        decoration: BoxDecoration(
                          color: c.sunken,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.lineStrong),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(
                              res?.previewJpgBytes ?? cur.bytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                            if (_rendering)
                              Container(
                                color: Colors.black.withValues(alpha: 0.35),
                                alignment: Alignment.center,
                                child: const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cur.name,
                            style: AppType.bold(c.ink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Input: ${cur.origWidth}×${cur.origHeight} px · $inKb KB',
                            style: AppType.small(c.sub),
                          ),
                          const SizedBox(height: 3),
                          if (res != null)
                            Text(
                              'Output: ${res.widthPx}×${res.heightPx} px · ${res.sizeKb.toStringAsFixed(1)} KB (${res.ext.toUpperCase()} Q${res.usedQuality})',
                              style: AppType.label(
                                res.hitTargetKb ? c.accent : c.ink,
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              FilterChipPill(
                                'Crop',
                                false,
                                onTap: _openCropDialog,
                              ),
                              FilterChipPill(
                                '+ Add',
                                false,
                                onTap: () => _pickImages('gallery'),
                              ),
                              FilterChipPill(
                                'Remove',
                                false,
                                onTap: () {
                                  setState(() {
                                    _items.removeAt(_activeIndex);
                                    if (_activeIndex >= _items.length && _items.isNotEmpty) {
                                      _activeIndex = _items.length - 1;
                                    }
                                    if (_items.isNotEmpty) {
                                      final next = _items[_activeIndex];
                                      _syncTextFieldsFromOpts(
                                        next.opts,
                                        next.origWidth,
                                        next.origHeight,
                                      );
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (_items.length > 1) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < _items.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChipPill(
                              '${i + 1}. ${_items[i].name}',
                              i == _activeIndex,
                              onTap: () {
                                setState(() {
                                  _activeIndex = i;
                                  final sel = _items[i];
                                  _syncTextFieldsFromOpts(
                                    sel.opts,
                                    sel.origWidth,
                                    sel.origHeight,
                                  );
                                });
                                if (_items[i].result == null) {
                                  _renderCurrent();
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (res != null && !res.hitTargetKb && cur.opts.targetMaxKb > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Note: Minimum size at ${res.widthPx}×${res.heightPx} px is ${res.sizeKb.toStringAsFixed(1)} KB (> ${cur.opts.targetMaxKb} KB). Enable "Allow gentle downscale" below if exact KB limit is strict.',
                      style: AppType.small(c.accent),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSizeKbTab(AppPalette c, _QueuedImageItem cur) {
    final opts = cur.opts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Exam & PAN Card Presets', first: true),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final pr in examImagePresets)
              FilterChipPill(
                pr.title,
                _selectedPresetId == pr.id,
                onTap: () => _applyPreset(pr),
              ),
          ],
        ),
        const GroupLabel('Dimensions & DPI'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedPill<ImageUnit>(
                    items: const [
                      (ImageUnit.px, 'px'),
                      (ImageUnit.cm, 'cm'),
                      (ImageUnit.mm, 'mm'),
                      (ImageUnit.inch, 'inch'),
                    ],
                    value: _unit,
                    onChanged: _onUnitChanged,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _wCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: AppType.body(c.ink),
                          decoration: InputDecoration(
                            labelText: 'Width (${_unit.name})',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => _onDimensionTextChanged(editedWidth: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _hCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: AppType.body(c.ink),
                          decoration: InputDecoration(
                            labelText: 'Height (${_unit.name})',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => _onDimensionTextChanged(editedWidth: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final d in const [96, 200, 300])
                        FilterChipPill(
                          '$d DPI',
                          opts.dpi == d,
                          onTap: () {
                            _updateCurrentOpts((o) => o.copyWith(dpi: d), immediate: true);
                          },
                        ),
                      FilterChipPill(
                        'Original (${cur.origWidth}×${cur.origHeight})',
                        opts.targetWidthPx == 0 && opts.targetHeightPx == 0,
                        onTap: () {
                          setState(() => _selectedPresetId = 'compress_kb');
                          _wCtrl.text = '${cur.origWidth}';
                          _hCtrl.text = '${cur.origHeight}';
                          _updateCurrentOpts(
                            (o) => o.copyWith(
                              targetWidthPx: 0,
                              targetHeightPx: 0,
                              allowDownscaleForKb: true,
                            ),
                            immediate: true,
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ListRow(
              title: 'Lock Aspect Ratio',
              subtitle: 'Keep width & height proportional while editing',
              trailing: Switch(
                value: _aspectLock,
                onChanged: (v) => setState(() => _aspectLock = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fit Inside Target Box', style: AppType.label(c.sub)),
                  const SizedBox(height: 6),
                  SegmentedPill<ImageResizeFit>(
                    items: const [
                      (ImageResizeFit.coverCrop, 'Cover Crop'),
                      (ImageResizeFit.containWhite, 'Fit White'),
                      (ImageResizeFit.stretch, 'Exact Fill'),
                    ],
                    value: opts.fitMode,
                    onChanged: (v) => _updateCurrentOpts(
                      (o) => o.copyWith(fitMode: v),
                      immediate: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Target KB File Size Compression'),
        GroupCard(
          children: [
            ListRow(
              title: 'Exact Max KB Limit',
              subtitle: 'Auto-tunes JPEG quality so file stays under portal limit',
              trailing: Switch(
                value: _kbCapEnabled,
                onChanged: (v) {
                  setState(() => _kbCapEnabled = v);
                  final kbVal = int.tryParse(_kbCtrl.text.trim()) ?? 50;
                  _updateCurrentOpts(
                    (o) => o.copyWith(targetMaxKb: v ? kbVal.clamp(1, 5120).toInt() : 0),
                    immediate: true,
                  );
                },
              ),
            ),
            if (_kbCapEnabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _kbCtrl,
                      keyboardType: TextInputType.number,
                      style: AppType.body(c.ink),
                      decoration: const InputDecoration(
                        labelText: 'Target Max KB (1 – 5120 KB)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: _onKbTextChanged,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final kb in const [10, 20, 30, 50, 60, 100, 200, 500])
                          FilterChipPill(
                            '$kb KB',
                            opts.targetMaxKb == kb,
                            onTap: () {
                              _kbCtrl.text = '$kb';
                              _updateCurrentOpts(
                                (o) => o.copyWith(targetMaxKb: kb),
                                immediate: true,
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('JPEG Quality: ${opts.jpegQuality}%', style: AppType.label(c.ink)),
                    Slider(
                      value: opts.jpegQuality.toDouble(),
                      min: 15,
                      max: 100,
                      divisions: 17,
                      onChanged: (v) => _updateCurrentOpts(
                        (o) => o.copyWith(jpegQuality: v.round()),
                      ),
                    ),
                  ],
                ),
              ),
            ListRow(
              title: 'Allow Gentle Downscale if Needed',
              subtitle: 'Scales pixels only when lowest JPEG quality still exceeds KB',
              trailing: Switch(
                value: opts.allowDownscaleForKb,
                onChanged: (v) => _updateCurrentOpts(
                  (o) => o.copyWith(allowDownscaleForKb: v),
                  immediate: true,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCropEnhanceTab(AppPalette c, _QueuedImageItem cur) {
    final opts = cur.opts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Crop, Rotate & Flip', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: AppBtn(
                      'Interactive Crop',
                      icon: Mdi.crop,
                      kind: BtnKind.accent,
                      height: 44,
                      onTap: _openCropDialog,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Rotate 90°',
                    onPressed: () => _updateCurrentOpts(
                      (o) => o.copyWith(rotateTurns: (o.rotateTurns + 1) % 4),
                      immediate: true,
                    ),
                    icon: MdiIcon(Mdi.rotateRight, color: c.accent),
                  ),
                  IconButton(
                    tooltip: 'Flip Horizontal',
                    onPressed: () => _updateCurrentOpts(
                      (o) => o.copyWith(flipH: !o.flipH),
                      immediate: true,
                    ),
                    icon: MdiIcon(
                      Mdi.swapHorizontal,
                      color: opts.flipH ? c.accent : c.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Signature Clean & Photo Enhance'),
        GroupCard(
          children: [
            ListRow(
              title: 'Clean Signature Paper (Pure White BG)',
              subtitle: 'Removes grey camera shadow & deepens blue/black pen ink',
              leading: MdiIcon(Mdi.drawPen, color: c.accent),
              trailing: Switch(
                value: opts.whitenSignature,
                onChanged: (v) => _updateCurrentOpts(
                  (o) => o.copyWith(whitenSignature: v),
                  immediate: true,
                ),
              ),
            ),
            _sliderRow(
              c,
              'Brightness',
              opts.brightness,
              -0.30,
              0.30,
              '${(opts.brightness * 100).round()}%',
              (v) => _updateCurrentOpts((o) => o.copyWith(brightness: v)),
            ),
            _sliderRow(
              c,
              'Contrast',
              opts.contrast,
              0.70,
              1.40,
              '${(opts.contrast * 100).round()}%',
              (v) => _updateCurrentOpts((o) => o.copyWith(contrast: v)),
            ),
            _sliderRow(
              c,
              'Saturation',
              opts.saturation,
              0.0,
              1.50,
              '${(opts.saturation * 100).round()}%',
              (v) => _updateCurrentOpts((o) => o.copyWith(saturation: v)),
            ),
            _sliderRow(
              c,
              'Sharpness',
              opts.sharpen,
              0.0,
              1.0,
              '${(opts.sharpen * 100).round()}%',
              (v) => _updateCurrentOpts((o) => o.copyWith(sharpen: v)),
            ),
            ListRow(
              title: 'Reset Tone & Crop',
              leading: MdiIcon(Mdi.restore, color: c.sub),
              onTap: () => _updateCurrentOpts(
                (o) => o.copyWith(
                  cropLeft: 0,
                  cropTop: 0,
                  cropRight: 1,
                  cropBottom: 1,
                  rotateTurns: 0,
                  flipH: false,
                  brightness: 0,
                  contrast: 1,
                  saturation: 1,
                  sharpen: 0,
                ),
                immediate: true,
              ),
            ),
          ],
        ),
        const GroupLabel('SSC / Exam Name & DOP Strip'),
        GroupCard(
          children: [
            ListRow(
              title: 'Print Candidate Name & Date on Photo',
              subtitle: 'Adds white Name + DOP bar at bottom (SSC / Police / Rly)',
              leading: MdiIcon(Mdi.formatText, color: c.accent),
              trailing: Switch(
                value: opts.showNameDop,
                onChanged: (v) => _updateCurrentOpts(
                  (o) => o.copyWith(
                    showNameDop: v,
                    personName: _nameCtrl.text.trim(),
                    dopText: _dopCtrl.text.trim(),
                  ),
                  immediate: true,
                ),
              ),
            ),
            if (opts.showNameDop)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Column(
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.characters,
                      style: AppType.body(c.ink),
                      decoration: const InputDecoration(
                        labelText: 'Candidate Name',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => _updateCurrentOpts(
                        (o) => o.copyWith(personName: v),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _dopCtrl,
                            style: AppType.body(c.ink),
                            decoration: const InputDecoration(
                              labelText: 'Date of Photo (DOP)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) => _updateCurrentOpts(
                              (o) => o.copyWith(dopText: v),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChipPill(
                          'Today',
                          false,
                          onTap: () {
                            final t = _todayText();
                            _dopCtrl.text = t;
                            _updateCurrentOpts(
                              (o) => o.copyWith(dopText: t),
                              immediate: true,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _sliderRow(
    AppPalette c,
    String title,
    double value,
    double min,
    double max,
    String valLabel,
    ValueChanged<double> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: AppType.label(c.ink)),
              const Spacer(),
              Text(valLabel, style: AppType.small(c.sub)),
            ],
          ),
          Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildExportTab(AppPalette c, _QueuedImageItem cur, ProcessedImageResult? res) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Convert Output Format', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedPill<ImageOutputFormat>(
                items: const [
                  (ImageOutputFormat.jpg, 'JPG (Portal)'),
                  (ImageOutputFormat.png, 'PNG (Lossless)'),
                  (ImageOutputFormat.pdf, 'Single PDF'),
                ],
                value: cur.opts.outputFormat,
                onChanged: (fmt) => _updateCurrentOpts(
                  (o) => o.copyWith(outputFormat: fmt),
                  immediate: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppBtn(
          'Save Processed ${cur.opts.outputFormat.name.toUpperCase()}',
          icon: Mdi.contentSaveOutline,
          kind: BtnKind.accent,
          busy: _saving,
          onTap: () => _saveCurrent(shareAfter: false),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Share',
                icon: Mdi.shareVariantOutline,
                kind: BtnKind.secondary,
                busy: _saving,
                onTap: () => _saveCurrent(shareAfter: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'Saved Files',
                icon: Mdi.folderOutline,
                kind: BtnKind.secondary,
                onTap: widget.onOpenFiles,
              ),
            ),
          ],
        ),
        if (_items.length > 1) ...[
          const SizedBox(height: 10),
          AppBtn(
            'Batch Save All (${_items.length} Images)',
            icon: Mdi.imageMultipleOutline,
            kind: BtnKind.primary,
            busy: _saving,
            onTap: _saveAllBatch,
          ),
        ],
        if (_savedPath != null && _savedName != null) ...[
          const GroupLabel('Last Saved Output'),
          GroupCard(
            children: [
              ListRow(
                title: _savedName!,
                subtitle: res != null
                    ? '${res.widthPx}×${res.heightPx} px · ${res.sizeKb.toStringAsFixed(1)} KB'
                    : 'Saved to Image Studio folder',
                leading: MdiIcon(Mdi.check, color: c.accent),
                trailing: FilterChipPill(
                  'Share',
                  false,
                  onTap: () => PlatformFiles.shareFile(_savedPath!, title: _savedName),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _KbImageCropDialog extends StatefulWidget {
  final Uint8List sourceBytes;
  final ImageKbOptions initialOpts;

  const _KbImageCropDialog({
    required this.sourceBytes,
    required this.initialOpts,
  });

  @override
  State<_KbImageCropDialog> createState() => _KbImageCropDialogState();
}

class _KbImageCropDialogState extends State<_KbImageCropDialog> {
  late double _left;
  late double _top;
  late double _right;
  late double _bottom;
  late int _turns;
  late bool _flipH;
  double? _aspectRatio;

  @override
  void initState() {
    super.initState();
    _left = widget.initialOpts.cropLeft;
    _top = widget.initialOpts.cropTop;
    _right = widget.initialOpts.cropRight;
    _bottom = widget.initialOpts.cropBottom;
    _turns = widget.initialOpts.rotateTurns;
    _flipH = widget.initialOpts.flipH;
    if (widget.initialOpts.targetWidthPx > 0 && widget.initialOpts.targetHeightPx > 0) {
      _aspectRatio = widget.initialOpts.targetWidthPx / widget.initialOpts.targetHeightPx;
    }
  }

  void _applyAspectPreset(double? ratio) {
    setState(() {
      _aspectRatio = ratio;
      if (ratio != null) {
        final cx = (_left + _right) / 2;
        final cy = (_top + _bottom) / 2;
        var w = (_right - _left).clamp(0.15, 0.96).toDouble();
        var h = (w / ratio).clamp(0.15, 0.96).toDouble();
        w = (h * ratio).clamp(0.15, 0.96).toDouble();
        _left = (cx - w / 2).clamp(0.0, 1.0 - w).toDouble();
        _right = (_left + w).clamp(0.0, 1.0).toDouble();
        _top = (cy - h / 2).clamp(0.0, 1.0 - h).toDouble();
        _bottom = (_top + h).clamp(0.0, 1.0).toDouble();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text('Crop & Rotate Image', style: AppType.title(c.ink).copyWith(fontSize: 17)),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: MdiIcon(Mdi.close, color: c.sub),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FilterChipPill('Free', _aspectRatio == null, onTap: () => _applyAspectPreset(null)),
                FilterChipPill(
                  '1:1',
                  _aspectRatio != null && (_aspectRatio! - 1.0).abs() < 0.05,
                  onTap: () => _applyAspectPreset(1.0),
                ),
                FilterChipPill(
                  '3.5×4.5',
                  _aspectRatio != null && (_aspectRatio! - 0.777).abs() < 0.05,
                  onTap: () => _applyAspectPreset(3.5 / 4.5),
                ),
                FilterChipPill(
                  '2:1 Sign',
                  _aspectRatio != null && (_aspectRatio! - 2.0).abs() < 0.05,
                  onTap: () => _applyAspectPreset(2.0),
                ),
                FilterChipPill(
                  'Rotate',
                  false,
                  onTap: () => setState(() => _turns = (_turns + 1) % 4),
                ),
                FilterChipPill(
                  'Flip H',
                  _flipH,
                  onTap: () => setState(() => _flipH = !_flipH),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 290,
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final w = box.maxWidth;
                  final h = box.maxHeight;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          color: Colors.black,
                          child: Transform.flip(
                            flipX: _flipH,
                            child: Transform.rotate(
                              angle: _turns * math.pi / 2,
                              child: Image.memory(widget.sourceBytes, fit: BoxFit.contain),
                            ),
                          ),
                        ),
                      ),
                      // Translucent crop selection overlay + corner drag
                      Positioned.fill(
                        child: GestureDetector(
                          onPanUpdate: (d) {
                            final dx = d.delta.dx / w;
                            final dy = d.delta.dy / h;
                            setState(() {
                              final curW = _right - _left;
                              final curH = _bottom - _top;
                              _left = (_left + dx).clamp(0.0, 1.0 - curW).toDouble();
                              _right = _left + curW;
                              _top = (_top + dy).clamp(0.0, 1.0 - curH).toDouble();
                              _bottom = _top + curH;
                            });
                          },
                          child: CustomPaint(
                            painter: _CropFramePainter(
                              left: _left,
                              top: _top,
                              right: _right,
                              bottom: _bottom,
                              accent: c.accent,
                            ),
                          ),
                        ),
                      ),
                      // Bottom-right resize handle
                      Positioned(
                        left: (_right * w - 16).clamp(0.0, w - 32).toDouble(),
                        top: (_bottom * h - 16).clamp(0.0, h - 32).toDouble(),
                        child: GestureDetector(
                          onPanUpdate: (d) {
                            setState(() {
                              final nr = (_right + d.delta.dx / w).clamp(_left + 0.12, 1.0).toDouble();
                              var nb = (_bottom + d.delta.dy / h).clamp(_top + 0.12, 1.0).toDouble();
                              if (_aspectRatio != null) {
                                final targetH = ((nr - _left) * w / _aspectRatio!) / h;
                                nb = (_top + targetH).clamp(_top + 0.10, 1.0).toDouble();
                              }
                              _right = nr;
                              _bottom = nb;
                            });
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c.accent,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const MdiIcon(Mdi.resize, size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppBtn(
                    'Reset',
                    kind: BtnKind.secondary,
                    height: 44,
                    onTap: () => setState(() {
                      _left = 0;
                      _top = 0;
                      _right = 1;
                      _bottom = 1;
                      _turns = 0;
                      _flipH = false;
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppBtn(
                    'Apply Crop',
                    kind: BtnKind.accent,
                    height: 44,
                    onTap: () => Navigator.pop(
                      context,
                      widget.initialOpts.copyWith(
                        cropLeft: _left,
                        cropTop: _top,
                        cropRight: _right,
                        cropBottom: _bottom,
                        rotateTurns: _turns,
                        flipH: _flipH,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CropFramePainter extends CustomPainter {
  final double left;
  final double top;
  final double right;
  final double bottom;
  final Color accent;

  const _CropFramePainter({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      left * size.width,
      top * size.height,
      right * size.width,
      bottom * size.height,
    );
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.45);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRect(rect),
      ),
      dim,
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(_CropFramePainter old) =>
      old.left != left ||
      old.top != top ||
      old.right != right ||
      old.bottom != bottom ||
      old.accent != accent;
}
