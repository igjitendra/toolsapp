import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr/qr.dart';

import 'models.dart';

enum QrContentType { url, upi, wifi, vcard, text }

enum QrErrLevel { l, m, q, h }

enum QrLogoKind { none, cscCrown, upiBadge, custom }

class QrStudioConfig {
  final QrContentType type;
  final String fgHex;
  final String bgHex;
  final int sizePx; // 240..1200
  final QrErrLevel errLevel;
  final QrLogoKind logoKind;
  final Uint8List? customLogoBytes;
  final bool showBanner;
  final String bannerTitle;
  final String bannerSubtitle;

  const QrStudioConfig({
    this.type = QrContentType.url,
    this.fgHex = '#000000',
    this.bgHex = '#FFFFFF',
    this.sizePx = 520,
    this.errLevel = QrErrLevel.m,
    this.logoKind = QrLogoKind.none,
    this.customLogoBytes,
    this.showBanner = false,
    this.bannerTitle = '',
    this.bannerSubtitle = '',
  });

  bool get hasLogo =>
      logoKind == QrLogoKind.cscCrown ||
      logoKind == QrLogoKind.upiBadge ||
      (logoKind == QrLogoKind.custom && customLogoBytes != null && customLogoBytes!.isNotEmpty);

  QrErrLevel get effectiveErrLevel => hasLogo ? QrErrLevel.h : errLevel;

  QrStudioConfig copyWith({
    QrContentType? type,
    String? fgHex,
    String? bgHex,
    int? sizePx,
    QrErrLevel? errLevel,
    QrLogoKind? logoKind,
    Uint8List? customLogoBytes,
    bool clearCustomLogo = false,
    bool? showBanner,
    String? bannerTitle,
    String? bannerSubtitle,
  }) =>
      QrStudioConfig(
        type: type ?? this.type,
        fgHex: fgHex ?? this.fgHex,
        bgHex: bgHex ?? this.bgHex,
        sizePx: sizePx ?? this.sizePx,
        errLevel: errLevel ?? this.errLevel,
        logoKind: logoKind ?? this.logoKind,
        customLogoBytes:
            clearCustomLogo ? null : (customLogoBytes ?? this.customLogoBytes),
        showBanner: showBanner ?? this.showBanner,
        bannerTitle: bannerTitle ?? this.bannerTitle,
        bannerSubtitle: bannerSubtitle ?? this.bannerSubtitle,
      );
}

class QrMatrixData {
  final int moduleCount;
  final List<bool> dark;

  const QrMatrixData({required this.moduleCount, required this.dark});

  bool isDark(int row, int col) {
    if (row < 0 || col < 0 || row >= moduleCount || col >= moduleCount) {
      return false;
    }
    return dark[row * moduleCount + col];
  }
}

/// Parses rupee string (e.g., "500", "149.50") strictly into integer paise without float math.
/// Returns `null` when empty, or throws [UserError] if negative/invalid.
int? parseQrAmountPaise(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{0,2}))?$').firstMatch(trimmed);
  if (match == null) {
    failUser('Enter a valid INR amount (up to 2 decimals, e.g., 150 or 149.50).');
  }
  final rupees = int.parse(match.group(1)!);
  final decPart = (match.group(2) ?? '').padRight(2, '0');
  final paisePart = int.parse(decPart);
  final total = rupees * 100 + paisePart;
  if (total <= 0) {
    failUser('Amount must be greater than ₹0.');
  }
  return total;
}

/// Formats integer paise to clean UPI `am=` decimal string without floats (e.g., 50050 -> "500.50", 50000 -> "500").
String formatPaiseForUpi(int paise) {
  final rupees = paise ~/ 100;
  final rem = paise % 100;
  if (rem == 0) return '$rupees';
  return '$rupees.${rem.toString().padLeft(2, '0')}';
}

String buildUrlQrPayload(String rawUrl) {
  var val = rawUrl.trim();
  if (val.isEmpty) failUser('Enter a website URL or link.');
  if (!val.contains('://')) {
    val = 'https://$val';
  }
  return val;
}

String buildUpiQrPayload({
  required String vpa,
  required String payeeName,
  int? amountPaise,
  String note = '',
}) {
  final cleanVpa = vpa.trim();
  final cleanName = payeeName.trim();
  if (cleanVpa.isEmpty || !cleanVpa.contains('@')) {
    failUser('Enter a valid UPI ID / VPA (e.g. 9876543210@paytm).');
  }
  if (cleanName.isEmpty) {
    failUser('Enter the payee / shop name for this UPI QR.');
  }
  if (amountPaise != null && amountPaise <= 0) {
    failUser('Optional UPI amount must be greater than ₹0.');
  }
  final buf = StringBuffer()
    ..write('upi://pay?pa=${Uri.encodeComponent(cleanVpa)}')
    ..write('&pn=${Uri.encodeComponent(cleanName)}');
  if (amountPaise != null) {
    buf.write('&am=${formatPaiseForUpi(amountPaise)}');
  }
  final cleanNote = note.trim();
  if (cleanNote.isNotEmpty) {
    buf.write('&tn=${Uri.encodeComponent(cleanNote)}');
  }
  buf.write('&cu=INR');
  return buf.toString();
}

String _escapeWifiField(String v) => v
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll(':', r'\:');

String buildWifiQrPayload({
  required String ssid,
  String password = '',
  String security = 'WPA',
}) {
  final cleanSsid = ssid.trim();
  if (cleanSsid.isEmpty) {
    failUser('Enter the WiFi Network Name (SSID).');
  }
  final sec = switch (security) {
    'WEP' => 'WEP',
    'nopass' => 'nopass',
    _ => 'WPA',
  };
  final pass = sec == 'nopass' ? '' : _escapeWifiField(password);
  return 'WIFI:S:${_escapeWifiField(cleanSsid)};T:$sec;P:$pass;;';
}

String buildVcardQrPayload({
  required String fullName,
  String phone = '',
  String email = '',
  String organization = '',
}) {
  final cleanName = fullName.trim();
  final cleanPhone = phone.trim();
  if (cleanName.isEmpty && cleanPhone.isEmpty) {
    failUser('Enter at least a contact name or mobile number.');
  }
  final nameVal = cleanName.isNotEmpty ? cleanName : cleanPhone;
  final lines = <String>[
    'BEGIN:VCARD',
    'VERSION:3.0',
    'N:$nameVal;;;;',
    'FN:$nameVal',
    if (cleanPhone.isNotEmpty) 'TEL;TYPE=CELL:$cleanPhone',
    if (email.trim().isNotEmpty) 'EMAIL:${email.trim()}',
    if (organization.trim().isNotEmpty) 'ORG:${organization.trim()}',
    'END:VCARD',
  ];
  return lines.join('\n');
}

String buildPlainTextQrPayload(String text) {
  final clean = text.trim();
  if (clean.isEmpty) failUser('Enter text or message content.');
  return clean;
}

int _toPackageErrLevel(QrErrLevel level) => switch (level) {
      QrErrLevel.l => QrErrorCorrectLevel.L,
      QrErrLevel.m => QrErrorCorrectLevel.M,
      QrErrLevel.q => QrErrorCorrectLevel.Q,
      QrErrLevel.h => QrErrorCorrectLevel.H,
    };

/// Generates an immutable QR module grid for [payload] with pure-Dart `qr`.
QrMatrixData buildQrMatrix(String payload, QrErrLevel level) {
  if (payload.trim().isEmpty) failUser('Enter QR details before generating.');
  try {
    final qrCode = QrCode.fromData(
      data: payload,
      errorCorrectLevel: _toPackageErrLevel(level),
    );
    final qrImage = QrImage(qrCode);
    final count = qrImage.moduleCount;
    final dark = List<bool>.filled(count * count, false);
    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        dark[r * count + c] = qrImage.isDark(r, c);
      }
    }
    return QrMatrixData(moduleCount: count, dark: dark);
  } catch (e) {
    failUser('Text is too long for a QR code. Shorten the content and retry.');
  }
}

(int, int, int) _parseHexRgb(String hex, [int fallback = 0x000000]) {
  final clean = hex.replaceFirst('#', '').trim();
  if (clean.length != 6) {
    return ((fallback >> 16) & 0xFF, (fallback >> 8) & 0xFF, fallback & 0xFF);
  }
  final v = int.tryParse(clean, radix: 16) ?? fallback;
  return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
}

String _escapeXml(String raw) => raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

/// Renders a crisp, print-ready high-resolution PNG of the QR code + optional logo & banner.
Uint8List renderQrPngBytes(String payload, QrStudioConfig config) {
  final matrix = buildQrMatrix(payload, config.effectiveErrLevel);
  final size = config.sizePx.clamp(240, 1200).toInt();
  final (fr, fg, fb) = _parseHexRgb(config.fgHex, 0x000000);
  final (br, bg, bb) = _parseHexRgb(config.bgHex, 0xFFFFFF);
  final fgColor = img.ColorRgb8(fr, fg, fb);
  final bgColor = img.ColorRgb8(br, bg, bb);

  final bannerH = config.showBanner ? math.max(58, (size * 0.19).round()) : 0;
  final totalH = size + bannerH;
  final out = img.Image(width: size, height: totalH);
  img.fill(out, color: bgColor);

  const quietModules = 2;
  final totalModules = matrix.moduleCount + quietModules * 2;
  final modPx = math.max(1, size ~/ totalModules);
  final qrDrawPx = modPx * matrix.moduleCount;
  final offset = (size - qrDrawPx) ~/ 2;

  for (var r = 0; r < matrix.moduleCount; r++) {
    for (var c = 0; c < matrix.moduleCount; c++) {
      if (!matrix.isDark(r, c)) continue;
      final x0 = offset + c * modPx;
      final y0 = offset + r * modPx;
      img.fillRect(
        out,
        x1: x0,
        y1: y0,
        x2: x0 + modPx - 1,
        y2: y0 + modPx - 1,
        color: fgColor,
      );
    }
  }

  // Optional center logo badge (always preserves clear backing pad).
  if (config.hasLogo) {
    final padSize = math.max(28, (qrDrawPx * 0.23).round());
    final padHalf = padSize ~/ 2;
    final cx = size ~/ 2;
    final cy = offset + qrDrawPx ~/ 2;
    final px0 = cx - padHalf;
    final py0 = cy - padHalf;
    final px1 = cx + padHalf;
    final py1 = cy + padHalf;
    img.fillRect(out, x1: px0, y1: py0, x2: px1, y2: py1, color: bgColor);
    img.drawRect(
      out,
      x1: px0,
      y1: py0,
      x2: px1,
      y2: py1,
      color: fgColor,
      thickness: math.max(2, modPx ~/ 2),
    );

    final inner = math.max(18, (padSize * 0.78).round());
    if (config.logoKind == QrLogoKind.custom && config.customLogoBytes != null) {
      final decoded = img.decodeImage(config.customLogoBytes!);
      if (decoded != null) {
        final sqSide = math.min(decoded.width, decoded.height);
        final cropped = img.copyCrop(
          decoded,
          x: (decoded.width - sqSide) ~/ 2,
          y: (decoded.height - sqSide) ~/ 2,
          width: sqSide,
          height: sqSide,
        );
        final scaled = img.copyResize(
          cropped,
          width: inner,
          height: inner,
          interpolation: img.Interpolation.cubic,
        );
        img.compositeImage(
          out,
          scaled,
          dstX: cx - inner ~/ 2,
          dstY: cy - inner ~/ 2,
        );
      }
    } else if (config.logoKind == QrLogoKind.cscCrown) {
      // Dark Red badge + white crown emblem.
      final badgeColor = img.ColorRgb8(185, 28, 28);
      img.fillRect(
        out,
        x1: cx - inner ~/ 2,
        y1: cy - inner ~/ 2,
        x2: cx + inner ~/ 2,
        y2: cy + inner ~/ 2,
        color: badgeColor,
      );
      _drawCenteredBitmapText(out, 'CSC', cx, cy - 7, img.ColorRgb8(255, 255, 255));
    } else if (config.logoKind == QrLogoKind.upiBadge) {
      img.fillRect(
        out,
        x1: cx - inner ~/ 2,
        y1: cy - inner ~/ 2,
        x2: cx + inner ~/ 2,
        y2: cy + inner ~/ 2,
        color: fgColor,
      );
      _drawCenteredBitmapText(out, 'UPI', cx, cy - 7, img.ColorRgb8(255, 255, 255));
    }
  }

  // Optional Shop / Scan-To-Pay poster footer strip.
  if (config.showBanner) {
    final title = config.bannerTitle.trim().isEmpty
        ? 'SCAN TO PAY'
        : config.bannerTitle.trim();
    final sub = config.bannerSubtitle.trim();
    img.fillRect(
      out,
      x1: 0,
      y1: size,
      x2: size - 1,
      y2: totalH - 1,
      color: fgColor,
    );
    final white = img.ColorRgb8(255, 255, 255);
    final font = size >= 440 ? img.arial24 : img.arial14;
    final lineH = size >= 440 ? 24 : 14;
    if (sub.isNotEmpty) {
      final topY = size + math.max<int>(6, (bannerH - lineH * 2 - 6) ~/ 2);
      _drawCenteredBitmapText(out, title, size ~/ 2, topY, white, font: font);
      _drawCenteredBitmapText(
        out,
        sub,
        size ~/ 2,
        topY + lineH + 6,
        white,
        font: img.arial14,
      );
    } else {
      final topY = size + math.max<int>(6, (bannerH - lineH) ~/ 2);
      _drawCenteredBitmapText(out, title, size ~/ 2, topY, white, font: font);
    }
  }

  return Uint8List.fromList(img.encodePng(out));
}

void _drawCenteredBitmapText(
  img.Image target,
  String text,
  int centerX,
  int y,
  img.Color color, {
  img.BitmapFont? font,
}) {
  final f = font ?? img.arial14;
  final ascii = StringBuffer();
  for (final code in text.codeUnits) {
    ascii.write(code >= 32 && code <= 126 ? String.fromCharCode(code) : ' ');
  }
  final clean = ascii.toString();
  var w = 0;
  for (final ch in clean.codeUnits) {
    w += f.characters[ch]?.xAdvance ?? (f.size ~/ 2);
  }
  final x = math.max(4, centerX - w ~/ 2);
  img.drawString(target, clean, font: f, x: x, y: y, color: color);
}

/// Builds a crisp scalable vector SVG document for banner/print output.
String buildQrSvg(String payload, QrStudioConfig config) {
  final matrix = buildQrMatrix(payload, config.effectiveErrLevel);
  const q = 2; // quiet zone in modules
  final grid = matrix.moduleCount + q * 2;
  final size = config.sizePx.clamp(240, 1200).toInt();
  final bannerUnits = config.showBanner ? (grid * 0.22) : 0.0;
  final totalViewH = grid + bannerUnits;
  final pixelH = config.showBanner ? (size + (size * 0.22).round()) : size;

  final pathBuf = StringBuffer();
  for (var r = 0; r < matrix.moduleCount; r++) {
    for (var c = 0; c < matrix.moduleCount; c++) {
      if (matrix.isDark(r, c)) {
        pathBuf.write('M${c + q} ${r + q}h1v1h-1z');
      }
    }
  }

  final fg = config.fgHex.startsWith('#') ? config.fgHex : '#${config.fgHex}';
  final bg = config.bgHex.startsWith('#') ? config.bgHex : '#${config.bgHex}';

  final svg = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$pixelH" viewBox="0 0 $grid ${totalViewH.toStringAsFixed(2)}" shape-rendering="crispEdges">',
    )
    ..writeln('  <rect width="$grid" height="${totalViewH.toStringAsFixed(2)}" fill="$bg"/>')
    ..writeln('  <path d="$pathBuf" fill="$fg"/>');

  if (config.hasLogo) {
    final padW = matrix.moduleCount * 0.24;
    final padX = (grid - padW) / 2;
    final padY = (grid - padW) / 2;
    svg.writeln(
      '  <rect x="${padX.toStringAsFixed(2)}" y="${padY.toStringAsFixed(2)}" width="${padW.toStringAsFixed(2)}" height="${padW.toStringAsFixed(2)}" rx="1.2" fill="$bg" stroke="$fg" stroke-width="0.45"/>',
    );
    if (config.logoKind == QrLogoKind.custom && config.customLogoBytes != null) {
      final b64 = base64Encode(config.customLogoBytes!);
      final padIn = padW * 0.8;
      final inX = (grid - padIn) / 2;
      final inY = (grid - padIn) / 2;
      svg.writeln(
        '  <image x="${inX.toStringAsFixed(2)}" y="${inY.toStringAsFixed(2)}" width="${padIn.toStringAsFixed(2)}" height="${padIn.toStringAsFixed(2)}" href="data:image/png;base64,$b64" preserveAspectRatio="xMidYMid slice"/>',
      );
    } else {
      final label = config.logoKind == QrLogoKind.cscCrown ? 'CSC' : 'UPI';
      final badgeColor = config.logoKind == QrLogoKind.cscCrown ? '#B91C1C' : fg;
      final padIn = padW * 0.78;
      final inX = (grid - padIn) / 2;
      final inY = (grid - padIn) / 2;
      svg.writeln(
        '  <rect x="${inX.toStringAsFixed(2)}" y="${inY.toStringAsFixed(2)}" width="${padIn.toStringAsFixed(2)}" height="${padIn.toStringAsFixed(2)}" rx="0.9" fill="$badgeColor"/>',
      );
      svg.writeln(
        '  <text x="${(grid / 2).toStringAsFixed(2)}" y="${(grid / 2 + padIn * 0.13).toStringAsFixed(2)}" text-anchor="middle" font-family="sans-serif" font-weight="700" font-size="${(padIn * 0.36).toStringAsFixed(2)}" fill="#FFFFFF">$label</text>',
      );
    }
  }

  if (config.showBanner) {
    final title = config.bannerTitle.trim().isEmpty
        ? 'SCAN TO PAY'
        : config.bannerTitle.trim();
    final sub = config.bannerSubtitle.trim();
    svg.writeln(
      '  <rect x="0" y="$grid" width="$grid" height="${bannerUnits.toStringAsFixed(2)}" fill="$fg"/>',
    );
    final cy1 = sub.isNotEmpty ? grid + bannerUnits * 0.44 : grid + bannerUnits * 0.62;
    svg.writeln(
      '  <text x="${(grid / 2).toStringAsFixed(2)}" y="${cy1.toStringAsFixed(2)}" text-anchor="middle" font-family="sans-serif" font-weight="700" font-size="${(bannerUnits * 0.30).toStringAsFixed(2)}" fill="#FFFFFF">${_escapeXml(title)}</text>',
    );
    if (sub.isNotEmpty) {
      final cy2 = grid + bannerUnits * 0.80;
      svg.writeln(
        '  <text x="${(grid / 2).toStringAsFixed(2)}" y="${cy2.toStringAsFixed(2)}" text-anchor="middle" font-family="sans-serif" font-weight="500" font-size="${(bannerUnits * 0.20).toStringAsFixed(2)}" fill="#FFFFFF">${_escapeXml(sub)}</text>',
      );
    }
  }

  svg.writeln('</svg>');
  return svg.toString();
}

/// Builds a crisp A4 counter standee / printable PDF containing vector QR + banner + payload.
Future<Uint8List> buildQrPosterPdfBytes(
  String payload,
  QrStudioConfig config,
) async {
  final matrix = buildQrMatrix(payload, config.effectiveErrLevel);
  final (fr, fg, fb) = _parseHexRgb(config.fgHex, 0x000000);
  final pdfColor = PdfColor(fr / 255.0, fg / 255.0, fb / 255.0);
  final title = config.bannerTitle.trim().isEmpty
      ? 'ProCscTools Quick QR'
      : config.bannerTitle.trim();
  final sub = config.bannerSubtitle.trim();

  pw.MemoryImage? logoImg;
  if (config.logoKind == QrLogoKind.custom && config.customLogoBytes != null) {
    final decoded = img.decodeImage(config.customLogoBytes!);
    if (decoded != null) {
      final side = math.min(decoded.width, decoded.height);
      final sq = img.copyCrop(
        decoded,
        x: (decoded.width - side) ~/ 2,
        y: (decoded.height - side) ~/ 2,
        width: side,
        height: side,
      );
      logoImg = pw.MemoryImage(Uint8List.fromList(img.encodePng(sq)));
    }
  }

  final doc = pw.Document();
  const qrBoxPt = 320.0;

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(42),
      build: (_) => pw.Center(
        child: pw.Container(
          width: 420,
          padding: const pw.EdgeInsets.all(28),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(18)),
            border: pw.Border.all(color: pdfColor, width: 2.5),
          ),
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: pw.BoxDecoration(
                  color: pdfColor,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
                ),
                child: pw.Column(
                  children: [
                    pw.Text(
                      title,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                    if (sub.isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      pw.Text(
                        sub,
                        textAlign: pw.TextAlign.center,
                        style: const pw.TextStyle(
                          fontSize: 12,
                          color: PdfColors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 24),
              pw.SizedBox(
                width: qrBoxPt,
                height: qrBoxPt,
                child: pw.Stack(
                  alignment: pw.Alignment.center,
                  children: [
                    pw.CustomPaint(
                      size: const PdfPoint(qrBoxPt, qrBoxPt),
                      painter: (canvas, size) {
                        canvas.setFillColor(pdfColor);
                        final cell = size.x / matrix.moduleCount;
                        for (var r = 0; r < matrix.moduleCount; r++) {
                          for (var c = 0; c < matrix.moduleCount; c++) {
                            if (matrix.isDark(r, c)) {
                              // PDF canvas y=0 is bottom-left.
                              final x = c * cell;
                              final y = size.y - (r + 1) * cell;
                              canvas.drawRect(x, y, cell + 0.15, cell + 0.15);
                              canvas.fillPath();
                            }
                          }
                        }
                      },
                    ),
                    if (config.hasLogo)
                      pw.Container(
                        width: 68,
                        height: 68,
                        padding: const pw.EdgeInsets.all(6),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white,
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
                          border: pw.Border.all(color: pdfColor, width: 2),
                        ),
                        child: logoImg != null
                            ? pw.Image(logoImg, fit: pw.BoxFit.cover)
                            : pw.Container(
                                alignment: pw.Alignment.center,
                                decoration: pw.BoxDecoration(
                                  color: config.logoKind == QrLogoKind.cscCrown
                                      ? const PdfColor.fromInt(0xFFB91C1C)
                                      : pdfColor,
                                  borderRadius: const pw.BorderRadius.all(
                                    pw.Radius.circular(8),
                                  ),
                                ),
                                child: pw.Text(
                                  config.logoKind == QrLogoKind.cscCrown ? 'CSC' : 'UPI',
                                  style: pw.TextStyle(
                                    color: PdfColors.white,
                                    fontWeight: pw.FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                payload.length > 96 ? '${payload.substring(0, 96)}...' : payload,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  return Uint8List.fromList(await doc.save());
}
