import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'geometry.dart';
import 'models.dart';

/// Pure-Dart PAN / Exam Photo & Image KB Studio engine.
///
/// Unifies exact portal presets (NSDL/UTI PAN, SSC, IBPS, UPSC), multi-unit
/// dimension resizing (`px`, `cm`, `mm`, `inch` at configurable DPI),
/// crop/rotate/mirror, signature white-paper ink cleanup, photo enhance,
/// SSC Name+DOP strip overlay, target-KB binary compression, and
/// JPG / PNG / PDF conversion.

enum ImageUnit { px, cm, mm, inch }

enum ImageOutputFormat { jpg, png, pdf }

enum ImageResizeFit { coverCrop, containWhite, stretch }

class ExamImagePreset {
  final String id;
  final String title;
  final String subtitle;
  final int widthPx;
  final int heightPx;
  final int dpi;
  final int targetMaxKb;
  final ImageResizeFit fitMode;
  final ImageOutputFormat format;
  final bool whitenSignature;
  final bool suggestNameDop;
  final bool allowDownscaleForKb;

  const ExamImagePreset({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.widthPx,
    required this.heightPx,
    this.dpi = 200,
    required this.targetMaxKb,
    this.fitMode = ImageResizeFit.coverCrop,
    this.format = ImageOutputFormat.jpg,
    this.whitenSignature = false,
    this.suggestNameDop = false,
    this.allowDownscaleForKb = false,
  });
}

const List<ExamImagePreset> examImagePresets = [
  ExamImagePreset(
    id: 'nsdl_photo',
    title: 'NSDL PAN Photo',
    subtitle: '276×197 px · 200 DPI · ≤20 KB',
    widthPx: 276,
    heightPx: 197,
    dpi: 200,
    targetMaxKb: 20,
    fitMode: ImageResizeFit.coverCrop,
  ),
  ExamImagePreset(
    id: 'nsdl_sign',
    title: 'NSDL PAN Sign',
    subtitle: '354×157 px · 200 DPI · ≤10 KB',
    widthPx: 354,
    heightPx: 157,
    dpi: 200,
    targetMaxKb: 10,
    fitMode: ImageResizeFit.containWhite,
    whitenSignature: true,
  ),
  ExamImagePreset(
    id: 'uti_photo',
    title: 'UTI PAN Photo',
    subtitle: '213×213 px · 300 DPI · ≤30 KB',
    widthPx: 213,
    heightPx: 213,
    dpi: 300,
    targetMaxKb: 30,
    fitMode: ImageResizeFit.coverCrop,
  ),
  ExamImagePreset(
    id: 'uti_sign',
    title: 'UTI PAN Sign',
    subtitle: '400×200 px · 300 DPI · ≤60 KB',
    widthPx: 400,
    heightPx: 200,
    dpi: 300,
    targetMaxKb: 60,
    fitMode: ImageResizeFit.containWhite,
    whitenSignature: true,
  ),
  ExamImagePreset(
    id: 'ssc_photo',
    title: 'SSC / Exam Photo',
    subtitle: '413×531 px · 300 DPI · ≤50 KB',
    widthPx: 413,
    heightPx: 531,
    dpi: 300,
    targetMaxKb: 50,
    fitMode: ImageResizeFit.coverCrop,
    suggestNameDop: true,
  ),
  ExamImagePreset(
    id: 'ssc_sign',
    title: 'SSC / IBPS Sign',
    subtitle: '140×60 px · 96 DPI · ≤20 KB',
    widthPx: 140,
    heightPx: 60,
    dpi: 96,
    targetMaxKb: 20,
    fitMode: ImageResizeFit.containWhite,
    whitenSignature: true,
  ),
  ExamImagePreset(
    id: 'ibps_photo',
    title: 'IBPS / Bank Photo',
    subtitle: '200×230 px · 200 DPI · ≤50 KB',
    widthPx: 200,
    heightPx: 230,
    dpi: 200,
    targetMaxKb: 50,
    fitMode: ImageResizeFit.coverCrop,
  ),
  ExamImagePreset(
    id: 'upsc_photo',
    title: 'UPSC OTR Photo',
    subtitle: '350×350 px · 300 DPI · ≤100 KB',
    widthPx: 350,
    heightPx: 350,
    dpi: 300,
    targetMaxKb: 100,
    fitMode: ImageResizeFit.coverCrop,
  ),
  ExamImagePreset(
    id: 'passport_35x45',
    title: 'Passport 3.5×4.5 cm',
    subtitle: '413×531 px · 300 DPI · ≤100 KB',
    widthPx: 413,
    heightPx: 531,
    dpi: 300,
    targetMaxKb: 100,
    fitMode: ImageResizeFit.coverCrop,
  ),
  ExamImagePreset(
    id: 'compress_kb',
    title: 'Shrink to KB Only',
    subtitle: 'Keep aspect · Hit target KB',
    widthPx: 0,
    heightPx: 0,
    dpi: 200,
    targetMaxKb: 50,
    fitMode: ImageResizeFit.containWhite,
    allowDownscaleForKb: true,
  ),
];

/// Converts [value] in [unit] at [dpi] to rounded pixel length (`>= 1`).
int unitToPx(double value, ImageUnit unit, {int dpi = 200}) {
  final safeDpi = dpi.clamp(72, 600).toInt();
  final safeVal = value.isFinite && value > 0 ? value : 1.0;
  final px = switch (unit) {
    ImageUnit.px => safeVal.round(),
    ImageUnit.inch => (safeVal * safeDpi).round(),
    ImageUnit.cm => (safeVal * (safeDpi / 2.54)).round(),
    ImageUnit.mm => (safeVal * (safeDpi / 25.4)).round(),
  };
  return px.clamp(16, 4096).toInt();
}

/// Converts pixel length [px] at [dpi] into [unit].
double pxToUnit(int px, ImageUnit unit, {int dpi = 200}) {
  final safeDpi = dpi.clamp(72, 600).toInt();
  return switch (unit) {
    ImageUnit.px => px.toDouble(),
    ImageUnit.inch => px / safeDpi,
    ImageUnit.cm => (px * 2.54) / safeDpi,
    ImageUnit.mm => (px * 25.4) / safeDpi,
  };
}

class ImageKbOptions {
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;
  final int rotateTurns;
  final bool flipH;

  /// `0` keeps cropped dimension on that axis (or proportionally scales).
  final int targetWidthPx;
  final int targetHeightPx;
  final ImageResizeFit fitMode;
  final int dpi;

  /// `<= 0` disables KB ceiling and encodes with [jpegQuality].
  final int targetMaxKb;
  final int jpegQuality;
  final bool allowDownscaleForKb;
  final ImageOutputFormat outputFormat;

  final double brightness; // -0.30 .. 0.30
  final double contrast; // 0.70 .. 1.40
  final double saturation; // 0.0 .. 1.50
  final double sharpen; // 0.0 .. 1.0
  final bool whitenSignature;

  final bool showNameDop;
  final String personName;
  final String dopText;

  const ImageKbOptions({
    this.cropLeft = 0.0,
    this.cropTop = 0.0,
    this.cropRight = 1.0,
    this.cropBottom = 1.0,
    this.rotateTurns = 0,
    this.flipH = false,
    this.targetWidthPx = 276,
    this.targetHeightPx = 197,
    this.fitMode = ImageResizeFit.coverCrop,
    this.dpi = 200,
    this.targetMaxKb = 20,
    this.jpegQuality = 92,
    this.allowDownscaleForKb = false,
    this.outputFormat = ImageOutputFormat.jpg,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.sharpen = 0.0,
    this.whitenSignature = false,
    this.showNameDop = false,
    this.personName = '',
    this.dopText = '',
  });

  bool get isCropIdentity =>
      cropLeft <= 0.001 &&
      cropTop <= 0.001 &&
      cropRight >= 0.999 &&
      cropBottom >= 0.999;

  ImageKbOptions copyWith({
    double? cropLeft,
    double? cropTop,
    double? cropRight,
    double? cropBottom,
    int? rotateTurns,
    bool? flipH,
    int? targetWidthPx,
    int? targetHeightPx,
    ImageResizeFit? fitMode,
    int? dpi,
    int? targetMaxKb,
    int? jpegQuality,
    bool? allowDownscaleForKb,
    ImageOutputFormat? outputFormat,
    double? brightness,
    double? contrast,
    double? saturation,
    double? sharpen,
    bool? whitenSignature,
    bool? showNameDop,
    String? personName,
    String? dopText,
  }) =>
      ImageKbOptions(
        cropLeft: cropLeft ?? this.cropLeft,
        cropTop: cropTop ?? this.cropTop,
        cropRight: cropRight ?? this.cropRight,
        cropBottom: cropBottom ?? this.cropBottom,
        rotateTurns: rotateTurns ?? this.rotateTurns,
        flipH: flipH ?? this.flipH,
        targetWidthPx: targetWidthPx ?? this.targetWidthPx,
        targetHeightPx: targetHeightPx ?? this.targetHeightPx,
        fitMode: fitMode ?? this.fitMode,
        dpi: dpi ?? this.dpi,
        targetMaxKb: targetMaxKb ?? this.targetMaxKb,
        jpegQuality: jpegQuality ?? this.jpegQuality,
        allowDownscaleForKb: allowDownscaleForKb ?? this.allowDownscaleForKb,
        outputFormat: outputFormat ?? this.outputFormat,
        brightness: brightness ?? this.brightness,
        contrast: contrast ?? this.contrast,
        saturation: saturation ?? this.saturation,
        sharpen: sharpen ?? this.sharpen,
        whitenSignature: whitenSignature ?? this.whitenSignature,
        showNameDop: showNameDop ?? this.showNameDop,
        personName: personName ?? this.personName,
        dopText: dopText ?? this.dopText,
      );
}

class ProcessedImageResult {
  final Uint8List bytes;
  final Uint8List previewJpgBytes;
  final String ext;
  final int widthPx;
  final int heightPx;
  final int sizeBytes;
  final int usedQuality;
  final bool hitTargetKb;
  final int inputWidthPx;
  final int inputHeightPx;
  final int inputSizeBytes;

  const ProcessedImageResult({
    required this.bytes,
    required this.previewJpgBytes,
    required this.ext,
    required this.widthPx,
    required this.heightPx,
    required this.sizeBytes,
    required this.usedQuality,
    required this.hitTargetKb,
    required this.inputWidthPx,
    required this.inputHeightPx,
    required this.inputSizeBytes,
  });

  double get sizeKb => sizeBytes / 1024.0;
  double get inputSizeKb => inputSizeBytes / 1024.0;
}

/// Patches JPEG APP0 JFIF density bytes (`units = 1 DPI`, `Xdensity`, `Ydensity`)
/// when a standard JFIF header is present, leaving non-JFIF streams untouched.
Uint8List patchJpegJfifDpi(Uint8List jpgBytes, int dpi) {
  if (jpgBytes.length < 18) return jpgBytes;
  final isJfif = jpgBytes[0] == 0xFF &&
      jpgBytes[1] == 0xD8 &&
      jpgBytes[2] == 0xFF &&
      jpgBytes[3] == 0xE0 &&
      jpgBytes[6] == 0x4A && // J
      jpgBytes[7] == 0x46 && // F
      jpgBytes[8] == 0x49 && // I
      jpgBytes[9] == 0x46 && // F
      jpgBytes[10] == 0x00;
  if (!isJfif) return jpgBytes;

  final safeDpi = dpi.clamp(72, 600).toInt();
  final out = Uint8List.fromList(jpgBytes);
  out[13] = 1; // dots per inch
  out[14] = (safeDpi >> 8) & 0xFF;
  out[15] = safeDpi & 0xFF;
  out[16] = (safeDpi >> 8) & 0xFF;
  out[17] = safeDpi & 0xFF;
  return out;
}

img.Image _flattenOnWhite(img.Image src) {
  final bg = img.Image(width: src.width, height: src.height, numChannels: 3);
  img.fill(bg, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(bg, src);
  return bg;
}

img.Image _cleanSignaturePaper(img.Image src) {
  final out = img.Image.from(src);
  // Estimate 75th-percentile background brightness from subsampled grid
  final lums = <int>[];
  final stepX = math.max(1, out.width ~/ 24);
  final stepY = math.max(1, out.height ~/ 16);
  for (var y = 0; y < out.height; y += stepY) {
    for (var x = 0; x < out.width; x += stepX) {
      final px = out.getPixel(x, y);
      lums.add((px.r.toInt() * 30 + px.g.toInt() * 59 + px.b.toInt() * 11) ~/ 100);
    }
  }
  lums.sort();
  final bgLum = lums.isEmpty ? 200 : lums[(lums.length * 0.75).floor()];
  final whiteThresh = (bgLum - 26).clamp(115, 225).toDouble();

  for (var y = 0; y < out.height; y++) {
    for (var x = 0; x < out.width; x++) {
      final p = out.getPixel(x, y);
      final lum = p.r.toDouble() * 0.299 + p.g.toDouble() * 0.587 + p.b.toDouble() * 0.114;
      if (lum >= whiteThresh) {
        out.setPixelRgb(x, y, 255, 255, 255);
      } else {
        // Deepen ink strokes relative to paper threshold for crisp portal readability
        final factor = ((whiteThresh - lum) / math.max(24.0, whiteThresh)).clamp(0.0, 1.0).toDouble();
        final darken = 1.0 - factor * 0.55;
        final nr = (p.r.toDouble() * darken).round().clamp(0, 255).toInt();
        final ng = (p.g.toDouble() * darken).round().clamp(0, 255).toInt();
        final nb = (p.b.toDouble() * darken).round().clamp(0, 255).toInt();
        out.setPixelRgb(x, y, nr, ng, nb);
      }
    }
  }
  return out;
}

img.Image _applyToneAndSharpen(img.Image src, ImageKbOptions opts) {
  var working = src;
  final needTone = opts.brightness.abs() > 0.005 ||
      (opts.contrast - 1.0).abs() > 0.01 ||
      (opts.saturation - 1.0).abs() > 0.01;
  if (needTone) {
    final shift = opts.brightness * 255.0;
    final con = opts.contrast.clamp(0.70, 1.40).toDouble();
    final sat = opts.saturation.clamp(0.0, 1.50).toDouble();
    for (var y = 0; y < working.height; y++) {
      for (var x = 0; x < working.width; x++) {
        final px = working.getPixel(x, y);
        var r = px.r.toDouble() + shift;
        var g = px.g.toDouble() + shift;
        var b = px.b.toDouble() + shift;
        r = (r - 128.0) * con + 128.0;
        g = (g - 128.0) * con + 128.0;
        b = (b - 128.0) * con + 128.0;
        if ((sat - 1.0).abs() > 0.01) {
          final l = 0.299 * r + 0.587 * g + 0.114 * b;
          r = l + (r - l) * sat;
          g = l + (g - l) * sat;
          b = l + (b - l) * sat;
        }
        working.setPixelRgb(
          x,
          y,
          r.round().clamp(0, 255).toInt(),
          g.round().clamp(0, 255).toInt(),
          b.round().clamp(0, 255).toInt(),
        );
      }
    }
  }

  final amount = opts.sharpen.clamp(0.0, 1.0).toDouble();
  if (amount > 0.02 && working.width >= 3 && working.height >= 3) {
    final srcCopy = img.Image.from(working);
    final k = amount * 0.75;
    for (var y = 1; y < working.height - 1; y++) {
      for (var x = 1; x < working.width - 1; x++) {
        final c = srcCopy.getPixel(x, y);
        final t = srcCopy.getPixel(x, y - 1);
        final b = srcCopy.getPixel(x, y + 1);
        final l = srcCopy.getPixel(x - 1, y);
        final r = srcCopy.getPixel(x + 1, y);

        final nr = (c.r * (1.0 + 4.0 * k) - (t.r + b.r + l.r + r.r) * k)
            .round()
            .clamp(0, 255)
            .toInt();
        final ng = (c.g * (1.0 + 4.0 * k) - (t.g + b.g + l.g + r.g) * k)
            .round()
            .clamp(0, 255)
            .toInt();
        final nb = (c.b * (1.0 + 4.0 * k) - (t.b + b.b + l.b + r.b) * k)
            .round()
            .clamp(0, 255)
            .toInt();
        working.setPixelRgb(x, y, nr, ng, nb);
      }
    }
  }
  return working;
}

img.Image _resizeToTarget(img.Image src, int dstW, int dstH, ImageResizeFit fitMode) {
  if (src.width == dstW && src.height == dstH) return src;
  if (fitMode == ImageResizeFit.stretch) {
    return img.copyResize(
      src,
      width: dstW,
      height: dstH,
      interpolation: img.Interpolation.cubic,
    );
  }
  if (fitMode == ImageResizeFit.containWhite) {
    final scale = math.min(dstW / src.width, dstH / src.height);
    final rw = math.max(8, (src.width * scale).round());
    final rh = math.max(8, (src.height * scale).round());
    final scaled = img.copyResize(
      src,
      width: rw,
      height: rh,
      interpolation: img.Interpolation.cubic,
    );
    final canvas = img.Image(width: dstW, height: dstH, numChannels: 3);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(
      canvas,
      scaled,
      dstX: (dstW - rw) ~/ 2,
      dstY: (dstH - rh) ~/ 2,
    );
    return canvas;
  }
  // coverCrop: center crop cleanly to exact aspect ratio before cubic resize
  final targetAspect = dstW / dstH;
  final srcAspect = src.width / src.height;
  var cx = 0;
  var cy = 0;
  var cw = src.width;
  var ch = src.height;
  if (srcAspect > targetAspect) {
    cw = math.max(4, (src.height * targetAspect).round());
    cx = (src.width - cw) ~/ 2;
  } else if (srcAspect < targetAspect) {
    ch = math.max(4, (src.width / targetAspect).round());
    cy = (src.height - ch) ~/ 2;
  }
  final cropped = img.copyCrop(src, x: cx, y: cy, width: cw, height: ch);
  return img.copyResize(
    cropped,
    width: dstW,
    height: dstH,
    interpolation: img.Interpolation.cubic,
  );
}

void _paintNameDopStrip(img.Image canvas, String name, String dop) {
  final cleanName = winAnsi(name.trim().toUpperCase());
  final cleanDop = winAnsi(dop.trim());
  if (cleanName.isEmpty && cleanDop.isEmpty) return;

  final w = canvas.width;
  final h = canvas.height;
  final font = w >= 340 ? img.arial24 : img.arial14;
  final lineH = w >= 340 ? 22 : 14;
  final hasTwo = cleanName.isNotEmpty && cleanDop.isNotEmpty;
  final stripH = math
      .max(hasTwo ? lineH * 2 + 10 : lineH + 10, (h * 0.16).round())
      .clamp(18, math.max(18, h ~/ 2))
      .toInt();
  final y0 = h - stripH;

  img.fillRect(
    canvas,
    x1: 0,
    y1: y0,
    x2: w - 1,
    y2: h - 1,
    color: img.ColorRgb8(255, 255, 255),
  );
  img.drawLine(
    canvas,
    x1: 0,
    y1: y0,
    x2: w - 1,
    y2: y0,
    color: img.ColorRgb8(203, 213, 225),
  );

  void centered(String txt, int y) {
    var tw = 0;
    for (final ch in txt.codeUnits) {
      tw += font.characters[ch]?.xAdvance ?? (font.size ~/ 2);
    }
    final x = math.max<int>(4, (w - tw) ~/ 2);
    img.drawString(
      canvas,
      txt,
      font: font,
      x: x,
      y: y,
      color: img.ColorRgb8(15, 23, 42),
    );
  }

  if (hasTwo) {
    final startY = y0 + math.max<int>(2, (stripH - lineH * 2 - 2) ~/ 2);
    centered(cleanName, startY);
    centered(cleanDop, startY + lineH + 2);
  } else {
    final startY = y0 + math.max<int>(2, (stripH - lineH) ~/ 2);
    centered(cleanName.isNotEmpty ? cleanName : cleanDop, startY);
  }
}

(Uint8List, int, bool) _encodeJpgWithTargetKb(
  img.Image image, {
  required int dpi,
  required int targetMaxKb,
  required int fixedQuality,
  required bool allowDownscale,
}) {
  if (targetMaxKb <= 0) {
    final q = fixedQuality.clamp(10, 100).toInt();
    final raw = Uint8List.fromList(img.encodeJpg(image, quality: q));
    return (patchJpegJfifDpi(raw, dpi), q, true);
  }

  final maxBytes = targetMaxKb * 1024;
  var working = image;
  final scales = allowDownscale ? const [1.0, 0.88, 0.76, 0.64, 0.52, 0.40] : const [1.0];

  Uint8List? bestOver;
  var bestOverQ = 10;

  for (final s in scales) {
    if (s < 1.0) {
      final nw = math.max(32, (image.width * s).round());
      final nh = math.max(32, (image.height * s).round());
      working = img.copyResize(
        image,
        width: nw,
        height: nh,
        interpolation: img.Interpolation.cubic,
      );
    }

    // Binary search highest JPEG quality whose size <= maxBytes
    var lo = 10;
    var hi = 98;
    Uint8List? bestFit;
    var bestFitQ = 10;

    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final candidate = patchJpegJfifDpi(
        Uint8List.fromList(img.encodeJpg(working, quality: mid)),
        dpi,
      );
      if (candidate.length <= maxBytes) {
        bestFit = candidate;
        bestFitQ = mid;
        lo = mid + 1;
      } else {
        bestOver = candidate;
        bestOverQ = mid;
        hi = mid - 1;
      }
    }
    if (bestFit != null) {
      return (bestFit, bestFitQ, true);
    }
  }

  final fallback = bestOver ??
      patchJpegJfifDpi(
        Uint8List.fromList(img.encodeJpg(working, quality: 10)),
        dpi,
      );
  return (fallback, bestOverQ, fallback.length <= maxBytes);
}

Future<ProcessedImageResult> processImageForKbAndPreset(
  Uint8List inputBytes, {
  ImageKbOptions opts = const ImageKbOptions(),
}) async {
  final decoded = img.decodeImage(inputBytes);
  if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
    failUser('Could not read image. Pick a valid JPG, PNG, or WebP photo.');
  }

  var working = img.bakeOrientation(decoded);
  final inW = working.width;
  final inH = working.height;

  final turns = ((opts.rotateTurns % 4) + 4) % 4;
  if (turns != 0) {
    working = img.copyRotate(working, angle: turns * 90);
  }
  if (opts.flipH) {
    working = img.flipHorizontal(working);
  }

  if (!opts.isCropIdentity && working.width >= 2 && working.height >= 2) {
    final l = opts.cropLeft.clamp(0.0, 0.94).toDouble();
    final t = opts.cropTop.clamp(0.0, 0.94).toDouble();
    final r = opts.cropRight.clamp(l + 0.05, 1.0).toDouble();
    final b = opts.cropBottom.clamp(t + 0.05, 1.0).toDouble();
    final x0 = (l * working.width).round().clamp(0, math.max(0, working.width - 2)).toInt();
    final y0 = (t * working.height).round().clamp(0, math.max(0, working.height - 2)).toInt();
    final cw = math
        .max(2, ((r - l) * working.width).round())
        .clamp(1, working.width - x0)
        .toInt();
    final ch = math
        .max(2, ((b - t) * working.height).round())
        .clamp(1, working.height - y0)
        .toInt();
    working = img.copyCrop(working, x: x0, y: y0, width: cw, height: ch);
  }

  if (opts.outputFormat != ImageOutputFormat.png || opts.whitenSignature) {
    working = _flattenOnWhite(working);
  }

  if (opts.whitenSignature) {
    working = _cleanSignaturePaper(working);
  }
  working = _applyToneAndSharpen(working, opts);

  int dstW = opts.targetWidthPx;
  int dstH = opts.targetHeightPx;
  if (dstW <= 0 && dstH <= 0) {
    dstW = working.width;
    dstH = working.height;
  } else if (dstW > 0 && dstH <= 0) {
    dstH = math.max(16, (working.height * (dstW / working.width)).round());
  } else if (dstH > 0 && dstW <= 0) {
    dstW = math.max(16, (working.width * (dstH / working.height)).round());
  }
  dstW = dstW.clamp(16, 4096).toInt();
  dstH = dstH.clamp(16, 4096).toInt();

  working = _resizeToTarget(working, dstW, dstH, opts.fitMode);

  if (opts.showNameDop) {
    _paintNameDopStrip(working, opts.personName, opts.dopText);
  }

  final previewJpg = patchJpegJfifDpi(
    Uint8List.fromList(img.encodeJpg(working, quality: 92)),
    opts.dpi,
  );

  if (opts.outputFormat == ImageOutputFormat.png) {
    var outPng = Uint8List.fromList(img.encodePng(working));
    var outW = working.width;
    var outH = working.height;
    var hit = opts.targetMaxKb <= 0 || outPng.length <= opts.targetMaxKb * 1024;
    if (!hit && opts.allowDownscaleForKb) {
      final maxBytes = opts.targetMaxKb * 1024;
      for (final s in const [0.85, 0.72, 0.58, 0.45]) {
        final scaled = img.copyResize(
          working,
          width: math.max(32, (working.width * s).round()),
          height: math.max(32, (working.height * s).round()),
          interpolation: img.Interpolation.cubic,
        );
        final cand = Uint8List.fromList(img.encodePng(scaled));
        outPng = cand;
        outW = scaled.width;
        outH = scaled.height;
        if (cand.length <= maxBytes) {
          hit = true;
          break;
        }
      }
    }
    return ProcessedImageResult(
      bytes: outPng,
      previewJpgBytes: previewJpg,
      ext: 'png',
      widthPx: outW,
      heightPx: outH,
      sizeBytes: outPng.length,
      usedQuality: 100,
      hitTargetKb: hit,
      inputWidthPx: inW,
      inputHeightPx: inH,
      inputSizeBytes: inputBytes.length,
    );
  }

  if (opts.outputFormat == ImageOutputFormat.pdf) {
    final safeDpi = opts.dpi.clamp(72, 600).toInt();
    final (imgBytes, usedQ, _) = _encodeJpgWithTargetKb(
      working,
      dpi: safeDpi,
      targetMaxKb: opts.targetMaxKb > 0 ? math.max(8, opts.targetMaxKb - 4) : 0,
      fixedQuality: opts.jpegQuality,
      allowDownscale: opts.allowDownscaleForKb,
    );
    final decodedOut = img.decodeImage(imgBytes) ?? working;
    final wPt = (decodedOut.width * 72.0 / safeDpi).clamp(72.0, 2400.0).toDouble();
    final hPt = (decodedOut.height * 72.0 / safeDpi).clamp(72.0, 2400.0).toDouble();
    final doc = pw.Document(compress: true);
    final mem = pw.MemoryImage(imgBytes);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(wPt, hPt),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Center(child: pw.Image(mem, fit: pw.BoxFit.contain)),
      ),
    );
    final pdfBytes = Uint8List.fromList(await doc.save());
    return ProcessedImageResult(
      bytes: pdfBytes,
      previewJpgBytes: previewJpg,
      ext: 'pdf',
      widthPx: decodedOut.width,
      heightPx: decodedOut.height,
      sizeBytes: pdfBytes.length,
      usedQuality: usedQ,
      hitTargetKb: opts.targetMaxKb <= 0 || pdfBytes.length <= opts.targetMaxKb * 1024,
      inputWidthPx: inW,
      inputHeightPx: inH,
      inputSizeBytes: inputBytes.length,
    );
  }

  // Default: JPG with optional JFIF DPI patch + binary KB compression
  final (jpgBytes, usedQ, hit) = _encodeJpgWithTargetKb(
    working,
    dpi: opts.dpi,
    targetMaxKb: opts.targetMaxKb,
    fixedQuality: opts.jpegQuality,
    allowDownscale: opts.allowDownscaleForKb,
  );
  final finalDecoded = img.decodeImage(jpgBytes) ?? working;
  return ProcessedImageResult(
    bytes: jpgBytes,
    previewJpgBytes: jpgBytes,
    ext: 'jpg',
    widthPx: finalDecoded.width,
    heightPx: finalDecoded.height,
    sizeBytes: jpgBytes.length,
    usedQuality: usedQ,
    hitTargetKb: hit,
    inputWidthPx: inW,
    inputHeightPx: inH,
    inputSizeBytes: inputBytes.length,
  );
}
