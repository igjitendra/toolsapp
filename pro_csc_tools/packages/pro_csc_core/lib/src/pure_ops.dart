import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'geometry.dart';
import 'models.dart';

/// Bundles multiple named files into a single ZIP archive.
Uint8List zipNamedFiles(List<NamedBytes> files) {
  if (files.isEmpty) failUser('Choose at least one file to zip.');
  final archive = Archive();
  final seen = <String>{};
  for (var i = 0; i < files.length; i++) {
    final f = files[i];
    var name = f.name.trim().isEmpty ? 'file-${i + 1}' : f.name;
    var suffix = 2;
    while (seen.contains(name)) {
      name = '${suffix++}-${f.name}';
    }
    seen.add(name);
    archive.addFile(ArchiveFile(name, f.bytes.length, f.bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

enum ImagePdfOrientation { auto, portrait, landscape }

enum ImagePdfMargin {
  none(0.0),
  normal(28.35), // 10 mm
  wide(56.70); // 20 mm

  final double points;
  const ImagePdfMargin(this.points);
}

class ImagePdfItem {
  final String name;
  final Uint8List bytes;
  final int quarterTurns;

  const ImagePdfItem({
    required this.name,
    required this.bytes,
    this.quarterTurns = 0,
  });
}

img.Image _flattenTransparentWhite(img.Image src) {
  if (src.numChannels < 4) return src;
  final bg = img.Image(width: src.width, height: src.height, numChannels: 3);
  img.fill(bg, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(bg, src);
  return bg;
}

/// Builds a multi-page PDF from ordered/rotated image items with exact page size,
/// orientation, 3-tier margins (`0/10/20 mm`), JPEG quality (`30..100`), and progress.
Future<Uint8List> buildImagesPdfFromItems(
  List<ImagePdfItem> items, {
  String pageSize = 'A4',
  ImagePdfOrientation orientation = ImagePdfOrientation.auto,
  ImagePdfMargin margin = ImagePdfMargin.normal,
  int quality = 85,
  void Function(int done, int total)? onProgress,
}) async {
  if (items.isEmpty) failUser('Choose at least one image.');
  final clampedQuality = quality.clamp(30, 100).toInt();
  final doc = pw.Document();
  final pad = pageSize == 'fit' ? 0.0 : margin.points;

  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    var decoded = img.decodeImage(item.bytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      failUser('Could not decode "${item.name}". Use PNG, JPEG, WebP or BMP.');
    }
    decoded = img.bakeOrientation(decoded);
    final turns = ((item.quarterTurns % 4) + 4) % 4;
    if (turns != 0) {
      decoded = img.copyRotate(decoded, angle: turns * 90);
    }
    decoded = _flattenTransparentWhite(decoded);
    const maxEdge = 2400;
    final longest = math.max(decoded.width, decoded.height);
    if (longest > maxEdge) {
      final scale = maxEdge / longest;
      decoded = img.copyResize(
        decoded,
        width: math.max(1, (decoded.width * scale).round()),
        height: math.max(1, (decoded.height * scale).round()),
      );
    }
    final jpg = Uint8List.fromList(img.encodeJpg(decoded, quality: clampedQuality));
    final pdfImg = pw.MemoryImage(jpg);
    final w = decoded.width.toDouble();
    final h = decoded.height.toDouble();

    PdfPageFormat format;
    if (pageSize == 'fit') {
      const fitW = 595.28;
      format = PdfPageFormat(fitW, fitW * h / math.max(1.0, w));
    } else {
      final (a, b) = standardPageSizes[pageSize] ?? a4Size;
      final useLandscape = switch (orientation) {
        ImagePdfOrientation.auto => w > h,
        ImagePdfOrientation.portrait => false,
        ImagePdfOrientation.landscape => true,
      };
      format = useLandscape ? PdfPageFormat(b, a) : PdfPageFormat(a, b);
    }

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.all(pad),
        build: (_) => pw.Center(
          child: pw.Image(pdfImg, fit: pw.BoxFit.contain),
        ),
      ),
    );
    onProgress?.call(i + 1, items.length);
  }
  return Uint8List.fromList(await doc.save());
}

/// Builds a multi-page PDF from raw image files (`JPG`, `PNG`, `WebP`, `BMP`).
Future<Uint8List> imagesToPdfBytes(
  List<NamedBytes> images, {
  String pageSize = 'fit',
  bool margin = true,
  ImagePdfMargin? marginMode,
  ImagePdfOrientation orientation = ImagePdfOrientation.auto,
  int quality = 92,
}) =>
    buildImagesPdfFromItems(
      images.map((e) => ImagePdfItem(name: e.name, bytes: e.bytes)).toList(),
      pageSize: pageSize,
      orientation: orientation,
      margin: marginMode ?? (margin ? ImagePdfMargin.normal : ImagePdfMargin.none),
      quality: quality,
    );

/// Generates a clean PDF containing one or more QR codes with labels.
Future<Uint8List> buildQrPdfBytes({
  required String data,
  String title = '',
  String caption = '',
  String pageSize = 'A4',
}) async {
  if (data.trim().isEmpty) failUser('Enter text or a URL for the QR code.');
  final (w, h) = standardPageSizes[pageSize] ?? a4Size;
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(w, h),
      build: (_) => pw.Center(
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            if (title.trim().isNotEmpty) ...[
              pw.Text(
                winAnsi(title.trim()),
                style: const pw.TextStyle(
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 20),
            ],
            pw.Container(
              padding: const pw.EdgeInsets.all(18),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400, width: 1),
                borderRadius: pw.BorderRadius.circular(12),
              ),
              child: pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(
                  errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                ),
                data: data.trim(),
                width: 240,
                height: 240,
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text(
              winAnsi(caption.trim().isNotEmpty ? caption.trim() : data.trim()),
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

/// Generates a clean readable PDF from plain text / Markdown report lines.
Future<Uint8List> buildTextPdfBytes(
  String title,
  String body, {
  String pageSize = 'A4',
}) async {
  final (w, h) = standardPageSizes[pageSize] ?? a4Size;
  final doc = pw.Document();
  final paragraphs = body.split('\n');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat(w, h),
      margin: const pw.EdgeInsets.all(42),
      build: (_) => [
        if (title.trim().isNotEmpty) ...[
          pw.Text(
            winAnsi(title.trim()),
            style: const pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 14),
        ],
        for (final line in paragraphs)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(
              winAnsi(line),
              style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2.5),
            ),
          ),
      ],
    ),
  );
  return Uint8List.fromList(await doc.save());
}

/// Builds a scan PDF from laid-out sheets and image byte buffers.
Future<Uint8List> buildScanPdfBytes(
  List<ScanSheet> sheets,
  List<Uint8List> imageBytes,
) async {
  final decoded = imageBytes.map((b) {
    final im = img.decodeImage(b);
    if (im == null) failUser('A scan image could not be decoded.');
    return im;
  }).toList();

  final doc = pw.Document();
  for (final sheet in sheets) {
    final placedWidgets = <pw.Widget>[];
    for (final item in sheet.items) {
      final src = decoded[item.img];
      final crop = item.crop;
      final cx = (crop.x * src.width).round().clamp(0, src.width - 1);
      final cy = (crop.y * src.height).round().clamp(0, src.height - 1);
      final cw = (crop.w * src.width).round().clamp(1, src.width - cx);
      final ch = (crop.h * src.height).round().clamp(1, src.height - cy);
      final region = (cx == 0 && cy == 0 && cw == src.width && ch == src.height)
          ? src
          : img.copyCrop(src, x: cx, y: cy, width: cw, height: ch);
      final jpg = Uint8List.fromList(img.encodeJpg(region, quality: 90));
      final mem = pw.MemoryImage(jpg);
      // PDF coordinates in `pw.Positioned` are from top-left; ScanPlaced y is from bottom.
      final top = sheet.height - item.y - item.h;
      placedWidgets.add(
        pw.Positioned(
          left: item.x,
          top: top,
          child: pw.SizedBox(
            width: item.w,
            height: item.h,
            child: pw.Image(mem, fit: pw.BoxFit.fill),
          ),
        ),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(sheet.width, sheet.height),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(children: placedWidgets),
      ),
    );
  }
  return Uint8List.fromList(await doc.save());
}

/// Re-encodes JPEG bytes at [quality] and optional [maxSide], returning null if invalid.
Uint8List? recompressJpegBytes(Uint8List bytes, int quality, int maxSide) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  var working = decoded;
  if (maxSide > 0 && math.max(decoded.width, decoded.height) > maxSide) {
    working = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: maxSide)
        : img.copyResize(decoded, height: maxSide);
  }
  return Uint8List.fromList(
    img.encodeJpg(working, quality: quality.clamp(1, 100)),
  );
}

/// Returns true when an already-decoded image is almost uniformly white/blank.
bool isNearBlankRawImage(img.Image im, {double inkRatioThreshold = 0.0025}) {
  if (im.width <= 0 || im.height <= 0) return true;
  final targetW = math.min(240, im.width);
  final small = targetW < im.width ? img.copyResize(im, width: targetW) : im;
  var darkPixels = 0;
  final total = small.width * small.height;
  for (final p in small) {
    final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
    if (lum < 235) darkPixels++;
  }
  return total > 0 && (darkPixels / total) < inkRatioThreshold;
}

/// Returns true when a rendered page bitmap is almost uniformly white/blank.
bool isNearBlankBitmap(Uint8List imageBytes, {double inkRatioThreshold = 0.0025}) {
  final im = img.decodeImage(imageBytes);
  if (im == null) return false;
  return isNearBlankRawImage(im, inkRatioThreshold: inkRatioThreshold);
}

/// Trims bright paper margins from a rendered page bitmap, returning `[x, y, w, h]`
/// fractions (y from top) or null if there is nothing meaningful to crop.
List<double>? autoCropImageMargin(Uint8List imageBytes) {
  final im = img.decodeImage(imageBytes);
  if (im == null) return null;
  final scale = math.min(1.0, 600.0 / math.max(im.width, im.height));
  final small = scale < 1.0
      ? img.copyResize(
          im,
          width: math.max(1, (im.width * scale).round()),
          height: math.max(1, (im.height * scale).round()),
        )
      : im;

  // Paper brightness = 90th percentile luminance.
  final hist = List<int>.filled(256, 0);
  final total = small.width * small.height;
  for (final p in small) {
    final l = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
    hist[l]++;
  }
  var paper = 255;
  var seen = 0;
  while (paper > 0 && seen + hist[paper] < total ~/ 10) {
    seen += hist[paper--];
  }
  final threshold = math.max(30, paper - 35);

  var minX = small.width;
  var minY = small.height;
  var maxX = -1;
  var maxY = -1;
  for (var y = 0; y < small.height; y++) {
    for (var x = 0; x < small.width; x++) {
      final p = small.getPixel(x, y);
      final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      if (lum < threshold) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < minX || maxY < minY) return null;
  const pad = 0.015;
  final x0 = (minX / small.width - pad).clamp(0.0, 1.0);
  final y0 = (minY / small.height - pad).clamp(0.0, 1.0);
  final x1 = ((maxX + 1) / small.width + pad).clamp(0.0, 1.0);
  final y1 = ((maxY + 1) / small.height + pad).clamp(0.0, 1.0);
  final w = x1 - x0;
  final h = y1 - y0;
  if (w < 0.06 || h < 0.06 || (w >= 0.97 && h >= 0.97)) return null;
  return [x0, y0, w, h];
}

class ProcessedScanResult {
  final Uint8List jpegBytes;
  final int width;
  final int height;
  final String bgHex;
  const ProcessedScanResult({
    required this.jpegBytes,
    required this.width,
    required this.height,
    required this.bgHex,
  });
}

/// Pure-Dart image pipeline for scan review: crop/perspective quad bounding box,
/// rotation, Adobe-style filters, brightness/contrast, paper background estimation,
/// and cleanup/markup strokes.
ProcessedScanResult processScanImageBytes(
  Uint8List srcBytes, {
  List<double>? corners,
  int rotation = 0,
  String filter = 'original',
  double brightness = 0,
  double contrast = 0,
  List<ScanStroke> strokes = const [],
  int maxSize = 2000,
}) {
  var im = img.decodeImage(srcBytes);
  if (im == null) failUser('Could not read scan photo.');

  final longSide = math.max(im.width, im.height);
  if (maxSize > 0 && longSide > maxSize) {
    im = im.width >= im.height
        ? img.copyResize(im, width: maxSize)
        : img.copyResize(im, height: maxSize);
  }

  // Perspective warp from 4 normalized corners [x0,y0, x1,y1, x2,y2, x3,y3].
  if (corners != null && corners.length == 8) {
    im = _perspectiveWarp(im, corners);
  }

  final normRot = ((rotation % 360) + 360) % 360;
  if (normRot != 0) {
    im = img.copyRotate(im, angle: normRot);
  }

  // Filter pass.
  switch (filter) {
    case 'gray':
      im = img.grayscale(im);
      im = img.normalize(im, min: 0, max: 255);
      break;
    case 'auto':
      im = img.adjustColor(im, contrast: 1.18, saturation: 1.15, brightness: 1.05);
      break;
    case 'light':
      im = img.grayscale(im);
      for (final p in im) {
        final v = p.r.toDouble();
        final out = v >= 230
            ? 255
            : (255.0 * math.pow(v / 230.0, 2.3)).round().clamp(0, 255);
        p.r = out;
        p.g = out;
        p.b = out;
      }
      break;
    case 'whiteboard':
      im = img.adjustColor(im, contrast: 1.35, saturation: 1.45, brightness: 1.08);
      break;
    default:
      break;
  }

  if (brightness != 0 || contrast != 0) {
    final alpha = 1.0 + contrast * 0.8;
    final beta = 128.0 * (1.0 - alpha) + brightness * 90.0;
    for (final p in im) {
      p.r = (p.r * alpha + beta).round().clamp(0, 255);
      p.g = (p.g * alpha + beta).round().clamp(0, 255);
      p.b = (p.b * alpha + beta).round().clamp(0, 255);
    }
  }

  // Estimate mean paper colour before drawing strokes (used by Cleanup "Auto").
  var sumR = 0;
  var sumG = 0;
  var sumB = 0;
  final count = im.width * im.height;
  for (final p in im) {
    sumR += p.r.toInt();
    sumG += p.g.toInt();
    sumB += p.b.toInt();
  }
  final avgR = (sumR / math.max(1, count)).round().clamp(0, 255);
  final avgG = (sumG / math.max(1, count)).round().clamp(0, 255);
  final avgB = (sumB / math.max(1, count)).round().clamp(0, 255);
  final bgHex =
      '#${avgR.toRadixString(16).padLeft(2, '0')}${avgG.toRadixString(16).padLeft(2, '0')}${avgB.toRadixString(16).padLeft(2, '0')}';

  // Burn in cleanup & markup strokes.
  for (final s in strokes) {
    _drawStrokeOnImage(im, s);
  }

  final encoded = Uint8List.fromList(img.encodeJpg(im, quality: 90));
  return ProcessedScanResult(
    jpegBytes: encoded,
    width: im.width,
    height: im.height,
    bgHex: bgHex,
  );
}

img.Image _perspectiveWarp(img.Image src, List<double> c) {
  final w = src.width.toDouble();
  final h = src.height.toDouble();
  final rawPts = [
    (c[0].clamp(0.0, 1.0) * w, c[1].clamp(0.0, 1.0) * h),
    (c[2].clamp(0.0, 1.0) * w, c[3].clamp(0.0, 1.0) * h),
    (c[4].clamp(0.0, 1.0) * w, c[5].clamp(0.0, 1.0) * h),
    (c[6].clamp(0.0, 1.0) * w, c[7].clamp(0.0, 1.0) * h),
  ];
  // Sort into TL, TR, BR, BL.
  final tl = rawPts.reduce((a, b) => (a.$1 + a.$2) <= (b.$1 + b.$2) ? a : b);
  final br = rawPts.reduce((a, b) => (a.$1 + a.$2) >= (b.$1 + b.$2) ? a : b);
  final tr = rawPts.reduce((a, b) => (a.$1 - a.$2) >= (b.$1 - b.$2) ? a : b);
  final bl = rawPts.reduce((a, b) => (a.$1 - a.$2) <= (b.$1 - b.$2) ? a : b);

  double dist((double, double) a, (double, double) b) =>
      math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

  final outW = math.max(16, math.max(dist(tl, tr), dist(bl, br)).round());
  final outH = math.max(16, math.max(dist(tl, bl), dist(tr, br)).round());
  return img.copyRectify(
    src,
    topLeft: img.Point(tl.$1.round(), tl.$2.round()),
    topRight: img.Point(tr.$1.round(), tr.$2.round()),
    bottomRight: img.Point(br.$1.round(), br.$2.round()),
    bottomLeft: img.Point(bl.$1.round(), bl.$2.round()),
    toImage: img.Image(width: outW, height: outH),
  );
}

void _drawStrokeOnImage(img.Image target, ScanStroke s) {
  if (s.points.length < 2) return;
  final hex = s.color.replaceFirst('#', '');
  final rgb = int.tryParse(hex, radix: 16) ?? 0x000000;
  final color = img.ColorRgb8((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF);
  final pts = <(int, int)>[];
  for (var i = 0; i + 1 < s.points.length; i += 2) {
    pts.add((
      (s.points[i] * target.width).round().clamp(0, target.width - 1),
      (s.points[i + 1] * target.height).round().clamp(0, target.height - 1),
    ));
  }
  final thickness = math.max(1, (s.width * target.width).round());
  if (s.shape == 'fill' || s.shape == 'rect') {
    final a = pts.first;
    final b = pts.last;
    final x1 = math.min(a.$1, b.$1);
    final y1 = math.min(a.$2, b.$2);
    final x2 = math.max(a.$1, b.$1);
    final y2 = math.max(a.$2, b.$2);
    if (s.shape == 'fill') {
      img.fillRect(target, x1: x1, y1: y1, x2: x2, y2: y2, color: color);
    } else {
      img.drawRect(
        target,
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        color: color,
        thickness: thickness,
      );
    }
  } else if (s.shape == 'ellipse') {
    final a = pts.first;
    final b = pts.last;
    final cx = ((a.$1 + b.$1) / 2).round();
    final cy = ((a.$2 + b.$2) / 2).round();
    final rx = ((b.$1 - a.$1).abs() / 2).round();
    final ry = ((b.$2 - a.$2).abs() / 2).round();
    // Approximate ellipse outline cleanly with 48 segments.
    const steps = 48;
    for (var i = 0; i < steps; i++) {
      final t1 = (i / steps) * math.pi * 2;
      final t2 = ((i + 1) / steps) * math.pi * 2;
      img.drawLine(
        target,
        x1: cx + (rx * math.cos(t1)).round(),
        y1: cy + (ry * math.sin(t1)).round(),
        x2: cx + (rx * math.cos(t2)).round(),
        y2: cy + (ry * math.sin(t2)).round(),
        color: color,
        thickness: thickness,
      );
    }
  } else {
    if (pts.length == 1) {
      img.fillCircle(
        target,
        x: pts[0].$1,
        y: pts[0].$2,
        radius: math.max(1, thickness ~/ 2),
        color: color,
      );
    } else {
      for (var i = 0; i < pts.length - 1; i++) {
        img.drawLine(
          target,
          x1: pts[i].$1,
          y1: pts[i].$2,
          x2: pts[i + 1].$1,
          y2: pts[i + 1].$2,
          color: color,
          thickness: thickness,
        );
      }
    }
  }
}

class DocxPageContent {
  final List<String> paragraphs;
  final Uint8List? fallbackJpeg;
  final int widthPt;
  final int heightPt;

  const DocxPageContent({
    this.paragraphs = const [],
    this.fallbackJpeg,
    this.widthPt = 595,
    this.heightPt = 842,
  });
}

String _escapeXml(String s) {
  final buf = StringBuffer();
  for (final code in s.runes) {
    switch (code) {
      case 0x26:
        buf.write('&amp;');
      case 0x3C:
        buf.write('&lt;');
      case 0x3E:
        buf.write('&gt;');
      case 0x22:
        buf.write('&quot;');
      default:
        if (code == 0x09 || (code >= 0x20 && code != 0xFFFE && code != 0xFFFF)) {
          buf.writeCharCode(code);
        }
    }
  }
  return buf.toString();
}

/// Generates an OpenXML `.docx` archive from extracted page text / page images.
Uint8List buildDocxBytes(List<DocxPageContent> pages) {
  if (pages.isEmpty) failUser('This PDF has no pages.');
  const emuPerPt = 12700;
  const maxW = 6120130;
  const maxH = 8900000;
  final archive = Archive();
  void put(String name, List<int> bytes) =>
      archive.addFile(ArchiveFile(name, bytes.length, bytes));

  final body = StringBuffer();
  final rels = StringBuffer();
  for (var i = 0; i < pages.length; i++) {
    final page = pages[i];
    final newPage = i > 0 ? '<w:pPr><w:pageBreakBefore/></w:pPr>' : '';
    final charCount = page.paragraphs.fold<int>(0, (s, p) => s + p.length);
    if (charCount >= 50 || page.fallbackJpeg == null) {
      if (page.paragraphs.isEmpty) {
        body.write('<w:p>$newPage</w:p>');
      } else {
        for (var k = 0; k < page.paragraphs.length; k++) {
          body.write(
            '<w:p>${k == 0 ? newPage : ''}<w:r><w:t xml:space="preserve">${_escapeXml(page.paragraphs[k])}</w:t></w:r></w:p>',
          );
        }
      }
      continue;
    }

    final id = 'page${i + 1}';
    put('word/media/$id.jpeg', page.fallbackJpeg!);
    final safeW = math.max(1, page.widthPt);
    final safeH = math.max(1, page.heightPt);
    final k = math.min(
      maxW / (safeW * emuPerPt),
      maxH / (safeH * emuPerPt),
    );
    final cx = (safeW * emuPerPt * k).round();
    final cy = (safeH * emuPerPt * k).round();
    rels.write(
      '<Relationship Id="$id" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/$id.jpeg"/>',
    );
    body.write(
      '<w:p>$newPage<w:r><w:drawing><wp:inline><wp:extent cx="$cx" cy="$cy"/><wp:docPr id="${i + 1}" name="Page ${i + 1}"/>'
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic>'
      '<pic:nvPicPr><pic:cNvPr id="${i + 1}" name="$id.jpeg"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="$id"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
      '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>',
    );
  }

  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  put(
    '[Content_Types].xml',
    utf8.encode(
      '$head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>',
    ),
  );
  put(
    '_rels/.rels',
    utf8.encode(
      '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>',
    ),
  );
  put(
    'word/_rels/document.xml.rels',
    utf8.encode(
      '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>',
    ),
  );
  put(
    'word/document.xml',
    utf8.encode(
      '$head<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>$body'
      '<w:sectPr><w:pgSz w="11906" w="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" '
      'w:header="0" w:footer="0" w:gutter="0"/></w:sectPr></w:body></w:document>',
    ),
  );

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// Compares extracted per-page text of two PDFs and returns a structured Markdown diff report.
String compareTextPages(
  String nameA,
  List<String> pagesA,
  String nameB,
  List<String> pagesB,
) {
  final maxPages = math.max(pagesA.length, pagesB.length);
  final buf = StringBuffer()
    ..writeln('# PDF Comparison Report')
    ..writeln('- File A: $nameA (${pagesA.length} pages)')
    ..writeln('- File B: $nameB (${pagesB.length} pages)')
    ..writeln();

  var identicalPages = 0;
  for (var i = 0; i < maxPages; i++) {
    final a = i < pagesA.length ? pagesA[i].trim() : null;
    final b = i < pagesB.length ? pagesB[i].trim() : null;
    if (a == b) {
      identicalPages++;
      continue;
    }
    buf.writeln('## Page ${i + 1}');
    if (a == null) {
      buf.writeln('+ Added in $nameB (${b!.length} chars)');
      buf.writeln();
      continue;
    }
    if (b == null) {
      buf.writeln('- Removed from $nameA (${a.length} chars)');
      buf.writeln();
      continue;
    }
    final linesA = a.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final linesB = b.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final countsA = <String, int>{};
    for (final line in linesA) {
      countsA[line] = (countsA[line] ?? 0) + 1;
    }
    final countsB = <String, int>{};
    for (final line in linesB) {
      countsB[line] = (countsB[line] ?? 0) + 1;
    }
    final diffs = <String>[];
    final leftRem = Map<String, int>.from(countsB);
    for (final line in linesA) {
      final rem = leftRem[line] ?? 0;
      if (rem > 0) {
        leftRem[line] = rem - 1;
      } else {
        diffs.add('- $line');
      }
    }
    final rightRem = Map<String, int>.from(countsA);
    for (final line in linesB) {
      final rem = rightRem[line] ?? 0;
      if (rem > 0) {
        rightRem[line] = rem - 1;
      } else {
        diffs.add('+ $line');
      }
    }
    if (diffs.isEmpty) {
      buf.writeln('(Whitespace / line-break differences only)');
    } else {
      for (final d in diffs) {
        buf.writeln(d);
      }
    }
    buf.writeln();
  }

  buf.writeln('---');
  buf.writeln('Identical pages: $identicalPages / $maxPages');
  return buf.toString();
}

/// Best-effort reader for classic PDF `/Info` dictionary string fields.
Map<String, String> readBasicPdfInfo(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  String extract(String key) {
    final match = RegExp('/$key\\s*\\(((?:[^()\\\\]|\\\\.)*)\\)').firstMatch(text);
    final raw = match?.group(1) ?? '';
    return raw
        .replaceAll(r'\(', '(')
        .replaceAll(r'\)', ')')
        .replaceAll(r'\\', r'\');
  }

  return {
    'title': extract('Title'),
    'author': extract('Author'),
    'subject': extract('Subject'),
    'keywords': extract('Keywords'),
  };
}

String md5Hex(Uint8List bytes) => md5.convert(bytes).toString();

/// Converts rendered PDF page JPEGs into a crisp grayscale or high-contrast B&W
/// toner-saver PDF matching each page's aspect ratio.
Future<Uint8List> buildGrayscalePdfFromJpegs(
  List<Uint8List> pageJpegs, {
  bool highContrast = true,
  int quality = 86,
}) async {
  if (pageJpegs.isEmpty) failUser('This PDF has no pages to convert.');
  final items = <ImagePdfItem>[];
  for (var i = 0; i < pageJpegs.length; i++) {
    final decoded = img.decodeImage(pageJpegs[i]);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      failUser('Could not render PDF page ${i + 1} to grayscale.');
    }
    var gray = img.grayscale(decoded);
    if (highContrast) {
      gray = img.normalize(gray, min: 0, max: 255);
      gray = img.adjustColor(gray, contrast: 1.32, brightness: 1.06);
    }
    items.add(
      ImagePdfItem(
        name: 'gray_${i + 1}.jpg',
        bytes: Uint8List.fromList(img.encodeJpg(gray, quality: quality.clamp(40, 96).toInt())),
      ),
    );
  }
  return buildImagesPdfFromItems(
    items,
    pageSize: 'fit',
    margin: ImagePdfMargin.none,
    quality: quality.clamp(40, 96).toInt(),
  );
}

/// Renders a crisp official double-bordered CSC Rubber Stamp PNG with optional
/// center ID / date subnote for overlay via `PdfBackend.fillAndSign`.
Uint8List buildRubberStampPng(
  String stampText, {
  String subnote = '',
  int colorRgb = 0xB91C1C,
}) {
  final mainTxt = winAnsi(stampText.trim().isEmpty ? 'VERIFIED BY CSC' : stampText.trim().toUpperCase());
  final subTxt = winAnsi(subnote.trim());

  const w = 480;
  const h = 152;
  final ink = img.ColorRgb8((colorRgb >> 16) & 0xFF, (colorRgb >> 8) & 0xFF, colorRgb & 0xFF);
  final canvas = img.Image(width: w, height: h, numChannels: 4);
  // Subtle light-tinted translucent badge background so underlying text remains neat
  img.fill(canvas, color: img.ColorRgba8(255, 255, 255, 230));

  img.drawRect(canvas, x1: 6, y1: 6, x2: w - 7, y2: h - 7, color: ink, thickness: 5);
  img.drawRect(canvas, x1: 14, y1: 14, x2: w - 15, y2: h - 15, color: ink, thickness: 2);

  final fontMain = mainTxt.length <= 13 ? img.arial48 : img.arial24;
  var tw = 0;
  for (final ch in mainTxt.codeUnits) {
    tw += fontMain.characters[ch]?.xAdvance ?? (fontMain.size ~/ 2);
  }
  final tx = math.max<int>(20, (w - tw) ~/ 2);
  final ty = subTxt.isEmpty ? (mainTxt.length <= 13 ? 48 : 62) : (mainTxt.length <= 13 ? 30 : 42);
  img.drawString(canvas, mainTxt, font: fontMain, x: tx, y: ty, color: ink);

  if (subTxt.isNotEmpty) {
    var sw = 0;
    for (final ch in subTxt.codeUnits) {
      sw += img.arial24.characters[ch]?.xAdvance ?? 12;
    }
    final sx = math.max<int>(20, (w - sw) ~/ 2);
    img.drawString(canvas, subTxt, font: img.arial24, x: sx, y: h - 48, color: ink);
  }
  return Uint8List.fromList(img.encodePng(canvas));
}
