import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:pro_csc_core/pro_csc_core.dart';
import 'package:test/test.dart';

Uint8List _samplePng({int w = 100, int h = 140, bool blank = false}) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  if (!blank) {
    img.fillRect(
      im,
      x1: 20,
      y1: 25,
      x2: w - 20,
      y2: h - 25,
      color: img.ColorRgb8(30, 30, 30),
    );
  }
  return Uint8List.fromList(img.encodePng(im));
}

class _FakeBackend implements PdfBackend {
  @override
  Future<Uint8List> alternatePdfs(List<NamedBytes> files, bool reverse) async =>
      Uint8List.fromList([1, 2, 3]);
  @override
  Future<Uint8List> compress(Uint8List pdfBytes, int quality, {int? maxSide}) async =>
      pdfBytes;
  @override
  Future<Uint8List> compressToSize(Uint8List pdfBytes, String targetMb) async =>
      pdfBytes;
  @override
  Future<Uint8List> cropOrResize(
    Uint8List pdfBytes,
    String mode,
    String sizeName,
    Map<String, List<double>> boxes,
  ) async =>
      pdfBytes;
  @override
  Future<List<(String, int)>> extractBookmarks(Uint8List pdfBytes) async => const [];
  @override
  Future<List<String>> extractPageTexts(Uint8List pdfBytes) async =>
      ['Alpha line\nShared', 'Beta line'];
  @override
  Future<Uint8List> fillAndSign(
    Uint8List pdfBytes,
    List<SignItem> items,
    Map<String, Uint8List> images,
  ) async =>
      pdfBytes;
  @override
  Future<Uint8List> flipPages(Uint8List pdfBytes, String axis) async => pdfBytes;
  @override
  Future<bool> isEncrypted(Uint8List pdfBytes) async => false;
  @override
  Future<Uint8List> mergePdfs(List<NamedBytes> files) async =>
      Uint8List.fromList(files.expand((e) => e.bytes).toList());
  @override
  Future<Uint8List> nUpPages(Uint8List pdfBytes, String perSheet, bool lines) async =>
      pdfBytes;
  @override
  Future<Uint8List> ocrPdf(Uint8List pdfBytes) async => pdfBytes;
  @override
  Future<Uint8List> organizePages(Uint8List pdfBytes, List<PageOrder> order) async =>
      pdfBytes;
  @override
  Future<int> pageCount(Uint8List pdfBytes) async => 2;
  @override
  Future<Uint8List> pageNumbers(
    Uint8List pdfBytes,
    String position,
    String format,
  ) async =>
      Uint8List.fromList([...pdfBytes, 99]);
  @override
  Future<List<int>> pageRotations(Uint8List pdfBytes) async => [0, 0];
  @override
  Future<List<(double, double)>> pageSizes(Uint8List pdfBytes) async =>
      [a4Size, a4Size];
  @override
  Future<List<NamedBytes>> pdfToImages(
    Uint8List pdfBytes,
    String format,
    String quality,
  ) async =>
      [NamedBytes('page-001.$format', _samplePng())];
  @override
  Future<Map<String, String>> readMetadata(Uint8List pdfBytes) async =>
      readBasicPdfInfo(pdfBytes);
  @override
  Future<Uint8List> redact(
    Uint8List pdfBytes,
    Map<String, List<List<double>>> boxes,
  ) async =>
      pdfBytes;
  @override
  Future<Uint8List> removeBlankPages(
    Uint8List pdfBytes, {
    bool removeDuplicates = false,
  }) async =>
      pdfBytes;
  @override
  Future<Uint8List> removePassword(Uint8List pdfBytes) async => pdfBytes;
  @override
  Future<Uint8List> renderPageJpeg(
    Uint8List pdfBytes,
    int pageIndex, {
    int maxWidth = 1000,
    int quality = 85,
  }) async =>
      _samplePng();
  @override
  Future<Uint8List> rotatePages(
    Uint8List pdfBytes,
    int angle,
    String pagesSpec,
  ) async =>
      pdfBytes;
  @override
  Future<Uint8List> setPassword(Uint8List pdfBytes, String password) async =>
      pdfBytes;
  @override
  Future<List<NamedBytes>> splitByGroups(
    Uint8List pdfBytes,
    List<List<int>> groups,
    List<String> names,
  ) async =>
      names.map((n) => NamedBytes(n, pdfBytes)).toList();
  @override
  Future<List<NamedBytes>> splitBySize(Uint8List pdfBytes, String maxMb) async =>
      [NamedBytes('part-1', pdfBytes)];
  @override
  Future<List<NamedBytes>> splitHalf(Uint8List pdfBytes, String mode) async =>
      [NamedBytes('first-half', pdfBytes), NamedBytes('second-half', pdfBytes)];
  @override
  Future<Uint8List> stampQrOnPdf(
    Uint8List pdfBytes,
    String data,
    String corner,
  ) async =>
      pdfBytes;
  @override
  Future<Uint8List?> unlockPdf(Uint8List pdfBytes, String password) async =>
      pdfBytes;
  @override
  Future<Uint8List> watermark(
    Uint8List pdfBytes,
    String text,
    double opacity,
    double scale,
  ) async =>
      pdfBytes;
  @override
  Future<Uint8List> writeMetadata(
    Uint8List pdfBytes, {
    required String title,
    required String author,
    required String subject,
    required String keywords,
  }) async =>
      pdfBytes;
}

class _FakeDriveAuth implements DriveTokenProvider {
  @override
  Future<String> chooseAccount() async => 'user@example.com';
  @override
  Future<String> getToken(String email, {required bool interactive}) async =>
      'token-123';
  @override
  Future<void> revokeAndClear(String email) async {}
}

class _FakeDriveApi implements DriveApi {
  final Map<String, ({String name, String parent, Uint8List bytes, String mod})>
      files = {};
  final Map<String, ({String name, String parent})> folders = {};
  int _seq = 1;

  @override
  Future<String> createFolder(String token, String parentId, String name) async {
    final id = 'fld-${_seq++}';
    folders[id] = (name: name, parent: parentId);
    return id;
  }

  @override
  Future<Uint8List> downloadBytes(String token, String fileId) async =>
      files[fileId]!.bytes;

  @override
  Future<String> ensureRoot(String token, String? knownId) async => 'root-id';

  @override
  Future<List<DriveItem>> listChildren(String token, String parentId) async {
    final out = <DriveItem>[];
    for (final kv in folders.entries) {
      if (kv.value.parent == parentId) {
        out.add(
          DriveItem(
            id: kv.key,
            name: kv.value.name,
            mime: driveFolderMime,
            size: 0,
            modifiedTime: '2026-10-20T10:00:00Z',
          ),
        );
      }
    }
    for (final kv in files.entries) {
      if (kv.value.parent == parentId) {
        out.add(
          DriveItem(
            id: kv.key,
            name: kv.value.name,
            mime: 'application/pdf',
            size: kv.value.bytes.length,
            md5: md5Hex(kv.value.bytes),
            modifiedTime: kv.value.mod,
          ),
        );
      }
    }
    return out;
  }

  @override
  Future<(String, String)> moveAndRename(
    String token,
    String fileId,
    String newName,
    String addParent,
    String removeParent,
  ) async {
    final prev = files[fileId]!;
    const mod = '2026-10-20T12:00:00Z';
    files[fileId] = (name: newName, parent: addParent, bytes: prev.bytes, mod: mod);
    return (fileId, mod);
  }

  @override
  Future<void> renameItem(String token, String itemId, String newName) async {
    final prev = folders[itemId];
    if (prev != null) folders[itemId] = (name: newName, parent: prev.parent);
  }

  @override
  Future<void> trashItem(String token, String itemId) async {
    files.remove(itemId);
    folders.remove(itemId);
  }

  @override
  Future<(String, String)> uploadFile(
    String token,
    File file,
    String name,
    String parentId, {
    String? existingId,
    String mime = 'application/pdf',
  }) async {
    final id = existingId ?? 'file-${_seq++}';
    const mod = '2026-10-20T11:00:00Z';
    files[id] = (
      name: name,
      parent: parentId,
      bytes: file.readAsBytesSync(),
      mod: mod,
    );
    return (id, mod);
  }
}

void main() {
  test('parseRanges parses ranges and rejects out-of-bounds', () {
    expect(
      parseRanges('1-2, 4, 5-', 6),
      [
        [0, 1],
        [3],
        [4, 5],
      ],
    );
    expect(() => parseRanges('9', 6), throwsA(isA<UserError>()));
  });

  test('placeOnPage and placeTurned align across page rotations', () {
    final item = [0.1, 0.2, 0.5, 0.1];
    final p0 = placeOnPage(item, 0, 400, 600);
    expect([p0.x.round(), p0.y.round(), p0.w.round(), p0.h.round()], [40, 420, 200, 60]);
    for (final rot in [0, 90, 180, 270]) {
      final dw = rot % 180 != 0 ? 600.0 : 400.0;
      final dh = rot % 180 != 0 ? 400.0 : 600.0;
      final t = placeTurned(0.1, 0.2, 0.5 * dw, 0.1 * dh, 0, 0, rot, 400, 600);
      final flat = placeOnPage(item, rot, 400, 600);
      expect(t.x.round(), flat.x.round());
      expect(t.y.round(), flat.y.round());
    }
  });

  test('unrotateBox maps display rects back to stored PDF frame', () {
    expect(unrotateBox([0.1, 0.2, 0.5, 0.6], 0), [0.1, 0.2, 0.5, 0.6].let((_) => [0.1, 1 - 0.2 - 0.6, 0.5, 0.6]));
    expect(unrotateBox([0.1, 0.2, 0.5, 0.6], 90), [0.2, 0.1, 0.6, 0.5]);
  });

  test('winAnsi folds currency and smart quotes', () {
    expect(winAnsi('Total ₹500 — “ok” ✓'), 'Total Rs. 500 - "ok" ');
  });

  test('layoutScanPage handles doc, book, and id modes', () {
    const sq = [(300, 300)];
    expect(layoutScanPage('doc', 'fit', sq).length, 1);
    final book = layoutScanPage('book', 'fit', sq);
    expect(book.length, 2);
    expect(book[1].items.first.crop, const ScanCrop(0.5, 0, 0.5, 1));
    expect(layoutScanPage('id', 'fit', [...sq, ...sq]).first.items.length, 2);
  });

  test('pure PDF generators produce valid PDF, DOCX, ZIP, and diff outputs', () async {
    final pdfBytes = await imagesToPdfBytes([NamedBytes('photo.png', _samplePng())]);
    expect(utf8.decode(pdfBytes.sublist(0, 4)), '%PDF');

    final qrPdf = await buildQrPdfBytes(data: 'https://example.com', title: 'Test QR');
    expect(utf8.decode(qrPdf.sublist(0, 4)), '%PDF');

    final textPdf = await buildTextPdfBytes('Report', 'Line 1\nLine 2');
    expect(utf8.decode(textPdf.sublist(0, 4)), '%PDF');

    final zipBytes = zipNamedFiles([
      NamedBytes('a.pdf', Uint8List.fromList([1, 2])),
      NamedBytes('a.pdf', Uint8List.fromList([3, 4])),
    ]);
    final archive = ZipDecoder().decodeBytes(zipBytes);
    expect(archive.files.map((f) => f.name).toSet().length, 2);

    final docx = buildDocxBytes([
      const DocxPageContent(paragraphs: ['Hello ProCscTools world with plenty of text to make a paragraph.']),
      DocxPageContent(fallbackJpeg: _samplePng()),
    ]);
    final docxArchive = ZipDecoder().decodeBytes(docx);
    expect(docxArchive.findFile('word/document.xml'), isNotNull);

    final diff = compareTextPages('a.pdf', ['Same', 'Old line'], 'b.pdf', ['Same', 'New line']);
    expect(diff, contains('- Old line'));
    expect(diff, contains('+ New line'));
  });

  test('blank detection and autoCrop work on sample bitmaps', () {
    expect(isNearBlankBitmap(_samplePng(blank: true)), isTrue);
    expect(isNearBlankBitmap(_samplePng(blank: false)), isFalse);
    final crop = autoCropImageMargin(_samplePng(w: 200, h: 200, blank: false));
    expect(crop, isNotNull);
    expect(crop![2], lessThan(0.95));
  });

  test('tool catalog has 32 tools and workflow chains steps', () async {
    expect(allTools.length, 32);
    expect(allTools.map((t) => t.id).toSet().length, 32);
    expect(toolById('passportPhoto')?.section, 0);

    final stepsCatalog = workflowStepTools();
    expect(stepsCatalog.map((t) => t.id), isNot(contains('passportPhoto')));
    expect(stepsCatalog.map((t) => t.id), isNot(contains('scan')));
    expect(stepsCatalog.map((t) => t.id), isNot(contains('workflow')));
    expect(
      stepsCatalog.every((t) => t.input == ToolInputKind.pdf || t.input == ToolInputKind.pdfs),
      isTrue,
    );

    final backend = _FakeBackend();
    final outs = await runWorkflow(
      backend,
      [
        NamedBytes('one.pdf', Uint8List.fromList([10])),
        NamedBytes('two.pdf', Uint8List.fromList([20])),
      ],
      const [
        WorkflowStep(id: '1', op: 'merge', opts: {}),
        WorkflowStep(id: '2', op: 'crop', opts: {}),
        WorkflowStep(id: '3', op: 'pageNumbers', opts: {'position': 'center', 'format': 'n'}),
      ],
    );
    expect(outs.length, 1);
    expect(outs.first.bytes, [10, 20, 99]);

    final splitOuts = await runWorkflow(
      backend,
      [NamedBytes('book.pdf', Uint8List.fromList([7]))],
      const [
        WorkflowStep(id: '1', op: 'splitHalf', opts: {'mode': 'file'}),
        WorkflowStep(id: '2', op: 'pageNumbers', opts: {'position': 'center', 'format': 'n'}),
      ],
    );
    expect(splitOuts.length, 2);
    expect(splitOuts[0].bytes, [7, 99]);
    expect(splitOuts[1].bytes, [7, 99]);
  });

  test('storage and 3-way Drive sync upload, rename, and list files', () async {
    final tmp = Directory.systemTemp.createTempSync('pro_csc_test_');
    try {
      final storage = StorageManager(tmp);
      final saved = storage.saveBytes('invoice', 'pdf', Uint8List.fromList([1, 2, 3, 4]));
      expect(saved.name, 'invoice.pdf');
      final folder = storage.createFolder('Receipts');
      storage.moveFile(saved.path, folder.path);
      expect(storage.listFiles(folder.path).length, 1);

      final api = _FakeDriveApi();
      final sync = DriveSyncManager(
        storage: storage,
        api: api,
        auth: _FakeDriveAuth(),
      );
      await sync.connect();
      expect(sync.state.enabled, isTrue);
      expect(api.files.length, 1);
      expect(api.files.values.first.name, 'invoice.pdf');
    } finally {
      tmp.deleteSync(recursive: true);
    }
  });
  test('passport photo crop, manual bg eraser, target KB, and print sheet PDF/JPG work', () async {
    final src = _samplePng(w: 400, h: 500);
    const opts = PassportEditOptions(
      widthMm: 35,
      heightMm: 45,
      bgColorHex: '#93C5FD',
      bgStrokes: [
        BgBrushStroke(erase: true, radius: 0.12, points: [0.1, 0.1, 0.2, 0.2]),
      ],
      autoEnhance: true,
      showNameDate: true,
      personName: 'Rahul Kumar',
      photoDate: '30/11/2026',
    );
    final rendered = renderPassportPhotoImage(src, opts, targetWidthPx: 413);
    expect(rendered.width, 413);
    expect(rendered.height, closeTo(531, 2));

    final smallJpg = encodeSinglePassportJpeg(rendered, maxKb: 20);
    expect(smallJpg.length, lessThanOrEqualTo(20 * 1024));

    final plan = computePrintSheetPlan(
      paper: printPapers.first, // 4x6 in
      orientation: 'auto',
      photoWmm: 35,
      photoHmm: 45,
      gapMm: 3,
      marginMm: 5,
      slotCopies: const [0],
    );
    expect(plan.maxCapacity, greaterThanOrEqualTo(6));

    final sheetPdf = await buildPassportSheetPdf(
      slots: [PassportPrintSlot(sourceBytes: src, opts: opts, copies: 6)],
      paper: printPapers.first,
    );
    expect(utf8.decode(sheetPdf.sublist(0, 4)), '%PDF');

    final sheetJpg = buildPassportSheetJpeg(
      slots: [PassportPrintSlot(sourceBytes: src, opts: opts, copies: 4)],
      paper: printPapers.first,
      dpi: 150,
    );
    expect(img.decodeJpg(sheetJpg), isNotNull);

    // Working buffer fast render + auto BG clean + border.
    final working = preparePassportWorkingImage(src, maxEdgePx: 300);
    expect(working.width, lessThanOrEqualTo(300));
    final fastRendered = renderPassportPhotoFromWorking(
      working,
      opts.copyWith(autoBgClean: true, borderMm: 1.0, borderColorHex: '#111827'),
      targetWidthPx: 200,
    );
    expect(fastRendered.width, 200);
    final topBorderPx = fastRendered.getPixel(100, 0);
    expect(topBorderPx.r, lessThan(40));

    // Multi-person uneven counts (2 + 4 + 1 = 7) & skipped (-1) slot on A4 sheet.
    final mixedPlan = computePrintSheetPlan(
      paper: printPapers[2], // A4
      orientation: 'auto',
      photoWmm: 35,
      photoHmm: 45,
      gapMm: 3,
      marginMm: 5,
      slotCopies: const [2, 4, 1, -1],
    );
    expect(mixedPlan.pageCount, 1);
    expect(mixedPlan.totalPlaced, 7);
    expect(mixedPlan.placements.where((p) => p.slotIndex == 0).length, 2);
    expect(mixedPlan.placements.where((p) => p.slotIndex == 1).length, 4);
    expect(mixedPlan.placements.where((p) => p.slotIndex == 2).length, 1);
    expect(mixedPlan.placements.where((p) => p.slotIndex == 3).length, 0);

    // Multi-page overflow when total copies exceed 1 sheet capacity.
    final overflowPlan = computePrintSheetPlan(
      paper: printPapers.first,
      orientation: 'auto',
      photoWmm: 35,
      photoHmm: 45,
      gapMm: 3,
      marginMm: 5,
      slotCopies: const [6, 6, 4],
    );
    expect(overflowPlan.totalPlaced, 16);
    expect(overflowPlan.pageCount, greaterThanOrEqualTo(2));

    final multiPageJpgs = buildPassportSheetJpegs(
      slots: [
        PassportPrintSlot(sourceBytes: src, opts: opts, copies: 6),
        PassportPrintSlot(sourceBytes: src, opts: opts, copies: 6),
        PassportPrintSlot(sourceBytes: src, opts: opts, copies: 4),
      ],
      paper: printPapers.first,
      dpi: 100,
    );
    expect(multiPageJpgs.length, overflowPlan.pageCount);

    // AI mask plane + encodeWorkingImageJpg + computeAutoFaceCrop.
    final workingJpg = encodeWorkingImageJpg(working, maxEdgePx: 200);
    expect(img.decodeJpg(workingJpg), isNotNull);

    final maskBytes = Uint8List(40 * 50);
    for (var y = 0; y < 50; y++) {
      for (var x = 0; x < 40; x++) {
        final inside = x >= 10 && x < 30 && y >= 10 && y < 45;
        maskBytes[y * 40 + x] = inside ? 255 : 0;
      }
    }
    final aiRendered = renderPassportPhotoFromWorking(
      working,
      PassportEditOptions(
        bgColorHex: '#FF0000',
        aiBgClean: true,
        aiMask: PassportMaskPlane(width: 40, height: 50, alphaBytes: maskBytes),
        borderMm: 0,
      ),
      targetWidthPx: 120,
    );
    final cornerPx = aiRendered.getPixel(2, 2);
    expect(cornerPx.r, greaterThan(220));
    expect(cornerPx.g, lessThan(30));

    final fit = computeAutoFaceCrop(
      personBox: const [0.25, 0.15, 0.75, 0.90],
      sourceWidth: 400,
      sourceHeight: 500,
      widthMm: 35,
      heightMm: 45,
    );
    expect(fit.zoom, inInclusiveRange(1.0, 3.6));
    expect(fit.panX, inInclusiveRange(-1.0, 1.0));
    expect(fit.panY, inInclusiveRange(-1.0, 1.0));
  });
}

extension _Let<T> on T {
  R let<R>(R Function(T) fn) => fn(this);
}
