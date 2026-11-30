import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/theme.dart';
import '../engine/native_bridge.dart';

/// Displays one [ScanPage] laid out into sheets (including Book split halves
/// and ID card front/back placement), matching `layoutScanPage`.
class ScanPagePreview extends StatelessWidget {
  final ScanPage page;

  const ScanPagePreview({super.key, required this.page});

  @override
  Widget build(BuildContext context) {
    final shots = page.shots;
    if (shots.isEmpty) return const SizedBox.shrink();
    final dims = [for (final s in shots) (s.shownW, s.shownH)];
    final sheets = layoutScanPage(page.kind, page.size, dims);
    if (sheets.isEmpty) return const SizedBox.shrink();
    final busy = shots.any((s) => !s.rendered);

    return Stack(
      alignment: Alignment.center,
      children: [
        if (sheets.length == 1)
          _SheetCard(sheet: sheets.first, shots: shots)
        else
          Row(
            children: [
              for (var i = 0; i < sheets.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: _SheetCard(sheet: sheets[i], shots: shots)),
              ],
            ],
          ),
        if (busy)
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: ScanUiColors.scrim,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ScanUiColors.accent,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text('Enhancing...', style: AppType.small(Colors.white)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SheetCard extends StatelessWidget {
  final ScanSheet sheet;
  final List<ScanShot> shots;

  const _SheetCard({required this.sheet, required this.shots});

  @override
  Widget build(BuildContext context) {
    final ratio = sheet.height > 0 ? sheet.width / sheet.height : 0.707;
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              return Stack(
                fit: StackFit.expand,
                children: [
                  for (final it in sheet.items)
                    if (it.img >= 0 && it.img < shots.length)
                      _PlacedShotWidget(
                        shot: shots[it.img],
                        item: it,
                        sheetW: sheet.width,
                        sheetH: sheet.height,
                        boxW: w,
                        boxH: h,
                      ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PlacedShotWidget extends StatelessWidget {
  final ScanShot shot;
  final ScanPlaced item;
  final double sheetW;
  final double sheetH;
  final double boxW;
  final double boxH;

  const _PlacedShotWidget({
    required this.shot,
    required this.item,
    required this.sheetW,
    required this.sheetH,
    required this.boxW,
    required this.boxH,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(shot.out ?? shot.src);
    if (!file.existsSync()) return const SizedBox.shrink();

    final left = (item.x / sheetW) * boxW;
    final top = ((sheetH - item.y - item.h) / sheetH) * boxH;
    final w = (item.w / sheetW) * boxW;
    final h = (item.h / sheetH) * boxH;
    final crop = item.crop;
    final isSplitCrop = crop.w < 0.99 || crop.h < 0.99;

    Widget imgWidget = Image.file(
      file,
      fit: BoxFit.fill,
      gaplessPlayback: true,
    );

    if (isSplitCrop) {
      final fullW = w / crop.w;
      final fullH = h / crop.h;
      imgWidget = ClipRect(
        child: OverflowBox(
          minWidth: fullW,
          maxWidth: fullW,
          minHeight: fullH,
          maxHeight: fullH,
          alignment: crop.x <= 0.1 ? Alignment.centerLeft : Alignment.centerRight,
          child: SizedBox(width: fullW, height: fullH, child: imgWidget),
        ),
      );
    }

    return Positioned(
      left: left,
      top: top,
      width: w,
      height: h,
      child: imgWidget,
    );
  }
}

/// Interactive 4-corner perspective crop editor with 2.5x magnifier loupe.
class ScanCropEditor extends StatefulWidget {
  final ScanPage page;

  const ScanCropEditor({super.key, required this.page});

  @override
  State<ScanCropEditor> createState() => _ScanCropEditorState();
}

class _ScanCropEditorState extends State<ScanCropEditor> {
  static const _full = [0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0];

  int _shotIdx = 0;
  late List<List<double>> _cornersList;
  int? _activeHandle;
  String? _note;
  bool _detecting = false;

  @override
  void initState() {
    super.initState();
    _cornersList = [
      for (final s in widget.page.shots)
        (s.corners != null && s.corners!.length == 8)
            ? List<double>.from(s.corners!)
            : List<double>.from(_full),
    ];
  }

  List<double> get _corners => _cornersList[_shotIdx];
  ScanShot get _shot => widget.page.shots[_shotIdx];

  void _setCorners(List<double> next) {
    setState(() {
      _cornersList[_shotIdx] = next;
      _note = null;
    });
  }

  bool _isFull(List<double> c) =>
      c[0] <= 0.01 &&
      c[1] <= 0.01 &&
      c[2] >= 0.99 &&
      c[3] <= 0.01 &&
      c[4] >= 0.99 &&
      c[5] >= 0.99 &&
      c[6] <= 0.01 &&
      c[7] >= 0.99;

  Future<void> _autoDetect() async {
    if (_detecting) return;
    setState(() {
      _detecting = true;
      _note = null;
    });
    try {
      List<double>? found;
      final native = await NativeAndroid.detectScanFile(_shot.src);
      if (native?.corners != null && native!.corners!.length == 8) {
        found = native.corners;
      } else {
        final raw = await File(_shot.src).readAsBytes();
        final box = autoCropImageMargin(raw);
        if (box != null) {
          found = [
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
      if (!mounted) return;
      if (found != null) {
        _setCorners(found);
      } else {
        setState(() => _note = 'No paper edges found. Drag corners manually.');
      }
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  void _done() {
    final result = [
      for (final c in _cornersList) _isFull(c) ? null : c,
    ];
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final file = File(_shot.src);
    final aspect = _shot.height > 0 ? _shot.width / _shot.height : 0.75;
    final corners = _corners;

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
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Text('Crop', style: AppType.bold(Colors.white).copyWith(fontSize: 17)),
                  if (widget.page.shots.length > 1) ...[
                    const SizedBox(width: 12),
                    for (var i = 0; i < widget.page.shots.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(i == 0 ? 'Front' : 'Back'),
                          selected: _shotIdx == i,
                          onSelected: (_) => setState(() => _shotIdx = i),
                          selectedColor: ScanUiColors.accent,
                          backgroundColor: ScanUiColors.panel,
                          labelStyle: AppType.label(Colors.white),
                          side: BorderSide.none,
                        ),
                      ),
                  ],
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _done,
                    icon: const MdiIcon(Mdi.check, color: ScanUiColors.accent),
                    label: Text('Done', style: AppType.bold(ScanUiColors.accent)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: aspect,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final h = constraints.maxHeight;
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                onPanStart: (d) {
                                  final p = d.localPosition;
                                  var best = 0;
                                  var bestD = double.infinity;
                                  for (var i = 0; i < 4; i++) {
                                    final dx = p.dx - corners[i * 2] * w;
                                    final dy = p.dy - corners[i * 2 + 1] * h;
                                    final dist = dx * dx + dy * dy;
                                    if (dist < bestD) {
                                      bestD = dist;
                                      best = i;
                                    }
                                  }
                                  if (bestD < 72 * 72) {
                                    setState(() => _activeHandle = best);
                                  }
                                },
                                onPanUpdate: (d) {
                                  final idx = _activeHandle;
                                  if (idx == null || w <= 0 || h <= 0) return;
                                  final nx = (corners[idx * 2] + d.delta.dx / w).clamp(0.0, 1.0);
                                  final ny = (corners[idx * 2 + 1] + d.delta.dy / h).clamp(0.0, 1.0);
                                  final updated = List<double>.from(corners);
                                  updated[idx * 2] = nx;
                                  updated[idx * 2 + 1] = ny;
                                  _setCorners(updated);
                                },
                                onPanEnd: (_) => setState(() => _activeHandle = null),
                                onPanCancel: () => setState(() => _activeHandle = null),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (file.existsSync())
                                      Image.file(file, fit: BoxFit.fill, gaplessPlayback: true),
                                    CustomPaint(
                                      painter: _CropQuadPainter(
                                        corners: corners,
                                        activeHandle: _activeHandle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_activeHandle != null && file.existsSync())
                              _MagnifierLoupe(
                                file: file,
                                normX: corners[_activeHandle! * 2],
                                normY: corners[_activeHandle! * 2 + 1],
                                boxW: w,
                                boxH: h,
                                placeRight: corners[_activeHandle! * 2] < 0.5,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            if (_note != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(_note!, style: AppType.small(ScanUiColors.accent)),
              ),
            Container(
              color: ScanUiColors.panel,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _EditorActionBtn(
                    icon: Mdi.autoFix,
                    label: _detecting ? 'Finding...' : 'Auto-detect',
                    onTap: _detecting ? null : _autoDetect,
                  ),
                  _EditorActionBtn(
                    icon: Mdi.fullscreen,
                    label: 'No crop',
                    onTap: () => _setCorners(List<double>.from(_full)),
                  ),
                  if (_shot.detected != null && _shot.detected!.length == 8)
                    _EditorActionBtn(
                      icon: Mdi.restore,
                      label: 'Reset',
                      onTap: () => _setCorners(List<double>.from(_shot.detected!)),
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

class _CropQuadPainter extends CustomPainter {
  final List<double> corners;
  final int? activeHandle;

  const _CropQuadPainter({required this.corners, required this.activeHandle});

  @override
  void paint(Canvas canvas, Size size) {
    final quad = Path()
      ..moveTo(corners[0] * size.width, corners[1] * size.height)
      ..lineTo(corners[2] * size.width, corners[3] * size.height)
      ..lineTo(corners[4] * size.width, corners[5] * size.height)
      ..lineTo(corners[6] * size.width, corners[7] * size.height)
      ..close();

    final outer = Path()..addRect(Offset.zero & size);
    final mask = Path.combine(PathOperation.difference, outer, quad);
    canvas.drawPath(mask, Paint()..color = const Color(0x99000000));

    canvas.drawPath(
      quad,
      Paint()
        ..color = ScanUiColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < 4; i++) {
      final center = Offset(corners[i * 2] * size.width, corners[i * 2 + 1] * size.height);
      final active = activeHandle == i;
      canvas.drawCircle(
        center,
        active ? 15 : 11,
        Paint()..color = ScanUiColors.accent.withValues(alpha: 0.3),
      );
      canvas.drawCircle(
        center,
        active ? 10 : 8,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        center,
        active ? 6 : 5,
        Paint()..color = ScanUiColors.accent,
      );
    }
  }

  @override
  bool shouldRepaint(_CropQuadPainter old) =>
      old.activeHandle != activeHandle || old.corners != corners;
}

class _MagnifierLoupe extends StatelessWidget {
  final File file;
  final double normX;
  final double normY;
  final double boxW;
  final double boxH;
  final bool placeRight;

  const _MagnifierLoupe({
    required this.file,
    required this.normX,
    required this.normY,
    required this.boxW,
    required this.boxH,
    required this.placeRight,
  });

  @override
  Widget build(BuildContext context) {
    const size = 96.0;
    const zoom = 2.5;
    return Positioned(
      top: 8,
      left: placeRight ? null : 8,
      right: placeRight ? 8 : null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ScanUiColors.accent, width: 2.5),
          color: Colors.black,
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Transform.translate(
              offset: Offset(
                size / 2 - normX * boxW * zoom,
                size / 2 - normY * boxH * zoom,
              ),
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: boxW * zoom,
                maxWidth: boxW * zoom,
                minHeight: boxH * zoom,
                maxHeight: boxH * zoom,
                child: Image.file(
                  file,
                  width: boxW * zoom,
                  height: boxH * zoom,
                  fit: BoxFit.fill,
                ),
              ),
            ),
            Center(
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ScanUiColors.accent, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive drawing editor for Cleanup (brush / area / eyedropper / Auto paper color)
/// and Markup (pen / rectangle / ellipse).
class ScanDrawEditor extends StatefulWidget {
  final ScanShot shot;
  final bool cleanup;

  const ScanDrawEditor({super.key, required this.shot, required this.cleanup});

  @override
  State<ScanDrawEditor> createState() => _ScanDrawEditorState();
}

class _ScanDrawEditorState extends State<ScanDrawEditor> {
  static const _markupColors = [
    '#B91C1C',
    '#D92D20',
    '#1570EF',
    '#039855',
    '#EAAA08',
    '#111110',
    '#FFFFFF',
  ];

  late String _shape; // 'path' | 'fill' | 'rect' | 'ellipse'
  late double _width;
  late String _color;
  bool _pickingColor = false;
  late List<ScanStroke> _strokes;
  ScanStroke? _draft;

  File? _baseFile;
  img.Image? _decodedBase;
  bool _loadingBase = true;
  int _imgW = 1;
  int _imgH = 1;

  @override
  void initState() {
    super.initState();
    _strokes = List<ScanStroke>.from(widget.shot.strokes);
    _shape = 'path';
    _width = widget.cleanup ? 0.022 : 0.008;
    _color = widget.cleanup ? (widget.shot.bg ?? '#FFFFFF') : '#B91C1C';
    _prepareBase();
  }

  Future<void> _prepareBase() async {
    final s = widget.shot;
    _imgW = s.shownW;
    _imgH = s.shownH;
    final tmpDir = Directory(p.join(Directory.systemTemp.path, 'procsc_draw'))
      ..createSync(recursive: true);
    final base = File(p.join(tmpDir.path, 'base-${uid()}.jpg'));
    try {
      final native = await NativeAndroid.processScanImage(
        srcPath: s.src,
        destPath: base.path,
        corners: s.corners,
        rotation: s.rotation,
        filter: s.filter,
        brightness: s.brightness,
        contrast: s.contrast,
        strokes: const [],
        maxSize: 1600,
      );
      Uint8List bytes;
      if (native != null) {
        _imgW = native.width;
        _imgH = native.height;
        bytes = await base.readAsBytes();
      } else {
        final raw = await File(s.src).readAsBytes();
        final processed = processScanImageBytes(
          raw,
          corners: s.corners,
          rotation: s.rotation,
          filter: s.filter,
          brightness: s.brightness,
          contrast: s.contrast,
          strokes: const [],
          maxSize: 1600,
        );
        _imgW = processed.width;
        _imgH = processed.height;
        bytes = processed.jpegBytes;
        await base.writeAsBytes(bytes, flush: true);
      }
      _decodedBase = img.decodeImage(bytes);
      _baseFile = base;
    } catch (_) {
      final fallback = File(s.out ?? s.src);
      if (fallback.existsSync()) {
        _baseFile = fallback;
        _decodedBase = img.decodeImage(await fallback.readAsBytes());
      }
    } finally {
      if (mounted) setState(() => _loadingBase = false);
    }
  }

  @override
  void dispose() {
    final f = _baseFile;
    if (f != null && f.path.contains('procsc_draw') && f.existsSync()) {
      try {
        f.deleteSync();
      } catch (_) {}
    }
    super.dispose();
  }

  void _samplePixel(double nx, double ny) {
    final im = _decodedBase;
    if (im == null) return;
    final px = (nx * im.width).round().clamp(0, im.width - 1);
    final py = (ny * im.height).round().clamp(0, im.height - 1);
    final pixel = im.getPixel(px, py);
    final r = pixel.r.round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final g = pixel.g.round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final b = pixel.b.round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    setState(() {
      _color = '#${(r + g + b).toUpperCase()}';
      _pickingColor = false;
    });
  }

  Color _parseHex(String hex) {
    final clean = hex.replaceFirst('#', '');
    if (clean.length != 6) return Colors.white;
    return Color(int.tryParse('FF$clean', radix: 16) ?? 0xFFFFFFFF);
  }

  @override
  Widget build(BuildContext context) {
    final aspect = _imgH > 0 ? _imgW / _imgH : 0.75;
    final widths = widget.cleanup ? [0.010, 0.022, 0.045] : [0.004, 0.008, 0.016];
    final bgHex = widget.shot.bg ?? '#FFFFFF';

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
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Text(
                    widget.cleanup ? 'Cleanup' : 'Markup',
                    style: AppType.bold(Colors.white).copyWith(fontSize: 17),
                  ),
                  const Spacer(),
                  if (_strokes.isNotEmpty) ...[
                    IconButton(
                      icon: const MdiIcon(Mdi.undo, color: Colors.white),
                      onPressed: () => setState(() => _strokes.removeLast()),
                    ),
                    IconButton(
                      icon: const MdiIcon(Mdi.trashCanOutline, color: Colors.white),
                      onPressed: () => setState(() => _strokes.clear()),
                    ),
                  ],
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(_strokes),
                    icon: const MdiIcon(Mdi.check, color: ScanUiColors.accent),
                    label: Text('Done', style: AppType.bold(ScanUiColors.accent)),
                  ),
                ],
              ),
            ),
            if (_pickingColor)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Tap anywhere on the page to pick a color',
                  style: AppType.small(ScanUiColors.accent),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Center(
                  child: _loadingBase
                      ? const CircularProgressIndicator(color: ScanUiColors.accent)
                      : AspectRatio(
                          aspectRatio: aspect,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final w = constraints.maxWidth;
                              final h = constraints.maxHeight;
                              return GestureDetector(
                                onTapDown: _pickingColor
                                    ? (d) => _samplePixel(
                                          (d.localPosition.dx / w).clamp(0.0, 1.0),
                                          (d.localPosition.dy / h).clamp(0.0, 1.0),
                                        )
                                    : null,
                                onPanStart: _pickingColor
                                    ? null
                                    : (d) {
                                        final nx = (d.localPosition.dx / w).clamp(0.0, 1.0);
                                        final ny = (d.localPosition.dy / h).clamp(0.0, 1.0);
                                        setState(() {
                                          _draft = ScanStroke(
                                            shape: _shape,
                                            points: [nx, ny, nx, ny],
                                            width: _width,
                                            color: _color,
                                          );
                                        });
                                      },
                                onPanUpdate: _pickingColor
                                    ? null
                                    : (d) {
                                        final cur = _draft;
                                        if (cur == null) return;
                                        final nx = (d.localPosition.dx / w).clamp(0.0, 1.0);
                                        final ny = (d.localPosition.dy / h).clamp(0.0, 1.0);
                                        setState(() {
                                          if (cur.shape == 'path') {
                                            _draft = ScanStroke(
                                              shape: 'path',
                                              points: [...cur.points, nx, ny],
                                              width: cur.width,
                                              color: cur.color,
                                            );
                                          } else {
                                            _draft = ScanStroke(
                                              shape: cur.shape,
                                              points: [cur.points[0], cur.points[1], nx, ny],
                                              width: cur.width,
                                              color: cur.color,
                                            );
                                          }
                                        });
                                      },
                                onPanEnd: (_) {
                                  if (_draft != null) {
                                    setState(() {
                                      _strokes.add(_draft!);
                                      _draft = null;
                                    });
                                  }
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (_baseFile != null && _baseFile!.existsSync())
                                        Image.file(
                                          _baseFile!,
                                          fit: BoxFit.fill,
                                          gaplessPlayback: true,
                                        ),
                                      CustomPaint(
                                        painter: _StrokePainter(
                                          strokes: [
                                            ..._strokes,
                                            if (_draft != null) _draft!,
                                          ],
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
            ),
            Container(
              color: ScanUiColors.panel,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (widget.cleanup) ...[
                        _ModeChip(
                          icon: Mdi.brush,
                          label: 'Brush',
                          selected: _shape == 'path' && !_pickingColor,
                          onTap: () => setState(() {
                            _shape = 'path';
                            _pickingColor = false;
                          }),
                        ),
                        const SizedBox(width: 8),
                        _ModeChip(
                          icon: Mdi.rectangle,
                          label: 'Area',
                          selected: _shape == 'fill' && !_pickingColor,
                          onTap: () => setState(() {
                            _shape = 'fill';
                            _pickingColor = false;
                          }),
                        ),
                      ] else ...[
                        _ModeChip(
                          icon: Mdi.drawPen,
                          label: 'Pen',
                          selected: _shape == 'path',
                          onTap: () => setState(() => _shape = 'path'),
                        ),
                        const SizedBox(width: 8),
                        _ModeChip(
                          icon: Mdi.rectangleOutline,
                          label: 'Rect',
                          selected: _shape == 'rect',
                          onTap: () => setState(() => _shape = 'rect'),
                        ),
                        const SizedBox(width: 8),
                        _ModeChip(
                          icon: Mdi.ellipseOutline,
                          label: 'Ellipse',
                          selected: _shape == 'ellipse',
                          onTap: () => setState(() => _shape = 'ellipse'),
                        ),
                      ],
                      const Spacer(),
                      for (var i = 0; i < widths.length; i++)
                        GestureDetector(
                          onTap: () => setState(() => _width = widths[i]),
                          child: Container(
                            margin: const EdgeInsets.only(left: 8),
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: (_width - widths[i]).abs() < 0.002
                                  ? ScanUiColors.accentSoft
                                  : ScanUiColors.raised,
                              border: Border.all(
                                color: (_width - widths[i]).abs() < 0.002
                                    ? ScanUiColors.accent
                                    : Colors.transparent,
                              ),
                            ),
                            child: Container(
                              width: 5.0 + i * 4.5,
                              height: 5.0 + i * 4.5,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (widget.cleanup) ...[
                          _ColorPill(
                            color: _parseHex(bgHex),
                            label: 'Auto',
                            selected: _color.toUpperCase() == bgHex.toUpperCase(),
                            onTap: () => setState(() {
                              _color = bgHex;
                              _pickingColor = false;
                            }),
                          ),
                          const SizedBox(width: 8),
                          _ColorPill(
                            color: Colors.white,
                            label: 'White',
                            selected: _color.toUpperCase() == '#FFFFFF',
                            onTap: () => setState(() {
                              _color = '#FFFFFF';
                              _pickingColor = false;
                            }),
                          ),
                          const SizedBox(width: 8),
                          _ColorPill(
                            color: Colors.black,
                            label: 'Black',
                            selected: _color.toUpperCase() == '#000000',
                            onTap: () => setState(() {
                              _color = '#000000';
                              _pickingColor = false;
                            }),
                          ),
                          const SizedBox(width: 8),
                          _ModeChip(
                            icon: Mdi.eyedropper,
                            label: 'Pick',
                            selected: _pickingColor,
                            onTap: () => setState(() => _pickingColor = !_pickingColor),
                          ),
                        ] else
                          for (final hex in _markupColors) ...[
                            GestureDetector(
                              onTap: () => setState(() => _color = hex),
                              child: Container(
                                margin: const EdgeInsets.only(right: 10),
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: _parseHex(hex),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _color.toUpperCase() == hex
                                        ? ScanUiColors.accent
                                        : Colors.white30,
                                    width: _color.toUpperCase() == hex ? 3 : 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                      ],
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

class _StrokePainter extends CustomPainter {
  final List<ScanStroke> strokes;
  const _StrokePainter({required this.strokes});

  Color _color(String hex) {
    final c = hex.replaceFirst('#', '');
    return Color(int.tryParse('FF$c', radix: 16) ?? 0xFF000000);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shortSide = math.min(size.width, size.height);
    for (final s in strokes) {
      if (s.points.length < 4) continue;
      final paint = Paint()
        ..color = _color(s.color)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = (s.width * shortSide).clamp(2.0, 80.0);

      if (s.shape == 'path') {
        paint.style = PaintingStyle.stroke;
        final path = Path()
          ..moveTo(s.points[0] * size.width, s.points[1] * size.height);
        for (var i = 2; i + 1 < s.points.length; i += 2) {
          path.lineTo(s.points[i] * size.width, s.points[i + 1] * size.height);
        }
        canvas.drawPath(path, paint);
      } else {
        final rect = Rect.fromPoints(
          Offset(s.points[0] * size.width, s.points[1] * size.height),
          Offset(s.points[2] * size.width, s.points[3] * size.height),
        );
        if (s.shape == 'fill') {
          paint.style = PaintingStyle.fill;
          canvas.drawRect(rect, paint);
        } else if (s.shape == 'rect') {
          paint.style = PaintingStyle.stroke;
          canvas.drawRect(rect, paint);
        } else if (s.shape == 'ellipse') {
          paint.style = PaintingStyle.stroke;
          canvas.drawOval(rect, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_StrokePainter old) => true;
}

/// Modal reorder sheet allowing drag-and-drop page reordering.
class ScanReorderSheet extends StatefulWidget {
  final List<ScanPage> pages;
  const ScanReorderSheet({super.key, required this.pages});

  @override
  State<ScanReorderSheet> createState() => _ScanReorderSheetState();
}

class _ScanReorderSheetState extends State<ScanReorderSheet> {
  late List<ScanPage> _ordered;

  @override
  void initState() {
    super.initState();
    _ordered = List<ScanPage>.from(widget.pages);
  }

  @override
  Widget build(BuildContext context) {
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
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Text(
                    'Reorder (${_ordered.length} pages)',
                    style: AppType.bold(Colors.white).copyWith(fontSize: 17),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(_ordered),
                    icon: const MdiIcon(Mdi.check, color: ScanUiColors.accent),
                    label: Text('Done', style: AppType.bold(ScanUiColors.accent)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: _ordered.length,
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final item = _ordered.removeAt(oldIndex);
                    _ordered.insert(newIndex, item);
                  });
                },
                itemBuilder: (ctx, i) {
                  final p = _ordered[i];
                  final s = p.shots.first;
                  final f = File(s.out ?? s.src);
                  return Container(
                    key: ValueKey(p.id),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: ScanUiColors.panel,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ScanUiColors.line),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 44,
                          height: 56,
                          child: f.existsSync()
                              ? Image.file(f, fit: BoxFit.cover)
                              : const SizedBox.shrink(),
                        ),
                      ),
                      title: Text('Page ${i + 1}', style: AppType.bold(Colors.white)),
                      subtitle: Text(
                        scanKindLabels[p.kind] ?? p.kind,
                        style: AppType.small(ScanUiColors.dim),
                      ),
                      trailing: const MdiIcon(Mdi.drag, color: ScanUiColors.dim),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorActionBtn extends StatelessWidget {
  final int icon;
  final String label;
  final VoidCallback? onTap;
  const _EditorActionBtn({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return TapBounce(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(icon, color: onTap == null ? ScanUiColors.dim : Colors.white),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppType.small(onTap == null ? ScanUiColors.dim : Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final int icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ModeChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? ScanUiColors.accentSoft : ScanUiColors.raised,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? ScanUiColors.accent : Colors.transparent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(icon, size: 16, color: selected ? ScanUiColors.accent : Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppType.label(selected ? ScanUiColors.accent : Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorPill extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ColorPill({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? ScanUiColors.accentSoft : ScanUiColors.raised,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? ScanUiColors.accent : ScanUiColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white54),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppType.label(selected ? ScanUiColors.accent : Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
