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

/// Foreground alpha plane (0 = background, 255 = person) in EXIF-baked source coordinates.
class PassportMaskPlane {
  final int width;
  final int height;
  final Uint8List alphaBytes;

  const PassportMaskPlane({
    required this.width,
    required this.height,
    required this.alphaBytes,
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
  final bool aiBgClean; // AI person segmentation mask (when aiMask is provided)
  final PassportMaskPlane? aiMask;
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
    this.aiBgClean = false,
    this.aiMask,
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
    bool? aiBgClean,
    PassportMaskPlane? aiMask,
    bool clearAiMask = false,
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
        aiBgClean: aiBgClean ?? this.aiBgClean,
        aiMask: clearAiMask ? null : (aiMask ?? this.aiMask),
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

/// Pre-decoded, EXIF-oriented, downscaled RGBA buffer for fast interactive preview rendering.
class PassportWorkingImage {
  final int width;
  final int height;
  final Uint8List rgbaBytes;

  const PassportWorkingImage({
    required this.width,
    required this.height,
    required this.rgbaBytes,
  });
}

/// Decodes [sourceBytes], bakes EXIF orientation, and scales down to [maxEdgePx]
/// so interactive slider/pan previews never re-decode full multi-megapixel photos.
PassportWorkingImage preparePassportWorkingImage(
  Uint8List sourceBytes, {
  int maxEdgePx = 900,
}) {
  var src = img.decodeImage(sourceBytes);
  if (src == null) failUser('Could not read the selected photo.');
  src = img.bakeOrientation(src);

  final maxDim = math.max(src.width, src.height);
  if (maxDim > maxEdgePx) {
    if (src.width >= src.height) {
      src = img.copyResize(
        src,
        width: maxEdgePx,
        interpolation: img.Interpolation.linear,
      );
    } else {
      src = img.copyResize(
        src,
        height: maxEdgePx,
        interpolation: img.Interpolation.linear,
      );
    }
  }
  return PassportWorkingImage(
    width: src.width,
    height: src.height,
    rgbaBytes: imageToRgbaBytes(src),
  );
}

/// Extracts packed RGBA8888 bytes from an [img.Image].
Uint8List imageToRgbaBytes(img.Image im) {
  final rgba = Uint8List(im.width * im.height * 4);
  var i = 0;
  for (final p in im) {
    rgba[i++] = p.r.toInt().clamp(0, 255).toInt();
    rgba[i++] = p.g.toInt().clamp(0, 255).toInt();
    rgba[i++] = p.b.toInt().clamp(0, 255).toInt();
    rgba[i++] = 255;
  }
  return rgba;
}

img.Image _workingToImage(PassportWorkingImage working) {
  final im = img.Image(width: working.width, height: working.height);
  var i = 0;
  final bytes = working.rgbaBytes;
  for (final p in im) {
    p.r = bytes[i++];
    p.g = bytes[i++];
    p.b = bytes[i++];
    i++; // skip alpha
  }
  return im;
}

/// Encodes an EXIF-oriented [PassportWorkingImage] to JPEG (max [maxEdgePx]) for
/// native Android ML Kit portrait segmentation without EXIF orientation mismatch.
Uint8List encodeWorkingImageJpg(
  PassportWorkingImage working, {
  int maxEdgePx = 448,
}) {
  var im = _workingToImage(working);
  final maxDim = math.max(im.width, im.height);
  if (maxDim > maxEdgePx) {
    im = im.width >= im.height
        ? img.copyResize(im, width: maxEdgePx, interpolation: img.Interpolation.linear)
        : img.copyResize(im, height: maxEdgePx, interpolation: img.Interpolation.linear);
  }
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

/// Computes ideal `(zoom, panX, panY)` to frame a detected person box
/// (`[minX, minY, maxX, maxY]` in normalized 0..1 EXIF-baked source coords)
/// inside a passport frame of [widthMm] x [heightMm].
({double zoom, double panX, double panY}) computeAutoFaceCrop({
  required List<double> personBox,
  required int sourceWidth,
  required int sourceHeight,
  required double widthMm,
  required double heightMm,
  int rotateTurns = 0,
  bool flipH = false,
}) {
  if (personBox.length < 4 || sourceWidth <= 0 || sourceHeight <= 0) {
    return (zoom: 1.0, panX: 0.0, panY: 0.0);
  }

  // Transform normalized personBox according to rotateTurns & flipH so framing works after rotation/flip.
  var x0 = personBox[0].clamp(0.0, 1.0);
  var y0 = personBox[1].clamp(0.0, 1.0);
  var x1 = personBox[2].clamp(0.0, 1.0);
  var y1 = personBox[3].clamp(0.0, 1.0);

  final turns = ((rotateTurns % 4) + 4) % 4;
  for (var t = 0; t < turns; t++) {
    // 90° clockwise: (x, y) -> (1 - y, x)
    final nx0 = 1.0 - y1;
    final ny0 = x0;
    final nx1 = 1.0 - y0;
    final ny1 = x1;
    x0 = nx0;
    y0 = ny0;
    x1 = nx1;
    y1 = ny1;
  }
  if (flipH) {
    final nx0 = 1.0 - x1;
    final nx1 = 1.0 - x0;
    x0 = nx0;
    x1 = nx1;
  }

  final rotW = (turns % 2 == 1 ? sourceHeight : sourceWidth).toDouble();
  final rotH = (turns % 2 == 1 ? sourceWidth : sourceHeight).toDouble();
  final targetAspect = widthMm.clamp(10.0, 150.0) / heightMm.clamp(10.0, 180.0);
  final srcAspect = rotW / math.max(1.0, rotH);

  final baseCropH = srcAspect > targetAspect ? rotH : (rotW / targetAspect);

  final boxW = math.max(0.08, x1 - x0);
  final boxH = math.max(0.08, y1 - y0);
  // For half/full-body photos, limit vertical framing span using shoulder width.
  final headTorsoSpan = math.min(boxH, boxW * 1.48);
  final desiredCropH = (headTorsoSpan * 1.32).clamp(0.26, 1.0);
  final desiredZoom = (baseCropH / (desiredCropH * rotH)).clamp(1.0, 3.6);

  final cropH = baseCropH / desiredZoom;
  final cropW = cropH * targetAspect;
  final maxPanX = math.max(0.0, (rotW - cropW) / 2);
  final maxPanY = math.max(0.0, (rotH - cropH) / 2);

  final pcx = (x0 + x1) / 2;
  final pcy = (y0 + 0.37 * headTorsoSpan).clamp(0.0, 1.0);
  final panX = maxPanX > 0.5 ? ((rotW / 2 - pcx * rotW) / maxPanX).clamp(-1.0, 1.0) : 0.0;
  final panY = maxPanY > 0.5 ? ((rotH / 2 - pcy * rotH) / maxPanY).clamp(-1.0, 1.0) : 0.0;

  return (zoom: desiredZoom, panX: panX, panY: panY);
}

/// Crops, straightens, applies manual/auto background replacement & brush mask,
/// color/light enhancements, Name+DOP strip, and border from raw encoded image bytes.
img.Image renderPassportPhotoImage(
  Uint8List sourceBytes,
  PassportEditOptions opts, {
  int? targetWidthPx,
}) {
  var src = img.decodeImage(sourceBytes);
  if (src == null) failUser('Could not read the selected photo.');

  // Apply EXIF orientation if present.
  src = img.bakeOrientation(src);
  return _renderPassportFromBaked(src, opts, targetWidthPx: targetWidthPx);
}

/// Fast interactive preview render from a pre-decoded [PassportWorkingImage].
img.Image renderPassportPhotoFromWorking(
  PassportWorkingImage working,
  PassportEditOptions opts, {
  int targetWidthPx = 340,
}) {
  final src = _workingToImage(working);
  return _renderPassportFromBaked(src, opts, targetWidthPx: targetWidthPx);
}

img.Image _renderPassportFromBaked(
  img.Image bakedSrc,
  PassportEditOptions opts, {
  int? targetWidthPx,
}) {
  var src = bakedSrc;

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
    interpolation: targetWidthPx != null && targetWidthPx <= 420
        ? img.Interpolation.linear
        : img.Interpolation.cubic,
  );

  // Build foreground alpha mask (255 = foreground photo, 0 = replaced background).
  if (opts.bgColorHex != null ||
      opts.aiBgClean ||
      opts.autoBgClean ||
      opts.bgStrokes.isNotEmpty) {
    final mask = Uint8List(outW * outH)..fillRange(0, outW * outH, 255);
    if (opts.aiBgClean && opts.aiMask != null) {
      _applyAiPortraitMask(
        mask: mask,
        ai: opts.aiMask!,
        turns: turns,
        flipH: opts.flipH,
        straightenDeg: opts.straightenDeg,
        normX0: x0 / math.max(1, src.width),
        normY0: y0 / math.max(1, src.height),
        normW: cw / math.max(1, src.width),
        normH: ch / math.max(1, src.height),
        outW: outW,
        outH: outH,
        tolerance: opts.bgTolerance,
      );
    }
    if (opts.autoBgClean) {
      final floodMask = Uint8List(outW * outH)..fillRange(0, outW * outH, 255);
      _applyBorderFloodMask(out, floodMask, opts.bgTolerance);
      for (var i = 0; i < mask.length; i++) {
        if (floodMask[i] < mask[i]) mask[i] = floodMask[i];
      }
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
          p.r = (p.r * a + br * (1 - a)).round().clamp(0, 255).toInt();
          p.g = (p.g * a + bg * (1 - a)).round().clamp(0, 255).toInt();
          p.b = (p.b * a + bb * (1 - a)).round().clamp(0, 255).toInt();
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

  // Crisp inner border on all 4 sides.
  if (opts.borderMm > 0.03) {
    final px = math.max(1, (outW * opts.borderMm / opts.widthMm).round());
    final (r, g, b) = _parseHexRgb(opts.borderColorHex);
    final borderColor = img.ColorRgb8(r, g, b);
    img.fillRect(out, x1: 0, y1: 0, x2: outW - 1, y2: math.min(outH - 1, px - 1), color: borderColor);
    img.fillRect(out, x1: 0, y1: math.max(0, outH - px), x2: outW - 1, y2: outH - 1, color: borderColor);
    img.fillRect(out, x1: 0, y1: 0, x2: math.min(outW - 1, px - 1), y2: outH - 1, color: borderColor);
    img.fillRect(out, x1: math.max(0, outW - px), y1: 0, x2: outW - 1, y2: outH - 1, color: borderColor);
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

void _applyAiPortraitMask({
  required Uint8List mask,
  required PassportMaskPlane ai,
  required int turns,
  required bool flipH,
  required double straightenDeg,
  required double normX0,
  required double normY0,
  required double normW,
  required double normH,
  required int outW,
  required int outH,
  required double tolerance,
}) {
  if (ai.width <= 0 || ai.height <= 0 || ai.alphaBytes.length < ai.width * ai.height) {
    return;
  }
  var mIm = img.Image(width: ai.width, height: ai.height);
  var k = 0;
  final raw = ai.alphaBytes;
  for (final p in mIm) {
    final v = raw[k++];
    p.r = v;
    p.g = v;
    p.b = v;
  }

  if (turns != 0) mIm = img.copyRotate(mIm, angle: turns * 90);
  if (flipH) mIm = img.flipHorizontal(mIm);
  if (straightenDeg.abs() > 0.05) {
    mIm = img.copyRotate(mIm, angle: straightenDeg);
  }

  final mx0 = (normX0 * mIm.width).round().clamp(0, math.max(0, mIm.width - 1)).toInt();
  final my0 = (normY0 * mIm.height).round().clamp(0, math.max(0, mIm.height - 1)).toInt();
  final mcw = (normW * mIm.width).round().clamp(1, math.max(1, mIm.width - mx0)).toInt();
  final mch = (normH * mIm.height).round().clamp(1, math.max(1, mIm.height - my0)).toInt();

  final cropped = img.copyCrop(mIm, x: mx0, y: my0, width: mcw, height: mch);
  final resized = img.copyResize(
    cropped,
    width: outW,
    height: outH,
    interpolation: img.Interpolation.linear,
  );

  // Map tolerance (0.06..0.55) to soft cutout threshold window so user can
  // tighten halo or keep softer hair edges.
  final tol = tolerance.clamp(0.05, 0.65);
  final low = (0.36 - tol * 0.45).clamp(0.05, 0.36);
  final high = (low + 0.34).clamp(low + 0.1, 0.92);
  final span = high - low;

  var idx = 0;
  for (final p in resized) {
    final f = p.r / 255.0;
    if (f <= low) {
      mask[idx] = 0;
    } else if (f >= high) {
      mask[idx] = 255;
    } else {
      mask[idx] = (((f - low) / span) * 255.0).round().clamp(0, 255).toInt();
    }
    idx++;
  }
}

void _applyBorderFloodMask(img.Image im, Uint8List mask, double tolerance) {
  final w = im.width;
  final h = im.height;
  if (w < 6 || h < 6) return;

  // Sample perimeter pixels (top, upper-left, upper-right) and take median RGB
  // so hair or shadows touching one spot don't skew the wall color reference.
  final rs = <double>[];
  final gs = <double>[];
  final bs = <double>[];
  void addSample(int x, int y) {
    final p = im.getPixel(x, y);
    rs.add(p.r.toDouble());
    gs.add(p.g.toDouble());
    bs.add(p.b.toDouble());
  }

  for (var x = 2; x < w - 2; x += math.max(2, w ~/ 16)) {
    addSample(x, 2);
  }
  final sideLimit = (h * 0.72).round();
  for (var y = 2; y < sideLimit; y += math.max(2, h ~/ 16)) {
    addSample(2, y);
    addSample(w - 3, y);
  }
  rs.sort();
  gs.sort();
  bs.sort();
  final refR = rs[rs.length ~/ 2];
  final refG = gs[gs.length ~/ 2];
  final refB = bs[bs.length ~/ 2];

  // Pre-extract RGB for fast inner-loop access without repeated getPixel overhead.
  final total = w * h;
  final pixR = Uint8List(total);
  final pixG = Uint8List(total);
  final pixB = Uint8List(total);
  var k = 0;
  for (final p in im) {
    pixR[k] = p.r.toInt();
    pixG[k] = p.g.toInt();
    pixB[k] = p.b.toInt();
    k++;
  }

  double colorDist(int idx, double r0, double g0, double b0) {
    final dr = pixR[idx] - r0;
    final dg = pixG[idx] - g0;
    final db = pixB[idx] - b0;
    // Perceptually weighted Euclidean distance (max ~765).
    return math.sqrt(2.0 * dr * dr + 4.0 * dg * dg + 3.0 * db * db);
  }

  final tol = tolerance.clamp(0.05, 0.65);
  final maxGlobalDist = tol * 520.0;
  final maxStepDist = math.max(18.0, tol * 135.0);
  final visited = Uint8List(total);
  final queue = <int>[];

  void trySeed(int x, int y) {
    final idx = y * w + x;
    if (visited[idx] != 0) return;
    final d = colorDist(idx, refR, refG, refB);
    if (d <= maxGlobalDist) {
      visited[idx] = 1;
      mask[idx] = d > maxGlobalDist * 0.76 ? 90 : 0;
      queue.add(idx);
    }
  }

  for (var x = 0; x < w; x++) {
    trySeed(x, 0);
    if (x < w * 0.22 || x > w * 0.78) {
      trySeed(x, h - 1);
    }
  }
  for (var y = 0; y < h; y++) {
    trySeed(0, y);
    trySeed(w - 1, y);
  }

  var head = 0;
  while (head < queue.length) {
    final idx = queue[head++];
    final x = idx % w;
    final y = idx ~/ w;
    final cr = pixR[idx].toDouble();
    final cg = pixG[idx].toDouble();
    final cb = pixB[idx].toDouble();

    void visitNeighbor(int nx, int ny) {
      if (nx < 0 || nx >= w || ny < 0 || ny >= h) return;
      final nIdx = ny * w + nx;
      if (visited[nIdx] != 0) return;
      final dg = colorDist(nIdx, refR, refG, refB);
      if (dg > maxGlobalDist * 1.15) return;
      final ds = colorDist(nIdx, cr, cg, cb);
      if (dg <= maxGlobalDist || ds <= maxStepDist) {
        visited[nIdx] = 1;
        mask[nIdx] = dg > maxGlobalDist * 0.78 ? 110 : 0;
        queue.add(nIdx);
      }
    }

    visitNeighbor(x + 1, y);
    visitNeighbor(x - 1, y);
    visitNeighbor(x, y + 1);
    visitNeighbor(x, y - 1);
  }

  // Soft 1-pixel boundary feathering for smoother hair/shoulder transitions.
  final feathered = Uint8List.fromList(mask);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final idx = y * w + x;
      final cur = mask[idx];
      final hasBg = mask[idx - 1] == 0 ||
          mask[idx + 1] == 0 ||
          mask[idx - w] == 0 ||
          mask[idx + w] == 0;
      final hasFg = mask[idx - 1] == 255 ||
          mask[idx + 1] == 255 ||
          mask[idx - w] == 255 ||
          mask[idx + w] == 255;
      if (cur != 0 && hasBg || cur != 255 && hasFg) {
        final sum = mask[idx - w - 1] +
            mask[idx - w] +
            mask[idx - w + 1] +
            mask[idx - 1] +
            cur * 2 +
            mask[idx + 1] +
            mask[idx + w - 1] +
            mask[idx + w] +
            mask[idx + w + 1];
        feathered[idx] = (sum / 10).round().clamp(0, 255).toInt();
      }
    }
  }
  mask.setAll(0, feathered);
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
  final List<List<PrintSheetPlacement>> pages;

  List<PrintSheetPlacement> get placements =>
      pages.isEmpty ? const [] : pages.first;

  int get pageCount => pages.length;

  int get totalPlaced => pages.fold(0, (sum, p) => sum + p.length);

  const PrintSheetPlan({
    required this.sheetWidthMm,
    required this.sheetHeightMm,
    required this.cols,
    required this.rows,
    required this.maxCapacity,
    required this.pages,
  });
}

/// Computes optimal grid placement across one or more print pages for one or
/// more passport photo slots. `slotCopies[i] == 0` means "fill remaining slots
/// on current page (Max)", `< 0` means skip, `> 0` means exact copy count
/// (automatically overflowing onto additional pages if needed).
PrintSheetPlan computePrintSheetPlan({
  required PrintPaper paper,
  required String orientation, // 'auto' | 'portrait' | 'landscape'
  required double photoWmm,
  required double photoHmm,
  required double gapMm,
  required double marginMm,
  required List<int> slotCopies,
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

  final pages = <List<PrintSheetPlacement>>[];
  var currentPage = <PrintSheetPlacement>[];
  var cursor = 0;

  void nextPageIfFull() {
    if (cursor >= maxCap) {
      pages.add(currentPage);
      currentPage = <PrintSheetPlacement>[];
      cursor = 0;
    }
  }

  for (var s = 0; s < slotCopies.length; s++) {
    final requested = slotCopies[s];
    if (requested < 0) continue;

    final count = requested == 0
        ? (cursor >= maxCap ? maxCap : maxCap - cursor)
        : requested;

    for (var k = 0; k < count; k++) {
      nextPageIfFull();
      final col = cursor % cols;
      final row = cursor ~/ cols;
      currentPage.add(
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

  if (currentPage.isNotEmpty || pages.isEmpty) {
    pages.add(currentPage);
  }

  return PrintSheetPlan(
    sheetWidthMm: sheetW,
    sheetHeightMm: sheetH,
    cols: cols,
    rows: rows,
    maxCapacity: maxCap,
    pages: pages,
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

  final usedSlots = <int>{
    for (final page in plan.pages)
      for (final pl in page) pl.slotIndex,
  };
  final renderedPhotos = <int, pw.MemoryImage>{
    for (final i in usedSlots)
      i: pw.MemoryImage(
        Uint8List.fromList(
          img.encodeJpg(
            renderPassportPhotoImage(slots[i].sourceBytes, slots[i].opts),
            quality: 95,
          ),
        ),
      ),
  };

  final doc = pw.Document();
  final wPt = plan.sheetWidthMm * _mmToPt;
  final hPt = plan.sheetHeightMm * _mmToPt;

  for (final pagePlacements in plan.pages) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(wPt, hPt),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(
          children: [
            for (final pl in pagePlacements) ...[
              pw.Positioned(
                left: pl.xMm * _mmToPt,
                top: pl.yMm * _mmToPt,
                child: pw.SizedBox(
                  width: pl.wMm * _mmToPt,
                  height: pl.hMm * _mmToPt,
                  child: pw.Image(
                    renderedPhotos[pl.slotIndex]!,
                    fit: pw.BoxFit.fill,
                  ),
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
  }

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

/// Renders one 300 DPI JPEG per print page (multi-page when total copies exceed 1 sheet).
List<Uint8List> buildPassportSheetJpegs({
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

  final usedSlots = <int>{
    for (final page in plan.pages)
      for (final pl in page) pl.slotIndex,
  };
  final renderedPhotos = <int, img.Image>{
    for (final i in usedSlots)
      i: renderPassportPhotoImage(
        slots[i].sourceBytes,
        slots[i].opts,
        targetWidthPx: math.max(80, (slots[i].opts.widthMm * pxPerMm).round()),
      ),
  };

  final tickPx = math.max(6, (1.8 * pxPerMm).round());
  final cutColor = img.ColorRgb8(130, 130, 130);

  return [
    for (final pagePlacements in plan.pages)
      () {
        final canvas = img.Image(width: sheetW, height: sheetH);
        img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

        for (final pl in pagePlacements) {
          final photo = renderedPhotos[pl.slotIndex]!;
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
      }(),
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
}) =>
    buildPassportSheetJpegs(
      slots: slots,
      paper: paper,
      orientation: orientation,
      gapMm: gapMm,
      marginMm: marginMm,
      cutMarks: cutMarks,
      dpi: dpi,
    ).first;
