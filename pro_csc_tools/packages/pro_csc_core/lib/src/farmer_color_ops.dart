import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'erp_models.dart';
import 'geometry.dart';
import 'models.dart';
import 'qr_ops.dart';

/// Pure-Dart Farmer / Kisan ID Card Maker & Color Eyedropper / WCAG Palette Engine.

// ─────────────────────────────────────────────────────────────────────────────
// 1. FARMER / KISAN ID CARD MAKER
// ─────────────────────────────────────────────────────────────────────────────

enum FarmerCardStyle { emeraldAgri, saffronOfficial }

class FarmerLandParcel {
  final String district;
  final String tehsil;
  final String village;
  final String surveyAndArea;

  const FarmerLandParcel({
    this.district = '',
    this.tehsil = '',
    this.village = '',
    this.surveyAndArea = '',
  });

  FarmerLandParcel copyWith({
    String? district,
    String? tehsil,
    String? village,
    String? surveyAndArea,
  }) =>
      FarmerLandParcel(
        district: district ?? this.district,
        tehsil: tehsil ?? this.tehsil,
        village: village ?? this.village,
        surveyAndArea: surveyAndArea ?? this.surveyAndArea,
      );
}

class FarmerIdData {
  final String farmerName;
  final String dob;
  final String gender;
  final String aadhaarNo;
  final String farmerId;
  final String mobile;
  final String address;
  final String stateName;
  final FarmerCardStyle style;
  final Uint8List? photoBytes;
  final List<FarmerLandParcel> landParcels;

  const FarmerIdData({
    this.farmerName = '',
    this.dob = '',
    this.gender = 'Male',
    this.aadhaarNo = '',
    this.farmerId = '',
    this.mobile = '',
    this.address = '',
    this.stateName = 'Uttar Pradesh',
    this.style = FarmerCardStyle.emeraldAgri,
    this.photoBytes,
    this.landParcels = const [
      FarmerLandParcel(
        district: 'Lucknow',
        tehsil: 'Mohanlalganj',
        village: 'Rampur',
        surveyAndArea: '112 - 1.45 ha',
      ),
    ],
  });

  FarmerIdData copyWith({
    String? farmerName,
    String? dob,
    String? gender,
    String? aadhaarNo,
    String? farmerId,
    String? mobile,
    String? address,
    String? stateName,
    FarmerCardStyle? style,
    Uint8List? photoBytes,
    bool clearPhoto = false,
    List<FarmerLandParcel>? landParcels,
  }) =>
      FarmerIdData(
        farmerName: farmerName ?? this.farmerName,
        dob: dob ?? this.dob,
        gender: gender ?? this.gender,
        aadhaarNo: aadhaarNo ?? this.aadhaarNo,
        farmerId: farmerId ?? this.farmerId,
        mobile: mobile ?? this.mobile,
        address: address ?? this.address,
        stateName: stateName ?? this.stateName,
        style: style ?? this.style,
        photoBytes: clearPhoto ? null : (photoBytes ?? this.photoBytes),
        landParcels: landParcels ?? this.landParcels,
      );
}

String buildFarmerQrPayload(FarmerIdData data) {
  final id = data.farmerId.trim().isEmpty ? 'UNKNOWN' : data.farmerId.trim();
  final name = data.farmerName.trim().isEmpty ? 'FARMER' : data.farmerName.trim();
  final firstLand = data.landParcels.isNotEmpty ? data.landParcels.first : const FarmerLandParcel();
  final dist = firstLand.district.trim().isEmpty ? '-' : firstLand.district.trim();
  final vil = firstLand.village.trim().isEmpty ? '-' : firstLand.village.trim();
  return 'FARMER:$id|NAME:$name|DIST:$dist|VILLAGE:$vil';
}

/// Renders Front Face `1011 × 638` px PNG at ~300 DPI (`CR-80` aspect).
Uint8List renderFarmerIdFrontPng(FarmerIdData data) {
  final name = winAnsi(data.farmerName.trim());
  final fId = winAnsi(data.farmerId.trim());
  if (name.isEmpty || fId.isEmpty) {
    failUser('Farmer Name and Farmer ID are required.');
  }

  const w = 1011;
  const h = 638;
  final primaryHex = data.style == FarmerCardStyle.emeraldAgri ? 0x15803D : 0xB45309;
  final darkHex = data.style == FarmerCardStyle.emeraldAgri ? 0x14532D : 0x7C2D12;
  final softHex = data.style == FarmerCardStyle.emeraldAgri ? 0xF0FDF4 : 0xFFFBEB;

  img.ColorRgb8 c(int hex) =>
      img.ColorRgb8((hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF);

  final canvas = img.Image(width: w, height: h, numChannels: 3);
  img.fill(canvas, color: c(softHex));
  img.drawRect(canvas, x1: 8, y1: 8, x2: w - 9, y2: h - 9, color: c(primaryHex), thickness: 6);

  // Header stripe
  img.fillRect(canvas, x1: 12, y1: 12, x2: w - 13, y2: 122, color: c(darkHex));
  img.drawString(
    canvas,
    winAnsi('${data.stateName.trim().toUpperCase()} FARMER REGISTRY CARD'),
    font: img.arial24,
    x: 34,
    y: 34,
    color: img.ColorRgb8(255, 255, 255),
  );
  img.drawString(
    canvas,
    'AgriStack Kisan Identity (CSC Print Format)',
    font: img.arial14,
    x: 34,
    y: 74,
    color: img.ColorRgb8(226, 232, 240),
  );

  // Photo slot
  img.fillRect(canvas, x1: 36, y1: 152, x2: 266, y2: 422, color: img.ColorRgb8(255, 255, 255));
  img.drawRect(canvas, x1: 36, y1: 152, x2: 266, y2: 422, color: c(primaryHex), thickness: 3);
  if (data.photoBytes != null && data.photoBytes!.isNotEmpty) {
    final dec = img.decodeImage(data.photoBytes!);
    if (dec != null) {
      final baked = img.bakeOrientation(dec);
      final side = math.min(baked.width, baked.height);
      final sq = img.copyCrop(
        baked,
        x: (baked.width - side) ~/ 2,
        y: (baked.height - side) ~/ 2,
        width: side,
        height: side,
      );
      final resized = img.copyResize(sq, width: 222, height: 262, interpolation: img.Interpolation.cubic);
      img.compositeImage(canvas, resized, dstX: 40, dstY: 156);
    }
  } else {
    img.drawString(canvas, 'PHOTO', font: img.arial24, x: 108, y: 274, color: c(primaryHex));
  }

  final ink = img.ColorRgb8(15, 23, 42);
  final sub = img.ColorRgb8(71, 85, 105);
  img.drawString(canvas, name, font: img.arial48, x: 294, y: 154, color: ink);
  img.drawLine(canvas, x1: 294, y1: 214, x2: w - 40, y2: 214, color: c(primaryHex), thickness: 2);

  final maskedAadhaar = data.aadhaarNo.trim().isEmpty
      ? '-'
      : maskAadhaarText(data.aadhaarNo.trim());
  img.drawString(canvas, 'Farmer ID: $fId', font: img.arial24, x: 294, y: 234, color: c(darkHex));
  img.drawString(
    canvas,
    'DOB: ${winAnsi(data.dob)}   Gender: ${winAnsi(data.gender)}',
    font: img.arial24,
    x: 294,
    y: 280,
    color: ink,
  );
  img.drawString(canvas, 'Mobile: ${winAnsi(data.mobile)}', font: img.arial24, x: 294, y: 326, color: ink);
  img.drawString(canvas, 'Aadhaar: $maskedAadhaar', font: img.arial24, x: 294, y: 372, color: sub);

  // Embedded crisp QR on bottom-right
  final qrPayload = buildFarmerQrPayload(data);
  final matrix = buildQrMatrix(qrPayload, QrErrLevel.m);
  const qrSize = 156;
  const qrX = w - qrSize - 32;
  const qrY = h - qrSize - 56;
  final modPx = math.max(1, qrSize ~/ matrix.moduleCount);
  img.fillRect(canvas, x1: qrX - 6, y1: qrY - 6, x2: qrX + qrSize + 6, y2: qrY + qrSize + 6, color: img.ColorRgb8(255, 255, 255));
  for (var r = 0; r < matrix.moduleCount; r++) {
    for (var col = 0; col < matrix.moduleCount; col++) {
      if (matrix.dark[r * matrix.moduleCount + col]) {
        img.fillRect(
          canvas,
          x1: qrX + col * modPx,
          y1: qrY + r * modPx,
          x2: qrX + (col + 1) * modPx - 1,
          y2: qrY + (r + 1) * modPx - 1,
          color: c(darkHex),
        );
      }
    }
  }

  // Footer
  img.fillRect(canvas, x1: 12, y1: h - 46, x2: w - 13, y2: h - 13, color: c(darkHex));
  img.drawString(
    canvas,
    'SELF-PRINTABLE FARMER REFERENCE CARD · PRO CSC TOOLS',
    font: img.arial14,
    x: 34,
    y: h - 36,
    color: img.ColorRgb8(255, 255, 255),
  );

  return Uint8List.fromList(img.encodePng(canvas));
}

/// Builds an A4 print-ready sheet containing both CR-80 Front & Back Farmer Cards.
Future<Uint8List> buildFarmerIdPdfBytes(FarmerIdData data) async {
  final frontPng = renderFarmerIdFrontPng(data);
  final frontMem = pw.MemoryImage(frontPng);
  final fontBold = pw.Font.helveticaBold();
  final fontReg = pw.Font.helvetica();
  final primary = data.style == FarmerCardStyle.emeraldAgri
      ? PdfColor.fromInt(0xFF15803D)
      : PdfColor.fromInt(0xFFB45309);
  final dark = data.style == FarmerCardStyle.emeraldAgri
      ? PdfColor.fromInt(0xFF14532D)
      : PdfColor.fromInt(0xFF7C2D12);
  final slate = PdfColor.fromInt(0xFF0F172A);

  const cardW = 85.60 * PdfPageFormat.mm;
  const cardH = 53.98 * PdfPageFormat.mm;

  final doc = pw.Document(compress: true);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'KISAN / FARMER ID PRINT SHEET (CR-80 FRONT & BACK)',
            style: pw.TextStyle(font: fontBold, fontSize: 12, color: dark),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              // Front Side (CR-80)
              pw.Container(
                width: cardW,
                height: cardH,
                child: pw.Image(frontMem, fit: pw.BoxFit.fill),
              ),
              pw.SizedBox(width: 16),
              // Back Side (CR-80) with Land Registry Table + Address
              pw.Container(
                width: cardW,
                height: cardH,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: primary, width: 1.5),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Container(
                      color: dark,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: pw.Text(
                        'LAND HOLDINGS & ADDRESS DETAILS',
                        style: pw.TextStyle(font: fontBold, fontSize: 7.5, color: PdfColors.white),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      winAnsi('Address: ${data.address.trim().isEmpty ? '-' : data.address.trim()}'),
                      maxLines: 2,
                      style: pw.TextStyle(font: fontReg, fontSize: 7, color: slate),
                    ),
                    pw.SizedBox(height: 5),
                    pw.Table(
                      border: pw.TableBorder.all(color: PdfColor.fromInt(0xFFCBD5E1), width: 0.5),
                      children: [
                        pw.TableRow(
                          decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F5F9)),
                          children: [
                            for (final h in const ['Dist.', 'Tehsil', 'Village', 'Survey / ha'])
                              pw.Padding(
                                padding: const pw.EdgeInsets.all(2.5),
                                child: pw.Text(h, style: pw.TextStyle(font: fontBold, fontSize: 6.5, color: slate)),
                              ),
                          ],
                        ),
                        for (final lp in data.landParcels.take(4))
                          pw.TableRow(
                            children: [
                              for (final cell in [
                                lp.district,
                                lp.tehsil,
                                lp.village,
                                lp.surveyAndArea,
                              ])
                                pw.Padding(
                                  padding: const pw.EdgeInsets.all(2.5),
                                  child: pw.Text(
                                    winAnsi(cell.trim().isEmpty ? '-' : cell.trim()),
                                    style: pw.TextStyle(font: fontReg, fontSize: 6.5, color: slate),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                    pw.Spacer(),
                    pw.Text(
                      'CSC Farmer Card Print · Verify on AgriStack / PM-Kisan Portal',
                      style: pw.TextStyle(font: fontReg, fontSize: 6, color: dark),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. COLOR PICKER, WCAG CONTRAST & IMAGE PALETTE EXTRACTOR
// ─────────────────────────────────────────────────────────────────────────────

class RgbColor {
  final int r;
  final int g;
  final int b;

  const RgbColor(this.r, this.g, this.b);

  int get argb => (0xFF << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF);
  String get hex => rgbToHex(r, g, b);
}

String rgbToHex(int r, int g, int b) {
  String hx(int v) => v.clamp(0, 255).toInt().toRadixString(16).padLeft(2, '0').toUpperCase();
  return '#${hx(r)}${hx(g)}${hx(b)}';
}

RgbColor? parseHexColor(String raw) {
  final clean = raw.replaceFirst('#', '').trim();
  if (clean.length != 6) return null;
  final v = int.tryParse(clean, radix: 16);
  if (v == null) return null;
  return RgbColor((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
}

({int h, int s, int l}) rgbToHsl(int r, int g, int b) {
  final rf = r / 255.0;
  final gf = g / 255.0;
  final bf = b / 255.0;
  final maxC = math.max(rf, math.max(gf, bf));
  final minC = math.min(rf, math.min(gf, bf));
  final l = (maxC + minC) / 2.0;
  var h = 0.0;
  var s = 0.0;
  if (maxC != minC) {
    final d = maxC - minC;
    s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC);
    if (maxC == rf) {
      h = (gf - bf) / d + (gf < bf ? 6.0 : 0.0);
    } else if (maxC == gf) {
      h = (bf - rf) / d + 2.0;
    } else {
      h = (rf - gf) / d + 4.0;
    }
    h /= 6.0;
  }
  return (h: (h * 360).round(), s: (s * 100).round(), l: (l * 100).round());
}

({int h, int s, int v}) rgbToHsv(int r, int g, int b) {
  final rf = r / 255.0;
  final gf = g / 255.0;
  final bf = b / 255.0;
  final maxC = math.max(rf, math.max(gf, bf));
  final minC = math.min(rf, math.min(gf, bf));
  final d = maxC - minC;
  var h = 0.0;
  final s = maxC == 0 ? 0.0 : d / maxC;
  if (maxC != minC) {
    if (maxC == rf) {
      h = (gf - bf) / d + (gf < bf ? 6.0 : 0.0);
    } else if (maxC == gf) {
      h = (bf - rf) / d + 2.0;
    } else {
      h = (rf - gf) / d + 4.0;
    }
    h /= 6.0;
  }
  return (h: (h * 360).round(), s: (s * 100).round(), v: (maxC * 100).round());
}

double relativeLuminance(int r, int g, int b) {
  double chan(int c) {
    final v = c / 255.0;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * chan(r) + 0.7152 * chan(g) + 0.0722 * chan(b);
}

double wcagContrastRatio(RgbColor a, RgbColor b) {
  final l1 = relativeLuminance(a.r, a.g, a.b);
  final l2 = relativeLuminance(b.r, b.g, b.b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

String wcagBadgeLabel(double ratio) {
  if (ratio >= 7.0) return 'AAA (Excellent)';
  if (ratio >= 4.5) return 'AA (Normal Text)';
  if (ratio >= 3.0) return 'AA Large Text';
  return 'Low Contrast';
}

RgbColor sampleImagePixelAt(Uint8List imageBytes, double normX, double normY) {
  final dec = img.decodeImage(imageBytes);
  if (dec == null || dec.width <= 0 || dec.height <= 0) {
    failUser('Could not read image pixels.');
  }
  final baked = img.bakeOrientation(dec);
  final x = (normX.clamp(0.0, 0.9999) * baked.width).floor().clamp(0, baked.width - 1).toInt();
  final y = (normY.clamp(0.0, 0.9999) * baked.height).floor().clamp(0, baked.height - 1).toInt();
  final p = baked.getPixel(x, y);
  return RgbColor(p.r.toInt(), p.g.toInt(), p.b.toInt());
}

List<RgbColor> extractDominantImagePalette(
  Uint8List imageBytes, {
  int maxColors = 6,
}) {
  final dec = img.decodeImage(imageBytes);
  if (dec == null || dec.width <= 0 || dec.height <= 0) {
    failUser('Could not extract colors from image.');
  }
  final baked = img.bakeOrientation(dec);
  final small = img.copyResize(
    baked,
    width: math.min(64, baked.width),
    height: math.min(64, baked.height),
    interpolation: img.Interpolation.average,
  );

  // Quantize into 16-level per channel buckets (4096 bins)
  final counts = <int, int>{};
  final sumR = <int, int>{};
  final sumG = <int, int>{};
  final sumB = <int, int>{};
  for (var y = 0; y < small.height; y++) {
    for (var x = 0; x < small.width; x++) {
      final p = small.getPixel(x, y);
      final r = p.r.toInt();
      final g = p.g.toInt();
      final b = p.b.toInt();
      final key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
      counts[key] = (counts[key] ?? 0) + 1;
      sumR[key] = (sumR[key] ?? 0) + r;
      sumG[key] = (sumG[key] ?? 0) + g;
      sumB[key] = (sumB[key] ?? 0) + b;
    }
  }
  final sorted = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final out = <RgbColor>[];
  for (final k in sorted) {
    final cnt = counts[k]!;
    final cand = RgbColor(sumR[k]! ~/ cnt, sumG[k]! ~/ cnt, sumB[k]! ~/ cnt);
    final tooClose = out.any(
      (e) => (e.r - cand.r).abs() + (e.g - cand.g).abs() + (e.b - cand.b).abs() < 48,
    );
    if (!tooClose) {
      out.add(cand);
      if (out.length >= maxColors) break;
    }
  }
  return out;
}
