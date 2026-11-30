import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';
import 'review_screen.dart';

class ScannerScreen extends StatefulWidget {
  final AppState appState;
  final String? scanId;
  final void Function(String path, String name) onOpenViewer;

  const ScannerScreen({
    super.key,
    required this.appState,
    this.scanId,
    required this.onOpenViewer,
  });

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  static const _modes = ['whiteboard', 'book', 'doc', 'id', 'card'];

  late ScanDoc _doc;
  late bool _captureMode;
  ScanPage? _retakePage;
  String _kind = 'doc';
  ScanShot? _idFront;
  bool _busy = false;
  bool _saving = false;

  CameraController? _camera;
  List<CameraDescription> _cameras = const [];
  int _cameraIdx = 0;
  FlashMode _flash = FlashMode.off;

  @override
  void initState() {
    super.initState();
    final storage = widget.appState.storage;
    _doc = (widget.scanId != null ? storage.loadScanDoc(widget.scanId!) : null) ??
        storage.newScanDoc();
    _captureMode = widget.scanId == null;

    if (widget.scanId != null) {
      storage.cleanScanFiles(_doc);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkDraft());
    }
    _initCamera();
  }

  Future<void> _checkDraft() async {
    final draft = widget.appState.storage.latestScanDraft();
    if (draft == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ScanUiColors.panel,
        title: Text('Continue your unsaved scan?', style: AppType.title(Colors.white).copyWith(fontSize: 19)),
        content: Text(
          '${draft.name} · ${pluralize(draft.pages.length, 'page')}',
          style: AppType.body(ScanUiColors.dim),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.appState.storage.deleteScanDoc(draft.id);
            },
            child: Text('Discard', style: AppType.label(ScanUiColors.accent)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('New scan', style: AppType.label(Colors.white)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ScanUiColors.accent),
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() {
                _doc = draft;
                _captureMode = false;
              });
              _renderPendingShots();
            },
            child: Text('Continue', style: AppType.label(ScanUiColors.onAccent)),
          ),
        ],
      ),
    );
  }

  Future<void> _initCamera() async {
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      await _bindCamera(_cameraIdx);
    } catch (_) {}
  }

  Future<void> _bindCamera(int index) async {
    if (_cameras.isEmpty) return;
    final old = _camera;
    final ctrl = CameraController(
      _cameras[index % _cameras.length],
      ResolutionPreset.high,
      enableAudio: false,
    );
    await ctrl.initialize();
    await old?.dispose();
    if (!mounted) {
      await ctrl.dispose();
      return;
    }
    setState(() => _camera = ctrl);
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  void _updateDoc(ScanDoc Function(ScanDoc) fn) {
    final next = fn(_doc);
    setState(() => _doc = next);
    if (next.pages.isNotEmpty || widget.scanId != null) {
      widget.appState.storage.saveScanDoc(next);
    }
    _renderPendingShots();
  }

  Future<void> _renderPendingShots() async {
    final storage = widget.appState.storage;
    final dir = storage.scanDirOf(_doc.id);
    for (final page in _doc.pages) {
      for (var i = 0; i < page.shots.length; i++) {
        final sh = page.shots[i];
        if (sh.rendered) continue;
        try {
          final bytes = await File(sh.src).readAsBytes();
          final processed = processScanImageBytes(
            bytes,
            corners: sh.corners,
            rotation: sh.rotation,
            filter: sh.filter,
            brightness: sh.brightness,
            contrast: sh.contrast,
            strokes: sh.strokes,
            maxSize: 2200,
          );
          final outFile = File(p.join(dir.path, 'out-${uid()}.jpg'))
            ..writeAsBytesSync(processed.jpegBytes);
          if (!mounted) return;
          setState(() {
            _doc = _doc.copyWith(
              pages: _doc.pages.map((q) {
                if (q.id != page.id) return q;
                return q.copyWith(
                  shots: [
                    for (var j = 0; j < q.shots.length; j++)
                      if (j == i && q.shots[j].rev == sh.rev)
                        q.shots[j].copyWith(
                          out: outFile.path,
                          outW: processed.width,
                          outH: processed.height,
                          bg: processed.bgHex,
                          outRev: sh.rev,
                        )
                      else
                        q.shots[j],
                  ],
                );
              }).toList(),
            );
          });
          storage.saveScanDoc(_doc);
        } catch (_) {}
      }
    }
  }

  Future<void> _addPhotoFile(String srcPath, String asKind) async {
    final storage = widget.appState.storage;
    final dest = File(p.join(storage.scanDirOf(_doc.id).path, 'src-${uid()}.jpg'));
    final raw = await File(srcPath).readAsBytes();
    final decoded = img.decodeImage(raw);
    if (decoded == null) return;
    dest.writeAsBytesSync(img.encodeJpg(decoded, quality: 92));
    final detected = autoCropImageMargin(raw);
    List<double>? corners;
    if (detected != null) {
      final x0 = detected[0];
      final y0 = detected[1];
      final x1 = x0 + detected[2];
      final y1 = y0 + detected[3];
      corners = [x0, y0, x1, y0, x1, y1, x0, y1];
    }

    final shot = ScanShot(
      src: dest.path,
      width: decoded.width,
      height: decoded.height,
      detected: corners,
    ).withDefaults(asKind, corners);

    if (asKind == 'id' && _idFront == null) {
      setState(() => _idFront = shot);
      return;
    }

    final page = ScanPage(
      id: _retakePage?.id ?? uid(),
      kind: asKind,
      size: _retakePage?.size ?? 'fit',
      shots: (asKind == 'id' && _idFront != null) ? [_idFront!, shot] : [shot],
    );
    _idFront = null;

    _updateDoc((d) {
      final idx = d.pages.indexWhere((p) => p.id == page.id);
      final pages = idx < 0
          ? [...d.pages, page]
          : [for (var i = 0; i < d.pages.length; i++) i == idx ? page : d.pages[i]];
      return d.copyWith(pages: pages);
    });

    if (_retakePage != null) {
      setState(() {
        _retakePage = null;
        _captureMode = false;
      });
    }
  }

  Future<void> _captureCamera() async {
    final ctrl = _camera;
    if (ctrl == null || !ctrl.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      await ctrl.setFlashMode(_flash);
      final x = await ctrl.takePicture();
      await _addPhotoFile(x.path, _kind);
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _importPhotos() async {
    final picked = await PlatformFiles.pickImages(multi: _retakePage == null);
    if (picked.isEmpty) return;
    setState(() => _busy = true);
    final asKind = _kind == 'id' ? 'card' : _kind;
    for (final f in picked) {
      await _addPhotoFile(f.path, asKind);
    }
    if (mounted) {
      setState(() {
        _busy = false;
        if (_doc.pages.isNotEmpty) _captureMode = false;
      });
    }
  }

  Future<void> _exportPdf() async {
    if (_doc.pages.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final storage = widget.appState.storage;
      final images = <Uint8List>[];
      final sheets = <ScanSheet>[];
      for (final page in _doc.pages) {
        final first = images.length;
        for (final sh in page.shots) {
          images.add(await File(sh.out ?? sh.src).readAsBytes());
        }
        final pageSheets = layoutScanPage(
          page.kind,
          page.size,
          [for (final sh in page.shots) (sh.shownW, sh.shownH)],
        );
        for (final s in pageSheets) {
          sheets.add(
            ScanSheet(
              s.width,
              s.height,
              [
                for (final it in s.items)
                  ScanPlaced(first + it.img, it.crop, it.x, it.y, it.w, it.h),
              ],
            ),
          );
        }
      }

      var pdfBytes = await buildScanPdfBytes(sheets, images);
      if (widget.appState.scanSearchable) {
        try {
          pdfBytes = await widget.appState.backend.ocrPdf(pdfBytes);
        } catch (_) {}
      }

      final saved = storage.saveBytes(_doc.name, 'pdf', pdfBytes);
      final next = _doc.copyWith(
        pdf: PdfRef(saved.path, saved.name),
        saved: SavedScanSnapshot(_doc.name, _doc.pages),
      );
      storage.saveScanDoc(next);
      storage.cleanScanFiles(next);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onOpenViewer(saved.path, saved.name);
    } catch (e) {
      if (mounted) {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Could not save PDF'),
            content: Text(e.toString()),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    if (_doc.isDirty && _doc.pages.isNotEmpty) {
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Save this scan?'),
          content: Text('${pluralize(_doc.pages.length, 'page')}, not saved as PDF yet.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('discard'),
              child: const Text('Discard'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('draft'),
              child: const Text('Keep draft'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: const Text('Save PDF'),
            ),
          ],
        ),
      );
      if (action == null) return;
      if (action == 'save') {
        await _exportPdf();
        return;
      }
      if (action == 'discard') {
        widget.appState.storage.deleteScanDoc(_doc.id);
      } else {
        widget.appState.storage.saveScanDoc(_doc);
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _showRecentScans() {
    final docs = widget.appState.storage.listScanDocs();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: ScanUiColors.bg,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: 440,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text('Recent scans', style: AppType.bold(Colors.white)),
              ),
              Expanded(
                child: docs.isEmpty
                    ? Center(
                        child: Text(
                          'No saved scans yet.',
                          style: AppType.body(ScanUiColors.dim),
                        ),
                      )
                    : ListView.builder(
                        itemCount: docs.length,
                        itemBuilder: (_, i) {
                          final d = docs[i];
                          return ListTile(
                            title: Text(d.name, style: AppType.item(Colors.white)),
                            subtitle: Text(
                              '${pluralize(d.pages.length, 'page')} · ${formatDate(d.modified)}',
                              style: AppType.small(ScanUiColors.dim),
                            ),
                            trailing: IconButton(
                              icon: const MdiIcon(Mdi.deleteOutline, color: ScanUiColors.dim),
                              onPressed: () {
                                widget.appState.storage.deleteScanDoc(d.id);
                                Navigator.of(ctx).pop();
                              },
                            ),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              setState(() {
                                _doc = d;
                                _captureMode = false;
                              });
                              _renderPendingShots();
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_captureMode && _doc.pages.isNotEmpty) {
      return ReviewScreen(
        doc: _doc,
        onUpdateDoc: _updateDoc,
        onClose: _leave,
        onSave: _exportPdf,
        saving: _saving,
        onAddMore: () => setState(() {
          _retakePage = null;
          _captureMode = true;
        }),
        onRetake: (p) => setState(() {
          _retakePage = p;
          _captureMode = true;
        }),
      );
    }

    final hasMobileCamera = _camera != null && _camera!.value.isInitialized;
    return Scaffold(
      backgroundColor: ScanUiColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    icon: const MdiIcon(Mdi.close, color: Colors.white),
                    onPressed: _doc.pages.isNotEmpty
                        ? () => setState(() => _captureMode = false)
                        : _leave,
                  ),
                  const Spacer(),
                  if (_doc.pages.isEmpty)
                    IconButton(
                      icon: const MdiIcon(Mdi.history, color: Colors.white),
                      onPressed: _showRecentScans,
                    ),
                  if (hasMobileCamera) ...[
                    IconButton(
                      icon: MdiIcon(
                        _flash == FlashMode.off
                            ? Mdi.flashOff
                            : (_flash == FlashMode.auto ? Mdi.flashAuto : Mdi.flash),
                        color: Colors.white,
                      ),
                      onPressed: () => setState(() {
                        _flash = switch (_flash) {
                          FlashMode.off => FlashMode.auto,
                          FlashMode.auto => FlashMode.always,
                          _ => FlashMode.off,
                        };
                      }),
                    ),
                    if (_cameras.length > 1)
                      IconButton(
                        icon: const MdiIcon(Mdi.cameraFlipOutline, color: Colors.white),
                        onPressed: () {
                          _cameraIdx = (_cameraIdx + 1) % _cameras.length;
                          _bindCamera(_cameraIdx);
                        },
                      ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: ScanUiColors.panel,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasMobileCamera)
                      CameraPreview(_camera!)
                    else
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const MdiIcon(
                                Mdi.imageMultipleOutline,
                                size: 48,
                                color: ScanUiColors.accent,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                Platform.isMacOS || Platform.isLinux
                                    ? 'Desktop Document Scanner'
                                    : 'Camera preview unavailable',
                                style: AppType.title(Colors.white).copyWith(fontSize: 20),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Import document photos (JPG, PNG, WebP) to crop, enhance, clean up and export as a searchable PDF.',
                                style: AppType.small(ScanUiColors.dim),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 18),
                              AppBtn(
                                'Import Photos',
                                icon: Mdi.imageMultipleOutline,
                                kind: BtnKind.accent,
                                onTap: _importPhotos,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_idFront != null)
                      Positioned(
                        top: 12,
                        left: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: ScanUiColors.scrim,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const MdiIcon(Mdi.check, color: ScanUiColors.accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Front captured — now capture the back',
                                  style: AppType.med(Colors.white),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _idFront = null),
                                child: Text('Reset', style: AppType.label(ScanUiColors.accent)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 54,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final m in _modes)
                    TapBounce(
                      onTap: () => setState(() => _kind = m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        child: Text(
                          scanKindLabels[m] ?? m,
                          style: AppType.bold(
                            _kind == m ? ScanUiColors.accent : Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 100,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  IconButton(
                    icon: const MdiIcon(Mdi.imageMultipleOutline, size: 28, color: Colors.white),
                    onPressed: _importPhotos,
                  ),
                  TapBounce(
                    scaleTo: 0.9,
                    onTap: hasMobileCamera && !_busy ? _captureCamera : _importPhotos,
                    child: Container(
                      width: 72,
                      height: 72,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3.5),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: _busy ? ScanUiColors.accent : Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                  TapBounce(
                    onTap: _doc.pages.isNotEmpty
                        ? () => setState(() => _captureMode = false)
                        : null,
                    child: Container(
                      width: 48,
                      height: 60,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: ScanUiColors.raised,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _doc.pages.isNotEmpty ? Colors.white : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        '${_doc.pages.length}',
                        style: AppType.bold(Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
