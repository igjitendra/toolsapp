import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'geometry.dart';
import 'models.dart';

const double _mmToPt = 72.0 / 25.4;
const double _mmToPx300 = 300.0 / 25.4; // ~11.811 px per mm at 300 DPI

class PassportPreset {
  final String id;
  final String label;
  final String subtitle;
  final double widthMm;
  final double heightMm;

  const PassportPreset({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.widthMm,
    required this.heightMm,
  });
}

const List<PassportPreset> passportPresets = [
  PassportPreset(
    id: 'india_35x45',
    label: '35×45 mm',
    subtitle: 'India / UK / EU',
    widthMm: 35,
    heightMm: 45,
  ),
  PassportPreset(
    id: 'us_2x2',
    label: '2×2 in',
    subtitle: 'US / OCI / PAN',
    widthMm: 51,
    heightMm: 51,
  ),
  PassportPreset(
    id: 'stamp_20x25',
    label: '20×25 mm',
    subtitle: 'Stamp size',
    widthMm: 20,
    heightMm: 25,
  ),
  PassportPreset(
    id: 'mini_25x30',
    label: '25×30 mm',
    subtitle: 'Mini ID',
    widthMm: 25,
    heightMm: 30,
  ),
  PassportPreset(
    id: 'custom',
    label: 'Custom',
    subtitle: 'Any mm size',
    widthMm: 35,
    heightMm: 45,
  ),
];

class PrintPaper {
  final String id;
  final String label;
  final double widthMm;
  final double heightMm;

  const PrintPaper(this.id, this.label, this.widthMm, this.heightMm);
}

const List<PrintPaper> printPapers = [
  PrintPaper('4x6', '4×6 in', 101.6, 152.4),
  PrintPaper('5x7', '5×7 in', 127.0, 177.8),
  PrintPaper('a4', 'A4', 210.0, 297.0),
  PrintPaper('a5', 'A5', 148.5, 210.0),
  PrintPaper('letter', 'Letter', 215.9, 279.4),
];

class BgBrushStroke {
  final bool erase; // true = erase to BG color, false = restore original pixel
  final double radius; // normalized to photo width (0.01..0.2)
  final List<double> points; // [x0, y0, x1, y1, ...] in 0..1 cropped frame

  const BgBrushStroke({
    required this.erase,
    required this.radius,
    required this.points,
  });
}

class PassportEditOptions {
  final double widthMm;
  final double heightMm;
  final double zoom; // >= 1.0
  final double panX; // -1..1
  final double panY; // -1..1
  final double straightenDeg; // -15..15
  final int rotateTurns; // 0..3
  final bool flipH;

  final String? bgColorHex; // null keeps original background
  final bool autoBgClean; // border color-key removal before manual strokes
  final double bgTolerance; // 0.05..0.55
  final List<BgBrushStroke> bgStrokes;

  final bool autoEnhance;
  final double brightness; // -1..1
  final double contrast; // -1..1
  final double warmth; // -1..1
  final double saturation; // -1..1
  final double sharpness; // 0..1
  final double shadowLift; // 0..1
  final bool grayscale;

  final bool showNameDate;
  final String personName;
  final String photoDate;

  final double borderMm; // 0, 0.4, 0.8
  final String borderColorHex;

  const PassportEditOptions({
    this.widthMm = 35,
    this.heightMm = 45,
    this.zoom = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
    this.straightenDeg = 0.0,
    this.rotateTurns = 0,
    this.flipH = false,
    this.bgColorHex,
    this.autoBgClean = false,
    this.bgTolerance = 0.22,
    this.bgStrokes = const [],
    this.autoEnhance = false,
    this.brightness = 0.0,
    this.contrast = 0.0,
    this.warmth = 0.0,
    this.saturation = 0.0,
    this.sharpness = 0.0,
    this.shadowLift = 0.0,
    this.grayscale = false,
    this.showNameDate = false,
    this.personName = '',
    this.photoDate = '',
    this.borderMm = 0.4,
    this.borderColorHex = '#CBD5E1',
  });

  PassportEditOptions copyWith({
    double? widthMm,
    double? heightMm,
    double? zoom,
    double? panX,
    double? panY,
    double? straightenDeg,
    int? rotateTurns,
    bool? flipH,
    String? bgColorHex,
    bool clearBgColor = false,
    bool? autoBgClean,
    double? bgTolerance,
    List<BgBrushStroke>? bgStrokes,
    bool? autoEnhance,
    double? brightness,
    double? contrast,
    double? warmth,
    double? saturation,
    double? sharpness,
    double? shadowLift,
    bool? grayscale,
    bool? showNameDate,
    String? personName,
    String? photoDate,
    double? borderMm,
    String? borderColorHex,
  }) =>
      PassportEditOptions(
        widthMm: widthMm ?? this.widthMm,
        heightMm: heightMm ?? this.heightMm,
        zoom: zoom ?? this.zoom,
        panX: panX ?? this.panX,
        panY: panY ?? this.panY,
        straightenDeg: straightenDeg ?? this.straightenDeg,
        rotateTurns: rotateTurns ?? this.rotateTurns,
        flipH: flipH ?? this.flipH,
        bgColorHex: clearBgColor ? null : (bgColorHex ?? this.bgColorHex),
        autoBgClean: autoBgClean ?? this.autoBgClean,
        bgTolerance: bgTolerance ?? this.bgTolerance,
        bgStrokes: bgStrokes ?? this.bgStrokes,
        autoEnhance: autoEnhance ?? this.autoEnhance,
        brightness: brightness ?? this.brightness,
        contrast: contrast ?? this.contrast,
        warmth: warmth ?? this.warmth,
        saturation: saturation ?? this.saturation,
        sharpness: sharpness ?? this.sharpness,
        shadowLift: shadowLift ?? this.shadowLift,
        grayscale: grayscale ?? this.grayscale,
        showNameDate: showNameDate ?? this.showNameDate,
        personName: personName ?? this.personName,
        photoDate: photoDate ?? this.photoDate,
        borderMm: borderMm ?? this.borderMm,
        borderColorHex: borderColorHex ?? this.borderColorHex,
      );
}

(int, int, int) _parseHexRgb(String hex) {
  final clean = hex.replaceFirst('#', '');
  final v = int.tryParse(clean, radix: 16) ?? 0xFFFFFF;
  return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
}

/// Crops, straightens, applies manual/auto background replacement & brush mask,
/// color/light enhancements, Name+DOP strip, and border.
img.Image renderPassportPhotoImage(
  Uint8List sourceBytes,
  PassportEditOptions opts, {
  int? targetWidthPx,
}) {
  var src = img.decodeImage(sourceBytes);
  if (src == null) failUser('Could not read the selected photo.');

  // Apply EXIF orientation if present.
  src = img.bakeOrientation(src);

  final turns = ((opts.rotateTurns % 4) + 4) % 4;
  if (turns != 0) src = img.copyRotate(src, angle: turns * 90);
  if (opts.flipH) src = img.flipHorizontal(src);

  final outW = targetWidthPx ??
      math.max(120, (opts.widthMm.clamp(10, 150) * _mmToPx300).round());
  final outH = math.max(
    120,
    (outW * opts.heightMm.clamp(10, 180) / opts.widthMm.clamp(10, 150)).round(),
  );

  // Straighten before sampling the target crop window.
  if (opts.straightenDeg.abs() > 0.05) {
    src = img.copyRotate(src, angle: opts.straightenDeg);
  }

  // Compute aspect-fitted crop rectangle with pan/zoom.
  final targetAspect = outW / outH;
  final srcAspect = src.width / math.max(1, src.height);
  double baseCropW;
  double baseCropH;
  if (srcAspect > targetAspect) {
    baseCropH = src.height.toDouble();
    baseCropW = baseCropH * targetAspect;
  } else {
    baseCropW = src.width.toDouble();
    baseCropH = baseCropW / targetAspect;
  }

  final z = opts.zoom.clamp(1.0, 5.0);
  final cropW = baseCropW / z;
  final cropH = baseCropH / z;
  final maxPanX = math.max(0.0, (src.width - cropW) / 2);
  final maxPanY = math.max(0.0, (src.height - cropH) / 2);
  final cx = src.width / 2 - opts.panX.clamp(-1.0, 1.0) * maxPanX;
  final cy = src.height / 2 - opts.panY.clamp(-1.0, 1.0) * maxPanY;
  final x0 = (cx - cropW / 2).round().clamp(0, math.max<int>(0, src.width - 1)).toInt();
  final y0 = (cy - cropH / 2).round().clamp(0, math.max<int>(0, src.height - 1)).toInt();
  final cw = cropW.round().clamp(1, math.max<int>(1, src.width - x0)).toInt();
  final ch = cropH.round().clamp(1, math.max<int>(1, src.height - y0)).toInt();

  final cropped = img.copyCrop(src, x: x0, y: y0, width: cw, height: ch);
  var out = img.copyResize(
    cropped,
    width: outW,
    height: outH,
    interpolation: img.Interpolation.cubic,
  );

  // Build foreground alpha mask (255 = foreground photo, 0 = replaced background).
  if (opts.bgColorHex != null || opts.autoBgClean || opts.bgStrokes.isNotEmpty) {
    final mask = Uint8List(outW * outH)..fillRange(0, outW * outH, 255);
    if (opts.autoBgClean) {
      _applyBorderFloodMask(out, mask, opts.bgTolerance);
    }
    for (final st in opts.bgStrokes) {
      _paintMaskStroke(mask, outW, outH, st);
    }
    final (br, bg, bb) = _parseHexRgb(opts.bgColorHex ?? '#FFFFFF');
    for (var y = 0; y < outH; y++) {
      for (var x = 0; x < outW; x++) {
        final m = mask[y * outW + x];
        if (m == 255) continue;
        final p = out.getPixel(x, y);
        if (m == 0) {
          p.r = br;
          p.g = bg;
          p.b = bb;
        } else {
          final a = m / 255.0;
          p.r = (p.r * a + br * (1 - a)).round().clamp(0, 255);
          p.g = (p.g * a + bg * (1 - a)).round().clamp(0, 255);
          p.b = (p.b * a + bb * (1 - a)).round().clamp(0, 255);
        }
      }
    }
  }

  // Enhancements.
  if (opts.autoEnhance) {
    out = img.normalize(out, min: 8, max: 248);
    out = img.adjustColor(out, contrast: 1.08, saturation: 1.06, brightness: 1.03);
  }
  if (opts.brightness != 0 ||
      opts.contrast != 0 ||
      opts.warmth != 0 ||
      opts.saturation != 0 ||
      opts.shadowLift != 0) {
    final cAlpha = 1.0 + opts.contrast * 0.75;
    final bOffset = opts.brightness * 75.0;
    final wShift = opts.warmth * 26.0;
    final sat = 1.0 + opts.saturation * 0.85;
    final gamma = 1.0 - opts.shadowLift * 0.35;

    for (final p in out) {
      var r = p.r.toDouble();
      var g = p.g.toDouble();
      var b = p.b.toDouble();

      if (opts.shadowLift > 0) {
        r = 255.0 * math.pow((r / 255.0).clamp(0.0, 1.0), gamma);
        g = 255.0 * math.pow((g / 255.0).clamp(0.0, 1.0), gamma);
        b = 255.0 * math.pow((b / 255.0).clamp(0.0, 1.0), gamma);
      }

      r = (r - 128.0) * cAlpha + 128.0 + bOffset + wShift;
      g = (g - 128.0) * cAlpha + 128.0 + bOffset;
      b = (b - 128.0) * cAlpha + 128.0 + bOffset - wShift;

      if (opts.saturation != 0) {
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        r = lum + (r - lum) * sat;
        g = lum + (g - lum) * sat;
        b = lum + (b - lum) * sat;
      }

      p.r = r.round().clamp(0, 255);
      p.g = g.round().clamp(0, 255);
      p.b = b.round().clamp(0, 255);
    }
  }

  if (opts.sharpness > 0.01) {
    out = _sharpen(out, opts.sharpness);
  }
  if (opts.grayscale) {
    out = img.grayscale(out);
  }

  // Name & Date of Photo (DOP) strip at bottom.
  if (opts.showNameDate &&
      (opts.personName.trim().isNotEmpty || opts.photoDate.trim().isNotEmpty)) {
    final stripH = math.max(24, (outH * 0.145).round());
    img.fillRect(
      out,
      x1: 0,
      y1: outH - stripH,
      x2: outW - 1,
      y2: outH - 1,
      color: img.ColorRgb8(255, 255, 255),
    );
    img.drawLine(
      out,
      x1: 0,
      y1: outH - stripH,
      x2: outW - 1,
      y2: outH - stripH,
      color: img.ColorRgb8(200, 200, 200),
      thickness: 1,
    );

    final name = winAnsi(opts.personName.trim().toUpperCase());
    final date = winAnsi(opts.photoDate.trim());
    final font = outW >= 340 ? img.arial24 : img.arial14;
    final lineH = outW >= 340 ? 24 : 14;

    if (name.isNotEmpty && date.isNotEmpty) {
      final y1 = outH - stripH + math.max<int>(2, (stripH - lineH * 2 - 2) ~/ 2);
      _drawCenteredText(out, name, font, y1, img.ColorRgb8(15, 23, 42));
      _drawCenteredText(out, date, font, y1 + lineH + 2, img.ColorRgb8(15, 23, 42));
    } else {
      final line = name.isNotEmpty ? name : date;
      final y1 = outH - stripH + math.max<int>(2, (stripH - lineH) ~/ 2);
      _drawCenteredText(out, line, font, y1, img.ColorRgb8(15, 23, 42));
    }
  }

  // Optional outer border.
  if (opts.borderMm > 0.05) {
    final px = math.max(1, (outW * opts.borderMm / opts.widthMm).round());
    final (r, g, b) = _parseHexRgb(opts.borderColorHex);
    img.drawRect(
      out,
      x1: 0,
      y1: 0,
      x2: outW - 1,
      y2: outH - 1,
      color: img.ColorRgb8(r, g, b),
      thickness: px,
    );
  }

  return out;
}

void _drawCenteredText(
  img.Image target,
  String text,
  img.BitmapFont font,
  int y,
  img.Color color,
) {
  var width = 0;
  for (final ch in text.codeUnits) {
    final g = font.characters[ch];
    width += g?.xAdvance ?? (font.size ~/ 2);
  }
  final x = math.max(4, (target.width - width) ~/ 2);
  img.drawString(target, text, font: font, x: x, y: y, color: color);
}

void _applyBorderFloodMask(img.Image im, Uint8List mask, double tolerance) {
  final w = im.width;
  final h = im.height;
  // Average top-left, top-right, and top-center border samples as wall reference.
  final samples = [
    im.getPixel(2, 2),
    im.getPixel(w - 3, 2),
    im.getPixel(w ~/ 2, 2),
    im.getPixel(2, h ~/ 4),
    im.getPixel(w - 3, h ~/ 4),
  ];
  final refR = samples.map((p) => p.r).reduce((a, b) => a + b) / samples.length;
  final refG = samples.map((p) => p.g).reduce((a, b) => a + b) / samples.length;
  final refB = samples.map((p) => p.b).reduce((a, b) => a + b) / samples.length;

  final maxDist = (tolerance.clamp(0.05, 0.65) * 441.67);
  final visited = Uint8List(w * h);
  final queue = <int>[];

  void enqueueIfMatch(int x, int y) {
    if (x < 0 || x >= w || y < 0 || y >= h) return;
    final idx = y * w + x;
    if (visited[idx] != 0) return;
    final p = im.getPixel(x, y);
    final d = math.sqrt(
      math.pow(p.r - refR, 2) + math.pow(p.g - refG, 2) + math.pow(p.b - refB, 2),
    );
    if (d <= maxDist) {
      visited[idx] = 1;
      mask[idx] = d > maxDist * 0.72 ? 95 : 0;
      queue.add(idx);
    }
  }

  for (var x = 0; x < w; x += 2) {
    enqueueIfMatch(x, 0);
    enqueueIfMatch(x, h - 1);
  }
  for (var y = 0; y < h; y += 2) {
    enqueueIfMatch(0, y);
    enqueueIfMatch(w - 1, y);
  }

  var head = 0;
  while (head < queue.length) {
    final idx = queue[head++];
    final x = idx % w;
    final y = idx ~/ w;
    enqueueIfMatch(x + 1, y);
    enqueueIfMatch(x - 1, y);
    enqueueIfMatch(x, y + 1);
    enqueueIfMatch(x, y - 1);
  }
}

void _paintMaskStroke(Uint8List mask, int w, int h, BgBrushStroke stroke) {
  if (stroke.points.length < 2) return;
  final rPx = math.max(2.0, stroke.radius * w);
  final rSq = rPx * rPx;
  final val = stroke.erase ? 0 : 255;

  void stampAt(double nx, double ny) {
    final cx = nx * w;
    final cy = ny * h;
    final x0 = math.max(0, (cx - rPx).floor());
    final x1 = math.min(w - 1, (cx + rPx).ceil());
    final y0 = math.max(0, (cy - rPx).floor());
    final y1 = math.min(h - 1, (cy + rPx).ceil());
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final dx = x - cx;
        final dy = y - cy;
        if (dx * dx + dy * dy <= rSq) {
          mask[y * w + x] = val;
        }
      }
    }
  }

  for (var i = 0; i + 1 < stroke.points.length; i += 2) {
    final x1 = stroke.points[i];
    final y1 = stroke.points[i + 1];
    if (i == 0) {
      stampAt(x1, y1);
      continue;
    }
    final x0 = stroke.points[i - 2];
    final y0 = stroke.points[i - 1];
    final dxPx = (x1 - x0) * w;
    final dyPx = (y1 - y0) * h;
    final distPx = math.sqrt(dxPx * dxPx + dyPx * dyPx);
    final steps = math.max(1, (distPx / math.max(1.0, rPx * 0.35)).ceil());
    for (var s = 0; s <= steps; s++) {
      final t = s / steps;
      stampAt(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t);
    }
  }
}

img.Image _sharpen(img.Image src, double amount) {
  final k = amount.clamp(0.0, 1.0) * 0.85;
  final blurred = img.gaussianBlur(src.clone(), radius: 1);
  final out = src.clone();
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final a = src.getPixel(x, y);
      final b = blurred.getPixel(x, y);
      final p = out.getPixel(x, y);
      p.r = (a.r + (a.r - b.r) * k).round().clamp(0, 255);
      p.g = (a.g + (a.g - b.g) * k).round().clamp(0, 255);
      p.b = (a.b + (a.b - b.b) * k).round().clamp(0, 255);
    }
  }
  return out;
}

/// Encodes a single rendered passport photo into JPEG bytes, fitting under [maxKb]
/// if requested (useful for online govt form uploads like 20KB / 50KB / 100KB).
Uint8List encodeSinglePassportJpeg(
  img.Image rendered, {
  int? maxKb,
}) {
  if (maxKb == null || maxKb <= 0) {
    return Uint8List.fromList(img.encodeJpg(rendered, quality: 95));
  }
  final targetBytes = maxKb * 1024;
  var working = rendered;
  for (final scale in [1.0, 0.85, 0.7, 0.55]) {
    if (scale < 1.0) {
      working = img.copyResize(
        rendered,
        width: math.max(100, (rendered.width * scale).round()),
        height: math.max(100, (rendered.height * scale).round()),
      );
    }
    for (var q = 92; q >= 24; q -= 8) {
      final jpg = Uint8List.fromList(img.encodeJpg(working, quality: q));
      if (jpg.length <= targetBytes) return jpg;
    }
  }
  return Uint8List.fromList(img.encodeJpg(working, quality: 24));
}

// ── Print Sheet Layout & Export ──────────────────────────────────────────────

class PassportPrintSlot {
  final Uint8List sourceBytes;
  final PassportEditOptions opts;
  final int copies; // 0 = auto max fill

  const PassportPrintSlot({
    required this.sourceBytes,
    required this.opts,
    required this.copies,
  });
}

class PrintSheetPlacement {
  final int slotIndex;
  final double xMm;
  final double yMm;
  final double wMm;
  final double hMm;

  const PrintSheetPlacement({
    required this.slotIndex,
    required this.xMm,
    required this.yMm,
    required this.wMm,
    required this.hMm,
  });
}

class PrintSheetPlan {
  final double sheetWidthMm;
  final double sheetHeightMm;
  final int cols;
  final int rows;
  final int maxCapacity;
  final List<PrintSheetPlacement> placements;

  const PrintSheetPlan({
    required this.sheetWidthMm,
    required this.sheetHeightMm,
    required this.cols,
    required this.rows,
    required this.maxCapacity,
    required this.placements,
  });
}

/// Computes optimal grid placement for one or more passport photo slots on a print sheet.
PrintSheetPlan computePrintSheetPlan({
  required PrintPaper paper,
  required String orientation, // 'auto' | 'portrait' | 'landscape'
  required double photoWmm,
  required double photoHmm,
  required double gapMm,
  required double marginMm,
  required List<int> slotCopies, // 0 on first slot means max fit
}) {
  final pW = paper.widthMm;
  final pH = paper.heightMm;

  (int cols, int rows, double w, double h) layoutFor(double w, double h) {
    final usableW = math.max(1.0, w - marginMm * 2);
    final usableH = math.max(1.0, h - marginMm * 2);
    final cols = math.max(1, ((usableW + gapMm) / (photoWmm + gapMm)).floor());
    final rows = math.max(1, ((usableH + gapMm) / (photoHmm + gapMm)).floor());
    return (cols, rows, w, h);
  }

  final port = layoutFor(pW, pH);
  final land = layoutFor(pH, pW);
  final chosen = switch (orientation) {
    'portrait' => port,
    'landscape' => land,
    _ => (land.$1 * land.$2 > port.$1 * port.$2) ? land : port,
  };

  final cols = chosen.$1;
  final rows = chosen.$2;
  final sheetW = chosen.$3;
  final sheetH = chosen.$4;
  final maxCap = cols * rows;

  final gridW = cols * photoWmm + (cols - 1) * gapMm;
  final gridH = rows * photoHmm + (rows - 1) * gapMm;
  final startX = (sheetW - gridW) / 2;
  final startY = (sheetH - gridH) / 2;

  final placements = <PrintSheetPlacement>[];
  var cursor = 0;
  for (var s = 0; s < slotCopies.length; s++) {
    final count = slotCopies[s] <= 0 ? (maxCap - cursor) : slotCopies[s];
    for (var k = 0; k < count && cursor < maxCap; k++) {
      final col = cursor % cols;
      final row = cursor ~/ cols;
      placements.add(
        PrintSheetPlacement(
          slotIndex: s,
          xMm: startX + col * (photoWmm + gapMm),
          yMm: startY + row * (photoHmm + gapMm),
          wMm: photoWmm,
          hMm: photoHmm,
        ),
      );
      cursor++;
    }
  }

  return PrintSheetPlan(
    sheetWidthMm: sheetW,
    sheetHeightMm: sheetH,
    cols: cols,
    rows: rows,
    maxCapacity: maxCap,
    placements: placements,
  );
}

enum CutMarksStyle { none, ticks, dashedGrid }

Future<Uint8List> buildPassportSheetPdf({
  required List<PassportPrintSlot> slots,
  required PrintPaper paper,
  String orientation = 'auto',
  double gapMm = 3.0,
  double marginMm = 5.0,
  CutMarksStyle cutMarks = CutMarksStyle.ticks,
}) async {
  if (slots.isEmpty) failUser('Add at least one photo.');
  final primary = slots.first.opts;
  final plan = computePrintSheetPlan(
    paper: paper,
    orientation: orientation,
    photoWmm: primary.widthMm,
    photoHmm: primary.heightMm,
    gapMm: gapMm,
    marginMm: marginMm,
    slotCopies: [for (final s in slots) s.copies],
  );

  final renderedPhotos = [
    for (final s in slots)
      pw.MemoryImage(
        Uint8List.fromList(
          img.encodeJpg(renderPassportPhotoImage(s.sourceBytes, s.opts), quality: 95),
        ),
      ),
  ];

  final doc = pw.Document();
  final wPt = plan.sheetWidthMm * _mmToPt;
  final hPt = plan.sheetHeightMm * _mmToPt;

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(wPt, hPt),
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(
        children: [
          for (final pl in plan.placements) ...[
            pw.Positioned(
              left: pl.xMm * _mmToPt,
              top: pl.yMm * _mmToPt,
              child: pw.SizedBox(
                width: pl.wMm * _mmToPt,
                height: pl.hMm * _mmToPt,
                child: pw.Image(renderedPhotos[pl.slotIndex], fit: pw.BoxFit.fill),
              ),
            ),
            if (cutMarks == CutMarksStyle.dashedGrid)
              pw.Positioned(
                left: pl.xMm * _mmToPt - 1,
                top: pl.yMm * _mmToPt - 1,
                child: pw.Container(
                  width: pl.wMm * _mmToPt + 2,
                  height: pl.hMm * _mmToPt + 2,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(
                      color: PdfColors.grey500,
                      width: 0.4,
                      style: pw.BorderStyle.dashed,
                    ),
                  ),
                ),
              ),
            if (cutMarks == CutMarksStyle.ticks)
              ..._pdfCornerTicks(
                pl.xMm * _mmToPt,
                pl.yMm * _mmToPt,
                pl.wMm * _mmToPt,
                pl.hMm * _mmToPt,
              ),
          ],
        ],
      ),
    ),
  );

  return Uint8List.fromList(await doc.save());
}

List<pw.Widget> _pdfCornerTicks(double x, double y, double w, double h) {
  const tick = 5.0;
  const line = PdfColors.grey600;
  return [
    // Top-left
    pw.Positioned(left: x - tick, top: y, child: pw.Container(width: tick, height: 0.5, color: line)),
    pw.Positioned(left: x, top: y - tick, child: pw.Container(width: 0.5, height: tick, color: line)),
    // Top-right
    pw.Positioned(left: x + w, top: y, child: pw.Container(width: tick, height: 0.5, color: line)),
    pw.Positioned(left: x + w, top: y - tick, child: pw.Container(width: 0.5, height: tick, color: line)),
    // Bottom-left
    pw.Positioned(left: x - tick, top: y + h, child: pw.Container(width: tick, height: 0.5, color: line)),
    pw.Positioned(left: x, top: y + h, child: pw.Container(width: 0.5, height: tick, color: line)),
    // Bottom-right
    pw.Positioned(left: x + w, top: y + h, child: pw.Container(width: tick, height: 0.5, color: line)),
    pw.Positioned(left: x + w, top: y + h, child: pw.Container(width: 0.5, height: tick, color: line)),
  ];
}

Uint8List buildPassportSheetJpeg({
  required List<PassportPrintSlot> slots,
  required PrintPaper paper,
  String orientation = 'auto',
  double gapMm = 3.0,
  double marginMm = 5.0,
  CutMarksStyle cutMarks = CutMarksStyle.ticks,
  int dpi = 300,
}) {
  if (slots.isEmpty) failUser('Add at least one photo.');
  final pxPerMm = dpi / 25.4;
  final primary = slots.first.opts;
  final plan = computePrintSheetPlan(
    paper: paper,
    orientation: orientation,
    photoWmm: primary.widthMm,
    photoHmm: primary.heightMm,
    gapMm: gapMm,
    marginMm: marginMm,
    slotCopies: [for (final s in slots) s.copies],
  );

  final sheetW = (plan.sheetWidthMm * pxPerMm).round();
  final sheetH = (plan.sheetHeightMm * pxPerMm).round();
  final canvas = img.Image(width: sheetW, height: sheetH);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

  final renderedPhotos = [
    for (final s in slots)
      renderPassportPhotoImage(
        s.sourceBytes,
        s.opts,
        targetWidthPx: math.max(80, (s.opts.widthMm * pxPerMm).round()),
      ),
  ];

  final tickPx = math.max(6, (1.8 * pxPerMm).round());
  final cutColor = img.ColorRgb8(130, 130, 130);

  for (final pl in plan.placements) {
    final photo = renderedPhotos[pl.slotIndex];
    final x = (pl.xMm * pxPerMm).round();
    final y = (pl.yMm * pxPerMm).round();
    final w = (pl.wMm * pxPerMm).round();
    final h = (pl.hMm * pxPerMm).round();
    final resized = (photo.width == w && photo.height == h)
        ? photo
        : img.copyResize(photo, width: w, height: h);
    img.compositeImage(canvas, resized, dstX: x, dstY: y);

    if (cutMarks == CutMarksStyle.dashedGrid) {
      img.drawRect(
        canvas,
        x1: math.max(0, x - 1),
        y1: math.max(0, y - 1),
        x2: math.min(sheetW - 1, x + w),
        y2: math.min(sheetH - 1, y + h),
        color: cutColor,
        thickness: 1,
      );
    } else if (cutMarks == CutMarksStyle.ticks) {
      img.drawLine(canvas, x1: math.max(0, x - tickPx), y1: y, x2: x, y2: y, color: cutColor);
      img.drawLine(canvas, x1: x, y1: math.max(0, y - tickPx), x2: x, y2: y, color: cutColor);
      img.drawLine(canvas, x1: x + w, y1: y, x2: math.min(sheetW - 1, x + w + tickPx), y2: y, color: cutColor);
      img.drawLine(canvas, x1: x + w, y1: math.max(0, y - tickPx), x2: x + w, y2: y, color: cutColor);
      img.drawLine(canvas, x1: math.max(0, x - tickPx), y1: y + h, x2: x, y2: y + h, color: cutColor);
      img.drawLine(canvas, x1: x, y1: y + h, x2: x, y2: math.min(sheetH - 1, y + h + tickPx), color: cutColor);
      img.drawLine(canvas, x1: x + w, y1: y + h, x2: math.min(sheetW - 1, x + w + tickPx), y2: y + h, color: cutColor);
      img.drawLine(canvas, x1: x + w, y1: y + h, x2: x + w, y2: math.min(sheetH - 1, y + h + tickPx), color: cutColor);
    }
  }

  return Uint8List.fromList(img.encodeJpg(canvas, quality: 95));
}
