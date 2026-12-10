import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';

/// Pure-Dart CSC PVC & Multi-ID Print Studio + WhatsApp Document Cleanup engine.

const double cr80WidthMm = 85.60;
const double cr80HeightMm = 53.98;
const double _ptPerMm = 72.0 / 25.4;

enum PvcCardPreset { aadhaar, pan, voter, ayushman, dl, whatsappDoc }

enum PvcSheetPaper { a4, photo4x6 }

enum PvcCutMarks { none, hairlineBorder, cornerTicks }

enum PvcToneFilter { original, crispColor, cleanDocBW }

String pvcPresetLabel(PvcCardPreset p) => switch (p) {
      PvcCardPreset.aadhaar => 'Aadhaar',
      PvcCardPreset.pan => 'PAN Card',
      PvcCardPreset.voter => 'Voter ID',
      PvcCardPreset.ayushman => 'Ayushman',
      PvcCardPreset.dl => 'Driving Lic.',
      PvcCardPreset.whatsappDoc => 'WA Doc',
    };

class PvcCardFace {
  final Uint8List sourceBytes;
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;
  final int rotateTurns;
  final bool mirrorH;
  final PvcToneFilter filter;
  final double brightness; // -0.35 .. 0.35

  const PvcCardFace({
    required this.sourceBytes,
    this.cropLeft = 0.0,
    this.cropTop = 0.0,
    this.cropRight = 1.0,
    this.cropBottom = 1.0,
    this.rotateTurns = 0,
    this.mirrorH = false,
    this.filter = PvcToneFilter.crispColor,
    this.brightness = 0.05,
  });

  bool get isCropIdentity =>
      cropLeft <= 0.001 &&
      cropTop <= 0.001 &&
      cropRight >= 0.999 &&
      cropBottom >= 0.999;

  PvcCardFace copyWith({
    Uint8List? sourceBytes,
    double? cropLeft,
    double? cropTop,
    double? cropRight,
    double? cropBottom,
    int? rotateTurns,
    bool? mirrorH,
    PvcToneFilter? filter,
    double? brightness,
  }) =>
      PvcCardFace(
        sourceBytes: sourceBytes ?? this.sourceBytes,
        cropLeft: cropLeft ?? this.cropLeft,
        cropTop: cropTop ?? this.cropTop,
        cropRight: cropRight ?? this.cropRight,
        cropBottom: cropBottom ?? this.cropBottom,
        rotateTurns: rotateTurns ?? this.rotateTurns,
        mirrorH: mirrorH ?? this.mirrorH,
        filter: filter ?? this.filter,
        brightness: brightness ?? this.brightness,
      );
}

class PvcCardPair {
  final String id;
  final PvcCardPreset preset;
  final String label;
  final PvcCardFace? front;
  final PvcCardFace? back;
  final double cardWidthMm;
  final double cardHeightMm;
  final int copies;

  const PvcCardPair({
    required this.id,
    this.preset = PvcCardPreset.aadhaar,
    this.label = 'ID Card',
    this.front,
    this.back,
    this.cardWidthMm = cr80WidthMm,
    this.cardHeightMm = cr80HeightMm,
    this.copies = 1,
  });

  PvcCardPair copyWith({
    PvcCardPreset? preset,
    String? label,
    PvcCardFace? front,
    bool clearFront = false,
    PvcCardFace? back,
    bool clearBack = false,
    double? cardWidthMm,
    double? cardHeightMm,
    int? copies,
  }) =>
      PvcCardPair(
        id: id,
        preset: preset ?? this.preset,
        label: label ?? this.label,
        front: clearFront ? null : (front ?? this.front),
        back: clearBack ? null : (back ?? this.back),
        cardWidthMm: cardWidthMm ?? this.cardWidthMm,
        cardHeightMm: cardHeightMm ?? this.cardHeightMm,
        copies: copies ?? this.copies,
      );
}

class PvcSheetOptions {
  final PvcSheetPaper paper;
  final double marginMm;
  final double gapMm;
  final PvcCutMarks cutMarks;
  final bool mirrorAll;
  final bool whatsappFullPageMode;

  const PvcSheetOptions({
    this.paper = PvcSheetPaper.a4,
    this.marginMm = 8.0,
    this.gapMm = 5.0,
    this.cutMarks = PvcCutMarks.hairlineBorder,
    this.mirrorAll = false,
    this.whatsappFullPageMode = false,
  });

  (double wMm, double hMm) get paperSizeMm => switch (paper) {
        PvcSheetPaper.a4 => (210.0, 297.0),
        PvcSheetPaper.photo4x6 => (101.6, 152.4),
      };

  PvcSheetOptions copyWith({
    PvcSheetPaper? paper,
    double? marginMm,
    double? gapMm,
    PvcCutMarks? cutMarks,
    bool? mirrorAll,
    bool? whatsappFullPageMode,
  }) =>
      PvcSheetOptions(
        paper: paper ?? this.paper,
        marginMm: marginMm ?? this.marginMm,
        gapMm: gapMm ?? this.gapMm,
        cutMarks: cutMarks ?? this.cutMarks,
        mirrorAll: mirrorAll ?? this.mirrorAll,
        whatsappFullPageMode: whatsappFullPageMode ?? this.whatsappFullPageMode,
      );
}

class PvcPlacedItem {
  final int pageIndex;
  final double xMm;
  final double yMm;
  final double wMm;
  final double hMm;
  final PvcCardFace face;
  final String tag;

  const PvcPlacedItem({
    required this.pageIndex,
    required this.xMm,
    required this.yMm,
    required this.wMm,
    required this.hMm,
    required this.face,
    required this.tag,
  });
}

/// Processes a single cropped card face or WhatsApp document photo cleanly.
img.Image renderPvcCardFaceImage(
  PvcCardFace face, {
  int targetWidthPx = 1011,
  int targetHeightPx = 638,
  bool stretchFill = true,
  bool forceMirror = false,
}) {
  final decoded = img.decodeImage(face.sourceBytes);
  if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
    failUser('Could not decode card image. Use a clear PNG, JPG, or PDF page.');
  }

  var working = img.bakeOrientation(decoded);
  final turns = ((face.rotateTurns % 4) + 4) % 4;
  if (turns != 0) {
    working = img.copyRotate(working, angle: turns * 90);
  }

  if (working.width >= 2 && working.height >= 2 && !face.isCropIdentity) {
    final l = face.cropLeft.clamp(0.0, 0.94).toDouble();
    final t = face.cropTop.clamp(0.0, 0.94).toDouble();
    final r = face.cropRight.clamp(l + 0.05, 1.0).toDouble();
    final b = face.cropBottom.clamp(t + 0.05, 1.0).toDouble();
    final maxX = math.max(0, working.width - 2);
    final maxY = math.max(0, working.height - 2);
    final x0 = (l * working.width).round().clamp(0, maxX).toInt();
    final y0 = (t * working.height).round().clamp(0, maxY).toInt();
    final cw = math.max(2, ((r - l) * working.width).round()).clamp(1, working.width - x0).toInt();
    final ch = math.max(2, ((b - t) * working.height).round()).clamp(1, working.height - y0).toInt();
    working = img.copyCrop(working, x: x0, y: y0, width: cw, height: ch);
  }

  if (stretchFill) {
    working = img.copyResize(
      working,
      width: math.max(64, targetWidthPx),
      height: math.max(64, targetHeightPx),
      interpolation: img.Interpolation.cubic,
    );
  } else {
    // Fit proportionally onto crisp white canvas (WhatsApp A4 photo/doc print mode)
    final outW = math.max(64, targetWidthPx);
    final outH = math.max(64, targetHeightPx);
    final scale = math.min(outW / working.width, outH / working.height);
    final rw = math.max(16, (working.width * scale).round());
    final rh = math.max(16, (working.height * scale).round());
    final scaled = img.copyResize(
      working,
      width: rw,
      height: rh,
      interpolation: img.Interpolation.cubic,
    );
    final canvas = img.Image(width: outW, height: outH);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    final ox = (outW - rw) ~/ 2;
    final oy = (outH - rh) ~/ 2;
    img.compositeImage(canvas, scaled, dstX: ox, dstY: oy);
    working = canvas;
  }

  // Tone / Shadow Cleanup for dark WhatsApp or camera captures
  if (face.filter != PvcToneFilter.original || face.brightness.abs() > 0.01) {
    final lums = <int>[];
    if (face.filter == PvcToneFilter.cleanDocBW || face.filter == PvcToneFilter.crispColor) {
      final sx = math.max(1, working.width ~/ 24);
      final sy = math.max(1, working.height ~/ 18);
      for (var y = 0; y < working.height; y += sy) {
        for (var x = 0; x < working.width; x += sx) {
          final p = working.getPixel(x, y);
          lums.add((p.r.toInt() * 30 + p.g.toInt() * 59 + p.b.toInt() * 11) ~/ 100);
        }
      }
      lums.sort();
    }
    final paperLum = lums.isEmpty ? 215 : lums[(lums.length * 80) ~/ 100];
    final lift = (face.brightness * 255).round();
    final whitePt = math.max(150, paperLum - 12);

    for (var y = 0; y < working.height; y++) {
      for (var x = 0; x < working.width; x++) {
        final p = working.getPixel(x, y);
        final r0 = p.r.toInt();
        final g0 = p.g.toInt();
        final b0 = p.b.toInt();

        if (face.filter == PvcToneFilter.cleanDocBW) {
          final lum = ((r0 * 30 + g0 * 59 + b0 * 11) ~/ 100) + lift;
          int v;
          if (lum >= whitePt - 10) {
            v = 255;
          } else {
            final scaled = ((lum - 30) * 255) ~/ math.max(60, whitePt - 40);
            v = scaled.clamp(0, 255).toInt();
          }
          p.setRgba(v, v, v, 255);
        } else {
          // Crisp Color: brighten highlights toward white paper + light contrast boost
          final contrast = face.filter == PvcToneFilter.crispColor ? 1.08 : 1.0;
          int adjust(int ch) {
            final c = ((ch - 128) * contrast + 128 + lift).round();
            if (face.filter == PvcToneFilter.crispColor && c > whitePt) {
              return math.min(255, c + (255 - c) ~/ 2);
            }
            return c.clamp(0, 255).toInt();
          }

          p.setRgba(adjust(r0), adjust(g0), adjust(b0), 255);
        }
      }
    }
  }

  if (face.mirrorH || forceMirror) {
    working = img.flipHorizontal(working);
  }
  return working;
}

/// Computes exact mm positions across one or more sheets without overlap.
List<PvcPlacedItem> computePvcSheetLayout(
  List<PvcCardPair> pairs,
  PvcSheetOptions opts,
) {
  final (paperW, paperH) = opts.paperSizeMm;
  final margin = opts.marginMm.clamp(2.0, 25.0).toDouble();
  final gap = opts.gapMm.clamp(1.0, 20.0).toDouble();
  final usableW = paperW - margin * 2;
  final usableH = paperH - margin * 2;

  final out = <PvcPlacedItem>[];

  if (opts.whatsappFullPageMode) {
    var page = 0;
    for (final pair in pairs) {
      final count = pair.copies.clamp(1, 5).toInt();
      for (var c = 0; c < count; c++) {
        if (pair.front != null) {
          out.add(
            PvcPlacedItem(
              pageIndex: page++,
              xMm: margin,
              yMm: margin,
              wMm: usableW,
              hMm: usableH,
              face: pair.front!,
              tag: pair.label,
            ),
          );
        }
        if (pair.back != null) {
          out.add(
            PvcPlacedItem(
              pageIndex: page++,
              xMm: margin,
              yMm: margin,
              wMm: usableW,
              hMm: usableH,
              face: pair.back!,
              tag: '${pair.label} (Back)',
            ),
          );
        }
      }
    }
    return out;
  }

  // Row-wise grid packer keeping Front + Back pairs aligned when side-by-side fits
  var page = 0;
  var curX = margin;
  var curY = margin;
  var rowMaxH = 0.0;

  void placeOne(double wMm, double hMm, PvcCardFace face, String tag) {
    final cw = math.min(wMm, usableW);
    final ch = math.min(hMm, usableH);
    if (curX + cw > paperW - margin + 0.1) {
      curX = margin;
      curY += rowMaxH + gap;
      rowMaxH = 0.0;
    }
    if (curY + ch > paperH - margin + 0.1) {
      page++;
      curX = margin;
      curY = margin;
      rowMaxH = 0.0;
    }
    out.add(
      PvcPlacedItem(
        pageIndex: page,
        xMm: curX,
        yMm: curY,
        wMm: cw,
        hMm: ch,
        face: face,
        tag: tag,
      ),
    );
    curX += cw + gap;
    if (ch > rowMaxH) rowMaxH = ch;
  }

  for (final pair in pairs) {
    final count = pair.copies.clamp(1, 10).toInt();
    for (var c = 0; c < count; c++) {
      // If a Front+Back pair wouldn't stay on the same row and starts mid-row, wrap nicely on A4
      if (pair.front != null && pair.back != null) {
        final pairW = pair.cardWidthMm * 2 + gap;
        if (pairW <= usableW && curX > margin + 0.5 && curX + pairW > paperW - margin + 0.1) {
          curX = margin;
          curY += rowMaxH + gap;
          rowMaxH = 0.0;
        }
      }
      if (pair.front != null) {
        placeOne(pair.cardWidthMm, pair.cardHeightMm, pair.front!, '${pair.label} Front');
      }
      if (pair.back != null) {
        placeOne(pair.cardWidthMm, pair.cardHeightMm, pair.back!, '${pair.label} Back');
      }
    }
  }
  return out;
}

/// Builds a print-ready exact-mm A4 or 4×6 vector+300DPI PDF sheet offline.
Future<Uint8List> buildPvcPrintSheetPdfBytes(
  List<PvcCardPair> pairs,
  PvcSheetOptions opts,
) async {
  final placed = computePvcSheetLayout(pairs, opts);
  if (placed.isEmpty) {
    failUser('Add at least one Front or Back card photo first.');
  }

  final (paperW, paperH) = opts.paperSizeMm;
  final pageFmt = PdfPageFormat(paperW * _ptPerMm, paperH * _ptPerMm);
  final maxPage = placed.fold<int>(0, (m, e) => math.max(m, e.pageIndex));

  // Pre-render each unique PvcCardFace once for speed
  final cache = <PvcCardFace, pw.MemoryImage>{};
  for (final item in placed) {
    if (cache.containsKey(item.face)) continue;
    final pxW = opts.whatsappFullPageMode
        ? 1654
        : math.max(300, (item.wMm * 300.0 / 25.4).round());
    final pxH = opts.whatsappFullPageMode
        ? 2339
        : math.max(200, (item.hMm * 300.0 / 25.4).round());
    final rendered = renderPvcCardFaceImage(
      item.face,
      targetWidthPx: pxW,
      targetHeightPx: pxH,
      stretchFill: !opts.whatsappFullPageMode,
      forceMirror: opts.mirrorAll,
    );
    cache[item.face] = pw.MemoryImage(
      Uint8List.fromList(img.encodeJpg(rendered, quality: 94)),
    );
  }

  final doc = pw.Document();
  for (var pIdx = 0; pIdx <= maxPage; pIdx++) {
    final pageItems = placed.where((e) => e.pageIndex == pIdx).toList();
    doc.addPage(
      pw.Page(
        pageFormat: pageFmt,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(
          children: [
            for (final it in pageItems)
              pw.Positioned(
                left: it.xMm * _ptPerMm,
                top: it.yMm * _ptPerMm,
                child: pw.Container(
                  width: it.wMm * _ptPerMm,
                  height: it.hMm * _ptPerMm,
                  decoration: opts.cutMarks == PvcCutMarks.hairlineBorder
                      ? pw.BoxDecoration(
                          border: pw.Border.all(
                            color: PdfColors.grey600,
                            width: 0.6,
                          ),
                        )
                      : null,
                  child: pw.Stack(
                    children: [
                      pw.Positioned.fill(
                        child: pw.Image(
                          cache[it.face]!,
                          fit: pw.BoxFit.fill,
                        ),
                      ),
                      if (opts.cutMarks == PvcCutMarks.cornerTicks)
                        pw.Positioned.fill(
                          child: pw.CustomPaint(
                            painter: (canvas, size) {
                              const t = 7.0;
                              canvas
                                ..setStrokeColor(PdfColors.grey700)
                                ..setLineWidth(0.7)
                                ..moveTo(0, t)
                                ..lineTo(0, 0)
                                ..lineTo(t, 0)
                                ..moveTo(size.x - t, 0)
                                ..lineTo(size.x, 0)
                                ..lineTo(size.x, t)
                                ..moveTo(0, size.y - t)
                                ..lineTo(0, size.y)
                                ..lineTo(t, size.y)
                                ..moveTo(size.x - t, size.y)
                                ..lineTo(size.x, size.y)
                                ..lineTo(size.x, size.y - t)
                                ..strokePath();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
  return Uint8List.fromList(await doc.save());
}

/// Builds 300-DPI PNG/JPG sheet image bytes for direct mobile/photo-lab printing.
Future<List<Uint8List>> buildPvcPrintSheetJpegs(
  List<PvcCardPair> pairs,
  PvcSheetOptions opts,
) async {
  final placed = computePvcSheetLayout(pairs, opts);
  if (placed.isEmpty) {
    failUser('Add at least one Front or Back card photo first.');
  }

  final (paperW, paperH) = opts.paperSizeMm;
  const dpi = 240.0; // crisp high-DPI while staying light on mobile RAM
  final sheetW = (paperW * dpi / 25.4).round();
  final sheetH = (paperH * dpi / 25.4).round();
  final maxPage = placed.fold<int>(0, (m, e) => math.max(m, e.pageIndex));

  final pages = <Uint8List>[];
  final renderedCache = <PvcCardFace, img.Image>{};

  for (var pIdx = 0; pIdx <= maxPage; pIdx++) {
    final sheet = img.Image(width: sheetW, height: sheetH);
    img.fill(sheet, color: img.ColorRgb8(255, 255, 255));
    for (final it in placed.where((e) => e.pageIndex == pIdx)) {
      final wPx = math.max(32, (it.wMm * dpi / 25.4).round());
      final hPx = math.max(32, (it.hMm * dpi / 25.4).round());
      final xPx = (it.xMm * dpi / 25.4).round();
      final yPx = (it.yMm * dpi / 25.4).round();

      final cardImg = renderedCache.putIfAbsent(
        it.face,
        () => renderPvcCardFaceImage(
          it.face,
          targetWidthPx: wPx,
          targetHeightPx: hPx,
          stretchFill: !opts.whatsappFullPageMode,
          forceMirror: opts.mirrorAll,
        ),
      );
      img.compositeImage(sheet, cardImg, dstX: xPx, dstY: yPx);
      if (opts.cutMarks != PvcCutMarks.none) {
        img.drawRect(
          sheet,
          x1: xPx,
          y1: yPx,
          x2: math.min(sheetW - 1, xPx + wPx - 1),
          y2: math.min(sheetH - 1, yPx + hPx - 1),
          color: img.ColorRgb8(150, 150, 150),
        );
      }
    }
    pages.add(Uint8List.fromList(img.encodeJpg(sheet, quality: 94)));
  }
  return pages;
}
