import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'geometry.dart';
import 'models.dart';

/// Pure-Dart Photo & Signature Joiner engine modeled on ProCscTools Web + Extra Upgrades.

enum JoinBorderStyle { none, solid, dashed, dotted }

enum JoinOutputFormat { png, jpg }

class ExamJoinPreset {
  final String id;
  final String name;
  final String category;
  final int width;
  final int height;

  const ExamJoinPreset({
    required this.id,
    required this.name,
    required this.category,
    required this.width,
    required this.height,
  });

  String get sizeLabel => '$width × $height px';
}

const List<ExamJoinPreset> examJoinPresets = [
  ExamJoinPreset(
    id: 'std_295x360',
    name: 'Standard (Most Common)',
    category: 'General',
    width: 295,
    height: 360,
  ),
  ExamJoinPreset(
    id: 'dsssb_photo',
    name: 'DSSSB Photo',
    category: 'DSSSB',
    width: 413,
    height: 531,
  ),
  ExamJoinPreset(
    id: 'dsssb_sign',
    name: 'DSSSB Signature',
    category: 'DSSSB',
    width: 827,
    height: 1063,
  ),
  ExamJoinPreset(
    id: 'dsssb_thumb',
    name: 'DSSSB Thumb',
    category: 'DSSSB',
    width: 315,
    height: 405,
  ),
  ExamJoinPreset(
    id: 'bank_photo',
    name: 'Bank Photo (IBPS / SBI)',
    category: 'Bank',
    width: 200,
    height: 230,
  ),
  ExamJoinPreset(
    id: 'bank_sign',
    name: 'Bank Signature (IBPS / SBI)',
    category: 'Bank',
    width: 450,
    height: 230,
  ),
  ExamJoinPreset(
    id: 'upsc_photo',
    name: 'UPSC Photo',
    category: 'UPSC',
    width: 450,
    height: 450,
  ),
  ExamJoinPreset(
    id: 'upsc_sign',
    name: 'UPSC Signature',
    category: 'UPSC',
    width: 500,
    height: 350,
  ),
  ExamJoinPreset(
    id: 'upsssc_photo',
    name: 'UPSSSC OTR Photo',
    category: 'UPSSSC',
    width: 200,
    height: 200,
  ),
  ExamJoinPreset(
    id: 'upsssc_sign',
    name: 'UPSSSC OTR Signature',
    category: 'UPSSSC',
    width: 220,
    height: 150,
  ),
  ExamJoinPreset(
    id: 'mppeb_sheet',
    name: 'MPPEB / PEB Profile Sheet',
    category: 'MPPEB',
    width: 800,
    height: 700,
  ),
  ExamJoinPreset(
    id: 'print_8x12',
    name: '8 × 12 Photo',
    category: 'Print',
    width: 590,
    height: 826,
  ),
  ExamJoinPreset(
    id: 'print_13x19',
    name: '13 × 19 Portrait Photo',
    category: 'Print',
    width: 961,
    height: 1417,
  ),
  ExamJoinPreset(
    id: 'print_19x13',
    name: '19 × 13 Landscape Photo',
    category: 'Print',
    width: 1417,
    height: 961,
  ),
];

class JoinCropBox {
  final double left;
  final double top;
  final double right;
  final double bottom;
  final int rotateTurns;

  const JoinCropBox({
    this.left = 0.0,
    this.top = 0.0,
    this.right = 1.0,
    this.bottom = 1.0,
    this.rotateTurns = 0,
  });

  bool get isIdentity =>
      left <= 0.001 &&
      top <= 0.001 &&
      right >= 0.999 &&
      bottom >= 0.999 &&
      (rotateTurns % 4) == 0;

  JoinCropBox copyWith({
    double? left,
    double? top,
    double? right,
    double? bottom,
    int? rotateTurns,
  }) =>
      JoinCropBox(
        left: left ?? this.left,
        top: top ?? this.top,
        right: right ?? this.right,
        bottom: bottom ?? this.bottom,
        rotateTurns: rotateTurns ?? this.rotateTurns,
      );
}

class PhotoSignOptions {
  final int width;
  final int height;
  final bool sideBySide;
  final int signSharePct; // 20..50
  final JoinBorderStyle borderStyle;
  final int borderWidth; // 1..12
  final int borderColorRgb; // 0x00RRGGBB or 0xAARRGGBB
  final int borderRadiusPx; // 0..40
  final bool showDivider;
  final bool whitenSignature;
  final bool coverPhoto;
  final bool showNameDop;
  final String personName;
  final String dopText;
  final JoinCropBox photoCrop;
  final JoinCropBox signCrop;
  final JoinOutputFormat format;
  final int? maxKb;

  const PhotoSignOptions({
    this.width = 295,
    this.height = 360,
    this.sideBySide = false,
    this.signSharePct = 40,
    this.borderStyle = JoinBorderStyle.solid,
    this.borderWidth = 3,
    this.borderColorRgb = 0xFFB91C1C,
    this.borderRadiusPx = 0,
    this.showDivider = true,
    this.whitenSignature = true,
    this.coverPhoto = true,
    this.showNameDop = false,
    this.personName = '',
    this.dopText = '',
    this.photoCrop = const JoinCropBox(),
    this.signCrop = const JoinCropBox(),
    this.format = JoinOutputFormat.png,
    this.maxKb,
  });

  PhotoSignOptions copyWith({
    int? width,
    int? height,
    bool? sideBySide,
    int? signSharePct,
    JoinBorderStyle? borderStyle,
    int? borderWidth,
    int? borderColorRgb,
    int? borderRadiusPx,
    bool? showDivider,
    bool? whitenSignature,
    bool? coverPhoto,
    bool? showNameDop,
    String? personName,
    String? dopText,
    JoinCropBox? photoCrop,
    JoinCropBox? signCrop,
    JoinOutputFormat? format,
    int? maxKb,
    bool clearMaxKb = false,
  }) =>
      PhotoSignOptions(
        width: width ?? this.width,
        height: height ?? this.height,
        sideBySide: sideBySide ?? this.sideBySide,
        signSharePct: signSharePct ?? this.signSharePct,
        borderStyle: borderStyle ?? this.borderStyle,
        borderWidth: borderWidth ?? this.borderWidth,
        borderColorRgb: borderColorRgb ?? this.borderColorRgb,
        borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
        showDivider: showDivider ?? this.showDivider,
        whitenSignature: whitenSignature ?? this.whitenSignature,
        coverPhoto: coverPhoto ?? this.coverPhoto,
        showNameDop: showNameDop ?? this.showNameDop,
        personName: personName ?? this.personName,
        dopText: dopText ?? this.dopText,
        photoCrop: photoCrop ?? this.photoCrop,
        signCrop: signCrop ?? this.signCrop,
        format: format ?? this.format,
        maxKb: clearMaxKb ? null : (maxKb ?? this.maxKb),
      );
}

class JoinedPhotoSignResult {
  final Uint8List bytes;
  final int width;
  final int height;
  final JoinOutputFormat format;

  const JoinedPhotoSignResult({
    required this.bytes,
    required this.width,
    required this.height,
    required this.format,
  });

  String get ext => format == JoinOutputFormat.jpg ? 'jpg' : 'png';
}

img.Image _decodeBaked(Uint8List bytes, String label) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
    failUser('Could not read $label image. Try another JPG or PNG.');
  }
  return img.bakeOrientation(decoded);
}

img.Image _applyCropBox(img.Image src, JoinCropBox box) {
  var out = src;
  final turns = ((box.rotateTurns % 4) + 4) % 4;
  if (turns != 0) {
    out = img.copyRotate(out, angle: turns * 90);
  }
  final l = box.left.clamp(0.0, 0.95).toDouble();
  final t = box.top.clamp(0.0, 0.95).toDouble();
  final r = box.right.clamp(l + 0.04, 1.0).toDouble();
  final b = box.bottom.clamp(t + 0.04, 1.0).toDouble();
  if (out.width < 2 || out.height < 2 ||
      (l <= 0.001 && t <= 0.001 && r >= 0.999 && b >= 0.999)) {
    return out;
  }
  final maxX = math.max(0, out.width - 2);
  final maxY = math.max(0, out.height - 2);
  final x0 = (l * out.width).round().clamp(0, maxX).toInt();
  final y0 = (t * out.height).round().clamp(0, maxY).toInt();
  final cw = math.max(2, ((r - l) * out.width).round()).clamp(1, out.width - x0).toInt();
  final ch = math.max(2, ((b - t) * out.height).round()).clamp(1, out.height - y0).toInt();
  return img.copyCrop(out, x: x0, y: y0, width: cw, height: ch);
}

/// Cleans off-white/shadowed paper background from scanned or photographed
/// signatures while keeping black/blue pen strokes crisp and legible.
img.Image cleanSignatureBackground(img.Image src) {
  final out = img.Image.from(src);
  // Estimate paper luminance using 85th percentile across a coarse grid.
  final lums = <int>[];
  final stepX = math.max(1, out.width ~/ 28);
  final stepY = math.max(1, out.height ~/ 20);
  for (var y = 0; y < out.height; y += stepY) {
    for (var x = 0; x < out.width; x += stepX) {
      final p = out.getPixel(x, y);
      if (p.a.toInt() < 32) {
        lums.add(255);
      } else {
        final lum = (p.r.toInt() * 30 + p.g.toInt() * 59 + p.b.toInt() * 11) ~/ 100;
        lums.add(lum);
      }
    }
  }
  lums.sort();
  final paperLum = lums.isEmpty ? 220 : lums[(lums.length * 80) ~/ 100];
  final whiteThresh = math.max(135, paperLum - 28);

  for (var y = 0; y < out.height; y++) {
    for (var x = 0; x < out.width; x++) {
      final p = out.getPixel(x, y);
      final a = p.a.toInt();
      if (a < 24) {
        p.setRgba(255, 255, 255, 255);
        continue;
      }
      final r = p.r.toInt();
      final g = p.g.toInt();
      final b = p.b.toInt();
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final lum = (r * 30 + g * 59 + b * 11) ~/ 100;
      final sat = maxC - minC;

      if (lum >= whiteThresh && sat < 45) {
        p.setRgba(255, 255, 255, 255);
      } else {
        // Slightly deepen ink strokes against white background.
        final factor = lum < whiteThresh ? 0.78 : 0.9;
        p.setRgba(
          (r * factor).round().clamp(0, 255).toInt(),
          (g * factor).round().clamp(0, 255).toInt(),
          (b * factor).round().clamp(0, 255).toInt(),
          255,
        );
      }
    }
  }
  return out;
}

void _drawZoneImage({
  required img.Image canvas,
  required img.Image src,
  required int dstX,
  required int dstY,
  required int zoneW,
  required int zoneH,
  required bool cover,
  int padPx = 0,
}) {
  if (zoneW <= 0 || zoneH <= 0) return;
  final innerW = math.max(4, zoneW - padPx * 2);
  final innerH = math.max(4, zoneH - padPx * 2);
  final srcRatio = src.width / src.height;
  final dstRatio = innerW / innerH;

  if (cover) {
    int cropW = src.width;
    int cropH = src.height;
    int cropX = 0;
    int cropY = 0;
    if (srcRatio > dstRatio) {
      cropW = math.max(2, (src.height * dstRatio).round());
      cropX = ((src.width - cropW) ~/ 2).clamp(0, src.width - cropW).toInt();
    } else if (srcRatio < dstRatio) {
      cropH = math.max(2, (src.width / dstRatio).round());
      cropY = ((src.height - cropH) ~/ 2).clamp(0, src.height - cropH).toInt();
    }
    final cropped = img.copyCrop(src, x: cropX, y: cropY, width: cropW, height: cropH);
    final scaled = img.copyResize(
      cropped,
      width: zoneW,
      height: zoneH,
      interpolation: img.Interpolation.cubic,
    );
    _blitOpaque(canvas, scaled, dstX, dstY);
  } else {
    int targetW;
    int targetH;
    if (srcRatio > dstRatio) {
      targetW = innerW;
      targetH = math.max(2, (innerW / srcRatio).round());
    } else {
      targetH = innerH;
      targetW = math.max(2, (innerH * srcRatio).round());
    }
    final scaled = img.copyResize(
      src,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.cubic,
    );
    final ox = dstX + padPx + (innerW - targetW) ~/ 2;
    final oy = dstY + padPx + (innerH - targetH) ~/ 2;
    _blitOpaque(canvas, scaled, ox, oy);
  }
}

void _blitOpaque(img.Image canvas, img.Image src, int ox, int oy) {
  for (var y = 0; y < src.height; y++) {
    final dy = oy + y;
    if (dy < 0 || dy >= canvas.height) continue;
    for (var x = 0; x < src.width; x++) {
      final dx = ox + x;
      if (dx < 0 || dx >= canvas.width) continue;
      final sp = src.getPixel(x, y);
      final a = sp.a.toInt();
      if (a >= 250) {
        canvas.setPixelRgb(dx, dy, sp.r.toInt(), sp.g.toInt(), sp.b.toInt());
      } else if (a > 0) {
        final dp = canvas.getPixel(dx, dy);
        final inv = 255 - a;
        canvas.setPixelRgb(
          dx,
          dy,
          (sp.r.toInt() * a + dp.r.toInt() * inv) ~/ 255,
          (sp.g.toInt() * a + dp.g.toInt() * inv) ~/ 255,
          (sp.b.toInt() * a + dp.b.toInt() * inv) ~/ 255,
        );
      }
    }
  }
}

void _drawNameDopOnZone(
  img.Image canvas, {
  required int zoneX,
  required int zoneY,
  required int zoneW,
  required int zoneH,
  required String name,
  required String dop,
}) {
  final cleanName = winAnsi(name.trim().toUpperCase());
  final cleanDop = winAnsi(dop.trim());
  if (cleanName.isEmpty && cleanDop.isEmpty) return;

  final font = zoneW >= 320 ? img.arial24 : img.arial14;
  final lineH = zoneW >= 320 ? 22 : 13;
  final hasTwo = cleanName.isNotEmpty && cleanDop.isNotEmpty;
  final stripH = math.max(
    hasTwo ? lineH * 2 + 8 : lineH + 8,
    (zoneH * 0.16).round(),
  ).clamp(18, math.max(18, zoneH ~/ 2)).toInt();

  final y0 = zoneY + zoneH - stripH;
  img.fillRect(
    canvas,
    x1: zoneX,
    y1: y0,
    x2: zoneX + zoneW - 1,
    y2: zoneY + zoneH - 1,
    color: img.ColorRgb8(255, 255, 255),
  );
  img.drawLine(
    canvas,
    x1: zoneX,
    y1: y0,
    x2: zoneX + zoneW - 1,
    y2: y0,
    color: img.ColorRgb8(203, 213, 225),
  );

  void centered(String txt, int y) {
    var tw = 0;
    for (final ch in txt.codeUnits) {
      tw += font.characters[ch]?.xAdvance ?? (font.size ~/ 2);
    }
    final x = zoneX + math.max<int>(4, (zoneW - tw) ~/ 2);
    img.drawString(canvas, txt, font: font, x: x, y: y, color: img.ColorRgb8(15, 23, 42));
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

void _applyCornerMaskAndBorder(
  img.Image canvas, {
  required JoinBorderStyle style,
  required int borderWidth,
  required int borderColorRgb,
  required int radiusPx,
}) {
  final w = canvas.width;
  final h = canvas.height;
  final r = radiusPx.clamp(0, math.min(w, h) ~/ 2 - 1).toDouble();
  final bw = style == JoinBorderStyle.none
      ? 0.0
      : borderWidth.clamp(1, math.max(1, math.min(w, h) ~/ 10)).toDouble();
  if (r <= 0.5 && bw <= 0) return;

  final br = (borderColorRgb >> 16) & 0xFF;
  final bg = (borderColorRgb >> 8) & 0xFF;
  final bb = borderColorRgb & 0xFF;

  final cx = w / 2.0;
  final cy = h / 2.0;
  final halfW = cx;
  final halfH = cy;
  final dashCycle = math.max(10.0, bw * 4.5);
  final dashOn = dashCycle * 0.62;
  final dotStep = math.max(6.0, bw * 2.4);

  for (var y = 0; y < h; y++) {
    final py = (y + 0.5) - cy;
    final ay = py.abs() - (halfH - r);
    for (var x = 0; x < w; x++) {
      final px = (x + 0.5) - cx;
      final ax = px.abs() - (halfW - r);

      final qx = ax > 0 ? ax : 0.0;
      final qy = ay > 0 ? ay : 0.0;
      final outDist = math.sqrt(qx * qx + qy * qy);
      final inDist = math.min(math.max(ax, ay), 0.0);
      final sdf = outDist + inDist - r; // < 0 inside, > 0 outside

      if (sdf > 0.5) {
        // Clip outside rounded corners cleanly to pure white background.
        canvas.setPixelRgb(x, y, 255, 255, 255);
        continue;
      }

      if (bw > 0 && sdf >= -bw) {
        var paint = false;
        if (style == JoinBorderStyle.solid) {
          paint = true;
        } else {
          // Perimeter coordinate for dashed/dotted rhythm
          final theta = math.atan2(py, px) + math.pi;
          final approxPerim = 2.0 * (w + h);
          final pos = (theta / (2.0 * math.pi)) * approxPerim;
          if (style == JoinBorderStyle.dashed) {
            paint = (pos % dashCycle) < dashOn;
          } else if (style == JoinBorderStyle.dotted) {
            paint = (pos % dotStep) < math.max(2.0, bw * 1.15);
          }
        }
        if (paint) {
          canvas.setPixelRgb(x, y, br, bg, bb);
        }
      }
    }
  }
}

Uint8List _encodeWithOptionalKbCap(
  img.Image rendered, {
  required JoinOutputFormat format,
  int? maxKb,
}) {
  if (format == JoinOutputFormat.png) {
    final png = Uint8List.fromList(img.encodePng(rendered));
    if (maxKb == null || maxKb <= 0 || png.length <= maxKb * 1024) {
      return png;
    }
    final target = maxKb * 1024;
    for (final scale in [0.85, 0.72, 0.6, 0.48]) {
      final shrunk = img.copyResize(
        rendered,
        width: math.max(64, (rendered.width * scale).round()),
        height: math.max(64, (rendered.height * scale).round()),
        interpolation: img.Interpolation.cubic,
      );
      final candidate = Uint8List.fromList(img.encodePng(shrunk));
      if (candidate.length <= target) return candidate;
    }
    return png;
  }

  if (maxKb == null || maxKb <= 0) {
    return Uint8List.fromList(img.encodeJpg(rendered, quality: 94));
  }
  final target = maxKb * 1024;
  var working = rendered;
  for (final scale in [1.0, 0.88, 0.75, 0.6]) {
    if (scale < 1.0) {
      working = img.copyResize(
        rendered,
        width: math.max(64, (rendered.width * scale).round()),
        height: math.max(64, (rendered.height * scale).round()),
        interpolation: img.Interpolation.cubic,
      );
    }
    for (var q = 92; q >= 24; q -= 8) {
      final jpg = Uint8List.fromList(img.encodeJpg(working, quality: q));
      if (jpg.length <= target) return jpg;
    }
  }
  return Uint8List.fromList(img.encodeJpg(working, quality: 24));
}

/// Renders the combined Photo + Signature image strictly offline in pure Dart.
JoinedPhotoSignResult joinPhotoAndSignatureBytes({
  required Uint8List photoBytes,
  required Uint8List signatureBytes,
  PhotoSignOptions opts = const PhotoSignOptions(),
}) {
  final w = opts.width.clamp(40, 3200).toInt();
  final h = opts.height.clamp(40, 3200).toInt();
  final signPct = opts.signSharePct.clamp(20, 50).toInt();

  var photo = _applyCropBox(_decodeBaked(photoBytes, 'photo'), opts.photoCrop);
  var sign = _applyCropBox(_decodeBaked(signatureBytes, 'signature'), opts.signCrop);
  if (opts.whitenSignature) {
    sign = cleanSignatureBackground(sign);
  }

  final canvas = img.Image(width: w, height: h);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

  if (opts.sideBySide) {
    final signW = ((w * signPct) / 100.0).round().clamp(16, w - 16).toInt();
    final photoW = w - signW;
    _drawZoneImage(
      canvas: canvas,
      src: photo,
      dstX: 0,
      dstY: 0,
      zoneW: photoW,
      zoneH: h,
      cover: opts.coverPhoto,
    );
    if (opts.showNameDop) {
      _drawNameDopOnZone(
        canvas,
        zoneX: 0,
        zoneY: 0,
        zoneW: photoW,
        zoneH: h,
        name: opts.personName,
        dop: opts.dopText,
      );
    }
    _drawZoneImage(
      canvas: canvas,
      src: sign,
      dstX: photoW,
      dstY: 0,
      zoneW: signW,
      zoneH: h,
      cover: false,
      padPx: math.max(2, (math.min(signW, h) * 0.04).round()),
    );
    if (opts.showDivider) {
      img.drawLine(
        canvas,
        x1: photoW,
        y1: 0,
        x2: photoW,
        y2: h - 1,
        color: img.ColorRgb8(203, 213, 225),
      );
    }
  } else {
    final signH = ((h * signPct) / 100.0).round().clamp(16, h - 16).toInt();
    final photoH = h - signH;
    _drawZoneImage(
      canvas: canvas,
      src: photo,
      dstX: 0,
      dstY: 0,
      zoneW: w,
      zoneH: photoH,
      cover: opts.coverPhoto,
    );
    if (opts.showNameDop) {
      _drawNameDopOnZone(
        canvas,
        zoneX: 0,
        zoneY: 0,
        zoneW: w,
        zoneH: photoH,
        name: opts.personName,
        dop: opts.dopText,
      );
    }
    _drawZoneImage(
      canvas: canvas,
      src: sign,
      dstX: 0,
      dstY: photoH,
      zoneW: w,
      zoneH: signH,
      cover: false,
      padPx: math.max(2, (math.min(w, signH) * 0.04).round()),
    );
    if (opts.showDivider) {
      img.drawLine(
        canvas,
        x1: 0,
        y1: photoH,
        x2: w - 1,
        y2: photoH,
        color: img.ColorRgb8(203, 213, 225),
      );
    }
  }

  _applyCornerMaskAndBorder(
    canvas,
    style: opts.borderStyle,
    borderWidth: opts.borderWidth,
    borderColorRgb: opts.borderColorRgb,
    radiusPx: opts.borderRadiusPx,
  );

  final outBytes = _encodeWithOptionalKbCap(
    canvas,
    format: opts.format,
    maxKb: opts.maxKb,
  );

  return JoinedPhotoSignResult(
    bytes: outBytes,
    width: canvas.width,
    height: canvas.height,
    format: opts.format,
  );
}
