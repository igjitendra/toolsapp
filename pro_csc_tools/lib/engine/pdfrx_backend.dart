import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' hide PdfDocument, PdfPage;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import 'native_bridge.dart';
import 'platform_services.dart';

/// Cross-platform PDF backend powered by `pdfrx` (PDFium on Android, iOS, macOS, Linux)
/// + pure-Dart `pdf` / `image` + platform bridges for OCR and PDF password encryption.
class PdfrxBackend implements PdfBackend {
  final OcrService ocr;
  PdfrxBackend({required this.ocr});

  Future<T> _withDoc<T>(
    Uint8List bytes,
    Future<T> Function(PdfDocument doc) fn, {
    String? password,
  }) async {
    try {
      final doc = await PdfDocument.openData(
        bytes,
        passwordProvider: password == null ? null : () => password,
      );
      try {
        return await fn(doc);
      } finally {
        await doc.dispose();
      }
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password')) {
        failUser('This PDF is password-protected. Unlock it first.');
      }
      failUser('Could not read this PDF. The file may be damaged.');
    }
  }

  @override
  Future<int> pageCount(Uint8List pdfBytes) =>
      _withDoc(pdfBytes, (d) async => d.pages.length);

  @override
  Future<List<(double, double)>> pageSizes(Uint8List pdfBytes) => _withDoc(
        pdfBytes,
        (d) async => [for (final p in d.pages) (p.width, p.height)],
      );

  @override
  Future<List<int>> pageRotations(Uint8List pdfBytes) => _withDoc(
        pdfBytes,
        (d) async => [for (final p in d.pages) p.rotation.index * 90],
      );

  @override
  Future<Uint8List> renderPageJpeg(
    Uint8List pdfBytes,
    int pageIndex, {
    int maxWidth = 1000,
    int quality = 85,
  }) =>
      _withDoc(pdfBytes, (d) async {
        if (pageIndex < 0 || pageIndex >= d.pages.length) {
          failUser('Page ${pageIndex + 1} is out of range.');
        }
        final page = d.pages[pageIndex];
        final w = maxWidth;
        final h = math.max(1, (page.height * w / page.width).round());
        final rendered = await page.render(
          width: w,
          height: h,
          backgroundColor: 0xFFFFFFFF,
        );
        if (rendered == null) failUser('Could not render page ${pageIndex + 1}.');
        try {
          final im = rendered.createImageNF();
          return Uint8List.fromList(img.encodeJpg(im, quality: quality));
        } finally {
          rendered.dispose();
        }
      });

  Future<img.Image> _renderRawImage(PdfPage page, int maxWidth) async {
    final w = math.min<int>(maxWidth, (page.width * 3).round().clamp(400, math.max<int>(400, maxWidth)).toInt());
    final h = math.max<int>(1, (page.height * w / page.width).round());
    final rendered = await page.render(
      width: w,
      height: h,
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) failUser('Could not render page ${page.pageNumber}.');
    try {
      return rendered.createImageNF();
    } finally {
      rendered.dispose();
    }
  }

  @override
  Future<List<String>> extractPageTexts(Uint8List pdfBytes) async {
    if (NativeAndroid.available) {
      final raw = await NativeAndroid.runRead<List<Object?>>(pdfBytes, 'extractPageTextsFile');
      if (raw != null) return [for (final s in raw) s?.toString() ?? ''];
    }
    return _withDoc(pdfBytes, (d) async {
      final out = <String>[];
      for (final p in d.pages) {
        final raw = await p.loadText();
        out.add(raw?.fullText ?? '');
      }
      return out;
    });
  }

  @override
  Future<List<(String, int)>> extractBookmarks(Uint8List pdfBytes) async {
    if (NativeAndroid.available) {
      final raw = await NativeAndroid.runRead<List<Object?>>(pdfBytes, 'extractBookmarksFile');
      if (raw != null) {
        return [
          for (final item in raw)
            if (item is Map)
              (item['title']?.toString() ?? 'Section', (item['pageIndex'] as num?)?.toInt() ?? 0),
        ];
      }
    }
    return _withDoc(pdfBytes, (d) async {
      final outline = await d.loadOutline();
      final marks = <(String, int)>[];
      void walk(List<PdfOutlineNode> nodes) {
        for (final n in nodes) {
          final pageNum = n.dest?.pageNumber;
          if (pageNum != null && pageNum >= 1 && pageNum <= d.pages.length) {
            marks.add((
              n.title.trim().isEmpty
                  ? 'Section ${marks.length + 1}'
                  : n.title.trim(),
              pageNum - 1,
            ));
          }
          if (n.children.isNotEmpty) walk(n.children);
        }
      }

      walk(outline);
      return marks;
    });
  }

  @override
  Future<Uint8List> mergePdfs(List<NamedBytes> files) async {
    if (files.isEmpty) failUser('Pick at least one PDF.');
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runMultiInOut(files, 'mergePdfsFile', const {});
      if (out != null) return out;
    }
    final docs = <PdfDocument>[];
    try {
      for (final f in files) {
        docs.add(await PdfDocument.openData(f.bytes));
      }
      final pages = [for (final d in docs) ...d.pages];
      if (pages.isEmpty) failUser('These PDFs have no pages.');
      final out = await PdfDocument.createNew(sourceName: 'merged.pdf');
      try {
        out.pages = pages;
        return await out.encodePdf();
      } finally {
        await out.dispose();
      }
    } finally {
      for (final d in docs) {
        await d.dispose();
      }
    }
  }

  @override
  Future<Uint8List> alternatePdfs(List<NamedBytes> files, bool reverse) async {
    if (files.isEmpty) failUser('Pick at least two PDFs.');
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runMultiInOut(
        files,
        'alternatePdfsFile',
        {'reverse': reverse},
      );
      if (out != null) return out;
    }
    final docs = <PdfDocument>[];
    try {
      for (final f in files) {
        docs.add(await PdfDocument.openData(f.bytes));
      }
      final stacks = <List<PdfPage>>[];
      for (var i = 0; i < docs.length; i++) {
        final list = docs[i].pages.toList();
        stacks.add((reverse && i > 0) ? list.reversed.toList() : list);
      }
      final maxLen = stacks.fold<int>(0, (m, s) => math.max(m, s.length));
      final combined = <PdfPage>[];
      for (var i = 0; i < maxLen; i++) {
        for (final s in stacks) {
          if (i < s.length) combined.add(s[i]);
        }
      }
      if (combined.isEmpty) failUser('These PDFs have no pages.');
      final out = await PdfDocument.createNew(sourceName: 'mixed.pdf');
      try {
        out.pages = combined;
        return await out.encodePdf();
      } finally {
        await out.dispose();
      }
    } finally {
      for (final d in docs) {
        await d.dispose();
      }
    }
  }

  @override
  Future<List<NamedBytes>> splitByGroups(
    Uint8List pdfBytes,
    List<List<int>> groups,
    List<String> names,
  ) async {
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSplitOut(pdfBytes, 'splitByGroupsFile', {
        'groups': groups,
        'names': names,
      });
      if (out != null) return out;
    }
    return _withDoc(pdfBytes, (src) async {
        final out = <NamedBytes>[];
        for (var i = 0; i < groups.length; i++) {
          final doc = await PdfDocument.createNew(sourceName: '${names[i]}.pdf');
          try {
            doc.pages = [for (final idx in groups[i]) src.pages[idx]];
            out.add(NamedBytes(names[i], await doc.encodePdf()));
          } finally {
            await doc.dispose();
          }
        }
        return out;
      });
  }

  @override
  Future<List<NamedBytes>> splitHalf(Uint8List pdfBytes, String mode) async {
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSplitOut(pdfBytes, 'splitHalfFile', {'mode': mode});
      if (out != null) return out;
    }
    if (mode == 'file') {
      return _withDoc(pdfBytes, (src) async {
        final n = src.pages.length;
        if (n < 2) failUser('Need at least 2 pages to split in half.');
        final h = (n + 1) ~/ 2;
        return splitByGroups(
          pdfBytes,
          [
            [for (var i = 0; i < h; i++) i],
            [for (var i = h; i < n; i++) i],
          ],
          const ['first-half', 'second-half'],
        );
      });
    }

    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
      for (final p in src.pages) {
        final im = await _renderRawImage(p, 2200);
        final regions = mode == 'vertical'
            ? [
                img.copyCrop(im, x: 0, y: 0, width: im.width ~/ 2, height: im.height),
                img.copyCrop(
                  im,
                  x: im.width ~/ 2,
                  y: 0,
                  width: im.width - im.width ~/ 2,
                  height: im.height,
                ),
              ]
            : [
                img.copyCrop(im, x: 0, y: 0, width: im.width, height: im.height ~/ 2),
                img.copyCrop(
                  im,
                  x: 0,
                  y: im.height ~/ 2,
                  width: im.width,
                  height: im.height - im.height ~/ 2,
                ),
              ];
        for (final r in regions) {
          final jpg = Uint8List.fromList(img.encodeJpg(r, quality: 90));
          final halfW = mode == 'vertical' ? p.width / 2 : p.width;
          final halfH = mode == 'vertical' ? p.height : p.height / 2;
          out.addPage(
            pw.Page(
              pageFormat: PdfPageFormat(halfW, halfH),
              margin: pw.EdgeInsets.zero,
              build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
            ),
          );
        }
      }
      return [NamedBytes('sliced', Uint8List.fromList(await out.save()))];
    });
  }

  @override
  Future<List<NamedBytes>> splitBySize(Uint8List pdfBytes, String maxMb) async {
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSplitOut(pdfBytes, 'splitBySizeFile', {'maxMb': maxMb});
      if (out != null) return out;
    }
    final limit = ((double.tryParse(maxMb.trim()) ?? 0) * 1024 * 1024).round();
    if (limit <= 0) failUser('Enter a size limit in MB.');
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final parts = <Uint8List>[];
      var cur = <int>[];
      Uint8List? lastBytes;

      Future<Uint8List> buildIndices(List<int> indices) async {
        final d = await PdfDocument.createNew(sourceName: 'part.pdf');
        try {
          d.pages = [for (final i in indices) src.pages[i]];
          return await d.encodePdf();
        } finally {
          await d.dispose();
        }
      }

      for (var i = 0; i < src.pages.length; i++) {
        final candidate = await buildIndices([...cur, i]);
        if (candidate.length > limit && cur.isNotEmpty && lastBytes != null) {
          parts.add(lastBytes);
          cur = [i];
          lastBytes = await buildIndices(cur);
        } else {
          cur.add(i);
          lastBytes = candidate;
        }
      }
      if (lastBytes != null) parts.add(lastBytes);
      return [
        for (var i = 0; i < parts.length; i++)
          NamedBytes('part-${i + 1}', parts[i]),
      ];
    });
  }

  @override
  Future<Uint8List> organizePages(Uint8List pdfBytes, List<PageOrder> all) async {
    final kept = all.where((o) => !o.deleted).toList();
    if (kept.isEmpty) failUser('Keep at least one page.');
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSingleInOut(pdfBytes, 'organizePagesFile', {
        'orders': [for (final o in all) o.toJson()],
      });
      if (out != null) return out;
    }

    // Fast path when no per-page extra rotation is requested.
    if (kept.every((o) => o.rot % 360 == 0)) {
      return _withDoc(pdfBytes, (src) async {
        if (src.pages.isEmpty) failUser('This PDF has no pages.');
        for (final o in kept) {
          if (o.index < 0 || o.index >= src.pages.length) {
            failUser('Page ${o.index + 1} is out of range.');
          }
        }
        final out = await PdfDocument.createNew(sourceName: 'organized.pdf');
        try {
          out.pages = [for (final o in kept) src.pages[o.index]];
          return await out.encodePdf();
        } finally {
          await out.dispose();
        }
      });
    }

    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
      for (final o in kept) {
        if (o.index < 0 || o.index >= src.pages.length) {
          failUser('Page ${o.index + 1} is out of range.');
        }
        final page = src.pages[o.index];
        var im = await _renderRawImage(page, 2000);
        final rot = ((o.rot % 360) + 360) % 360;
        if (rot != 0) im = img.copyRotate(im, angle: rot);
        final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
        final w = rot % 180 != 0 ? page.height : page.width;
        final h = rot % 180 != 0 ? page.width : page.height;
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(w, h),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
          ),
        );
      }
      return Uint8List.fromList(await out.save());
    });
  }

  @override
  Future<Uint8List> rotatePages(
    Uint8List pdfBytes,
    int angle,
    String pagesSpec,
  ) async {
    final normAngle = ((angle % 360) + 360) % 360;
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSingleInOut(pdfBytes, 'rotatePagesFile', {
        'angle': normAngle,
        'pagesSpec': pagesSpec,
      });
      if (out != null) return out;
    }
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final sel = pagesSpec.trim().isEmpty
          ? {for (var i = 0; i < src.pages.length; i++) i}
          : parseRanges(pagesSpec, src.pages.length).expand((g) => g).toSet();
      final order = [
        for (var i = 0; i < src.pages.length; i++)
          PageOrder(index: i, rot: sel.contains(i) ? normAngle : 0),
      ];
      return organizePages(pdfBytes, order);
    });
  }

  @override
  Future<Uint8List> flipPages(Uint8List pdfBytes, String axis) async {
    if (axis != 'h' && axis != 'v' && axis != 'both') {
      failUser('Choose Horizontal, Vertical, or Both.');
    }
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSingleInOut(pdfBytes, 'flipPagesFile', {'axis': axis});
      if (out != null) return out;
    }
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
      for (final p in src.pages) {
        var im = await _renderRawImage(p, 2000);
        if (axis == 'h' || axis == 'both') im = img.flipHorizontal(im);
        if (axis == 'v' || axis == 'both') im = img.flipVertical(im);
        final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(p.width, p.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
          ),
        );
      }
      return Uint8List.fromList(await out.save());
    });
  }

  static const Map<String, (int, int)> _gridMap = {
    '2': (2, 1),
    '4': (2, 2),
    '6': (2, 3),
    '9': (3, 3),
    '16': (4, 4),
  };

  @override
  Future<Uint8List> nUpPages(
    Uint8List pdfBytes,
    String perSheet,
    bool lines,
  ) async {
    final grid = _gridMap[perSheet];
    if (grid == null) failUser('Choose 2, 4, 6, 9 or 16 pages per sheet.');
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'nUpPagesFile',
      {'perSheet': perSheet, 'lines': lines},
    );
    if (native != null) return native;
    final (c0, r0) = grid;

    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final w0 = src.pages.first.width > 0 ? src.pages.first.width : 1.0;
      final h0 = src.pages.first.height > 0 ? src.pages.first.height : 1.0;
      const m = 18.0;
      const portrait = a4Size;
      final landscape = (a4Size.$2, a4Size.$1);
      final a = c0 > r0
          ? (c0, r0, landscape.$1, landscape.$2)
          : (c0, r0, portrait.$1, portrait.$2);
      final b = c0 > r0
          ? (r0, c0, portrait.$1, portrait.$2)
          : (r0, c0, landscape.$1, landscape.$2);
      double fit((int, int, double, double) l) =>
          math.min((l.$3 - m * 2) / l.$1 / w0, (l.$4 - m * 2) / l.$2 / h0);
      final (cols, rows, sheetW, sheetH) = fit(b) > fit(a) ? b : a;
      final cw = (sheetW - m * 2) / cols;
      final ch = (sheetH - m * 2) / rows;
      final perPage = cols * rows;

      final rendered = <pw.MemoryImage>[];
      for (final p in src.pages) {
        final im = await _renderRawImage(p, 1400);
        rendered.add(
          pw.MemoryImage(Uint8List.fromList(img.encodeJpg(im, quality: 88))),
        );
      }

      final out = pw.Document();
      for (var start = 0; start < rendered.length; start += perPage) {
        final chunk = rendered.sublist(
          start,
          math.min(start + perPage, rendered.length),
        );
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(sheetW, sheetH),
            margin: const pw.EdgeInsets.all(m),
            build: (_) => pw.GridView(
              crossAxisCount: cols,
              childAspectRatio: cw / ch,
              children: [
                for (var idx = 0; idx < perPage; idx++)
                  pw.Container(
                    decoration: lines
                        ? pw.BoxDecoration(
                            border: pw.Border.all(
                              color: PdfColors.grey400,
                              width: 0.5,
                            ),
                          )
                        : null,
                    padding: const pw.EdgeInsets.all(4),
                    child: idx < chunk.length
                        ? pw.Image(chunk[idx], fit: pw.BoxFit.contain)
                        : pw.SizedBox(),
                  ),
              ],
            ),
          ),
        );
      }
        return Uint8List.fromList(await out.save());
      });
  }

  @override
  Future<Uint8List> cropOrResize(
    Uint8List pdfBytes,
    String mode,
    String sizeName,
    Map<String, List<double>> boxes,
  ) async {
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'cropOrResizeFile',
      {'mode': mode, 'sizeName': sizeName, 'boxes': boxes},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      if (mode == 'crop') {
        final validCount = [
          for (var i = 0; i < src.pages.length; i++)
            if ((boxes['$i']?.length ?? 0) >= 4) i,
        ].length;
        if (validCount == 0) {
          failUser('Pull a page’s corners in, or tap Auto crop, to choose what to keep.');
        }
      }
      final out = pw.Document();
      final (a, b) = standardPageSizes[sizeName] ?? a4Size;

      for (var i = 0; i < src.pages.length; i++) {
        final p = src.pages[i];
        var im = await _renderRawImage(p, 2000);
        var pageW = p.width > 0 ? p.width : a4Size.$1;
        var pageH = p.height > 0 ? p.height : a4Size.$2;

        if (mode == 'crop') {
          final box = boxes['$i'];
          if (box != null && box.length >= 4) {
            final fx = box[0].clamp(0.0, 1.0).toDouble();
            final fy = box[1].clamp(0.0, 1.0).toDouble();
            final fw = box[2].clamp(0.0, 1.0 - fx).toDouble();
            final fh = box[3].clamp(0.0, 1.0 - fy).toDouble();
            final x = (fx * im.width).round().clamp(0, im.width - 1).toInt();
            final y = (fy * im.height).round().clamp(0, im.height - 1).toInt();
            final w = (fw * im.width).round().clamp(1, im.width - x).toInt();
            final h = (fh * im.height).round().clamp(1, im.height - y).toInt();
            if (w < 8 || h < 8) failUser('The crop on page ${i + 1} is too small.');
            im = img.copyCrop(im, x: x, y: y, width: w, height: h);
            pageW = (pageW * fw).clamp(1.0, double.infinity).toDouble();
            pageH = (pageH * fh).clamp(1.0, double.infinity).toDouble();
          }
          final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
          out.addPage(
            pw.Page(
              pageFormat: PdfPageFormat(pageW, pageH),
              margin: pw.EdgeInsets.zero,
              build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
            ),
          );
        } else {
          final landscape = pageW > pageH;
          final targetW = landscape ? b : a;
          final targetH = landscape ? a : b;
          final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
          out.addPage(
            pw.Page(
              pageFormat: PdfPageFormat(targetW, targetH),
              margin: pw.EdgeInsets.zero,
              build: (_) => pw.Center(
                child: pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.contain),
              ),
            ),
          );
        }
      }
      return Uint8List.fromList(await out.save());
    });
  }

  @override
  Future<Uint8List> fillAndSign(
    Uint8List pdfBytes,
    List<SignItem> items,
    Map<String, Uint8List> images,
  ) async {
    if (items.isEmpty) failUser('Add some text or a signature to a page first.');
    final native = await NativeAndroid.fillAndSign(pdfBytes, items, images);
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
      for (var i = 0; i < src.pages.length; i++) {
        final p = src.pages[i];
        final im = await _renderRawImage(p, 2000);
        final bg = pw.MemoryImage(Uint8List.fromList(img.encodeJpg(im, quality: 90)));
        final pageItems = items.where((it) => it.page == i).toList();

        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(p.width, p.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Stack(
              children: [
                pw.Positioned.fill(child: pw.Image(bg, fit: pw.BoxFit.fill)),
                for (final it in pageItems)
                  _buildSignOverlay(it, p.width, p.height, images),
              ],
            ),
          ),
        );
      }
      return Uint8List.fromList(await out.save());
    });
  }

  pw.Widget _buildSignOverlay(
    SignItem it,
    double pageW,
    double pageH,
    Map<String, Uint8List> images,
  ) {
    final left = it.x * pageW;
    final top = it.y * pageH;
    final angleRad = it.angle * math.pi / 180;
    pw.Widget child;
    if (it.kind == 'image') {
      final raw = images[it.path];
      if (raw == null) return pw.SizedBox();
      child = pw.SizedBox(
        width: it.w * pageW,
        height: it.h * pageH,
        child: pw.Image(pw.MemoryImage(raw), fit: pw.BoxFit.contain),
      );
    } else {
      final text = winAnsi(it.text);
      if (text.isEmpty) return pw.SizedBox();
      final hex = (it.color ?? defaultPenHex).replaceFirst('#', '');
      final colorVal = int.tryParse('FF$hex', radix: 16) ?? 0xFF0F172A;
      child = pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: it.size * pageH,
          color: PdfColor.fromInt(colorVal),
        ),
      );
    }
    return pw.Positioned(
      left: left,
      top: top,
      child: pw.Opacity(
        opacity: it.opacity.clamp(0.05, 1.0),
        child: pw.Transform.rotate(angle: angleRad, child: child),
      ),
    );
  }

  @override
  Future<Uint8List> watermark(
    Uint8List pdfBytes,
    String typed,
    double opacity,
    double scale,
  ) async {
    if (typed.trim().isEmpty) failUser('Enter watermark text.');
    final text = winAnsi(typed).trim();
    if (text.isEmpty) {
      failUser('Watermarks can only use Latin letters, numbers and common symbols.');
    }
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'watermarkFile',
      {'text': text, 'opacity': opacity, 'scale': scale},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
      for (final p in src.pages) {
        final im = await _renderRawImage(p, 1800);
        final bg = pw.MemoryImage(Uint8List.fromList(img.encodeJpg(im, quality: 90)));
        final layout = watermarkLayout(text, p.width, p.height, scale);
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(p.width, p.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Stack(
              alignment: pw.Alignment.center,
              children: [
                pw.Positioned.fill(child: pw.Image(bg, fit: pw.BoxFit.fill)),
                pw.Opacity(
                  opacity: opacity.clamp(0.05, 1.0).toDouble(),
                  child: pw.Transform.rotate(
                    angle: layout.angleRad,
                    child: pw.Text(
                      text,
                      style: pw.TextStyle(
                        fontSize: layout.fontSize,
                        fontWeight: pw.FontWeight.bold,
                        color: const PdfColor.fromInt(0xFFD1452B),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return Uint8List.fromList(await out.save());
    });
  }

  @override
  Future<Uint8List> pageNumbers(
    Uint8List pdfBytes,
    String position,
    String format,
  ) async {
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'pageNumbersFile',
      {'position': position, 'format': format},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
        final total = src.pages.length;
        for (var i = 0; i < total; i++) {
          final p = src.pages[i];
          final im = await _renderRawImage(p, 1800);
          final bg = pw.MemoryImage(Uint8List.fromList(img.encodeJpg(im, quality: 90)));
          final label = format == 'of' ? 'Page ${i + 1} of $total' : '${i + 1}';
          final align = switch (position) {
            'left' => pw.Alignment.bottomLeft,
            'right' => pw.Alignment.bottomRight,
            _ => pw.Alignment.bottomCenter,
          };
          out.addPage(
            pw.Page(
              pageFormat: PdfPageFormat(p.width, p.height),
              margin: pw.EdgeInsets.zero,
              build: (_) => pw.Stack(
                children: [
                  pw.Positioned.fill(child: pw.Image(bg, fit: pw.BoxFit.fill)),
                  pw.Positioned.fill(
                    child: pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 18,
                      ),
                      child: pw.Align(
                        alignment: align,
                        child: pw.Text(
                          label,
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Uint8List.fromList(await out.save());
      });
  }

  @override
  Future<Uint8List> redact(
    Uint8List pdfBytes,
    Map<String, List<List<double>>> boxes,
  ) async {
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'redactFile',
      {'boxes': boxes},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final hasBoxes = [
        for (var i = 0; i < src.pages.length; i++)
          if ((boxes['$i'] ?? const []).any((b) => b.length >= 4 && b[2] > 0 && b[3] > 0)) i,
      ].isNotEmpty;
      if (!hasBoxes) failUser('Drag across at least one area to black it out.');
      final out = pw.Document();
      for (var i = 0; i < src.pages.length; i++) {
          final p = src.pages[i];
          final list = boxes['$i'] ?? const [];
          final im = await _renderRawImage(p, 2400);
          for (final b in list) {
            if (b.length < 4) continue;
            final x1 = (b[0] * im.width).round().clamp(0, im.width - 1).toInt();
            final y1 = (b[1] * im.height).round().clamp(0, im.height - 1).toInt();
            final x2 = ((b[0] + b[2]) * im.width).round().clamp(0, im.width - 1).toInt();
            final y2 = ((b[1] + b[3]) * im.height).round().clamp(0, im.height - 1).toInt();
            img.fillRect(
              im,
              x1: x1,
              y1: y1,
              x2: x2,
              y2: y2,
              color: img.ColorRgb8(0, 0, 0),
            );
          }
          final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
          out.addPage(
            pw.Page(
              pageFormat: PdfPageFormat(p.width, p.height),
              margin: pw.EdgeInsets.zero,
              build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
            ),
          );
        }
        return Uint8List.fromList(await out.save());
      });
  }

  static const Map<int, int> _maxSideByQuality = {80: 0, 60: 2000, 35: 1400};

  @override
  Future<Uint8List> compress(
    Uint8List pdfBytes,
    int quality, {
    int? maxSide,
  }) async {
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'compressFile',
      {'quality': quality, 'maxSide': maxSide},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final targetSide = maxSide ?? (_maxSideByQuality[quality] ?? 1800);
      final out = pw.Document();
      for (final p in src.pages) {
        final renderW = targetSide > 0
            ? math.min<int>(targetSide, (p.width * 2).round().clamp(600, math.max<int>(600, targetSide)).toInt())
            : 2200;
        final im = await _renderRawImage(p, renderW);
        final jpg = Uint8List.fromList(
          img.encodeJpg(im, quality: quality.clamp(15, 95).toInt()),
        );
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(p.width, p.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
          ),
        );
      }
      final result = Uint8List.fromList(await out.save());
      return result.length < pdfBytes.length ? result : pdfBytes;
    });
  }

  @override
  Future<Uint8List> compressToSize(Uint8List pdfBytes, String targetMb) async {
    final cleanTarget = targetMb.trim();
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'compressToSizeFile',
      {'targetMb': cleanTarget},
    );
    if (native != null) return native;
    final target = ((double.tryParse(cleanTarget) ?? 0) * 1024 * 1024).round();
    if (target <= 0) failUser('Enter the size to fit under, in MB.');
    if (await pageCount(pdfBytes) <= 0) failUser('This PDF has no pages.');
    if (pdfBytes.length <= target) return pdfBytes;
    const steps = [(75, 2200), (60, 1800), (45, 1500), (35, 1200), (25, 950), (18, 760)];
    var best = pdfBytes;
    for (final (q, side) in steps) {
      final candidate = await compress(pdfBytes, q, maxSide: side);
      if (candidate.length < best.length) best = candidate;
      if (candidate.length <= target) return candidate;
    }
    return best;
  }

  @override
  Future<Uint8List> ocrPdf(Uint8List pdfBytes) => ocr.makeSearchablePdf(
        pdfBytes,
        extractTexts: extractPageTexts,
        renderPage: (i) => renderPageJpeg(pdfBytes, i, maxWidth: 2200, quality: 90),
        pageSizes: () => pageSizes(pdfBytes),
      );

  @override
  Future<bool> isEncrypted(Uint8List pdfBytes) async {
    final native = await NativeAndroid.runRead<bool>(pdfBytes, 'isEncryptedFile');
    if (native != null) return native;
    try {
      final doc = await PdfDocument.openData(pdfBytes);
      await doc.dispose();
      return false;
    } catch (e) {
      return e.toString().toLowerCase().contains('password');
    }
  }

  @override
  Future<Uint8List?> unlockPdf(Uint8List pdfBytes, String password) async {
    if (NativeAndroid.available) {
      return NativeAndroid.unlockPdf(pdfBytes, password);
    }
    try {
      final src = await PdfDocument.openData(
        pdfBytes,
        passwordProvider: () => password,
      );
      try {
        final out = await PdfDocument.createNew(sourceName: 'unlocked.pdf');
        try {
          out.pages = src.pages;
          return await out.encodePdf();
        } finally {
          await out.dispose();
        }
      } finally {
        await src.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List> removePassword(Uint8List pdfBytes) async {
    final native = await NativeAndroid.runSingleInOut(pdfBytes, 'removePasswordFile', {});
    if (native != null) return native;
    final unlocked = await unlockPdf(pdfBytes, '');
    if (unlocked != null) return unlocked;
    if (await isEncrypted(pdfBytes)) {
      failUser('This PDF is password-protected. Unlock it first.');
    }
    if (await pageCount(pdfBytes) <= 0) failUser('This PDF has no pages.');
    return pdfBytes;
  }

  @override
  Future<Uint8List> setPassword(Uint8List pdfBytes, String password) async {
    if (password.isEmpty) failUser('Enter a password.');
    if (await isEncrypted(pdfBytes)) {
      failUser('This PDF already has a password.');
    }
    return PlatformPdfSecurity.encryptPdf(pdfBytes, password);
  }

  @override
  Future<Map<String, String>> readMetadata(Uint8List pdfBytes) async {
    final native = await NativeAndroid.runRead<Map<Object?, Object?>>(
      pdfBytes,
      'readMetadataFile',
    );
    if (native != null) {
      return {
        for (final e in native.entries)
          if (e.key != null) e.key.toString(): e.value?.toString() ?? '',
      };
    }
    return readBasicPdfInfo(pdfBytes);
  }

  @override
  Future<Uint8List> writeMetadata(
    Uint8List pdfBytes, {
    required String title,
    required String author,
    required String subject,
    required String keywords,
  }) async {
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'writeMetadataFile',
      {
        'title': title,
        'author': author,
        'subject': subject,
        'keywords': keywords,
      },
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document(
        title: title.trim().isEmpty ? null : title.trim(),
        author: author.trim().isEmpty ? null : author.trim(),
        subject: subject.trim().isEmpty ? null : subject.trim(),
        keywords: keywords.trim().isEmpty ? null : keywords.trim(),
      );
      for (final p in src.pages) {
        final im = await _renderRawImage(p, 1800);
        final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(p.width, p.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
          ),
        );
      }
      return Uint8List.fromList(await out.save());
    });
  }

  @override
  Future<List<NamedBytes>> pdfToImages(
    Uint8List pdfBytes,
    String format,
    String quality,
  ) =>
      _withDoc(pdfBytes, (src) async {
        if (src.pages.isEmpty) failUser('This PDF has no pages.');
        final fmt = format.toLowerCase() == 'png' ? 'png' : 'jpg';
        final maxW = (int.tryParse(quality.trim()) ?? 2200).clamp(300, 4000).toInt();
        final out = <NamedBytes>[];
        for (var i = 0; i < src.pages.length; i++) {
          final im = await _renderRawImage(src.pages[i], maxW);
          final bytes = fmt == 'png'
              ? Uint8List.fromList(img.encodePng(im))
              : Uint8List.fromList(img.encodeJpg(im, quality: 92));
          final num = '${i + 1}'.padLeft(3, '0');
          out.add(NamedBytes('page-$num.$fmt', bytes));
        }
        return out;
      });

  @override
  Future<Uint8List> removeBlankPages(
    Uint8List pdfBytes, {
    bool removeDuplicates = false,
  }) async {
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'removeBlankPagesFile',
      {'removeDuplicates': removeDuplicates},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final kept = <PdfPage>[];
      final seenHashes = <String>{};
      for (var i = 0; i < src.pages.length; i++) {
        final im = await _renderRawImage(src.pages[i], 280);
        if (isNearBlankRawImage(im)) continue;
        if (removeDuplicates) {
          final hash = md5Hex(Uint8List.fromList(img.encodeJpg(im, quality: 70)));
          if (!seenHashes.add(hash)) continue;
        }
        kept.add(src.pages[i]);
      }
      if (kept.isEmpty) {
        failUser('Every page in this PDF looks blank. Nothing to keep.');
      }
      final out = await PdfDocument.createNew(sourceName: 'cleaned.pdf');
      try {
        out.pages = kept;
        return await out.encodePdf();
      } finally {
        await out.dispose();
      }
    });
  }

  @override
  Future<Uint8List> stampQrOnPdf(
    Uint8List pdfBytes,
    String data,
    String corner,
  ) async {
    final clean = data.trim();
    if (clean.isEmpty) failUser('Enter text or a URL for the QR code.');
    if (clean.length > 2953) failUser('Text is too long to encode into a QR code.');
    final native = await NativeAndroid.runSingleInOut(
      pdfBytes,
      'stampQrOnPdfFile',
      {'data': clean, 'corner': corner},
    );
    if (native != null) return native;
    return _withDoc(pdfBytes, (src) async {
      if (src.pages.isEmpty) failUser('This PDF has no pages.');
      final out = pw.Document();
      final align = switch (corner) {
        'bl' => pw.Alignment.bottomLeft,
        'tr' => pw.Alignment.topRight,
        'tl' => pw.Alignment.topLeft,
        _ => pw.Alignment.bottomRight,
      };
      for (final p in src.pages) {
        final im = await _renderRawImage(p, 1800);
        final bg = pw.MemoryImage(Uint8List.fromList(img.encodeJpg(im, quality: 90)));
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(p.width, p.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Stack(
              children: [
                pw.Positioned.fill(child: pw.Image(bg, fit: pw.BoxFit.fill)),
                pw.Positioned.fill(
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.all(22),
                    child: pw.Align(
                      alignment: align,
                      child: pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        color: PdfColors.white,
                        child: pw.BarcodeWidget(
                          barcode: pw.Barcode.qrCode(),
                          data: data.trim(),
                          width: 68,
                          height: 68,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return Uint8List.fromList(await out.save());
    });
  }
}

/// Helper so desktop/mobile platform directory writes work cleanly.
Future<void> writeBytesToPath(String path, Uint8List bytes) =>
    File(path).writeAsBytes(bytes);
