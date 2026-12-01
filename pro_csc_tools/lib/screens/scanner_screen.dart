import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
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
import '../engine/native_bridge.dart';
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
  String? _camError;

  bool _autoCapture = true;
  bool _frameInFlight = false;
  int _lastDetectMs = 0;
  List<double>? _liveCorners;
  List<double>? _steadyAnchor;
  int? _steadySinceMs;
  double _steadyProgress = 0;
  int _lastAutoCaptureMs = 0;
  String? _qrText;
  String? _dismissedQr;
  bool _shutterFlash = false;
  bool _rendering = false;
  bool _renderAgain = false;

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
    setState(() => _camError = null);
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) setState(() => _camError = 'No camera found on this device.');
        return;
      }
      await _bindCamera(_cameraIdx);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _camError = e.description ?? 'Camera permission is needed to scan documents.');
      }
    } catch (e) {
      if (mounted) setState(() => _camError = e.toString());
    }
  }

  Future<void> _bindCamera(int index) async {
    if (_cameras.isEmpty) return;
    final old = _camera;
    if (old != null) {
      try {
        if (old.value.isStreamingImages) await old.stopImageStream();
      } catch (_) {}
    }
    final ctrl = CameraController(
      _cameras[index % _cameras.length],
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    try {
      await ctrl.initialize();
    } on CameraException catch (e) {
      await ctrl.dispose();
      if (mounted) {
        setState(() => _camError = e.description ?? 'Could not open camera.');
      }
      return;
    }
    await old?.dispose();
    if (!mounted) {
      await ctrl.dispose();
      return;
    }
    setState(() {
      _camera = ctrl;
      _camError = null;
    });
    await _syncStream();
  }

  Future<void> _syncStream() async {
    final ctrl = _camera;
    if (!NativeAndroid.available || ctrl == null || !ctrl.value.isInitialized) {
      return;
    }
    final shouldStream = _captureMode && !_busy;
    try {
      if (shouldStream && !ctrl.value.isStreamingImages) {
        await ctrl.startImageStream(_onCameraFrame);
      } else if (!shouldStream && ctrl.value.isStreamingImages) {
        await ctrl.stopImageStream();
      }
    } catch (_) {}
  }

  void _onCameraFrame(CameraImage camImg) {
    if (!_captureMode || _busy || _frameInFlight || camImg.planes.length < 3) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastDetectMs < 130) return;
    _lastDetectMs = now;
    _frameInFlight = true;

    final packed = _decimateYuv(camImg);
    final rot = _camera?.description.sensorOrientation ?? 90;
    final wantDoc = _kind != 'whiteboard';

    NativeAndroid.detectLiveYuv(
      y: packed.y,
      u: packed.u,
      v: packed.v,
      yRowStride: packed.w,
      uvRowStride: packed.w ~/ 2,
      uvPixelStride: 1,
      width: packed.w,
      height: packed.h,
      rotation: rot,
      detectDoc: wantDoc,
      detectQr: true,
    ).then((res) {
      if (!mounted || !_captureMode || res == null) return;
      final t = DateTime.now().millisecondsSinceEpoch;
      final qr = res.qr;
      final corners = wantDoc ? res.corners : null;

      List<double>? nextLive;
      if (corners != null && corners.length == 8 && _quadArea(corners) >= 0.06) {
        nextLive = _smoothQuad(_liveCorners, corners);
      }

      var steadySince = _steadySinceMs;
      var anchor = _steadyAnchor;
      var progress = 0.0;
      var triggerAuto = false;

      if (_autoCapture && nextLive != null && !_busy && t - _lastAutoCaptureMs > 1800) {
        if (anchor != null && _maxCornerDelta(anchor, nextLive) < 0.038) {
          steadySince ??= t;
          progress = ((t - steadySince) / 1100.0).clamp(0.0, 1.0);
          if (t - steadySince >= 1100) {
            triggerAuto = true;
            steadySince = null;
            anchor = null;
            progress = 0;
          }
        } else {
          steadySince = t;
          anchor = List<double>.from(nextLive);
        }
      } else {
        steadySince = null;
        anchor = null;
      }

      setState(() {
        _liveCorners = nextLive;
        _steadySinceMs = steadySince;
        _steadyAnchor = anchor;
        _steadyProgress = progress;
        if (qr != null && qr.isNotEmpty && qr != _dismissedQr) {
          _qrText = qr;
        }
      });

      if (triggerAuto) {
        _lastAutoCaptureMs = t;
        _captureCamera();
      }
    }).catchError((_) {}).whenComplete(() {
      _frameInFlight = false;
    });
  }

  @override
  void dispose() {
    final cam = _camera;
    _camera = null;
    if (cam != null) {
      if (cam.value.isStreamingImages) {
        cam.stopImageStream().catchError((_) {}).whenComplete(() => cam.dispose());
      } else {
        cam.dispose();
      }
    }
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
    if (_rendering) {
      _renderAgain = true;
      return;
    }
    _rendering = true;
    try {
      do {
        _renderAgain = false;
        final storage = widget.appState.storage;
        final dir = storage.scanDirOf(_doc.id);
        for (final page in _doc.pages) {
          for (var i = 0; i < page.shots.length; i++) {
            final sh = page.shots[i];
            if (sh.rendered) continue;
            try {
              final outFile = File(p.join(dir.path, 'out-${uid()}.jpg'));
              int outW;
              int outH;
              String bgHex;

              final native = await NativeAndroid.processScanImage(
                srcPath: sh.src,
                destPath: outFile.path,
                corners: sh.corners,
                rotation: sh.rotation,
                filter: sh.filter,
                brightness: sh.brightness,
                contrast: sh.contrast,
                strokes: sh.strokes,
                maxSize: 2200,
              );
              if (native != null) {
                outW = native.width;
                outH = native.height;
                bgHex = native.bgHex;
              } else {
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
                outFile.writeAsBytesSync(processed.jpegBytes);
                outW = processed.width;
                outH = processed.height;
                bgHex = processed.bgHex;
              }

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
                              outW: outW,
                              outH: outH,
                              bg: bgHex,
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
      } while (_renderAgain && mounted);
    } finally {
      _rendering = false;
    }
  }

  Future<void> _addPhotoFile(String srcPath, String asKind) async {
    final storage = widget.appState.storage;
    final dest = File(p.join(storage.scanDirOf(_doc.id).path, 'src-${uid()}.jpg'));
    int width;
    int height;
    List<double>? corners;

    if (NativeAndroid.available) {
      await File(srcPath).copy(dest.path);
      final detect = await NativeAndroid.detectScanFile(dest.path);
      if (detect != null) {
        width = detect.width;
        height = detect.height;
        corners = detect.corners;
      } else {
        final raw = await dest.readAsBytes();
        final decoded = img.decodeImage(raw);
        if (decoded == null) return;
        width = decoded.width;
        height = decoded.height;
        final box = autoCropImageMargin(raw);
        if (box != null) {
          corners = [
            box[0],
            box[1],
            box[0] + box[2],
            box[1],
            box[0] + box[2],
            box[1] + box[3],
            box[0],
            box[1] + box[3],
          ];
        }
      }
    } else {
      final raw = await File(srcPath).readAsBytes();
      final decoded = img.decodeImage(raw);
      if (decoded == null) return;
      dest.writeAsBytesSync(img.encodeJpg(decoded, quality: 92));
      width = decoded.width;
      height = decoded.height;
      final detected = autoCropImageMargin(raw);
      if (detected != null) {
        final x0 = detected[0];
        final y0 = detected[1];
        final x1 = x0 + detected[2];
        final y1 = y0 + detected[3];
        corners = [x0, y0, x1, y0, x1, y1, x0, y1];
      }
    }

    final shot = ScanShot(
      src: dest.path,
      width: width,
      height: height,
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
      await _syncStream();
    }
  }

  Future<void> _captureCamera() async {
    final ctrl = _camera;
    if (ctrl == null || !ctrl.value.isInitialized || _busy) return;
    setState(() {
      _busy = true;
      _shutterFlash = true;
    });
    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _shutterFlash = false);
    });
    try {
      if (ctrl.value.isStreamingImages) {
        await ctrl.stopImageStream();
      }
      await ctrl.setFlashMode(_flash);
      final x = await ctrl.takePicture();
      await _addPhotoFile(x.path, _kind);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _syncStream();
    }
  }

  Future<void> _importPhotos() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await PlatformFiles.pickImages(multi: _retakePage == null);
      if (picked.isEmpty) return;
      final asKind = _kind == 'id' ? 'card' : _kind;
      for (final f in picked) {
        await _addPhotoFile(f.path, asKind);
      }
      if (mounted && _doc.pages.isNotEmpty) {
        setState(() => _captureMode = false);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not import photo: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _syncStream();
    }
  }

  Future<void> _exportPdf() async {
    if (_doc.pages.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final storage = widget.appState.storage;
      final imagePaths = <String>[];
      final sheets = <ScanSheet>[];
      for (final page in _doc.pages) {
        final first = imagePaths.length;
        for (final sh in page.shots) {
          imagePaths.add(sh.out ?? sh.src);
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

      var pdfBytes = await NativeAndroid.buildScanPdf(sheets, imagePaths) ??
          await buildScanPdfBytes(
            sheets,
            [for (final path in imagePaths) await File(path).readAsBytes()],
          );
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
                              icon: const MdiIcon(Mdi.trashCanOutline, color: ScanUiColors.dim),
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
                              _syncStream();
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

  void _setCaptureMode(bool value, {ScanPage? retake}) {
    setState(() {
      _retakePage = retake;
      _captureMode = value;
      _liveCorners = null;
      _steadySinceMs = null;
      _steadyAnchor = null;
      _steadyProgress = 0;
    });
    _syncStream();
  }

  @override
  Widget build(BuildContext context) {
    final showReview = !_captureMode && _doc.pages.isNotEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_captureMode && _doc.pages.isNotEmpty) {
          _setCaptureMode(false);
        } else {
          _leave();
        }
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: const Cubic(0.22, 1.0, 0.36, 1.0),
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.06, 0),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: showReview
            ? KeyedSubtree(
                key: const ValueKey('review'),
                child: ReviewScreen(
                  doc: _doc,
                  onUpdateDoc: _updateDoc,
                  onClose: _leave,
                  onSave: _exportPdf,
                  saving: _saving,
                  onAddMore: () => _setCaptureMode(true),
                  onRetake: (p) => _setCaptureMode(true, retake: p),
                ),
              )
            : KeyedSubtree(
                key: const ValueKey('capture'),
                child: _buildCaptureScaffold(),
              ),
      ),
    );
  }

  Widget _buildCaptureScaffold() {
    final hasMobileCamera = _camera != null && _camera!.value.isInitialized;
    final pv = hasMobileCamera ? _camera!.value.previewSize : null;
    final rot = _camera?.description.sensorOrientation ?? 90;
    final uprightW = pv == null
        ? 3.0
        : ((rot == 90 || rot == 270) ? pv.height : pv.width);
    final uprightH = pv == null
        ? 4.0
        : ((rot == 90 || rot == 270) ? pv.width : pv.height);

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
                        ? () => _setCaptureMode(false)
                        : _leave,
                  ),
                  if (hasMobileCamera && _kind != 'whiteboard')
                    TapBounce(
                      onTap: () => setState(() {
                        _autoCapture = !_autoCapture;
                        _steadySinceMs = null;
                        _steadyAnchor = null;
                        _steadyProgress = 0;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _autoCapture ? ScanUiColors.accentSoft : ScanUiColors.panel,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _autoCapture ? ScanUiColors.accent : ScanUiColors.line,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MdiIcon(
                              Mdi.lineScan,
                              size: 16,
                              color: _autoCapture ? ScanUiColors.accent : ScanUiColors.dim,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _autoCapture ? 'Auto' : 'Manual',
                              style: AppType.label(
                                _autoCapture ? ScanUiColors.accent : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                        color: _flash == FlashMode.off ? Colors.white : ScanUiColors.accent,
                      ),
                      onPressed: () async {
                        final next = switch (_flash) {
                          FlashMode.off => FlashMode.auto,
                          FlashMode.auto => FlashMode.always,
                          _ => FlashMode.off,
                        };
                        setState(() => _flash = next);
                        try {
                          await _camera?.setFlashMode(next);
                        } catch (_) {}
                      },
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
                      FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: uprightW,
                          height: uprightH,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CameraPreview(_camera!),
                              if (_liveCorners != null && _kind != 'whiteboard')
                                CustomPaint(
                                  painter: _LiveQuadPainter(
                                    corners: _liveCorners!,
                                    progress: _autoCapture ? _steadyProgress : 0,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      )
                    else
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MdiIcon(
                                _camError != null
                                    ? Mdi.cameraOffOutline
                                    : Mdi.imageMultipleOutline,
                                size: 48,
                                color: ScanUiColors.accent,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                Platform.isMacOS || Platform.isLinux
                                    ? 'Desktop Document Scanner'
                                    : 'Camera unavailable',
                                style: AppType.title(Colors.white).copyWith(fontSize: 20),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _camError ??
                                    'Import document photos (JPG, PNG, WebP) to crop, enhance, clean up and export as a searchable PDF.',
                                style: AppType.small(ScanUiColors.dim),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 18),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  AppBtn(
                                    'Import Photos',
                                    icon: Mdi.imageMultipleOutline,
                                    kind: BtnKind.accent,
                                    onTap: _importPhotos,
                                  ),
                                  if (Platform.isAndroid || Platform.isIOS)
                                    AppBtn(
                                      'Retry camera',
                                      icon: Mdi.restore,
                                      kind: BtnKind.secondary,
                                      onTap: _initCamera,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _shutterFlash ? 0.65 : 0.0,
                        duration: const Duration(milliseconds: 140),
                        child: Container(color: Colors.white),
                      ),
                    ),
                    if (_autoCapture && _steadyProgress > 0.08 && _idFront == null)
                      Positioned(
                        top: 14,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: ScanUiColors.scrim,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Hold steady...',
                              style: AppType.small(Colors.white),
                            ),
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
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.file(
                                  File(_idFront!.src),
                                  width: 34,
                                  height: 34,
                                  fit: BoxFit.cover,
                                ),
                              ),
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
                    if (_qrText != null)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: ScanUiColors.scrim,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: ScanUiColors.line),
                          ),
                          child: Row(
                            children: [
                              const MdiIcon(Mdi.qrcode, size: 20, color: ScanUiColors.accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _qrText!,
                                  style: AppType.small(Colors.white),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (_qrText!.startsWith('http://') ||
                                  _qrText!.startsWith('https://'))
                                IconButton(
                                  icon: const MdiIcon(
                                    Mdi.openInNew,
                                    size: 18,
                                    color: ScanUiColors.accent,
                                  ),
                                  onPressed: () => PlatformFiles.openUrl(_qrText!),
                                ),
                              IconButton(
                                icon: const MdiIcon(
                                  Mdi.shareVariantOutline,
                                  size: 18,
                                  color: Colors.white,
                                ),
                                onPressed: () => PlatformFiles.shareText(_qrText!),
                              ),
                              IconButton(
                                icon: const MdiIcon(
                                  Mdi.close,
                                  size: 18,
                                  color: ScanUiColors.dim,
                                ),
                                onPressed: () => setState(() {
                                  _dismissedQr = _qrText;
                                  _qrText = null;
                                }),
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
                      onTap: () => setState(() {
                        _kind = m;
                        _idFront = null;
                        _liveCorners = null;
                        _steadySinceMs = null;
                        _steadyProgress = 0;
                      }),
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
                    child: SizedBox(
                      width: 76,
                      height: 76,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (_autoCapture && _steadyProgress > 0)
                            SizedBox(
                              width: 76,
                              height: 76,
                              child: CircularProgressIndicator(
                                value: _steadyProgress,
                                strokeWidth: 3.5,
                                valueColor: const AlwaysStoppedAnimation(ScanUiColors.accent),
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          Container(
                            width: 68,
                            height: 68,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _steadyProgress > 0 ? Colors.transparent : Colors.white,
                                width: 3.5,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: _busy ? ScanUiColors.accent : Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _PageStackThumb(
                    doc: _doc,
                    onTap: _doc.pages.isNotEmpty
                        ? () => _setCaptureMode(false)
                        : null,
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

class _LiveQuadPainter extends CustomPainter {
  final List<double> corners;
  final double progress;

  const _LiveQuadPainter({required this.corners, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (corners.length != 8) return;
    final path = Path()
      ..moveTo(corners[0] * size.width, corners[1] * size.height)
      ..lineTo(corners[2] * size.width, corners[3] * size.height)
      ..lineTo(corners[4] * size.width, corners[5] * size.height)
      ..lineTo(corners[6] * size.width, corners[7] * size.height)
      ..close();

    final fillPaint = Paint()
      ..color = ScanUiColors.accent.withValues(alpha: progress > 0.1 ? 0.24 : 0.14)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final strokePaint = Paint()
      ..color = ScanUiColors.accent
      ..strokeWidth = 5.0
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, strokePaint);

    final dotPaint = Paint()..color = Colors.white;
    for (var i = 0; i < 4; i++) {
      final pt = Offset(corners[i * 2] * size.width, corners[i * 2 + 1] * size.height);
      canvas.drawCircle(pt, 7.5, strokePaint..style = PaintingStyle.fill);
      canvas.drawCircle(pt, 4.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_LiveQuadPainter old) =>
      old.progress != progress || old.corners != corners;
}

class _PageStackThumb extends StatelessWidget {
  final ScanDoc doc;
  final VoidCallback? onTap;

  const _PageStackThumb({required this.doc, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (doc.pages.isEmpty) {
      return const SizedBox(width: 52, height: 62);
    }
    final last = doc.pages.last.shots.first;
    final path = last.out ?? last.src;
    return TapBounce(
      onTap: onTap,
      child: SizedBox(
        width: 54,
        height: 64,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (doc.pages.length >= 3)
              Transform.rotate(
                angle: -0.10,
                child: Container(
                  width: 44,
                  height: 54,
                  decoration: BoxDecoration(
                    color: ScanUiColors.raised,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Colors.white30),
                  ),
                ),
              ),
            if (doc.pages.length >= 2)
              Transform.rotate(
                angle: 0.08,
                child: Container(
                  width: 44,
                  height: 54,
                  decoration: BoxDecoration(
                    color: ScanUiColors.raised,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Colors.white54),
                  ),
                ),
              ),
            Container(
              width: 44,
              height: 56,
              decoration: BoxDecoration(
                color: ScanUiColors.raised,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: File(path).existsSync()
                  ? Image.file(File(path), fit: BoxFit.cover)
                  : const SizedBox.shrink(),
            ),
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: ScanUiColors.accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${doc.pages.length}',
                  style: AppType.label(Colors.white).copyWith(fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YuvPack {
  final Uint8List y;
  final Uint8List u;
  final Uint8List v;
  final int w;
  final int h;
  const _YuvPack(this.y, this.u, this.v, this.w, this.h);
}

_YuvPack _decimateYuv(CameraImage img) {
  final step = math.max(1, (img.width / 540).ceil());
  final outW = ((img.width ~/ step) & ~1).clamp(2, img.width);
  final outH = ((img.height ~/ step) & ~1).clamp(2, img.height);
  final yPlane = img.planes[0];
  final uPlane = img.planes[1];
  final vPlane = img.planes[2];
  final yRow = yPlane.bytesPerRow;
  final uvRow = uPlane.bytesPerRow;
  final uvPix = uPlane.bytesPerPixel ?? 1;

  final yBytes = yPlane.bytes;
  final uBytes = uPlane.bytes;
  final vBytes = vPlane.bytes;

  final yOut = Uint8List(outW * outH);
  var dst = 0;
  for (var r = 0; r < outH; r++) {
    final rowOff = (r * step) * yRow;
    for (var c = 0; c < outW; c++) {
      final idx = rowOff + c * step;
      yOut[dst++] = idx < yBytes.length ? yBytes[idx] : 0;
    }
  }

  final cw = outW ~/ 2;
  final ch = outH ~/ 2;
  final uOut = Uint8List(cw * ch);
  final vOut = Uint8List(cw * ch);
  var uvDst = 0;
  for (var r = 0; r < ch; r++) {
    final rowOff = (r * step) * uvRow;
    for (var c = 0; c < cw; c++) {
      final idx = rowOff + (c * step) * uvPix;
      uOut[uvDst] = idx < uBytes.length ? uBytes[idx] : 128;
      vOut[uvDst] = idx < vBytes.length ? vBytes[idx] : 128;
      uvDst++;
    }
  }
  return _YuvPack(yOut, uOut, vOut, outW, outH);
}

double _quadArea(List<double> c) {
  var area = 0.0;
  for (var i = 0; i < 4; i++) {
    final j = (i + 1) % 4;
    area += c[i * 2] * c[j * 2 + 1] - c[j * 2] * c[i * 2 + 1];
  }
  return area.abs() * 0.5;
}

List<double> _smoothQuad(List<double>? prev, List<double> next) {
  if (prev == null || prev.length != 8) return next;
  const alpha = 0.45;
  return [
    for (var i = 0; i < 8; i++) prev[i] + (next[i] - prev[i]) * alpha,
  ];
}

double _maxCornerDelta(List<double> a, List<double> b) {
  var m = 0.0;
  for (var i = 0; i < 4; i++) {
    final dx = a[i * 2] - b[i * 2];
    final dy = a[i * 2 + 1] - b[i * 2 + 1];
    final d = math.sqrt(dx * dx + dy * dy);
    if (d > m) m = d;
  }
  return m;
}
