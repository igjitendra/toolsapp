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
  test('parseRanges parses ranges and rejects out-of-bounds or malformed', () {
    expect(
      parseRanges('1-2, 4, 5-', 6),
      [
        [0, 1],
        [3],
        [4, 5],
      ],
    );
    expect(() => parseRanges('9', 6), throwsA(isA<UserError>()));
    expect(() => parseRanges('-3', 6), throwsA(isA<UserError>()));
    expect(() => parseRanges('0-2', 6), throwsA(isA<UserError>()));
    expect(() => parseRanges('1-3-5', 6), throwsA(isA<UserError>()));
    expect(() => parseRanges('1-2', 0), throwsA(isA<UserError>()));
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

    var reportedProgress = 0;
    final hqBytes = await buildImagesPdfFromItems(
      [
        ImagePdfItem(name: 'a.png', bytes: _samplePng(w: 220, h: 140), quarterTurns: 1),
        ImagePdfItem(name: 'b.png', bytes: _samplePng(w: 220, h: 140)),
      ],
      pageSize: 'A4',
      orientation: ImagePdfOrientation.portrait,
      margin: ImagePdfMargin.wide,
      quality: 95,
      onProgress: (done, total) {
        expect(total, 2);
        reportedProgress = done;
      },
    );
    final lqBytes = await buildImagesPdfFromItems(
      [
        ImagePdfItem(name: 'a.png', bytes: _samplePng(w: 220, h: 140), quarterTurns: 1),
        ImagePdfItem(name: 'b.png', bytes: _samplePng(w: 220, h: 140)),
      ],
      pageSize: 'A4',
      orientation: ImagePdfOrientation.portrait,
      margin: ImagePdfMargin.none,
      quality: 35,
    );
    expect(reportedProgress, 2);
    expect(utf8.decode(hqBytes.sublist(0, 4)), '%PDF');
    expect(lqBytes.length, lessThan(hqBytes.length));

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

  test('tool catalog has 55 tools and workflow chains steps', () async {
    expect(allTools.length, 55);
    expect(allTools.map((t) => t.id).toSet().length, 55);
    expect(toolById('extractPages')?.section, 1);
    expect(toolById('deletePages')?.section, 1);
    expect(toolById('reversePdf')?.section, 1);
    expect(toolById('grayscalePdf')?.section, 2);
    expect(toolById('rubberStamp')?.section, 3);
    expect(toolById('passportPhoto')?.section, 0);
    expect(toolById('cscIdCardMaker')?.section, 0);
    expect(toolById('photoSignJoiner')?.section, 0);
    expect(toolById('imageKbStudio')?.section, 0);
    expect(toolById('resumeBuilder')?.section, 0);
    expect(toolById('pvcPrintStudio')?.section, 0);
    expect(toolById('cscCalculators')?.section, 7);
    expect(toolById('notebookSticker')?.section, 7);
    expect(toolById('coverLetter')?.section, 7);
    expect(toolById('farmerDirectory')?.section, 7);
    expect(toolById('selfDeclaration')?.section, 7);
    expect(toolById('cscAffidavit')?.section, 7);
    expect(toolById('salarySlip')?.section, 7);
    expect(toolById('whatsappDirect')?.section, 7);
    expect(toolById('passwordGen')?.section, 7);
    expect(toolById('typingTest')?.section, 7);
    expect(toolById('farmerIdCard')?.section, 7);
    expect(toolById('colorPicker')?.section, 7);
    expect(toolById('qrGeneratorStudio')?.section, 5);

    final stepsCatalog = workflowStepTools();
    expect(stepsCatalog.map((t) => t.id), isNot(contains('passportPhoto')));
    expect(stepsCatalog.map((t) => t.id), isNot(contains('cscIdCardMaker')));
    expect(stepsCatalog.map((t) => t.id), isNot(contains('photoSignJoiner')));
    expect(stepsCatalog.map((t) => t.id), isNot(contains('scan')));
    expect(stepsCatalog.map((t) => t.id), isNot(contains('qrGeneratorStudio')));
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

  test('organize, rotate, and flip tools handle defaults and options', () async {
    final spy = _OrganizeSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([1, 2, 3]))];

    await toolById('organize')!.run(spy, pdf, const {});
    expect(spy.lastOrder?.map((o) => o.index).toList(), [0, 1]);

    await toolById('organize')!.run(spy, pdf, {
      'order': [
        const PageOrder(index: 1, rot: 90).toJson(),
        const PageOrder(index: 0, deleted: true).toJson(),
      ],
    });
    expect(spy.lastOrder?.length, 2);
    expect(spy.lastOrder?.first.index, 1);
    expect(spy.lastOrder?.first.rot, 90);
    expect(spy.lastOrder?.last.deleted, isTrue);

    spy.mockPageCount = 0;
    await expectLater(
      () => toolById('organize')!.run(spy, pdf, const {}),
      throwsA(isA<UserError>()),
    );

    await toolById('rotate')!.run(spy, pdf, const {'angle': '180', 'pages': '1-2'});
    expect(spy.lastAngle, 180);
    expect(spy.lastPagesSpec, '1-2');

    await toolById('flip')!.run(spy, pdf, const {'axis': 'both'});
    expect(spy.lastAxis, 'both');
  });

  test('nup, crop, and removeBlankPages forward options and detect blank raw images', () async {
    final blankRaw = img.decodePng(_samplePng(blank: true))!;
    final contentRaw = img.decodePng(_samplePng(blank: false))!;
    expect(isNearBlankRawImage(blankRaw), isTrue);
    expect(isNearBlankRawImage(contentRaw), isFalse);

    final spy = _SheetSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([4, 5, 6]))];

    await toolById('nup')!.run(spy, pdf, const {'perSheet': '9', 'lines': true});
    expect(spy.lastPerSheet, '9');
    expect(spy.lastLines, isTrue);

    await toolById('crop')!.run(spy, pdf, const {
      'mode': 'crop',
      'boxes': {
        '0': [0.1, 0.1, 0.8, 0.8],
      },
    });
    expect(spy.lastCropMode, 'crop');
    expect(spy.lastCropBoxes?['0'], [0.1, 0.1, 0.8, 0.8]);

    await toolById('crop')!.run(spy, pdf, const {'mode': 'resize', 'size': 'Letter'});
    expect(spy.lastCropMode, 'resize');
    expect(spy.lastCropSize, 'Letter');

    await toolById('removeBlankPages')!.run(spy, pdf, const {'dedupe': true});
    expect(spy.lastDedupe, isTrue);
  });

  test('fillSign, watermark, and pageNumbers forward options cleanly', () async {
    final spy = _StampSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([7, 8, 9]))];

    await expectLater(
      () => toolById('fillSign')!.run(spy, pdf, const {}),
      throwsA(isA<UserError>()),
    );

    final imgBytes = Uint8List.fromList([137, 80, 78, 71]);
    await toolById('fillSign')!.run(spy, pdf, {
      'items': [
        const SignItem(
          page: 0,
          kind: 'text',
          x: 0.2,
          y: 0.3,
          size: 0.03,
          text: 'Approved',
          color: '#1D4ED8',
          angle: 15,
          opacity: 0.75,
        ).toJson(),
        const SignItem(
          page: 0,
          kind: 'image',
          x: 0.4,
          y: 0.5,
          w: 0.3,
          h: 0.12,
          path: 'sig.png',
        ).toJson(),
      ],
      '_resolvedImages': {'sig.png': imgBytes},
    });
    expect(spy.lastSignItems?.length, 2);
    expect(spy.lastSignItems?.first.color, '#1D4ED8');
    expect(spy.lastSignItems?.first.angle, 15);
    expect(spy.lastSignImages?['sig.png'], imgBytes);

    final wm = watermarkLayout('CONFIDENTIAL', 595, 842, 1.0);
    expect(wm.fontSize, greaterThan(20));
    expect(wm.angleRad, greaterThan(0.5));

    await toolById('watermark')!.run(spy, pdf, const {
      'text': 'DRAFT',
      'opacity': '0.35',
      'scale': '1.4',
    });
    expect(spy.lastWatermarkText, 'DRAFT');
    expect(spy.lastWatermarkOpacity, closeTo(0.35, 0.001));
    expect(spy.lastWatermarkScale, closeTo(1.4, 0.001));

    await toolById('pageNumbers')!.run(spy, pdf, const {
      'position': 'right',
      'format': 'of',
    });
    expect(spy.lastNumberPos, 'right');
    expect(spy.lastNumberFmt, 'of');
  });

  test('redact, metadata, and qrPdf tools handle options and basic PDF info', () async {
    final info = readBasicPdfInfo(
      Uint8List.fromList(utf8.encode(r'%PDF-1.4 /Title (Invoice \(2026\)) /Author (CSC)')),
    );
    expect(info['title'], 'Invoice (2026)');
    expect(info['author'], 'CSC');

    final spy = _InspectSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([3, 1, 4]))];

    await expectLater(
      () => toolById('redact')!.run(spy, pdf, const {}),
      throwsA(isA<UserError>()),
    );

    await toolById('redact')!.run(spy, pdf, const {
      'boxes': {
        '0': [
          [0.1, 0.2, 0.3, 0.05],
        ],
      },
    });
    expect(spy.lastRedactBoxes?['0']?.length, 1);

    await toolById('metadata')!.run(spy, pdf, const {
      'title': 'Form 16',
      'author': 'Center',
      'subject': 'Tax',
      'keywords': '2026, pan',
    });
    expect(spy.lastTitle, 'Form 16');
    expect(spy.lastKeywords, '2026, pan');

    await toolById('qrPdf')!.run(spy, pdf, const {
      'data': 'upi://pay?pa=test@upi',
      'corner': 'tl',
    });
    expect(spy.lastQrData, 'upi://pay?pa=test@upi');
    expect(spy.lastQrCorner, 'tl');
  });

  test('compress, password, and unlock tools validate and forward options', () async {
    final spy = _SecuritySpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([9, 8, 7]))];

    await toolById('compress')!.run(spy, pdf, const {'mode': 'level', 'quality': '35'});
    expect(spy.lastQuality, 35);

    await toolById('compress')!.run(spy, pdf, const {'mode': 'size', 'targetMB': '1.5'});
    expect(spy.lastTargetMb, '1.5');

    await expectLater(
      () => toolById('password')!.run(spy, pdf, const {'password': ''}),
      throwsA(isA<UserError>()),
    );
    await toolById('password')!.run(spy, pdf, const {'password': 'secret'});
    expect(spy.lastPassword, 'secret');

    await toolById('unlock')!.run(spy, pdf, const {});
    expect(spy.removedPassword, isTrue);
  });

  test('ocr, imagesToPdf, pdfToImages, and pdfToText validate inputs and outputs', () async {
    final spy = _ConvertSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([1, 3, 5]))];

    final ocrOut = await toolById('ocr')!.run(spy, pdf, const {});
    expect(ocrOut.single.name, 'searchable');
    expect(spy.ranOcr, isTrue);

    final imgOut = await toolById('imagesToPdf')!.run(
      spy,
      [
        NamedBytes('p1.png', _samplePng(w: 120, h: 180)),
        NamedBytes('p2.png', _samplePng(w: 180, h: 120)),
      ],
      const {'pageSize': 'fit', 'margin': false},
    );
    expect(utf8.decode(imgOut.single.bytes.sublist(0, 4)), '%PDF');

    final singleImg = await toolById('pdfToImages')!.run(spy, pdf, const {
      'format': 'png',
      'quality': '1200',
    });
    expect(singleImg.single.ext, 'png');
    expect(spy.lastImageQuality, '1200');

    spy.pageImagesToReturn = [
      NamedBytes('page-001.jpg', _samplePng()),
      NamedBytes('page-002.jpg', _samplePng()),
    ];
    final multiImg = await toolById('pdfToImages')!.run(spy, pdf, const {'format': 'jpg'});
    expect(multiImg.single.ext, 'zip');

    spy.pageImagesToReturn = const [];
    await expectLater(
      () => toolById('pdfToImages')!.run(spy, pdf, const {}),
      throwsA(isA<UserError>()),
    );

    final mdOut = await toolById('pdfToText')!.run(spy, pdf, const {'format': 'md'});
    expect(mdOut.single.ext, 'md');
    expect(utf8.decode(mdOut.single.bytes), contains('## Page 1'));

    spy.mockTexts = ['   ', '\n'];
    await expectLater(
      () => toolById('pdfToText')!.run(spy, pdf, const {'format': 'txt'}),
      throwsA(isA<UserError>()),
    );
  });

  test('pdfToDocx, comparePdfs, and workflow handle edge cases and options', () async {
    expect(() => buildDocxBytes(const []), throwsA(isA<UserError>()));

    final docx = buildDocxBytes([
      DocxPageContent(paragraphs: ['Heading', 'Body text here' * 5], widthPt: 0, heightPt: 0),
      DocxPageContent(fallbackJpeg: _samplePng(), widthPt: 0, heightPt: 0),
    ]);
    expect(docx, isNotEmpty);

    final multisetDiff = compareTextPages('a.pdf', ['Line\nLine'], 'b.pdf', ['Line']);
    expect(multisetDiff, contains('- Line'));

    final spy = _ConvertSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([2, 4, 6]))];

    final docxOut = await toolById('pdfToDocx')!.run(spy, pdf, const {});
    expect(docxOut.single.ext, 'docx');

    spy.mockTexts = const [];
    await expectLater(
      () => toolById('pdfToDocx')!.run(spy, pdf, const {}),
      throwsA(isA<UserError>()),
    );

    spy.mockTexts = ['Alpha line', 'Beta line'];
    final diffMd = await toolById('comparePdfs')!.run(spy, [...pdf, ...pdf], const {'output': 'md'});
    expect(diffMd.single.ext, 'md');
    expect(utf8.decode(diffMd.single.bytes), contains('Identical pages: 2 / 2'));

    await expectLater(
      () => runWorkflow(spy, const [], const [WorkflowStep(id: '1', op: 'compress', opts: {})]),
      throwsA(isA<UserError>()),
    );
    await expectLater(
      () => runWorkflow(spy, pdf, const [WorkflowStep(id: '1', op: 'merge', opts: {})]),
      throwsA(isA<UserError>()),
    );
  });

  test('ERP integer-paise money helpers, GST split, and Aadhaar masking are exact', () {
    expect(formatInr(12500050), '₹1,25,000.50');
    expect(formatInr(5000, compactWhole: true), '₹50');
    expect(formatInr(-2505, showSign: true), '-₹25.05');
    expect(parseRupeesToPaise('₹1,250.5'), 125050);
    expect(parseRupeesToPaise('49.99'), 4999);
    expect(parseRupeesToPaise('100'), 10000);

    // 18% of 105 paise = 18.90 -> 19 paise; CGST 9 + SGST 10 == 19
    final tax = computeTaxPaise(105, 1800);
    expect(tax, 19);
    final (cgst, sgst) = splitCgstSgst(tax);
    expect(cgst + sgst, tax);

    expect(
      maskAadhaarText('Aadhaar 1234 5678 9012 verified'),
      'Aadhaar XXXX-XXXX-9012 verified',
    );
  });

  test('ErpStore enforces daily tokens, Khata balance integrity, and no double-counting', () {
    final tmp = Directory.systemTemp.createTempSync('erp_store_test_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final store = ErpStore(StorageManager(tmp));
    expect(store.services.length, greaterThanOrEqualTo(10));
    expect(store.bookmarks.length, greaterThanOrEqualTo(8));

    final cust = store.addCustomer(
      name: 'Ramesh Verma',
      phone: '9876543210',
      villageWard: 'Ward 4',
      maskedIdRef: '4321 8765 1234',
    );
    expect(cust.maskedIdRef, 'XXXX-XXXX-1234');

    // Order 1: Rs.50 fee + Rs.15 govt = Rs.65 (6500p), paid Rs.25 -> Rs.40 due on Khata
    final o1 = store.createWorkOrder(
      title: 'Caste Certificate',
      customerId: cust.id,
      feePaise: 5000,
      govtCostPaise: 1500,
      paidPaise: 2500,
      paymentMode: PaymentMode.cash,
    );
    expect(o1.tokenNumber, 'T-001');
    expect(o1.duePaise, 4000);
    expect(store.customerById(cust.id)!.balancePaise, 4000);
    expect(store.verifyLedgerIntegrity(), isEmpty);

    // Collect remaining Rs.40 on the same day -> Khata settled, collectedToday == 6500 (not 10500!)
    store.collectOrderBalance(
      orderId: o1.id,
      addPaidPaise: 4000,
      paymentMode: PaymentMode.upi,
    );
    expect(store.customerById(cust.id)!.balancePaise, 0);
    expect(store.verifyLedgerIntegrity(), isEmpty);

    // Order 2: Walk-in Rs.100 paid full
    final o2 = store.createWorkOrder(
      title: 'PAN Card',
      feePaise: 10000,
      paidPaise: 10000,
    );
    expect(o2.tokenNumber, 'T-002');

    // Add direct Khata Udhar -> deleteCustomer must fail while balance != 0
    store.addKhataEntry(
      customerId: cust.id,
      entryType: KhataEntryType.debitDue,
      amountPaise: 3000,
      note: 'Photocopy udhar',
    );
    expect(() => store.deleteCustomer(cust.id), throwsA(isA<UserError>()));

    // Cashbook expense Rs.20 (2000p) -> netCash = (6500 + 10000) - 2000 = 14500
    store.addCashEntry(
      entryType: CashEntryType.expense,
      category: 'Paper',
      title: 'A4 Paper Rim',
      amountPaise: 2000,
    );
    final sum = store.dailySummary(o1.tokenDate);
    expect(sum.ordersCount, 2);
    expect(sum.collectedPaise, 16500);
    expect(sum.expensePaise, 2000);
    expect(sum.netCashPaise, 14500);
    expect(sum.totalOutstandingUdharPaise, 3000);
    expect(store.verifyLedgerIntegrity(), isEmpty);

    // Reload from disk verifies persistence & zero drift
    final reloaded = ErpStore(StorageManager(tmp));
    expect(reloaded.workOrders.length, 2);
    expect(reloaded.customerById(cust.id)!.balancePaise, 3000);
    expect(reloaded.verifyLedgerIntegrity(), isEmpty);
  });

  test('buildErpReceiptPdf generates A4, 80mm, and 58mm PDFs with UPI QR', () async {
    const profile = ErpShopProfile(
      shopName: 'Maa Sharde Jan Seva Kendra',
      operatorName: 'Jitendra',
      cscId: 'CSC-998877',
      phone: '9876543210',
      address: 'Main Market, Lucknow',
      upiId: 'janseva@okaxis',
    );
    final inv = ErpInvoice(
      id: 'inv_1',
      receiptNo: 'REC-20261202-001',
      customerName: 'Sita Devi',
      customerPhone: '9123456789',
      items: const [
        ErpInvoiceItem(
          id: 'i1',
          label: 'Income Certificate',
          qty: 1,
          unitPricePaise: 5000,
          govtChallanPaise: 1500,
        ),
      ],
      subtotalPaise: 6500,
      discountPaise: 500,
      taxPaise: 0,
      totalPaise: 6000,
      paidPaise: 6000,
      duePaise: 0,
      issuedAt: DateTime(2026, 12, 2, 10, 30).millisecondsSinceEpoch,
    );
    for (final fmt in ReceiptFormat.values) {
      final bytes = await buildErpReceiptPdf(
        invoice: inv,
        profile: profile,
        format: fmt,
        tokenNumber: 'T-001',
      );
      expect(bytes.length, greaterThan(500));
      expect(utf8.decode(bytes.sublist(0, 5), allowMalformed: true), '%PDF-');
    }
  });

  test('ErpStore POS billing, customer phone lookup, period report, backup & report PDF', () async {
    final tmp = Directory.systemTemp.createTempSync('erp_pos_report_test_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final store = ErpStore(StorageManager(tmp));
    final cust = store.addCustomer(name: 'Sunita Devi', phone: '+91 98765 43210');
    expect(store.customerByPhone('9876543210')?.id, cust.id);
    expect(store.customerByPhone('91-98765-43210')?.id, cust.id);
    expect(store.customerByPhone('0000000000'), isNull);

    // Bill 1: Service Rs.100 x 2 = Rs.200, discount Rs.20, 18% GST on Rs.200 = Rs.36 -> Total Rs.216, paid full via UPI
    final inv1 = store.createInvoice(
      customerId: cust.id,
      items: const [
        ErpInvoiceItem(
          id: 'l1',
          label: 'PAN Card',
          qty: 2,
          unitPricePaise: 10000,
          gstBps: 1800,
        ),
      ],
      discountPaise: 2000,
      paidPaise: 21600,
      paymentMode: PaymentMode.upi,
    );
    expect(inv1.initialPaidPaise, 21600);
    expect(inv1.totalPaise, 21600);
    expect(inv1.duePaise, 0);

    // Bill 2: Rs.150, paid Rs.50 Cash, Rs.100 Udhar
    final inv2 = store.createInvoice(
      customerId: cust.id,
      items: const [
        ErpInvoiceItem(id: 'l2', label: 'Aadhaar Print', qty: 3, unitPricePaise: 5000),
      ],
      paidPaise: 5000,
      paymentMode: PaymentMode.cash,
    );
    expect(inv2.duePaise, 10000);
    expect(store.customerById(cust.id)!.balancePaise, 10000);

    // Daily summary must immediately reflect initialPaidPaise (21600 + 5000 = 26600)
    final todaySum = store.dailySummary();
    expect(todaySum.collectedPaise, 26600);
    expect(todaySum.netCashPaise, 26600);

    // Collect remaining Rs.100 due on inv2 via Bank -> total collected becomes 36600, due 0
    store.collectInvoiceBalance(
      invoiceId: inv2.id,
      addPaidPaise: 10000,
      paymentMode: PaymentMode.bank,
    );
    expect(store.customerById(cust.id)!.balancePaise, 0);
    expect(store.dailySummary().collectedPaise, 36600);
    expect(store.verifyLedgerIntegrity(), isEmpty);

    // Period report check
    final now = DateTime.now().millisecondsSinceEpoch;
    final rep = store.periodReport(
      startMs: now - 86400000,
      endMs: now + 86400000,
    );
    expect(rep.billsCount, 2);
    expect(rep.totalBilledPaise, 36600);
    expect(rep.totalCollectedPaise, 36600);
    expect(rep.totalDuePaise, 0);
    expect(rep.upiPaise, 21600);
    expect(rep.cashPaise, 5000);
    expect(rep.bankPaise, 10000);
    expect(rep.topServices.first.label, 'PAN Card');

    // Generate report PDF
    final pdfBytes = await buildErpReportPdf(
      report: rep,
      profile: store.profile,
      periodLabel: 'Today',
      invoices: store.invoices,
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(utf8.decode(pdfBytes.sublist(0, 5), allowMalformed: true), '%PDF-');

    // Backup export -> reset -> restore round-trip
    final backupJson = store.exportBackupJson();
    store.resetAllData(keepProfile: false);
    expect(store.customers, isEmpty);
    expect(store.invoices, isEmpty);
    store.importBackupJson(backupJson);
    expect(store.customers.length, 1);
    expect(store.invoices.length, 2);
    expect(store.verifyLedgerIntegrity(), isEmpty);

    // Exact prompt discount-then-GST math + CSC-XXXX numbering + Invoice/Sheet settings
    expect(inv1.receiptNo, 'CSC-0001');
    expect(inv2.receiptNo, 'CSC-0002');
    expect(store.lastBillNumber, 2);
    expect(rep.dailyPoints.length, 1);

    final breakdown = computeCscBillBreakdown(
      items: const [
        ErpInvoiceItem(id: 'x1', label: 'Passport Service', qty: 2, unitPricePaise: 50000),
      ],
      discountBps: 1000, // 10%
      gstBps: 1800, // 18% of afterDiscount (Rs.900) = Rs.162 -> Total Rs.1062
    );
    expect(breakdown.subtotalPaise, 100000);
    expect(breakdown.discountPaise, 10000);
    expect(breakdown.afterDiscountPaise, 90000);
    expect(breakdown.gstPaise, 16200);
    expect(breakdown.totalPaise, 106200);

    store.saveInvoiceSettings(ErpInvoiceSettings.preset(2));
    store.saveSheetConfig(const ErpGoogleSheetConfig(
      webAppUrl: 'https://script.google.com/macros/s/demo/exec',
      autoSync: true,
      isConnected: true,
    ));
    final reloaded2 = ErpStore(StorageManager(tmp));
    expect(reloaded2.invoiceSettings.templateId, 2);
    expect(reloaded2.invoiceSettings.primaryColorHex, '#059669');
    expect(reloaded2.sheetConfig.autoSync, isTrue);

    // Edit & Delete invoice preserves Khata integrity
    final inv3 = store.createInvoice(
      customerId: cust.id,
      items: const [ErpInvoiceItem(id: 'x2', label: 'Aadhaar Update', qty: 1, unitPricePaise: 3000)],
      discountBps: 0,
      gstBps: 1800,
      paidPaise: 1000,
      paymentMode: PaymentMode.card,
    );
    expect(inv3.receiptNo, 'CSC-0003');
    expect(inv3.totalPaise, 3540);
    expect(store.customerById(cust.id)!.balancePaise, 2540);

    store.updateInvoice(
      invoiceId: inv3.id,
      customerId: cust.id,
      items: const [ErpInvoiceItem(id: 'x2', label: 'Aadhaar Update', qty: 2, unitPricePaise: 3000)],
      gstBps: 0,
      paidPaise: 6000,
      paymentMode: PaymentMode.upi,
    );
    expect(store.customerById(cust.id)!.balancePaise, 0);
    expect(store.verifyLedgerIntegrity(), isEmpty);

    store.deleteInvoice(inv3.id);
    expect(store.invoices.any((e) => e.id == inv3.id), isFalse);
    expect(store.verifyLedgerIntegrity(), isEmpty);
  });

  test('Photo & Signature Joiner handles presets, borders, clean sign & KB target', () {
    expect(examJoinPresets.length, 14);
    expect(toolById('photoSignJoiner'), isNotNull);

    final photo = _samplePng(w: 220, h: 280);
    final sign = _samplePng(w: 300, h: 100);

    // 1. Default Vertical Standard 295x360 PNG with solid border + Name/DOP
    final vertical = joinPhotoAndSignatureBytes(
      photoBytes: photo,
      signatureBytes: sign,
      opts: const PhotoSignOptions(
        width: 295,
        height: 360,
        signSharePct: 40,
        borderStyle: JoinBorderStyle.solid,
        borderWidth: 3,
        borderRadiusPx: 12,
        whitenSignature: true,
        showNameDop: true,
        personName: 'Ramesh',
        dopText: '02/12/2026',
      ),
    );
    expect(vertical.width, 295);
    expect(vertical.height, 360);
    expect(vertical.ext, 'png');
    final decVertical = img.decodeImage(vertical.bytes)!;
    expect(decVertical.width, 295);
    expect(decVertical.height, 360);

    // 2. Side-by-Side Dashed Border JPG capped <= 20 KB
    final horiz = joinPhotoAndSignatureBytes(
      photoBytes: photo,
      signatureBytes: sign,
      opts: const PhotoSignOptions(
        width: 450,
        height: 230,
        sideBySide: true,
        signSharePct: 35,
        borderStyle: JoinBorderStyle.dashed,
        borderWidth: 4,
        format: JoinOutputFormat.jpg,
        maxKb: 20,
      ),
    );
    expect(horiz.ext, 'jpg');
    expect(horiz.bytes.length, lessThanOrEqualTo(20 * 1024));
    final decHoriz = img.decodeImage(horiz.bytes)!;
    expect(decHoriz.width, 450);
    expect(decHoriz.height, 230);
  });

  test('Resume Builder drafts and multi-template A4 PDF export work offline', () async {
    expect(toolById('resumeBuilder'), isNotNull);
    final tmp = Directory.systemTemp.createTempSync('resume_test_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final doc = defaultResumeDocument(id: 'cust_ramesh').copyWith(
      draftName: 'Ramesh Kumar CV',
      photoBytes: _samplePng(w: 140, h: 170),
      signatureBytes: _samplePng(w: 240, h: 80),
    );
    expect(doc.sections.length, 9);

    saveResumeDraft(tmp, doc);
    final drafts = listResumeDrafts(tmp);
    expect(drafts.length, 1);
    expect(drafts.first.draftName, 'Ramesh Kumar CV');
    expect(drafts.first.photoBytes, isNotNull);
    expect(drafts.first.signatureBytes, isNotNull);

    for (final tpl in ResumeTemplateStyle.values) {
      final pdfBytes = await buildResumePdfBytes(
        doc.copyWith(style: doc.style.copyWith(template: tpl)),
      );
      expect(pdfBytes.length, greaterThan(1000));
      expect(utf8.decode(pdfBytes.sublist(0, 5), allowMalformed: true), '%PDF-');
    }

    deleteResumeDraft(tmp, 'cust_ramesh');
    expect(listResumeDrafts(tmp), isEmpty);
  });

  test('PVC & Multi-ID Print Studio imposes CR-80 cards, mirror tray & WA full-page PDF/JPG', () async {
    expect(toolById('pvcPrintStudio'), isNotNull);
    final frontBytes = _samplePng(w: 240, h: 150);
    final backBytes = _samplePng(w: 240, h: 150);

    final pairs = [
      PvcCardPair(
        id: 'c1',
        preset: PvcCardPreset.aadhaar,
        label: 'Aadhaar',
        front: PvcCardFace(sourceBytes: frontBytes, filter: PvcToneFilter.crispColor),
        back: PvcCardFace(sourceBytes: backBytes, filter: PvcToneFilter.cleanDocBW),
        copies: 3,
      ),
      PvcCardPair(
        id: 'c2',
        preset: PvcCardPreset.pan,
        label: 'PAN',
        front: PvcCardFace(sourceBytes: frontBytes, mirrorH: true),
        copies: 1,
      ),
    ];

    // 3 pairs * 2 + 1 = 7 faces fits cleanly on 1 A4 sheet (up to 10 CR-80 faces)
    final placedA4 = computePvcSheetLayout(pairs, const PvcSheetOptions(paper: PvcSheetPaper.a4));
    expect(placedA4.length, 7);
    expect(placedA4.every((e) => e.pageIndex == 0), isTrue);

    final pdfA4 = await buildPvcPrintSheetPdfBytes(
      pairs,
      const PvcSheetOptions(paper: PvcSheetPaper.a4, mirrorAll: true),
    );
    expect(utf8.decode(pdfA4.sublist(0, 5), allowMalformed: true), '%PDF-');

    final jpgs4x6 = await buildPvcPrintSheetJpegs(
      [pairs.first.copyWith(copies: 1)],
      const PvcSheetOptions(paper: PvcSheetPaper.photo4x6, cutMarks: PvcCutMarks.cornerTicks),
    );
    expect(jpgs4x6.length, 1);
    expect(img.decodeJpg(jpgs4x6.first), isNotNull);
  });

  test('Image KB Studio hits PAN NSDL/UTI px & KB targets, unit conversions, Name+DOP & PDF', () async {
    expect(toolById('imageKbStudio'), isNotNull);
    expect(unitToPx(3.5, ImageUnit.cm, dpi: 200), 276);
    expect(unitToPx(2.5, ImageUnit.cm, dpi: 200), 197);
    expect(pxToUnit(200, ImageUnit.inch, dpi: 200), closeTo(1.0, 0.01));

    final sample = _samplePng(w: 420, h: 480);

    // 1. NSDL PAN Photo preset (276x197 <= 20 KB) with JFIF 200 DPI check
    final nsdlPhoto = await processImageForKbAndPreset(
      sample,
      opts: const ImageKbOptions(
        targetWidthPx: 276,
        targetHeightPx: 197,
        dpi: 200,
        targetMaxKb: 20,
      ),
    );
    expect(nsdlPhoto.ext, 'jpg');
    expect(nsdlPhoto.widthPx, 276);
    expect(nsdlPhoto.heightPx, 197);
    expect(nsdlPhoto.sizeBytes, lessThanOrEqualTo(20 * 1024));
    expect(nsdlPhoto.hitTargetKb, isTrue);

    // 2. NSDL Signature clean white paper + <= 10 KB
    final nsdlSign = await processImageForKbAndPreset(
      sample,
      opts: const ImageKbOptions(
        targetWidthPx: 354,
        targetHeightPx: 157,
        dpi: 200,
        targetMaxKb: 10,
        fitMode: ImageResizeFit.containWhite,
        whitenSignature: true,
      ),
    );
    expect(nsdlSign.widthPx, 354);
    expect(nsdlSign.heightPx, 157);
    expect(nsdlSign.sizeBytes, lessThanOrEqualTo(10 * 1024));

    // 3. SSC Photo with Name+DOP strip + PDF output
    final sscPdf = await processImageForKbAndPreset(
      sample,
      opts: const ImageKbOptions(
        targetWidthPx: 413,
        targetHeightPx: 531,
        dpi: 300,
        targetMaxKb: 80,
        showNameDop: true,
        personName: 'RAMESH KUMAR',
        dopText: '10-12-2026',
        outputFormat: ImageOutputFormat.pdf,
      ),
    );
    expect(sscPdf.ext, 'pdf');
    expect(utf8.decode(sscPdf.bytes.sublist(0, 5), allowMalformed: true), '%PDF-');
  });

  test('CSC Calculators Suite: Age cutoff, Date diff, GST paise split, Loan EMI & CGPA', () {
    expect(toolById('cscCalculators'), isNotNull);

    // 1. Exam Age & Cutoff
    final age = calculateExamAge(
      DateTime(1998, 5, 15),
      DateTime(2026, 8, 1),
      minAgeYears: 18,
      maxAgeYears: 30,
    );
    expect(age.years, 28);
    expect(age.months, 2);
    expect(age.days, 17);
    expect(age.eligibilityStatus, 'Eligible');

    // 2. Date difference & working days (Mon 7..Sun 13 Dec 2026 = 7 days inclusive -> 5 Mon-Fri, 6 Mon-Sat, 1 Sun)
    final diff = calculateDateDifference(DateTime(2026, 12, 7), DateTime(2026, 12, 13));
    expect(diff.totalDays, 6);
    expect(diff.workingDaysMonFri, 5);
    expect(diff.workingDaysMonSat, 6);
    expect(diff.sundaysCount, 1);

    // 3. GST Exclusive & Inclusive strictly integer paise (₹1,000 + 18% -> ₹1,180; CGST+SGST == GST)
    final gstEx = calculateGstPaise(amountPaise: 100000, gstRateBps: 1800, inclusive: false);
    expect(gstEx.netBasePaise, 100000);
    expect(gstEx.gstPaise, 18000);
    expect(gstEx.cgstPaise + gstEx.sgstPaise, gstEx.gstPaise);
    expect(gstEx.totalGrossPaise, 118000);

    final gstInc = calculateGstPaise(amountPaise: 118000, gstRateBps: 1800, inclusive: true, interState: true);
    expect(gstInc.netBasePaise, 100000);
    expect(gstInc.igstPaise, 18000);

    // 4. Loan EMI schedule (₹1,00,000 @ 12% for 12 months -> closes at 0 paise)
    final emi = calculateLoanEmi(principalPaise: 10000000, annualRateBps: 1200, tenureMonths: 12);
    expect(emi.emiPaise, inInclusiveRange(888000, 889000));
    expect(emi.yearlySchedule.length, 1);
    expect(emi.yearlySchedule.last.closingBalancePaise, 0);

    // 5. Percentage & CGPA
    final pct = calculatePercentage(mode: PercentageMode.marksScore, a: 450, b: 600);
    expect(pct.primaryValue, closeTo(75.0, 0.01));
    expect(pct.divisionBadge, contains('Distinction'));

    final cgpa = calculateCgpa(
      subjects: const [
        CgpaSubject(name: 'Math', credits: 4, gradePoint: 9.0),
        CgpaSubject(name: 'CS', credits: 4, gradePoint: 10.0),
      ],
    );
    expect(cgpa.cgpa, closeTo(9.5, 0.01));
    expect(cgpa.equivalentPercent, closeTo(90.25, 0.01));
  });

  test('Notebook Name Sticker PNG + A4 PDF, Cover Letter PDF & Farmer Portals work offline', () async {
    expect(toolById('notebookSticker'), isNotNull);
    expect(toolById('coverLetter'), isNotNull);
    expect(toolById('farmerDirectory'), isNotNull);

    // 1. Notebook sticker PNG & A4 10-up PDF
    final samplePhoto = _samplePng(w: 180, h: 180);
    final stickerData = NotebookStickerData(
      studentName: 'Aarav Sharma',
      schoolName: 'ProCsc Public School',
      className: '8th',
      section: 'A',
      rollNo: '14',
      subject: 'Science',
      theme: StickerThemeStyle.crimsonClassic,
      emblem: StickerEmblem.crown,
      qty: 10,
      studentPhotoBytes: samplePhoto,
    );
    final stickerPng = buildNotebookStickerPng(stickerData);
    final decSticker = img.decodePng(stickerPng);
    expect(decSticker, isNotNull);
    expect(decSticker!.width, 960);
    expect(decSticker.height, 540);

    final stickerPdf = await buildNotebookStickerSheetPdf(stickerData);
    expect(utf8.decode(stickerPdf.sublist(0, 5), allowMalformed: true), '%PDF-');

    // 2. Job Cover Letter composer + A4 PDF
    const clData = CoverLetterData(
      fullName: 'Ramesh Kumar',
      email: 'ramesh@example.com',
      phone: '9876543210',
      location: 'Lucknow, UP',
      jobTitle: 'CSC Operator & Accountant',
      companyName: 'Digital Seva Kendra',
      experienceYears: '3',
      skills: 'GST Billing, MS Excel, Voter/PAN Seva',
      style: CoverLetterStyle.modernAccent,
    );
    final composed = composeCoverLetter(clData);
    expect(composed.salutation, contains('Hiring Manager'));
    expect(composed.wordCount, greaterThan(40));
    final clPdf = await buildCoverLetterPdfBytes(clData);
    expect(utf8.decode(clPdf.sublist(0, 5), allowMalformed: true), '%PDF-');

    // 3. Farmer directory search
    expect(farmerRegistryPortals.length, 9);
    expect(filterFarmerPortals('uttar pradesh').length, 1);
    expect(filterFarmerPortals('agristack').length, greaterThanOrEqualTo(7));
  });

  test('Self Declaration, CSC Affidavit & Integer-Paise Salary Slip PDFs work offline', () async {
    expect(toolById('selfDeclaration'), isNotNull);
    expect(toolById('cscAffidavit'), isNotNull);
    expect(toolById('salarySlip'), isNotNull);

    // 1. Self Declaration + Aadhaar mask
    const decl = SelfDeclarationData(
      applicantName: 'Suresh Verma',
      guardianName: 'Mahesh Verma',
      address: 'Gomti Nagar, Lucknow, UP',
      aadhaarOrId: '1234 5678 9012',
      place: 'Lucknow',
      dateLabel: '11-12-2026',
      purpose: SelfDeclarationPurpose.income,
      customDetails: 'Rs. 96,000 per annum',
    );
    final declText = composeSelfDeclarationText(decl);
    expect(declText, contains('XXXX-XXXX-9012'));
    final declPdf = await buildSelfDeclarationPdfBytes(decl);
    expect(utf8.decode(declPdf.sublist(0, 5), allowMalformed: true), '%PDF-');

    // 2. Affidavit format PDF with stamp header margin
    const aff = AffidavitData(
      type: AffidavitType.nameChange,
      stampMode: StampPaperMode.stamp50,
      leaveBlankTopForPhysicalStamp: false,
      deponentName: 'Suresh Verma',
      guardianName: 'Mahesh Verma',
      address: 'Lucknow, UP',
      oldOrIncorrect: 'Suresh Varma',
      newOrCorrect: 'Suresh Verma',
      place: 'Lucknow',
      dateLabel: '11-12-2026',
    );
    final affPdf = await buildAffidavitPdfBytes(aff);
    expect(utf8.decode(affPdf.sublist(0, 5), allowMalformed: true), '%PDF-');

    // 3. Salary Slip integer paise + Indian words
    expect(paiseToIndianWords(12500050), 'One Lakh Twenty Five Thousand Rupees and Fifty Paise Only');
    const slip = SalarySlipData(
      companyName: 'ProCsc Services Pvt Ltd',
      companyAddress: 'Lucknow, UP',
      employeeName: 'Amit Tiwari',
      employeeId: 'CSC-104',
      designation: 'VLE Executive',
      department: 'Operations',
      payPeriod: 'November 2026',
      dateOfJoining: '01-04-2024',
      basicPaise: 2500000,
      hraPaise: 1000000,
      conveyancePaise: 160000,
      medicalPaise: 125000,
      pfPaise: 180000,
      profTaxPaise: 20000,
    );
    final summary = summarizeSalarySlip(slip);
    expect(summary.grossEarningsPaise, 3785000);
    expect(summary.totalDeductionsPaise, 200000);
    expect(summary.netPayablePaise, 3585000);
    expect(summary.netPayableWords, contains('Thirty Five Thousand Eight Hundred Fifty Rupees'));
    final slipPdf = await buildSalarySlipPdfBytes(slip);
    expect(utf8.decode(slipPdf.sublist(0, 5), allowMalformed: true), '%PDF-');
  });

  test('Quick Utility Studio: WhatsApp links/QR, Password/PIN gen & CPCT Typing metrics work offline', () {
    expect(toolById('whatsappDirect'), isNotNull);
    expect(toolById('passwordGen'), isNotNull);
    expect(toolById('typingTest'), isNotNull);

    // 1. WhatsApp phone normalization, bulk split & branded QR PNG
    final waUrl = buildWhatsappUrl(rawPhone: '98765-43210', message: 'Ready');
    expect(waUrl, 'https://wa.me/919876543210?text=Ready');
    final bulk = buildWhatsappBroadcastLinks('9876543210\ninvalid\n09123456789', message: 'Hi');
    expect(bulk.valid.length, 2);
    expect(bulk.invalidCount, 1);
    final waQr = buildWhatsappQrCardPng(rawPhone: '9876543210', businessName: 'Test CSC');
    expect(img.decodePng(waQr), isNotNull);

    // 2. Cryptographic password & 6-digit PIN generation
    final pwd = generatePassword(const PasswordOptions(length: 16));
    expect(pwd.value.length, 16);
    expect(pwd.entropyBits, greaterThan(60));
    final pin = generatePassword(const PasswordOptions(length: 6, pinOnly: true));
    expect(pin.value, matches(RegExp(r'^\d{6}$')));
    expect(generatePasswordBatch(const PasswordOptions(), count: 5).length, 5);

    // 3. CPCT / SSC typing test WPM & accuracy
    const samplePassage = 'The Government of India has launched digital initiatives.';
    final metrics = evaluateTypingSession(
      targetText: samplePassage,
      typedText: 'The Government of India',
      elapsedSeconds: 30,
    );
    expect(metrics.correctChars, 23);
    expect(metrics.wrongChars, 0);
    expect(metrics.accuracyPct, closeTo(100.0, 0.01));
    expect(metrics.netWpm, greaterThan(0));
  });

  test('Farmer / Kisan ID Maker PNG/PDF & Color Picker WCAG + palette extraction work offline', () async {
    expect(toolById('farmerIdCard'), isNotNull);
    expect(toolById('colorPicker'), isNotNull);

    final samplePhoto = _samplePng(w: 160, h: 160);
    final farmerData = FarmerIdData(
      farmerName: 'Ramcharan Patel',
      dob: '12-06-1978',
      gender: 'Male',
      aadhaarNo: '4321 8765 9988',
      farmerId: 'UP-FRM-2026-991',
      mobile: '9876543210',
      address: 'Village Rampur, Mohanlalganj, Lucknow',
      photoBytes: samplePhoto,
    );
    expect(buildFarmerQrPayload(farmerData), contains('UP-FRM-2026-991'));
    final fPng = renderFarmerIdFrontPng(farmerData);
    final dec = img.decodePng(fPng);
    expect(dec, isNotNull);
    expect(dec!.width, 1011);
    final fPdf = await buildFarmerIdPdfBytes(farmerData);
    expect(utf8.decode(fPdf.sublist(0, 5), allowMalformed: true), '%PDF-');

    // Color picker conversions, WCAG & image palette
    const crimson = RgbColor(185, 28, 28);
    expect(crimson.hex, '#B91C1C');
    expect(parseHexColor('#B91C1C')?.r, 185);
    expect(wcagContrastRatio(crimson, const RgbColor(255, 255, 255)), greaterThan(5.0));
    final palette = extractDominantImagePalette(samplePhoto, maxColors: 4);
    expect(palette, isNotEmpty);
  });

  test('Pro PDF Utility Pack: extractPages, deletePages, reversePdf, grayscalePdf & rubberStamp', () async {
    final spy = _PdfProSpyBackend();
    final pdf = [NamedBytes('doc.pdf', Uint8List.fromList([1, 2, 3]))];

    // 1. Extract pages 2, 4
    await toolById('extractPages')!.run(spy, pdf, {'pages': '2, 4'});
    expect(spy.lastOrder?.map((o) => o.index).toList(), [1, 3]);

    // 2. Delete pages 1, 3 -> keeps [1, 3] (pages 2 & 4)
    await toolById('deletePages')!.run(spy, pdf, {'pages': '1, 3'});
    expect(spy.lastOrder?.map((o) => o.index).toList(), [1, 3]);

    // 3. Reverse 4-page PDF -> [3, 2, 1, 0]
    await toolById('reversePdf')!.run(spy, pdf, const {});
    expect(spy.lastOrder?.map((o) => o.index).toList(), [3, 2, 1, 0]);

    // 4. Grayscale toner-saver PDF
    final grayOuts = await toolById('grayscalePdf')!.run(spy, pdf, {'mode': 'crisp', 'dpi': '1200'});
    expect(utf8.decode(grayOuts.first.bytes.sublist(0, 5), allowMalformed: true), '%PDF-');

    // 5. CSC Rubber Stamp
    await toolById('rubberStamp')!.run(spy, pdf, {'stamp': 'PAID', 'corner': 'br', 'pages': 'all'});
    expect(spy.lastSignItems?.length, 4);
    expect(spy.lastSignImages?.containsKey('stamp'), isTrue);
  });

  test('QR Studio payload builders, PNG, SVG, and Poster PDF exports work offline', () async {
    expect(buildUrlQrPayload('procsctools.in'), 'https://procsctools.in');
    expect(() => buildUrlQrPayload('   '), throwsA(isA<UserError>()));

    final amountPaise = parseQrAmountPaise('500.50');
    expect(amountPaise, 50050);
    final upi = buildUpiQrPayload(
      vpa: '6387617678@paytm',
      payeeName: 'Pal CSC Center',
      amountPaise: amountPaise,
      note: 'Fee',
    );
    expect(upi, startsWith('upi://pay?pa=6387617678%40paytm'));
    expect(upi, contains('&am=500.50'));
    expect(upi, contains('&cu=INR'));
    expect(
      () => buildUpiQrPayload(vpa: 'invalidvpa', payeeName: 'Shop'),
      throwsA(isA<UserError>()),
    );

    final wifi = buildWifiQrPayload(ssid: 'Shop;WiFi', password: 'pass:123', security: 'WPA');
    expect(wifi, r'WIFI:S:Shop\;WiFi;T:WPA;P:pass\:123;;');

    final vcard = buildVcardQrPayload(
      fullName: 'Ramesh Kumar',
      phone: '+91 9876543210',
      email: 'ramesh@example.com',
      organization: 'CSC Center',
    );
    expect(vcard, contains('BEGIN:VCARD'));
    expect(vcard, contains('TEL;TYPE=CELL:+91 9876543210'));
    expect(vcard, contains('END:VCARD'));

    final cfg = QrStudioConfig(
      type: QrContentType.upi,
      fgHex: '#B91C1C',
      sizePx: 320,
      errLevel: QrErrLevel.m,
      logoKind: QrLogoKind.upiBadge,
      showBanner: true,
      bannerTitle: 'SCAN TO PAY',
      bannerSubtitle: 'Pal CSC Center',
    );
    expect(cfg.effectiveErrLevel, QrErrLevel.h);

    final matrix = buildQrMatrix(upi, cfg.effectiveErrLevel);
    expect(matrix.moduleCount, greaterThanOrEqualTo(21));

    final png = renderQrPngBytes(upi, cfg);
    final decodedPng = img.decodePng(png);
    expect(decodedPng, isNotNull);
    expect(decodedPng!.width, 320);
    expect(decodedPng.height, greaterThan(320));

    final svg = buildQrSvg(upi, cfg);
    expect(svg, contains('<svg'));
    expect(svg, contains('fill="#B91C1C"'));
    expect(svg, contains('SCAN TO PAY'));

    final posterPdf = await buildQrPosterPdfBytes(upi, cfg);
    expect(utf8.decode(posterPdf.sublist(0, 5), allowMalformed: true), '%PDF-');
  });

  test('CSC ID Card Maker Code128, QR, Signature, PNG and CR-80/A4 PDFs work offline', () async {
    expect(() => validateIdCardData(const IdCardData(fullName: '')), throwsA(isA<UserError>()));
    expect(() => validateIdCardData(const IdCardData(idNumber: '')), throwsA(isA<UserError>()));

    final bars = encodeCode128B('CSC789012');
    // Start B (11) + 9 chars (99) + Checksum (11) + Stop (13) = 134 modules
    expect(bars.length, 134);
    expect(bars.first, isTrue);
    expect(bars.last, isTrue);

    final sigPng = renderSignaturePngBytes([
      const [SignaturePoint(0.1, 0.7), SignaturePoint(0.4, 0.3), SignaturePoint(0.8, 0.6)],
    ]);
    final sigImg = img.decodePng(sigPng);
    expect(sigImg, isNotNull);
    expect(sigImg!.width, 360);

    final cardData = IdCardData(
      fullName: 'Rajesh Kumar',
      idNumber: 'CSC789012',
      centerName: 'Digital India Center',
      mobile: '9876543210',
      email: 'vle@digitalseva.in',
      template: IdCardTemplateId.proCrimson,
      orientation: IdCardOrientation.landscape,
      photoBytes: _samplePng(w: 160, h: 160),
      signatureBytes: sigPng,
    );

    final qrPayload = buildIdCardQrPayload(cardData);
    expect(qrPayload, contains('"id":"CSC789012"'));

    final frontPng = renderIdCardFacePngBytes(cardData, isBack: false);
    final backPng = renderIdCardFacePngBytes(cardData, isBack: true);
    final decodedFront = img.decodePng(frontPng);
    final decodedBack = img.decodePng(backPng);
    expect(decodedFront!.width, 1016);
    expect(decodedFront.height, 638);
    expect(decodedBack!.width, 1016);
    expect(decodedBack.height, 638);

    final portraitPng = renderIdCardFacePngBytes(
      cardData.copyWith(
        orientation: IdCardOrientation.portrait,
        template: IdCardTemplateId.cleanIvory,
      ),
      isBack: false,
    );
    final decodedPortrait = img.decodePng(portraitPng);
    expect(decodedPortrait!.width, 638);
    expect(decodedPortrait.height, 1016);

    final cr80Pdf = await buildIdCardPdfBytes(cardData, a4PrintSheet: false);
    expect(utf8.decode(cr80Pdf.sublist(0, 5), allowMalformed: true), '%PDF-');

    final a4Pdf = await buildIdCardPdfBytes(
      cardData.copyWith(template: IdCardTemplateId.officialSlate),
      a4PrintSheet: true,
    );
    expect(utf8.decode(a4Pdf.sublist(0, 5), allowMalformed: true), '%PDF-');
  });
}

class _ConvertSpyBackend extends _FakeBackend {
  bool ranOcr = false;
  String? lastImageQuality;
  List<NamedBytes>? pageImagesToReturn;
  List<String> mockTexts = ['First page text', 'Second page text'];

  @override
  Future<Uint8List> ocrPdf(Uint8List pdfBytes) async {
    ranOcr = true;
    return pdfBytes;
  }

  @override
  Future<List<NamedBytes>> pdfToImages(
    Uint8List pdfBytes,
    String format,
    String quality,
  ) async {
    lastImageQuality = quality;
    return pageImagesToReturn ?? [NamedBytes('page-001.$format', _samplePng())];
  }

  @override
  Future<List<String>> extractPageTexts(Uint8List pdfBytes) async => mockTexts;
}

class _SecuritySpyBackend extends _FakeBackend {
  int? lastQuality;
  String? lastTargetMb;
  String? lastPassword;
  bool removedPassword = false;

  @override
  Future<Uint8List> compress(Uint8List pdfBytes, int quality, {int? maxSide}) async {
    lastQuality = quality;
    return pdfBytes;
  }

  @override
  Future<Uint8List> compressToSize(Uint8List pdfBytes, String targetMb) async {
    lastTargetMb = targetMb;
    return pdfBytes;
  }

  @override
  Future<Uint8List> setPassword(Uint8List pdfBytes, String password) async {
    lastPassword = password;
    return pdfBytes;
  }

  @override
  Future<Uint8List> removePassword(Uint8List pdfBytes) async {
    removedPassword = true;
    return pdfBytes;
  }
}

class _InspectSpyBackend extends _FakeBackend {
  Map<String, List<List<double>>>? lastRedactBoxes;
  String? lastTitle;
  String? lastKeywords;
  String? lastQrData;
  String? lastQrCorner;

  @override
  Future<Uint8List> redact(
    Uint8List pdfBytes,
    Map<String, List<List<double>>> boxes,
  ) async {
    lastRedactBoxes = boxes;
    return pdfBytes;
  }

  @override
  Future<Uint8List> writeMetadata(
    Uint8List pdfBytes, {
    required String title,
    required String author,
    required String subject,
    required String keywords,
  }) async {
    lastTitle = title;
    lastKeywords = keywords;
    return pdfBytes;
  }

  @override
  Future<Uint8List> stampQrOnPdf(
    Uint8List pdfBytes,
    String data,
    String corner,
  ) async {
    lastQrData = data;
    lastQrCorner = corner;
    return pdfBytes;
  }
}

class _StampSpyBackend extends _FakeBackend {
  List<SignItem>? lastSignItems;
  Map<String, Uint8List>? lastSignImages;
  String? lastWatermarkText;
  double? lastWatermarkOpacity;
  double? lastWatermarkScale;
  String? lastNumberPos;
  String? lastNumberFmt;

  @override
  Future<Uint8List> fillAndSign(
    Uint8List pdfBytes,
    List<SignItem> items,
    Map<String, Uint8List> images,
  ) async {
    lastSignItems = items;
    lastSignImages = images;
    return pdfBytes;
  }

  @override
  Future<Uint8List> watermark(
    Uint8List pdfBytes,
    String text,
    double opacity,
    double scale,
  ) async {
    lastWatermarkText = text;
    lastWatermarkOpacity = opacity;
    lastWatermarkScale = scale;
    return pdfBytes;
  }

  @override
  Future<Uint8List> pageNumbers(
    Uint8List pdfBytes,
    String position,
    String format,
  ) async {
    lastNumberPos = position;
    lastNumberFmt = format;
    return pdfBytes;
  }
}

class _SheetSpyBackend extends _FakeBackend {
  String? lastPerSheet;
  bool? lastLines;
  String? lastCropMode;
  String? lastCropSize;
  Map<String, List<double>>? lastCropBoxes;
  bool? lastDedupe;

  @override
  Future<Uint8List> nUpPages(Uint8List pdfBytes, String perSheet, bool lines) async {
    lastPerSheet = perSheet;
    lastLines = lines;
    return pdfBytes;
  }

  @override
  Future<Uint8List> cropOrResize(
    Uint8List pdfBytes,
    String mode,
    String sizeName,
    Map<String, List<double>> boxes,
  ) async {
    lastCropMode = mode;
    lastCropSize = sizeName;
    lastCropBoxes = boxes;
    return pdfBytes;
  }

  @override
  Future<Uint8List> removeBlankPages(
    Uint8List pdfBytes, {
    bool removeDuplicates = false,
  }) async {
    lastDedupe = removeDuplicates;
    return pdfBytes;
  }
}

class _OrganizeSpyBackend extends _FakeBackend {
  int mockPageCount = 2;
  List<PageOrder>? lastOrder;
  int? lastAngle;
  String? lastPagesSpec;
  String? lastAxis;

  @override
  Future<int> pageCount(Uint8List pdfBytes) async => mockPageCount;

  @override
  Future<Uint8List> organizePages(Uint8List pdfBytes, List<PageOrder> order) async {
    lastOrder = order;
    return pdfBytes;
  }

  @override
  Future<Uint8List> rotatePages(
    Uint8List pdfBytes,
    int angle,
    String pagesSpec,
  ) async {
    lastAngle = angle;
    lastPagesSpec = pagesSpec;
    return pdfBytes;
  }

  @override
  Future<Uint8List> flipPages(Uint8List pdfBytes, String axis) async {
    lastAxis = axis;
    return pdfBytes;
  }
}

class _PdfProSpyBackend extends _FakeBackend {
  List<PageOrder>? lastOrder;
  List<SignItem>? lastSignItems;
  Map<String, Uint8List>? lastSignImages;

  @override
  Future<int> pageCount(Uint8List pdfBytes) async => 4;

  @override
  Future<Uint8List> organizePages(Uint8List pdfBytes, List<PageOrder> order) async {
    lastOrder = order;
    return pdfBytes;
  }

  @override
  Future<Uint8List> renderPageJpeg(
    Uint8List pdfBytes,
    int pageIndex, {
    int maxWidth = 1000,
    int quality = 85,
  }) async =>
      _samplePng(w: 80, h: 110);

  @override
  Future<Uint8List> fillAndSign(
    Uint8List pdfBytes,
    List<SignItem> items,
    Map<String, Uint8List> images,
  ) async {
    lastSignItems = items;
    lastSignImages = images;
    return pdfBytes;
  }
}

extension _Let<T> on T {
  R let<R>(R Function(T) fn) => fn(this);
}
