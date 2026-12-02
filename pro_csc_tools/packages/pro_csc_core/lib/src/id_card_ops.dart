import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';
import 'qr_ops.dart';

/// Standard CR-80 ID Card dimensions matching `procsctools.in/tools/csc-id-card-maker/`.
const double idCardWidthMm = 86.0;
const double idCardHeightMm = 54.0;

enum IdCardTemplateId {
  royalBlue,
  saffron,
  emeraldGreen,
  govtGold,
  modernViolet,
  obsidianPremium,
  proCrimson,
}

enum IdCardOrientation { landscape, portrait }

class IdCardTemplateStyle {
  final IdCardTemplateId id;
  final String label;
  final String gradStartHex;
  final String gradEndHex;
  final String accentHex;
  final String badgeBgHex;
  final String badgeTextHex;
  final String qrHex;
  final String? borderHex;
  final bool goldTitle;

  const IdCardTemplateStyle({
    required this.id,
    required this.label,
    required this.gradStartHex,
    required this.gradEndHex,
    required this.accentHex,
    required this.badgeBgHex,
    required this.badgeTextHex,
    required this.qrHex,
    this.borderHex,
    this.goldTitle = false,
  });
}

const List<IdCardTemplateStyle> idCardTemplates = [
  IdCardTemplateStyle(
    id: IdCardTemplateId.royalBlue,
    label: 'Blue',
    gradStartHex: '#1E3A8A',
    gradEndHex: '#1E40AF',
    accentHex: '#93C5FD',
    badgeBgHex: '#3B5998',
    badgeTextHex: '#DBEAFE',
    qrHex: '#1E3A8A',
  ),
  IdCardTemplateStyle(
    id: IdCardTemplateId.saffron,
    label: 'Saffron',
    gradStartHex: '#9A3412',
    gradEndHex: '#C2410C',
    accentHex: '#FDBA74',
    badgeBgHex: '#B45309',
    badgeTextHex: '#FFEDD5',
    qrHex: '#9A3412',
  ),
  IdCardTemplateStyle(
    id: IdCardTemplateId.emeraldGreen,
    label: 'Green',
    gradStartHex: '#14532D',
    gradEndHex: '#15803D',
    accentHex: '#86EFAC',
    badgeBgHex: '#166534',
    badgeTextHex: '#DCFCE7',
    qrHex: '#14532D',
  ),
  IdCardTemplateStyle(
    id: IdCardTemplateId.govtGold,
    label: 'Govt.',
    gradStartHex: '#0F172A',
    gradEndHex: '#1E293B',
    accentHex: '#FBBF24',
    badgeBgHex: '#453214',
    badgeTextHex: '#FBBF24',
    qrHex: '#0F172A',
    borderHex: '#D97706',
  ),
  IdCardTemplateStyle(
    id: IdCardTemplateId.modernViolet,
    label: 'Modern',
    gradStartHex: '#4C1D95',
    gradEndHex: '#7C3AED',
    accentHex: '#C4B5FD',
    badgeBgHex: '#5B21B6',
    badgeTextHex: '#EDE9FE',
    qrHex: '#4C1D95',
  ),
  IdCardTemplateStyle(
    id: IdCardTemplateId.obsidianPremium,
    label: 'Premium',
    gradStartHex: '#0C0A1D',
    gradEndHex: '#1A1435',
    accentHex: '#FBBF24',
    badgeBgHex: '#F59E0B',
    badgeTextHex: '#0C0A1D',
    qrHex: '#0C0A1D',
    borderHex: '#FBBF24',
    goldTitle: true,
  ),
  IdCardTemplateStyle(
    id: IdCardTemplateId.proCrimson,
    label: 'Crimson',
    gradStartHex: '#2B0B10',
    gradEndHex: '#B91C1C',
    accentHex: '#FCA5A5',
    badgeBgHex: '#7F1D1D',
    badgeTextHex: '#FDE8EA',
    qrHex: '#B91C1C',
    borderHex: '#DC2626',
  ),
];

IdCardTemplateStyle idCardTemplateStyle(IdCardTemplateId id) {
  for (final t in idCardTemplates) {
    if (t.id == id) return t;
  }
  return idCardTemplates.first;
}

class IdCardData {
  final String roleTitle;
  final String badgeLabel;
  final String fullName;
  final String idNumber;
  final String centerName;
  final String mobile;
  final String email;
  final String address;
  final String issueDate;
  final String expiryDate;
  final String helpline;
  final String issuingAuthority;
  final String terms;
  final IdCardTemplateId template;
  final IdCardOrientation orientation;
  final Uint8List? photoBytes;
  final Uint8List? signatureBytes;

  const IdCardData({
    this.roleTitle = 'CSC VLE',
    this.badgeLabel = 'Identity Card',
    this.fullName = 'Rajesh Kumar',
    this.idNumber = 'CSC789012',
    this.centerName = 'Digital India Center',
    this.mobile = '9876543210',
    this.email = 'vle@digitalseva.in',
    this.address = '123, Main Road, New Delhi - 110001',
    this.issueDate = '26-06-2026',
    this.expiryDate = '26-06-2028',
    this.helpline = '1800-111-2222',
    this.issuingAuthority = 'CSC e-Governance Services India Ltd.',
    this.terms =
        'This ID card is the property of CSC e-Governance Services. It must be presented upon request. Unauthorized use is prohibited. Valid only with authorized signature and photo.',
    this.template = IdCardTemplateId.royalBlue,
    this.orientation = IdCardOrientation.landscape,
    this.photoBytes,
    this.signatureBytes,
  });

  IdCardData copyWith({
    String? roleTitle,
    String? badgeLabel,
    String? fullName,
    String? idNumber,
    String? centerName,
    String? mobile,
    String? email,
    String? address,
    String? issueDate,
    String? expiryDate,
    String? helpline,
    String? issuingAuthority,
    String? terms,
    IdCardTemplateId? template,
    IdCardOrientation? orientation,
    Uint8List? photoBytes,
    bool clearPhoto = false,
    Uint8List? signatureBytes,
    bool clearSignature = false,
  }) =>
      IdCardData(
        roleTitle: roleTitle ?? this.roleTitle,
        badgeLabel: badgeLabel ?? this.badgeLabel,
        fullName: fullName ?? this.fullName,
        idNumber: idNumber ?? this.idNumber,
        centerName: centerName ?? this.centerName,
        mobile: mobile ?? this.mobile,
        email: email ?? this.email,
        address: address ?? this.address,
        issueDate: issueDate ?? this.issueDate,
        expiryDate: expiryDate ?? this.expiryDate,
        helpline: helpline ?? this.helpline,
        issuingAuthority: issuingAuthority ?? this.issuingAuthority,
        terms: terms ?? this.terms,
        template: template ?? this.template,
        orientation: orientation ?? this.orientation,
        photoBytes: clearPhoto ? null : (photoBytes ?? this.photoBytes),
        signatureBytes:
            clearSignature ? null : (signatureBytes ?? this.signatureBytes),
      );
}

void validateIdCardData(IdCardData data) {
  if (data.fullName.trim().isEmpty) {
    failUser('Enter VLE / cardholder name.');
  }
  if (data.idNumber.trim().isEmpty) {
    failUser('Enter CSC ID / card number.');
  }
}

/// Generates JSON QR payload matching `procsctools.in/tools/csc-id-card-maker/`.
String buildIdCardQrPayload(IdCardData data) {
  final map = <String, String>{
    'name': data.fullName.trim().isEmpty ? 'VLE' : data.fullName.trim(),
    'id': data.idNumber.trim().isEmpty ? 'CSC' : data.idNumber.trim(),
    'center': data.centerName.trim().isEmpty ? 'Center' : data.centerName.trim(),
    'mobile': data.mobile.trim(),
    'email': data.email.trim(),
  };
  return jsonEncode(map);
}

// Standard ISO/IEC 15417 Code128 bar-space module patterns (values 0..106).
const List<String> _code128Patterns = [
  '212222', '222122', '222221', '121223', '121322', '131222', // 0-5
  '122213', '122312', '132212', '221213', '221312', '231212', // 6-11
  '112232', '122132', '122231', '113222', '123122', '123221', // 12-17
  '223211', '221132', '221231', '213212', '223112', '312131', // 18-23
  '311222', '321122', '321221', '312212', '322112', '322211', // 24-29
  '212123', '212321', '232121', '111323', '131123', '131321', // 30-35
  '112313', '132113', '132311', '211313', '231113', '231311', // 36-41
  '112133', '112331', '132131', '113123', '113321', '133121', // 42-47
  '313121', '211331', '231131', '213113', '213311', '213131', // 48-53
  '311123', '311321', '331121', '312113', '312311', '332111', // 54-59
  '314111', '221411', '431111', '111224', '111422', '121124', // 60-65
  '121421', '141122', '141221', '112214', '112412', '122114', // 66-71
  '122411', '142112', '142211', '241211', '221114', '413111', // 72-77
  '241112', '134111', '111242', '121142', '121241', '114212', // 78-83
  '124112', '124211', '411212', '421112', '421211', '212141', // 84-89
  '214121', '412121', '111143', '111341', '131141', '114113', // 90-95
  '114311', '411113', '411311', '113141', '114131', '311141', // 96-101
  '411131', '211412', '211214', '211232', '2331112', // 102-106 (Stop)
];

/// Encodes [rawValue] using ISO/IEC 15417 Code128 Subset B.
/// Returns 1D module flags where `true` represents a dark bar and `false` a light space.
List<bool> encodeCode128B(String rawValue) {
  final cleaned = rawValue
      .trim()
      .codeUnits
      .where((u) => u >= 32 && u <= 126)
      .map(String.fromCharCode)
      .join();
  final text = cleaned.isEmpty ? 'CSC000' : cleaned;

  const startB = 104;
  var checksum = startB;
  final codes = <int>[startB];
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i) - 32;
    codes.add(code);
    checksum += code * (i + 1);
  }
  codes.add(checksum % 103);
  codes.add(106); // Stop pattern (7 widths: 2331112)

  final modules = <bool>[];
  for (final code in codes) {
    final pattern = _code128Patterns[code];
    for (var i = 0; i < pattern.length; i++) {
      final isBar = i.isEven;
      final width = pattern.codeUnitAt(i) - 48;
      for (var k = 0; k < width; k++) {
        modules.add(isBar);
      }
    }
  }
  return modules;
}

class SignaturePoint {
  final double x;
  final double y;
  const SignaturePoint(this.x, this.y);
}

/// Rasterizes normalized (`0..1`) signature strokes onto a crisp transparent PNG.
Uint8List renderSignaturePngBytes(
  List<List<SignaturePoint>> strokes, {
  int width = 360,
  int height = 120,
  double strokeRadius = 2.6,
}) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));
  final ink = img.ColorRgba8(15, 23, 42, 255); // #0F172A slate dark ink
  final r = math.max(1, strokeRadius.round());

  for (final stroke in strokes) {
    if (stroke.isEmpty) continue;
    for (var i = 0; i < stroke.length; i++) {
      final p0 = stroke[i];
      final p1 = i + 1 < stroke.length ? stroke[i + 1] : p0;
      final x0 = (p0.x * width).clamp(0.0, width - 1.0).toDouble();
      final y0 = (p0.y * height).clamp(0.0, height - 1.0).toDouble();
      final x1 = (p1.x * width).clamp(0.0, width - 1.0).toDouble();
      final y1 = (p1.y * height).clamp(0.0, height - 1.0).toDouble();
      final steps = math.max(1, math.max((x1 - x0).abs(), (y1 - y0).abs()).ceil());
      for (var s = 0; s <= steps; s++) {
        final t = s / steps;
        final cx = (x0 + (x1 - x0) * t).round().clamp(0, width - 1).toInt();
        final cy = (y0 + (y1 - y0) * t).round().clamp(0, height - 1).toInt();
        img.fillCircle(canvas, x: cx, y: cy, radius: r, color: ink);
      }
    }
  }
  return Uint8List.fromList(img.encodePng(canvas));
}

(int r, int g, int b) _hexRgb(String hex) {
  final clean = hex.replaceAll('#', '').trim();
  if (clean.length != 6) return (30, 58, 138);
  final v = int.tryParse(clean, radix: 16) ?? 0x1E3A8A;
  return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
}

void _drawLinearGradient(
  img.Image canvas,
  (int r, int g, int b) startRgb,
  (int r, int g, int b) endRgb,
) {
  final w = canvas.width;
  final h = canvas.height;
  final denom = math.max(1.0, (w + h - 2).toDouble());
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final t = ((x + y) / denom).clamp(0.0, 1.0).toDouble();
      final r = (startRgb.$1 + (endRgb.$1 - startRgb.$1) * t).round().clamp(0, 255).toInt();
      final g = (startRgb.$2 + (endRgb.$2 - startRgb.$2) * t).round().clamp(0, 255).toInt();
      final b = (startRgb.$3 + (endRgb.$3 - startRgb.$3) * t).round().clamp(0, 255).toInt();
      canvas.setPixelRgba(x, y, r, g, b, 255);
    }
  }
}

void _drawCircleAvatar(
  img.Image canvas,
  Uint8List? photoBytes, {
  required int cx,
  required int cy,
  required int radius,
  required (int r, int g, int b) borderRgb,
}) {
  img.fillCircle(
    canvas,
    x: cx,
    y: cy,
    radius: radius + 4,
    color: img.ColorRgb8(borderRgb.$1, borderRgb.$2, borderRgb.$3),
  );
  img.fillCircle(
    canvas,
    x: cx,
    y: cy,
    radius: radius,
    color: img.ColorRgb8(226, 232, 240),
  );

  if (photoBytes == null || photoBytes.isEmpty) return;
  final decoded = img.decodeImage(photoBytes);
  if (decoded == null) return;
  final baked = img.bakeOrientation(decoded);
  final side = math.min(baked.width, baked.height);
  final cropX = ((baked.width - side) / 2).round().clamp(0, math.max(0, baked.width - 1)).toInt();
  final cropY = ((baked.height - side) / 2).round().clamp(0, math.max(0, baked.height - 1)).toInt();
  final square = img.copyCrop(baked, x: cropX, y: cropY, width: side, height: side);
  final diameter = radius * 2;
  final resized = img.copyResize(
    square,
    width: diameter,
    height: diameter,
    interpolation: img.Interpolation.cubic,
  );
  final r2 = radius * radius;
  for (var dy = -radius; dy < radius; dy++) {
    for (var dx = -radius; dx < radius; dx++) {
      if (dx * dx + dy * dy > r2) continue;
      final tx = (cx + dx).clamp(0, canvas.width - 1).toInt();
      final ty = (cy + dy).clamp(0, canvas.height - 1).toInt();
      final sx = (dx + radius).clamp(0, resized.width - 1).toInt();
      final sy = (dy + radius).clamp(0, resized.height - 1).toInt();
      final px = resized.getPixel(sx, sy);
      canvas.setPixelRgb(tx, ty, px.r.toInt(), px.g.toInt(), px.b.toInt());
    }
  }
}

void _drawQrBlock(
  img.Image canvas,
  QrMatrixData matrix, {
  required int x,
  required int y,
  required int size,
  required (int r, int g, int b) fgRgb,
}) {
  img.fillRect(
    canvas,
    x1: x - 6,
    y1: y - 6,
    x2: x + size + 6,
    y2: y + size + 6,
    color: img.ColorRgb8(255, 255, 255),
  );
  final count = matrix.moduleCount;
  if (count <= 0) return;
  final cell = size / count;
  final fg = img.ColorRgb8(fgRgb.$1, fgRgb.$2, fgRgb.$3);
  for (var r = 0; r < count; r++) {
    for (var c = 0; c < count; c++) {
      if (!matrix.isDark(r, c)) continue;
      final px1 = (x + c * cell).floor().clamp(0, canvas.width - 1).toInt();
      final py1 = (y + r * cell).floor().clamp(0, canvas.height - 1).toInt();
      final px2 = (x + (c + 1) * cell).ceil().clamp(px1 + 1, canvas.width).toInt();
      final py2 = (y + (r + 1) * cell).ceil().clamp(py1 + 1, canvas.height).toInt();
      img.fillRect(canvas, x1: px1, y1: py1, x2: px2 - 1, y2: py2 - 1, color: fg);
    }
  }
}

void _drawBarcodeBlock(
  img.Image canvas,
  List<bool> modules, {
  required int x,
  required int y,
  required int width,
  required int height,
  required (int r, int g, int b) fgRgb,
}) {
  img.fillRect(
    canvas,
    x1: x - 6,
    y1: y - 4,
    x2: x + width + 6,
    y2: y + height + 4,
    color: img.ColorRgb8(255, 255, 255),
  );
  if (modules.isEmpty) return;
  final fg = img.ColorRgb8(fgRgb.$1, fgRgb.$2, fgRgb.$3);
  final modW = width / modules.length;
  for (var i = 0; i < modules.length; i++) {
    if (!modules[i]) continue;
    final x1 = (x + i * modW).floor().clamp(0, canvas.width - 1).toInt();
    final x2 = (x + (i + 1) * modW).ceil().clamp(x1 + 1, canvas.width).toInt();
    img.fillRect(
      canvas,
      x1: x1,
      y1: y,
      x2: x2 - 1,
      y2: (y + height - 1).clamp(0, canvas.height - 1).toInt(),
      color: fg,
    );
  }
}

/// Pure-Dart 300-DPI CR-80 PNG renderer (`1016×638` landscape or `638×1016` portrait).
Uint8List renderIdCardFacePngBytes(
  IdCardData data, {
  required bool isBack,
}) {
  validateIdCardData(data);
  final style = idCardTemplateStyle(data.template);
  final portrait = data.orientation == IdCardOrientation.portrait;
  final w = portrait ? 638 : 1016;
  final h = portrait ? 1016 : 638;

  final canvas = img.Image(width: w, height: h, numChannels: 4);
  final startRgb = _hexRgb(style.gradStartHex);
  final endRgb = _hexRgb(style.gradEndHex);
  final accentRgb = _hexRgb(style.accentHex);
  final badgeBgRgb = _hexRgb(style.badgeBgHex);
  final badgeTextRgb = _hexRgb(style.badgeTextHex);
  final qrRgb = _hexRgb(style.qrHex);

  _drawLinearGradient(canvas, startRgb, endRgb);

  if (style.borderHex != null) {
    final bRgb = _hexRgb(style.borderHex!);
    final borderColor = img.ColorRgb8(bRgb.$1, bRgb.$2, bRgb.$3);
    for (var i = 0; i < 6; i++) {
      img.drawRect(
        canvas,
        x1: i,
        y1: i,
        x2: w - 1 - i,
        y2: h - 1 - i,
        color: borderColor,
      );
    }
  }

  final white = img.ColorRgb8(255, 255, 255);
  final softWhite = img.ColorRgb8(226, 232, 240);
  final accentCol = img.ColorRgb8(accentRgb.$1, accentRgb.$2, accentRgb.$3);
  final titleCol = style.goldTitle ? accentCol : white;

  if (!isBack) {
    // Header band
    final role = data.roleTitle.trim().isEmpty ? 'CSC VLE' : data.roleTitle.trim();
    final badge = data.badgeLabel.trim().isEmpty ? 'Identity Card' : data.badgeLabel.trim();
    img.drawString(canvas, role, font: img.arial24, x: 32, y: 24, color: accentCol);
    final badgeW = math.min(260, badge.length * 14 + 34);
    img.fillRect(
      canvas,
      x1: w - 32 - badgeW,
      y1: 20,
      x2: w - 32,
      y2: 56,
      color: img.ColorRgb8(badgeBgRgb.$1, badgeBgRgb.$2, badgeBgRgb.$3),
    );
    img.drawString(
      canvas,
      badge,
      font: img.arial14,
      x: w - 32 - badgeW + 16,
      y: 31,
      color: img.ColorRgb8(badgeTextRgb.$1, badgeTextRgb.$2, badgeTextRgb.$3),
    );

    final qrData = buildIdCardQrPayload(data);
    final matrix = buildQrMatrix(qrData, errLevel: QrErrLevel.h);
    final bars = encodeCode128B(data.idNumber);

    if (!portrait) {
      // Landscape Front
      _drawCircleAvatar(
        canvas,
        data.photoBytes,
        cx: 120,
        cy: 190,
        radius: 76,
        borderRgb: accentRgb,
      );
      img.drawString(
        canvas,
        data.fullName.trim(),
        font: img.arial48,
        x: 230,
        y: 102,
        color: titleCol,
      );
      img.drawString(
        canvas,
        'ID: ${data.idNumber.trim()}',
        font: img.arial24,
        x: 230,
        y: 162,
        color: accentCol,
      );
      img.drawString(
        canvas,
        data.centerName.trim(),
        font: img.arial24,
        x: 230,
        y: 196,
        color: softWhite,
      );
      img.drawString(
        canvas,
        'Tel: ${data.mobile.trim()}',
        font: img.arial24,
        x: 230,
        y: 246,
        color: white,
      );
      if (data.email.trim().isNotEmpty) {
        img.drawString(
          canvas,
          data.email.trim(),
          font: img.arial14,
          x: 230,
          y: 282,
          color: softWhite,
        );
      }
      if (data.address.trim().isNotEmpty) {
        img.drawString(
          canvas,
          data.address.trim(),
          font: img.arial14,
          x: 230,
          y: 308,
          color: softWhite,
        );
      }

      // Divider line above footer
      img.drawLine(canvas, x1: 32, y1: 422, x2: w - 32, y2: 422, color: accentCol);

      // QR bottom-left + Code128 bottom-center + Signature bottom-right
      _drawQrBlock(canvas, matrix, x: 42, y: 444, size: 146, fgRgb: qrRgb);
      _drawBarcodeBlock(
        canvas,
        bars,
        x: 230,
        y: 470,
        width: 340,
        height: 82,
        fgRgb: qrRgb,
      );
      img.drawString(
        canvas,
        data.idNumber.trim(),
        font: img.arial14,
        x: 340,
        y: 564,
        color: softWhite,
      );

      // Signature box
      img.fillRect(
        canvas,
        x1: w - 320,
        y1: 454,
        x2: w - 42,
        y2: 548,
        color: white,
      );
      if (data.signatureBytes != null && data.signatureBytes!.isNotEmpty) {
        final sigImg = img.decodeImage(data.signatureBytes!);
        if (sigImg != null) {
          final fitted = img.copyResize(sigImg, width: 240, height: 80);
          img.compositeImage(canvas, fitted, dstX: w - 300, dstY: 460);
        }
      }
      img.drawString(
        canvas,
        'Authorized Signature',
        font: img.arial14,
        x: w - 268,
        y: 562,
        color: accentCol,
      );
    } else {
      // Portrait Front (638 x 1016)
      _drawCircleAvatar(
        canvas,
        data.photoBytes,
        cx: w ~/ 2,
        cy: 196,
        radius: 88,
        borderRgb: accentRgb,
      );
      img.drawString(
        canvas,
        data.fullName.trim(),
        font: img.arial48,
        x: 42,
        y: 316,
        color: titleCol,
      );
      img.drawString(
        canvas,
        'ID: ${data.idNumber.trim()}',
        font: img.arial24,
        x: 42,
        y: 378,
        color: accentCol,
      );
      img.drawString(
        canvas,
        data.centerName.trim(),
        font: img.arial24,
        x: 42,
        y: 416,
        color: softWhite,
      );
      img.drawString(
        canvas,
        'Mobile: ${data.mobile.trim()}',
        font: img.arial24,
        x: 42,
        y: 472,
        color: white,
      );
      img.drawString(
        canvas,
        'Email: ${data.email.trim()}',
        font: img.arial14,
        x: 42,
        y: 512,
        color: softWhite,
      );
      img.drawString(
        canvas,
        data.address.trim(),
        font: img.arial14,
        x: 42,
        y: 542,
        color: softWhite,
      );

      img.drawLine(canvas, x1: 32, y1: 610, x2: w - 32, y2: 610, color: accentCol);
      _drawQrBlock(canvas, matrix, x: 42, y: 636, size: 170, fgRgb: qrRgb);
      img.fillRect(canvas, x1: 256, y1: 650, x2: w - 42, y2: 750, color: white);
      if (data.signatureBytes != null && data.signatureBytes!.isNotEmpty) {
        final sigImg = img.decodeImage(data.signatureBytes!);
        if (sigImg != null) {
          final fitted = img.copyResize(sigImg, width: 300, height: 88);
          img.compositeImage(canvas, fitted, dstX: 274, dstY: 656);
        }
      }
      img.drawString(
        canvas,
        'Signature',
        font: img.arial14,
        x: 380,
        y: 764,
        color: accentCol,
      );
      _drawBarcodeBlock(
        canvas,
        bars,
        x: 42,
        y: 860,
        width: w - 84,
        height: 94,
        fgRgb: qrRgb,
      );
    }
  } else {
    // Back Face (Landscape or Portrait)
    img.drawString(
      canvas,
      data.roleTitle.trim().isEmpty ? 'CSC VLE' : data.roleTitle.trim(),
      font: img.arial24,
      x: 32,
      y: 26,
      color: accentCol,
    );
    img.drawString(
      canvas,
      'Authorized Back',
      font: img.arial14,
      x: w - 180,
      y: 34,
      color: accentCol,
    );
    img.drawLine(canvas, x1: 32, y1: 70, x2: w - 32, y2: 70, color: accentCol);

    final fields = [
      ('Issue Date', data.issueDate.trim()),
      ('Expiry Date', data.expiryDate.trim()),
      ('Helpline', data.helpline.trim()),
      ('Authority', data.issuingAuthority.trim()),
    ];
    var y = 104;
    for (final f in fields) {
      img.drawString(canvas, '${f.$1}:', font: img.arial24, x: 36, y: y, color: accentCol);
      img.drawString(canvas, f.$2, font: img.arial24, x: 240, y: y, color: white);
      y += portrait ? 68 : 54;
    }

    y += 14;
    img.drawLine(canvas, x1: 32, y1: y, x2: w - 32, y2: y, color: accentCol);
    y += 22;
    img.drawString(canvas, 'Terms & Conditions', font: img.arial24, x: 36, y: y, color: accentCol);
    y += 38;
    final words = data.terms.trim().split(RegExp(r'\s+'));
    final maxChars = portrait ? 46 : 74;
    var line = '';
    for (final word in words) {
      if ((line.length + word.length + 1) > maxChars) {
        img.drawString(canvas, line.trim(), font: img.arial14, x: 36, y: y, color: softWhite);
        y += 24;
        line = '$word ';
        if (y > h - 60) break;
      } else {
        line += '$word ';
      }
    }
    if (line.trim().isNotEmpty && y <= h - 60) {
      img.drawString(canvas, line.trim(), font: img.arial14, x: 36, y: y, color: softWhite);
    }
    img.drawString(
      canvas,
      '8.6 cm x 5.4 cm  |  ProCscTools CR-80',
      font: img.arial14,
      x: 36,
      y: h - 34,
      color: accentCol,
    );
  }

  return Uint8List.fromList(img.encodePng(canvas));
}

/// Builds a print-ready PDF of the CSC ID card:
/// - `a4PrintSheet = false`: 2-page exact CR-80 PDF (`86×54mm` landscape or `54×86mm` portrait).
/// - `a4PrintSheet = true`: Single A4 page containing both Front & Back at exact `86×54mm` (`54×86mm`) with scissor trim ticks.
Future<Uint8List> buildIdCardPdfBytes(
  IdCardData data, {
  bool a4PrintSheet = false,
  Uint8List? frontPngOverride,
  Uint8List? backPngOverride,
}) async {
  validateIdCardData(data);
  final frontBytes =
      frontPngOverride ?? renderIdCardFacePngBytes(data, isBack: false);
  final backBytes =
      backPngOverride ?? renderIdCardFacePngBytes(data, isBack: true);

  final frontMem = pw.MemoryImage(frontBytes);
  final backMem = pw.MemoryImage(backBytes);

  final portrait = data.orientation == IdCardOrientation.portrait;
  final cardW = (portrait ? idCardHeightMm : idCardWidthMm) * PdfPageFormat.mm;
  final cardH = (portrait ? idCardWidthMm : idCardHeightMm) * PdfPageFormat.mm;

  final doc = pw.Document(title: '${data.fullName.trim()} - CSC ID Card');

  if (!a4PrintSheet) {
    final pageFormat = PdfPageFormat(cardW, cardH);
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(frontMem, width: cardW, height: cardH, fit: pw.BoxFit.fill),
      ),
    );
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(backMem, width: cardW, height: cardH, fit: pw.BoxFit.fill),
      ),
    );
  } else {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(14 * PdfPageFormat.mm),
        build: (_) {
          pw.Widget cardSlot(String label, pw.MemoryImage imgMem) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  label,
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Container(
                  width: cardW,
                  height: cardH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(
                      color: PdfColors.grey500,
                      width: 0.6,
                      style: pw.BorderStyle.dashed,
                    ),
                  ),
                  child: pw.Image(
                    imgMem,
                    width: cardW,
                    height: cardH,
                    fit: pw.BoxFit.fill,
                  ),
                ),
              ],
            );
          }

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'CSC ID Card Print Sheet (CR-80: ${portrait ? "5.4 x 8.6" : "8.6 x 5.4"} cm)',
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                '${data.fullName.trim()}  |  ${data.idNumber.trim()}  |  Print at 100% / Actual Size & cut along dashed border',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
              pw.SizedBox(height: 18),
              if (portrait)
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    cardSlot('FRONT SIDE', frontMem),
                    pw.SizedBox(width: 16 * PdfPageFormat.mm),
                    cardSlot('BACK SIDE', backMem),
                  ],
                )
              else
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    cardSlot('FRONT SIDE', frontMem),
                    pw.SizedBox(height: 14 * PdfPageFormat.mm),
                    cardSlot('BACK SIDE', backMem),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  return doc.save();
}
