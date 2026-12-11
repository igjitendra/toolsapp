import 'dart:convert';
import 'dart:typed_data';

import 'geometry.dart';
import 'models.dart';
import 'pure_ops.dart';

/// Platform/engine abstraction implemented by `PdfrxBackend` in the Flutter app
/// (or a fake backend in unit tests).
abstract class PdfBackend {
  Future<int> pageCount(Uint8List pdfBytes);
  Future<List<(double, double)>> pageSizes(Uint8List pdfBytes);
  Future<List<int>> pageRotations(Uint8List pdfBytes);
  Future<Uint8List> renderPageJpeg(Uint8List pdfBytes, int pageIndex, {int maxWidth = 1000, int quality = 85});
  Future<List<String>> extractPageTexts(Uint8List pdfBytes);
  Future<List<(String title, int pageIndex)>> extractBookmarks(Uint8List pdfBytes);

  Future<Uint8List> mergePdfs(List<NamedBytes> files);
  Future<Uint8List> alternatePdfs(List<NamedBytes> files, bool reverse);
  Future<List<NamedBytes>> splitByGroups(Uint8List pdfBytes, List<List<int>> groups, List<String> names);
  Future<List<NamedBytes>> splitHalf(Uint8List pdfBytes, String mode);
  Future<List<NamedBytes>> splitBySize(Uint8List pdfBytes, String maxMb);

  Future<Uint8List> organizePages(Uint8List pdfBytes, List<PageOrder> order);
  Future<Uint8List> rotatePages(Uint8List pdfBytes, int angle, String pagesSpec);
  Future<Uint8List> flipPages(Uint8List pdfBytes, String axis);
  Future<Uint8List> nUpPages(Uint8List pdfBytes, String perSheet, bool lines);
  Future<Uint8List> cropOrResize(
    Uint8List pdfBytes,
    String mode,
    String sizeName,
    Map<String, List<double>> boxes,
  );

  Future<Uint8List> fillAndSign(
    Uint8List pdfBytes,
    List<SignItem> items,
    Map<String, Uint8List> images,
  );
  Future<Uint8List> watermark(Uint8List pdfBytes, String text, double opacity, double scale);
  Future<Uint8List> pageNumbers(Uint8List pdfBytes, String position, String format);
  Future<Uint8List> redact(Uint8List pdfBytes, Map<String, List<List<double>>> boxes);
  Future<Uint8List> compress(Uint8List pdfBytes, int quality, {int? maxSide});
  Future<Uint8List> compressToSize(Uint8List pdfBytes, String targetMb);

  Future<Uint8List> ocrPdf(Uint8List pdfBytes);
  Future<bool> isEncrypted(Uint8List pdfBytes);
  Future<Uint8List?> unlockPdf(Uint8List pdfBytes, String password);
  Future<Uint8List> removePassword(Uint8List pdfBytes);
  Future<Uint8List> setPassword(Uint8List pdfBytes, String password);

  Future<Map<String, String>> readMetadata(Uint8List pdfBytes);
  Future<Uint8List> writeMetadata(
    Uint8List pdfBytes, {
    required String title,
    required String author,
    required String subject,
    required String keywords,
  });

  // ── New ProCscTools capabilities ──
  Future<List<NamedBytes>> pdfToImages(Uint8List pdfBytes, String format, String quality);
  Future<Uint8List> removeBlankPages(Uint8List pdfBytes, {bool removeDuplicates = false});
  Future<Uint8List> stampQrOnPdf(Uint8List pdfBytes, String data, String corner);
}

typedef ToolRunner = Future<List<ToolOutput>> Function(
  PdfBackend backend,
  List<NamedBytes> files,
  OptsMap opts,
);

class ToolDef {
  final String id;
  final int section;
  final String title;
  final String desc;
  final String cta;
  final String doing;
  final ToolInputKind input;
  final int? minInputs;
  final bool noPreview;
  final List<OptDef> opts;
  final StepSpec? step;
  final ToolRunner run;

  const ToolDef({
    required this.id,
    required this.section,
    required this.title,
    required this.desc,
    required this.cta,
    required this.doing,
    required this.input,
    this.minInputs,
    this.noPreview = false,
    this.opts = const [],
    this.step,
    required this.run,
  });

  String get stepTitle => step?.title ?? title;
  List<OptDef> get stepOpts => step?.opts ?? opts;
}

const List<String> toolSections = [
  'Capture',
  'Combine & split',
  'Arrange pages',
  'Fill & mark up',
  'Protect & shrink',
  'Convert & compare',
  'Automate',
  'CSC Utilities',
];

const _squeezeOpt = SegOpt(
  'mode',
  'Compress by',
  [('level', 'Level'), ('size', 'Fit under a size')],
  'level',
);
final _qualityOpt = SegOpt(
  'quality',
  'Compression level',
  [('80', 'Light'), ('60', 'Balanced'), ('35', 'Strong')],
  '60',
  (o) => o.str('mode') != 'size',
);
final _targetMbOpt = TextOpt(
  'targetMB',
  'Fit under (MB)',
  '2',
  placeholder: '2',
  fieldKind: FieldKind.decimal,
  stripPattern: RegExp(r'[^0-9.]'),
  visible: (o) => o.str('mode') == 'size',
);

final List<OptDef> cropToolOpts = [
  const SegOpt(
    'mode',
    'Mode',
    [('crop', 'Crop pages'), ('resize', 'Resize pages')],
    'crop',
  ),
  SegOpt(
    'size',
    'Page size',
    [for (final k in standardPageSizes.keys) (k, k)],
    'A4',
    (o) => o.str('mode') == 'resize',
  ),
];

const Set<String> _excludedWorkflowIds = {
  'scan',
  'passportPhoto',
  'workflow',
  'organize',
  'redact',
  'fillSign',
  'zip',
  'password',
  'unlock',
  'metadata',
  'imagesToPdf',
  'pdfToImages',
  'pdfToText',
  'pdfToDocx',
  'comparePdfs',
  'qrGeneratorStudio',
  'cscIdCardMaker',
  'photoSignJoiner',
  'resumeBuilder',
  'pvcPrintStudio',
  'imageKbStudio',
  'cscCalculators',
  'notebookSticker',
  'coverLetter',
  'farmerDirectory',
  'selfDeclaration',
  'cscAffidavit',
  'salarySlip',
  'whatsappDirect',
  'passwordGen',
  'typingTest',
  'farmerIdCard',
  'colorPicker',
};

List<ToolDef> workflowStepTools() =>
    allTools.where((t) => !_excludedWorkflowIds.contains(t.id)).toList();

ToolDef? toolById(String? id) {
  if (id == null) return null;
  for (final t in allTools) {
    if (t.id == id) return t;
  }
  return null;
}

Future<List<ToolOutput>> runWorkflow(
  PdfBackend backend,
  List<NamedBytes> files,
  List<WorkflowStep> steps,
) async {
  if (files.isEmpty) failUser('Choose at least one PDF first.');
  if (steps.isEmpty) failUser('Add at least one step.');
  var cur = files
      .map((f) => NamedBytes(stripPdfExt(f.name), f.bytes))
      .toList();

  for (final step in steps) {
    final tool = toolById(step.op);
    if (tool == null) {
      failUser(
        'A step in this workflow is no longer available. Remove it and try again.',
      );
    }
    final mergedOpts = <String, Object?>{
      ...step.opts,
      if (tool.step != null) ...tool.step!.fixed,
    };
    if (tool.input == ToolInputKind.pdfs) {
      final minReq = tool.minInputs ?? 2;
      if (cur.length < minReq) {
        failUser('Add at least $minReq PDFs to run "${tool.stepTitle}".');
      }
      final base = cur.first.name;
      final outs = await tool.run(backend, cur, mergedOpts);
      if (outs.isEmpty) failUser('No output files were produced by "${tool.stepTitle}".');
      cur = outs.map((o) => NamedBytes('$base-${o.name}', o.bytes)).toList();
      continue;
    }
    final next = <NamedBytes>[];
    for (final f in cur) {
      final outs = await tool.run(backend, [f], mergedOpts);
      for (final o in outs) {
        next.add(
          NamedBytes(
            outs.length > 1 ? '${f.name}-${o.name}' : f.name,
            o.bytes,
          ),
        );
      }
    }
    if (next.isEmpty) failUser('No output files were produced by "${tool.stepTitle}".');
    cur = next;
  }

  return cur.length == 1
      ? [ToolOutput('processed', cur.first.bytes)]
      : cur
          .map((f) => ToolOutput('${f.name}-processed', f.bytes, fullName: true))
          .toList();
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

final List<ToolDef> allTools = [
  // ── 0: Capture ──
  ToolDef(
    id: 'scan',
    section: 0,
    title: 'Scan Document',
    desc:
        'Scan pages from camera or import photos, auto-crop, apply filters and export a searchable PDF.',
    cta: 'Create PDF',
    doing: 'Building PDF',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open the scanner from the Scan button.'),
  ),
  ToolDef(
    id: 'passportPhoto',
    section: 0,
    title: 'Passport Photo Print',
    desc:
        'Crop to passport/visa sizes, edit background & lighting, add Name+DOP stamp, and build a 4×6 or A4 print sheet.',
    cta: 'Create sheet',
    doing: 'Building sheet',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Passport Photo Print from Tools.'),
  ),
  ToolDef(
    id: 'photoSignJoiner',
    section: 0,
    title: 'Photo & Sign Joiner',
    desc:
        'Join passport photo & signature for Bank, UPSC, DSSSB & UPSSSC OTR with crop, clean ink, custom border & target KB.',
    cta: 'Join Photo + Sign',
    doing: 'Joining images',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Photo & Sign Joiner from Tools.'),
  ),
  ToolDef(
    id: 'imageKbStudio',
    section: 0,
    title: 'PAN & Image KB Studio',
    desc:
        'Resize & compress images to exact px/cm/mm & target KB (NSDL/UTI PAN, SSC, IBPS, UPSC), clean signature ink, add Name+DOP & convert JPG/PNG/PDF.',
    cta: 'Resize & Compress',
    doing: 'Processing image',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open PAN & Image KB Studio from Tools.'),
  ),
  ToolDef(
    id: 'resumeBuilder',
    section: 0,
    title: 'CSC Resume & CV Builder',
    desc:
        'Create Indian job & govt biodata resumes with passport photo, qualification tables, custom sections, signature pad & A4 PDF.',
    cta: 'Build Resume PDF',
    doing: 'Building resume PDF',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Resume Builder from Tools.'),
  ),
  ToolDef(
    id: 'pvcPrintStudio',
    section: 0,
    title: 'PVC & Multi-ID Print Studio',
    desc:
        'Crop Aadhaar/PAN/Voter cards (supports locked PDFs), clean WhatsApp doc shadows, mirror for PVC tray & print up to 5 pairs on A4/4×6.',
    cta: 'Build Print Sheet',
    doing: 'Building print sheet',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open PVC & ID Print Studio from Tools.'),
  ),
  ToolDef(
    id: 'cscIdCardMaker',
    section: 0,
    title: 'CSC ID Card Maker',
    desc:
        'Create CSC VLE, staff & student ID cards with photo, signature pad, QR & Code128 barcode in CR-80 8.6×5.4 cm PNG & PDF.',
    cta: 'Create ID Card',
    doing: 'Generating ID Card',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open CSC ID Card Maker from Tools.'),
  ),

  // ── 1: Combine & split ──
  ToolDef(
    id: 'merge',
    section: 1,
    title: 'Merge PDFs',
    desc: 'Combine multiple PDFs into one document. Reorder files before merging.',
    cta: 'Merge PDFs',
    doing: 'Merging',
    input: ToolInputKind.pdfs,
    run: (b, files, _) async => [ToolOutput('merged', await b.mergePdfs(files))],
  ),
  ToolDef(
    id: 'alternate',
    section: 1,
    title: 'Alternate & Mix PDF',
    desc: 'Interleave the pages of two or more PDFs, one page from each in turn.',
    cta: 'Mix pages',
    doing: 'Interleaving pages',
    input: ToolInputKind.pdfs,
    opts: const [
      ToggleOpt('reverse', 'Reverse later files (back sides of a duplex scan)', false),
    ],
    run: (b, files, o) async => [
      ToolOutput('mixed', await b.alternatePdfs(files, o.flag('reverse'))),
    ],
  ),
  ToolDef(
    id: 'split',
    section: 1,
    title: 'Split PDF',
    desc: 'Separate a PDF into individual pages or extract custom page ranges.',
    cta: 'Split PDF',
    doing: 'Splitting',
    input: ToolInputKind.pdf,
    opts: [
      const SegOpt(
        'mode',
        'Split into',
        [('every', 'Every page'), ('ranges', 'Custom ranges')],
        'every',
      ),
      TextOpt(
        'ranges',
        'Page ranges — one file per range',
        '',
        placeholder: '1-3, 4-6, 7-',
        fieldKind: FieldKind.pageList,
        stripPattern: RegExp(r'[^0-9,\-\s]'),
        visible: (o) => o.str('mode') == 'ranges',
      ),
    ],
    run: (b, files, o) async {
      final bytes = files.first.bytes;
      final total = await b.pageCount(bytes);
      if (total <= 0) failUser('This PDF has no pages.');
      final groups = o.str('mode') == 'ranges'
          ? parseRanges(o.str('ranges'), total)
          : [for (var i = 0; i < total; i++) [i]];
      if (groups.isEmpty) failUser('No pages selected to split.');
      final names = groups
          .map((g) => g.length > 1
              ? 'pages-${g.first + 1}-${g.last + 1}'
              : 'page-${g.first + 1}')
          .toList();
      final parts = await b.splitByGroups(bytes, groups, names);
      return parts.map((p) => ToolOutput(p.name, p.bytes)).toList();
    },
  ),
  ToolDef(
    id: 'splitText',
    section: 1,
    title: 'Split PDF by Text',
    desc: 'Start a new file at every page containing a phrase you choose.',
    cta: 'Split by text',
    doing: 'Reading every page',
    input: ToolInputKind.pdf,
    opts: const [
      TextOpt(
        'phrase',
        'Start a new file at pages containing',
        '',
        placeholder: 'e.g. Invoice No.',
      ),
    ],
    run: (b, files, o) async {
      final phrase = o.str('phrase');
      final needle = _norm(phrase);
      if (needle.isEmpty) failUser('Enter the phrase to split at.');
      final bytes = files.first.bytes;
      final texts = await b.extractPageTexts(bytes);
      final groups = <List<int>>[];
      var hits = 0;
      for (var i = 0; i < texts.length; i++) {
        final hit = _norm(texts[i]).contains(needle);
        if (hit) hits++;
        if (groups.isEmpty || (hit && groups.last.isNotEmpty)) {
          groups.add(<int>[]);
        }
        groups.last.add(i);
      }
      if (hits == 0) {
        failUser(
          '"$phrase" was not found on any page. If this is a scan, run OCR first.',
        );
      }
      final names = [for (var i = 0; i < groups.length; i++) 'part-${i + 1}'];
      final parts = await b.splitByGroups(bytes, groups, names);
      return parts.map((p) => ToolOutput(p.name, p.bytes)).toList();
    },
  ),
  ToolDef(
    id: 'splitBookmarks',
    section: 1,
    title: 'Split PDF by Bookmarks',
    desc: 'Turn each chapter or bookmarked section into its own PDF file.',
    cta: 'Split by bookmarks',
    doing: 'Reading bookmarks',
    input: ToolInputKind.pdf,
    run: (b, files, _) async {
      final bytes = files.first.bytes;
      final total = await b.pageCount(bytes);
      if (total <= 0) failUser('This PDF has no pages.');
      final rawMarks = await b.extractBookmarks(bytes);
      final marks = [
        for (final m in rawMarks)
          if (m.$2 >= 0 && m.$2 < total) m,
      ];
      if (marks.isEmpty) failUser('This PDF has no bookmarks to split by.');
      final sorted = [...marks]..sort((a, b) => a.$2.compareTo(b.$2));
      if (sorted.first.$2 > 0) sorted.insert(0, ('Front matter', 0));
      final uniq = <(String, int)>[];
      for (final m in sorted) {
        if (uniq.isEmpty || uniq.last.$2 != m.$2) uniq.add(m);
      }
      final groups = <List<int>>[];
      final names = <String>[];
      for (var i = 0; i < uniq.length; i++) {
        final start = uniq[i].$2;
        final end = i + 1 < uniq.length ? uniq[i + 1].$2 : total;
        if (start >= end) continue;
        groups.add([for (var p = start; p < end; p++) p]);
        names.add(uniq[i].$1);
      }
      if (groups.isEmpty) {
        failUser('This PDF has no bookmarks pointing to valid page ranges.');
      }
      final parts = await b.splitByGroups(bytes, groups, names);
      return parts.map((p) => ToolOutput(p.name, p.bytes)).toList();
    },
  ),
  ToolDef(
    id: 'splitHalf',
    section: 1,
    title: 'Split PDF in Half',
    desc: 'Cut a PDF into two files, or slice every page down the middle for book scans.',
    cta: 'Split in half',
    doing: 'Cutting pages',
    input: ToolInputKind.pdf,
    opts: const [
      SegOpt(
        'mode',
        'How to split',
        [('file', 'Two files'), ('vertical', 'Left | Right'), ('horizontal', 'Top / Bottom')],
        'file',
      ),
    ],
    run: (b, files, o) async {
      final parts = await b.splitHalf(files.first.bytes, o.str('mode', 'file'));
      return parts.map((p) => ToolOutput(p.name, p.bytes)).toList();
    },
  ),
  ToolDef(
    id: 'splitSize',
    section: 1,
    title: 'Split PDF by Size',
    desc: 'Break a large PDF into parts that each stay under a file size limit.',
    cta: 'Split by size',
    doing: 'Measuring parts',
    input: ToolInputKind.pdf,
    opts: [
      TextOpt(
        'maxMB',
        'Max size per part (MB)',
        '5',
        placeholder: '5',
        fieldKind: FieldKind.decimal,
        stripPattern: RegExp(r'[^0-9.]'),
      ),
    ],
    run: (b, files, o) async {
      final parts = await b.splitBySize(files.first.bytes, o.str('maxMB', '5'));
      return parts.map((p) => ToolOutput(p.name, p.bytes)).toList();
    },
  ),
  ToolDef(
    id: 'zip',
    section: 1,
    title: 'PDF to ZIP',
    desc: 'Bundle multiple PDFs into a single compressed ZIP archive.',
    cta: 'Create ZIP',
    doing: 'Zipping',
    input: ToolInputKind.pdfs,
    minInputs: 1,
    noPreview: true,
    run: (_, files, __) async => [ToolOutput('bundle', zipNamedFiles(files), ext: 'zip')],
  ),
  ToolDef(
    id: 'extractPages',
    section: 1,
    title: 'Extract PDF Pages',
    desc: 'Pull specific pages or ranges (e.g. 1-3, 5, 8) into a new lossless PDF.',
    cta: 'Extract pages',
    doing: 'Extracting pages',
    input: ToolInputKind.pdf,
    opts: [
      TextOpt(
        'pages',
        'Pages to extract',
        '',
        placeholder: 'e.g. 1-3, 5',
        fieldKind: FieldKind.pageList,
        stripPattern: RegExp(r'[^0-9,\-\s]'),
      ),
    ],
    run: (b, files, o) async {
      final bytes = files.first.bytes;
      final count = await b.pageCount(bytes);
      final groups = parseRanges(o.str('pages'), count);
      final order = <PageOrder>[
        for (final g in groups)
          for (final idx in g) PageOrder(index: idx),
      ];
      return [ToolOutput('extracted', await b.organizePages(bytes, order))];
    },
  ),
  ToolDef(
    id: 'deletePages',
    section: 1,
    title: 'Delete PDF Pages',
    desc: 'Remove unwanted cover, instruction, or extra pages cleanly from a PDF.',
    cta: 'Delete pages',
    doing: 'Removing pages',
    input: ToolInputKind.pdf,
    opts: [
      TextOpt(
        'pages',
        'Pages to remove',
        '',
        placeholder: 'e.g. 2, 4-6',
        fieldKind: FieldKind.pageList,
        stripPattern: RegExp(r'[^0-9,\-\s]'),
      ),
    ],
    run: (b, files, o) async {
      final bytes = files.first.bytes;
      final count = await b.pageCount(bytes);
      final groups = parseRanges(o.str('pages'), count);
      final drop = <int>{
        for (final g in groups) ...g,
      };
      if (drop.length >= count) {
        failUser('Cannot remove all $count pages — keep at least 1 page.');
      }
      final order = <PageOrder>[
        for (var i = 0; i < count; i++)
          if (!drop.contains(i)) PageOrder(index: i),
      ];
      return [ToolOutput('trimmed', await b.organizePages(bytes, order))];
    },
  ),
  ToolDef(
    id: 'reversePdf',
    section: 1,
    title: 'Reverse Page Order',
    desc: 'Flip scan stacks so last page becomes first and first page becomes last.',
    cta: 'Reverse PDF',
    doing: 'Reordering pages',
    input: ToolInputKind.pdf,
    run: (b, files, _) async {
      final bytes = files.first.bytes;
      final count = await b.pageCount(bytes);
      if (count <= 0) failUser('This PDF has no pages.');
      final order = <PageOrder>[
        for (var i = count - 1; i >= 0; i--) PageOrder(index: i),
      ];
      return [ToolOutput('reversed', await b.organizePages(bytes, order))];
    },
  ),

  // ── 2: Arrange pages ──
  ToolDef(
    id: 'organize',
    section: 2,
    title: 'Organize Pages',
    desc: 'Rotate, delete, reorder, or rearrange PDF pages visually.',
    cta: 'Save pages',
    doing: 'Saving your page order',
    input: ToolInputKind.pdf,
    noPreview: true,
    run: (b, files, o) async {
      final raw = (o['order'] as List?) ?? const [];
      final List<PageOrder> order;
      if (raw.isEmpty) {
        final count = await b.pageCount(files.first.bytes);
        if (count <= 0) failUser('This PDF has no pages.');
        order = [for (var i = 0; i < count; i++) PageOrder(index: i)];
      } else {
        order = raw
            .map((e) => PageOrder.fromJson((e as Map).cast<String, Object?>()))
            .toList();
      }
      return [ToolOutput('organized', await b.organizePages(files.first.bytes, order))];
    },
  ),
  ToolDef(
    id: 'rotate',
    section: 2,
    title: 'Rotate PDF',
    desc: 'Rotate individual pages or the entire PDF — 90°, 180°, 270°.',
    cta: 'Rotate PDF',
    doing: 'Rotating',
    input: ToolInputKind.pdf,
    opts: [
      const SegOpt(
        'angle',
        'Rotate clockwise by',
        [('90', '90°'), ('180', '180°'), ('270', '270°')],
        '90',
      ),
      TextOpt(
        'pages',
        'Pages (leave blank for all)',
        '',
        placeholder: 'e.g. 1, 3-5',
        fieldKind: FieldKind.pageList,
        stripPattern: RegExp(r'[^0-9,\-\s]'),
      ),
    ],
    run: (b, files, o) async => [
      ToolOutput(
        'rotated',
        await b.rotatePages(files.first.bytes, o.intVal('angle', 90), o.str('pages')),
      ),
    ],
  ),
  ToolDef(
    id: 'flip',
    section: 2,
    title: 'Flip PDF',
    desc: 'Mirror every page of a PDF horizontally, vertically or both.',
    cta: 'Flip PDF',
    doing: 'Mirroring pages',
    input: ToolInputKind.pdf,
    opts: const [
      SegOpt(
        'axis',
        'Mirror',
        [('h', 'Horizontal'), ('v', 'Vertical'), ('both', 'Both')],
        'h',
      ),
    ],
    run: (b, files, o) async => [
      ToolOutput('flipped', await b.flipPages(files.first.bytes, o.str('axis', 'h'))),
    ],
  ),
  ToolDef(
    id: 'nup',
    section: 2,
    title: 'Multiple Pages Per Sheet',
    desc: 'Place 2, 4, 6, 9 or 16 PDF pages on a single sheet to save paper.',
    cta: 'Arrange on sheets',
    doing: 'Laying out sheets',
    input: ToolInputKind.pdf,
    opts: const [
      SegOpt(
        'perSheet',
        'Pages per sheet',
        [('2', '2'), ('4', '4'), ('6', '6'), ('9', '9'), ('16', '16')],
        '4',
      ),
      ToggleOpt('lines', 'Thin lines between pages', false),
    ],
    run: (b, files, o) async => [
      ToolOutput(
        'n-up',
        await b.nUpPages(files.first.bytes, o.str('perSheet', '4'), o.flag('lines')),
      ),
    ],
  ),
  ToolDef(
    id: 'crop',
    section: 2,
    title: 'Crop & Resize',
    desc: 'Trim margins automatically, pull corners in, or resize every page to A4/Letter/A5/Legal.',
    cta: 'Apply',
    doing: 'Resizing pages',
    input: ToolInputKind.pdf,
    opts: cropToolOpts,
    step: StepSpec(
      'Resize pages',
      [
        SegOpt(
          'size',
          'Page size',
          [for (final k in standardPageSizes.keys) (k, k)],
          'A4',
        ),
      ],
      const {'mode': 'resize'},
    ),
    run: (b, files, o) async {
      final rawBoxes = (o['boxes'] as Map?) ?? const {};
      final boxes = rawBoxes.map(
        (k, v) => MapEntry(
          k.toString(),
          (v as List).map((n) => (n as num).toDouble()).toList(),
        ),
      );
      return [
        ToolOutput(
          'resized',
          await b.cropOrResize(
            files.first.bytes,
            o.str('mode', 'crop'),
            o.str('size', 'A4'),
            boxes,
          ),
        ),
      ];
    },
  ),
  ToolDef(
    id: 'removeBlankPages',
    section: 2,
    title: 'Remove Blank Pages',
    desc: 'Automatically detect and drop empty white pages (and optional duplicate pages).',
    cta: 'Clean pages',
    doing: 'Scanning pages',
    input: ToolInputKind.pdf,
    opts: const [
      ToggleOpt('dedupe', 'Also remove exact duplicate pages', false),
    ],
    run: (b, files, o) async => [
      ToolOutput(
        'cleaned',
        await b.removeBlankPages(
          files.first.bytes,
          removeDuplicates: o.flag('dedupe'),
        ),
      ),
    ],
  ),
  ToolDef(
    id: 'grayscalePdf',
    section: 2,
    title: 'Grayscale Toner-Saver PDF',
    desc: 'Convert color PDF pages into crisp B&W or balanced grayscale for clean laser/inkjet printing.',
    cta: 'Convert to Grayscale',
    doing: 'Converting pages',
    input: ToolInputKind.pdf,
    opts: const [
      SegOpt(
        'mode',
        'Contrast profile',
        [('crisp', 'High-Contrast B&W'), ('soft', 'Balanced Gray')],
        'crisp',
      ),
      SegOpt(
        'dpi',
        'Render clarity',
        [('1200', 'Standard'), ('1600', 'Print HD')],
        '1600',
      ),
    ],
    run: (b, files, o) async {
      final bytes = files.first.bytes;
      final count = await b.pageCount(bytes);
      if (count <= 0) failUser('This PDF has no pages.');
      final maxW = o.intVal('dpi', 1600);
      final jpgs = <Uint8List>[];
      for (var i = 0; i < count; i++) {
        jpgs.add(await b.renderPageJpeg(bytes, i, maxWidth: maxW, quality: 90));
      }
      return [
        ToolOutput(
          'grayscale',
          await buildGrayscalePdfFromJpegs(
            jpgs,
            highContrast: o.str('mode', 'crisp') == 'crisp',
          ),
        ),
      ];
    },
  ),

  // ── 3: Fill & mark up ──
  ToolDef(
    id: 'fillSign',
    section: 3,
    title: 'Fill & Sign',
    desc: 'Type straight onto a form and drop a signature or picture anywhere on any page.',
    cta: 'Apply',
    doing: 'Writing on pages',
    input: ToolInputKind.pdf,
    run: (b, files, o) async {
      final raw = (o['items'] as List?) ?? const [];
      if (raw.isEmpty) failUser('Add some text or a signature to a page first.');
      final items = raw
          .map((e) => SignItem.fromJson((e as Map).cast<String, Object?>()))
          .toList();
      final images = (o['_resolvedImages'] as Map?)?.cast<String, Uint8List>() ??
          const <String, Uint8List>{};
      return [ToolOutput('signed', await b.fillAndSign(files.first.bytes, items, images))];
    },
  ),
  ToolDef(
    id: 'watermark',
    section: 3,
    title: 'Add Watermark',
    desc: 'Stamp diagonal text like CONFIDENTIAL or DRAFT across every page.',
    cta: 'Add watermark',
    doing: 'Stamping pages',
    input: ToolInputKind.pdf,
    opts: const [
      TextOpt('text', 'Watermark text', 'CONFIDENTIAL', placeholder: 'CONFIDENTIAL'),
      SegOpt('scale', 'Size', [('0.6', 'Small'), ('1', 'Medium'), ('1.4', 'Large')], '1'),
      SegOpt('opacity', 'Opacity', [('0.1', '10%'), ('0.2', '20%'), ('0.35', '35%')], '0.2'),
    ],
    run: (b, files, o) async => [
      ToolOutput(
        'watermarked',
        await b.watermark(
          files.first.bytes,
          o.str('text'),
          o.numVal('opacity', 0.2),
          o.numVal('scale', 1.0),
        ),
      ),
    ],
  ),
  ToolDef(
    id: 'pageNumbers',
    section: 3,
    title: 'Add Page Numbers',
    desc: 'Number every page at the bottom left, center or right.',
    cta: 'Add page numbers',
    doing: 'Numbering pages',
    input: ToolInputKind.pdf,
    opts: const [
      SegOpt(
        'position',
        'Position',
        [('left', 'Left'), ('center', 'Center'), ('right', 'Right')],
        'center',
      ),
      SegOpt(
        'format',
        'Format',
        [('n', '1, 2, 3'), ('of', 'Page 1 of N')],
        'n',
      ),
    ],
    run: (b, files, o) async => [
      ToolOutput(
        'numbered',
        await b.pageNumbers(
          files.first.bytes,
          o.str('position', 'center'),
          o.str('format', 'n'),
        ),
      ),
    ],
  ),
  ToolDef(
    id: 'redact',
    section: 3,
    title: 'Redact PDF',
    desc: 'Permanently black out private text or areas so nothing underneath can be copied or searched.',
    cta: 'Redact PDF',
    doing: 'Blacking out',
    input: ToolInputKind.pdf,
    run: (b, files, o) async {
      final raw = (o['boxes'] as Map?) ?? const {};
      if (raw.isEmpty) failUser('Drag across at least one area to black it out.');
      final boxes = <String, List<List<double>>>{};
      raw.forEach((k, v) {
        boxes[k.toString()] = (v as List)
            .map((rect) => (rect as List).map((n) => (n as num).toDouble()).toList())
            .toList();
      });
      return [ToolOutput('redacted', await b.redact(files.first.bytes, boxes))];
    },
  ),
  ToolDef(
    id: 'metadata',
    section: 3,
    title: 'Edit PDF Details',
    desc: 'View and update title, author, subject and keywords stored in the PDF.',
    cta: 'Save details',
    doing: 'Saving details',
    input: ToolInputKind.pdf,
    noPreview: true,
    run: (b, files, o) async => [
      ToolOutput(
        'details',
        await b.writeMetadata(
          files.first.bytes,
          title: o.str('title'),
          author: o.str('author'),
          subject: o.str('subject'),
          keywords: o.str('keywords'),
        ),
      ),
    ],
  ),
  ToolDef(
    id: 'qrPdf',
    section: 3,
    title: 'QR Stamp on PDF',
    desc: 'Embed a scannable QR code (link, UPI, verification ID) onto every page of a PDF.',
    cta: 'Stamp QR code',
    doing: 'Generating QR',
    input: ToolInputKind.pdf,
    opts: const [
      TextOpt('data', 'QR link or text', '', placeholder: 'https://example.com'),
      SegOpt(
        'corner',
        'Corner',
        [('br', 'Bottom Right'), ('bl', 'Bottom Left'), ('tr', 'Top Right'), ('tl', 'Top Left')],
        'br',
      ),
    ],
    run: (b, files, o) async => [
      ToolOutput(
        'qr-stamped',
        await b.stampQrOnPdf(
          files.first.bytes,
          o.str('data'),
          o.str('corner', 'br'),
        ),
      ),
    ],
  ),
  ToolDef(
    id: 'rubberStamp',
    section: 3,
    title: 'CSC Rubber Stamp',
    desc: 'Place a crisp VERIFIED BY CSC, PAID, APPROVED, or ORIGINAL SEEN official stamp on PDF pages.',
    cta: 'Apply Stamp',
    doing: 'Stamping PDF',
    input: ToolInputKind.pdf,
    opts: const [
      SegOpt(
        'stamp',
        'Stamp preset',
        [
          ('VERIFIED BY CSC', 'VERIFIED'),
          ('PAID', 'PAID'),
          ('APPROVED', 'APPROVED'),
          ('ORIGINAL SEEN', 'ORIGINAL SEEN'),
          ('ATTESTED', 'ATTESTED'),
        ],
        'VERIFIED BY CSC',
      ),
      SegOpt(
        'corner',
        'Corner',
        [('tr', 'Top Right'), ('br', 'Bottom Right'), ('tl', 'Top Left'), ('bl', 'Bottom Left')],
        'tr',
      ),
      TextOpt(
        'subnote',
        'Center / Date sub-note (optional)',
        '',
        placeholder: 'e.g. CSC-UP-441 · 11-12-2026',
      ),
      SegOpt(
        'pages',
        'Apply to',
        [('all', 'All pages'), ('first', 'First page')],
        'all',
      ),
    ],
    run: (b, files, o) async {
      final bytes = files.first.bytes;
      final count = await b.pageCount(bytes);
      if (count <= 0) failUser('This PDF has no pages.');
      final stampPng = buildRubberStampPng(
        o.str('stamp', 'VERIFIED BY CSC'),
        subnote: o.str('subnote'),
      );
      final corner = o.str('corner', 'tr');
      final (nx, ny) = switch (corner) {
        'tl' => (0.05, 0.05),
        'bl' => (0.05, 0.84),
        'br' => (0.67, 0.84),
        _ => (0.67, 0.05),
      };
      final targetPages = o.str('pages', 'all') == 'first'
          ? [0]
          : [for (var i = 0; i < count; i++) i];
      final items = [
        for (final pIdx in targetPages)
          SignItem(
            page: pIdx,
            kind: 'image',
            path: 'stamp',
            x: nx,
            y: ny,
            w: 0.28,
            h: 0.09,
            angle: -6,
            opacity: 0.9,
          ),
      ];
      return [ToolOutput('stamped', await b.fillAndSign(bytes, items, {'stamp': stampPng}))];
    },
  ),

  // ── 4: Protect & shrink ──
  ToolDef(
    id: 'compress',
    section: 4,
    title: 'Compress PDF',
    desc: 'Shrink photos and scans inside a PDF or fit it under a target MB limit.',
    cta: 'Compress PDF',
    doing: 'Recompressing',
    input: ToolInputKind.pdf,
    opts: [_squeezeOpt, _qualityOpt, _targetMbOpt],
    run: (b, files, o) async => [
      ToolOutput(
        'compressed',
        o.str('mode') == 'size'
            ? await b.compressToSize(files.first.bytes, o.str('targetMB', '2'))
            : await b.compress(files.first.bytes, o.intVal('quality', 60)),
      ),
    ],
  ),
  ToolDef(
    id: 'ocr',
    section: 4,
    title: 'OCR Scanned PDF',
    desc: 'Read text in scanned PDFs and make pages searchable and selectable offline.',
    cta: 'Make searchable',
    doing: 'Reading every page',
    input: ToolInputKind.pdf,
    run: (b, files, _) async => [ToolOutput('searchable', await b.ocrPdf(files.first.bytes))],
  ),
  ToolDef(
    id: 'unlock',
    section: 4,
    title: 'Remove Password',
    desc: 'Save an unlocked copy of a password-protected PDF with no restrictions.',
    cta: 'Remove password',
    doing: 'Unlocking',
    input: ToolInputKind.pdf,
    noPreview: true,
    run: (b, files, _) async => [ToolOutput('unlocked', await b.removePassword(files.first.bytes))],
  ),
  ToolDef(
    id: 'password',
    section: 4,
    title: 'Set Password',
    desc: 'Protect a PDF with a password before sharing or archiving it.',
    cta: 'Set password',
    doing: 'Encrypting',
    input: ToolInputKind.pdf,
    noPreview: true,
    opts: const [
      TextOpt(
        'password',
        'Password',
        '',
        placeholder: 'Type a password',
        fieldKind: FieldKind.password,
      ),
    ],
    run: (b, files, o) async {
      final pw = o.str('password');
      if (pw.isEmpty) failUser('Enter a password.');
      return [ToolOutput('protected', await b.setPassword(files.first.bytes, pw))];
    },
  ),

  // ── 5: Convert & compare ──
  ToolDef(
    id: 'imagesToPdf',
    section: 5,
    title: 'Images to PDF',
    desc: 'Convert & reorder JPG, PNG, WebP or BMP photos into a custom-sized, compressed PDF.',
    cta: 'Open Studio',
    doing: 'Building PDF',
    input: ToolInputKind.images,
    minInputs: 1,
    opts: [
      SegOpt(
        'pageSize',
        'Page size',
        [('fit', 'Fit image'), for (final k in standardPageSizes.keys) (k, k)],
        'A4',
      ),
      const SegOpt(
        'orientation',
        'Orientation',
        [('auto', 'Auto'), ('portrait', 'Portrait'), ('landscape', 'Landscape')],
        'auto',
      ),
      const ToggleOpt('margin', 'Add white page margins', true),
    ],
    run: (_, files, o) async {
      final rawMargin = o['margin'];
      final marginMode = switch (rawMargin) {
        'none' || false => ImagePdfMargin.none,
        'wide' => ImagePdfMargin.wide,
        _ => ImagePdfMargin.normal,
      };
      final orient = switch (o.str('orientation', 'auto')) {
        'portrait' => ImagePdfOrientation.portrait,
        'landscape' => ImagePdfOrientation.landscape,
        _ => ImagePdfOrientation.auto,
      };
      final q = int.tryParse(o.str('quality', '85')) ?? 85;
      return [
        ToolOutput(
          'images',
          await imagesToPdfBytes(
            files,
            pageSize: o.str('pageSize', 'A4'),
            marginMode: marginMode,
            orientation: orient,
            quality: q,
          ),
        ),
      ];
    },
  ),
  ToolDef(
    id: 'pdfToImages',
    section: 5,
    title: 'PDF to Images',
    desc: 'Export every page of a PDF as crisp PNG or JPEG images (ZIP for multi-page).',
    cta: 'Export images',
    doing: 'Rendering pages',
    input: ToolInputKind.pdf,
    noPreview: true,
    opts: const [
      SegOpt('format', 'Format', [('jpg', 'JPEG'), ('png', 'PNG')], 'jpg'),
      SegOpt('quality', 'Resolution', [('1200', 'Standard'), ('2200', 'High')], '2200'),
    ],
    run: (b, files, o) async {
      final fmt = o.str('format', 'jpg').toLowerCase() == 'png' ? 'png' : 'jpg';
      final imgs = await b.pdfToImages(
        files.first.bytes,
        fmt,
        o.str('quality', '2200'),
      );
      if (imgs.isEmpty) failUser('This PDF has no pages.');
      if (imgs.length == 1) {
        return [
          ToolOutput(
            'page-1',
            imgs.first.bytes,
            ext: fmt,
          ),
        ];
      }
      return [ToolOutput('pages', zipNamedFiles(imgs), ext: 'zip')];
    },
  ),
  ToolDef(
    id: 'pdfToText',
    section: 5,
    title: 'PDF to Text / Markdown',
    desc: 'Extract readable text from every page into a clean .txt or .md file.',
    cta: 'Extract text',
    doing: 'Reading text',
    input: ToolInputKind.pdf,
    noPreview: true,
    opts: const [
      SegOpt('format', 'Format', [('txt', 'Plain Text'), ('md', 'Markdown')], 'md'),
    ],
    run: (b, files, o) async {
      final fmt = o.str('format', 'md') == 'txt' ? 'txt' : 'md';
      final pages = await b.extractPageTexts(files.first.bytes);
      if (pages.isEmpty) failUser('This PDF has no pages.');
      if (pages.every((t) => t.trim().isEmpty)) {
        failUser('No selectable text found on these pages. Run OCR Scanned PDF first if it is scanned.');
      }
      final buf = StringBuffer();
      for (var i = 0; i < pages.length; i++) {
        if (fmt == 'md') {
          buf.writeln('## Page ${i + 1}\n');
        } else {
          buf.writeln('--- Page ${i + 1} ---');
        }
        buf.writeln(pages[i].trim());
        buf.writeln();
      }
      return [
        ToolOutput(
          'text',
          Uint8List.fromList(utf8.encode(buf.toString())),
          ext: fmt,
        ),
      ];
    },
  ),
  ToolDef(
    id: 'pdfToDocx',
    section: 5,
    title: 'PDF to Word (.docx)',
    desc: 'Convert text pages to editable Word paragraphs and scanned pages as images.',
    cta: 'Save as Word',
    doing: 'Building Word doc',
    input: ToolInputKind.pdf,
    noPreview: true,
    run: (b, files, _) async {
      final bytes = files.first.bytes;
      final texts = await b.extractPageTexts(bytes);
      if (texts.isEmpty) failUser('This PDF has no pages.');
      final sizes = await b.pageSizes(bytes);
      final docPages = <DocxPageContent>[];
      for (var i = 0; i < texts.length; i++) {
        final paras = texts[i]
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        final chars = paras.fold<int>(0, (s, p) => s + p.length);
        final (w, h) = i < sizes.length ? sizes[i] : a4Size;
        if (chars >= 50) {
          docPages.add(
            DocxPageContent(
              paragraphs: paras,
              widthPt: w.round(),
              heightPt: h.round(),
            ),
          );
        } else {
          final jpg = await b.renderPageJpeg(bytes, i, maxWidth: 1600, quality: 85);
          docPages.add(
            DocxPageContent(
              fallbackJpeg: jpg,
              widthPt: w.round(),
              heightPt: h.round(),
            ),
          );
        }
      }
      return [ToolOutput('document', buildDocxBytes(docPages), ext: 'docx')];
    },
  ),
  ToolDef(
    id: 'comparePdfs',
    section: 5,
    title: 'Compare PDFs',
    desc: 'Compare two PDFs page by page to spot added, removed, or changed text.',
    cta: 'Compare PDFs',
    doing: 'Comparing pages',
    input: ToolInputKind.pdfs,
    minInputs: 2,
    opts: const [
      SegOpt('output', 'Report format', [('pdf', 'PDF Report'), ('md', 'Markdown')], 'pdf'),
    ],
    run: (b, files, o) async {
      if (files.length < 2) failUser('Pick two PDFs to compare.');
      final pagesA = await b.extractPageTexts(files[0].bytes);
      final pagesB = await b.extractPageTexts(files[1].bytes);
      if (pagesA.isEmpty || pagesB.isEmpty) {
        failUser('Both PDFs must have at least one page to compare.');
      }
      final md = compareTextPages(files[0].name, pagesA, files[1].name, pagesB);
      if (o.str('output', 'pdf') == 'md') {
        return [ToolOutput('diff', Uint8List.fromList(utf8.encode(md)), ext: 'md')];
      }
      return [
        ToolOutput(
          'comparison',
          await buildTextPdfBytes('PDF Comparison Report', md),
        ),
      ];
    },
  ),
  ToolDef(
    id: 'qrGeneratorStudio',
    section: 5,
    title: 'QR & UPI Generator',
    desc: 'Create custom QR codes for URL, UPI payments, WiFi, vCard contacts, or text with logo, colors, PNG, SVG & PDF poster export.',
    cta: 'Open QR Studio',
    doing: 'Generating QR',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open QR & UPI Generator from Tools.'),
  ),

  // ── 6: Automate ──
  ToolDef(
    id: 'workflow',
    section: 6,
    title: 'PDF Workflow Builder',
    desc: 'Chain multiple tools in sequence — merge, watermark, number, compress, and export in one run.',
    cta: 'Run workflow',
    doing: 'Running steps',
    input: ToolInputKind.pdfs,
    minInputs: 1,
    run: (b, files, o) async {
      final raw = (o['steps'] as List?) ?? const [];
      final steps = raw
          .map((e) => WorkflowStep.fromJson((e as Map).cast<String, Object?>()))
          .toList();
      return runWorkflow(b, files, steps);
    },
  ),

  // ── 7: CSC Utilities ──
  ToolDef(
    id: 'cscCalculators',
    section: 7,
    title: 'CSC Calculators Suite',
    desc:
        'Exam Age Cutoff, GST Tax (CGST/SGST/IGST), Loan EMI & Amortization, CGPA↔%, Percentage & Working Days.',
    cta: 'Open Calculators',
    doing: 'Calculating',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open CSC Calculators Suite from Tools.'),
  ),
  ToolDef(
    id: 'notebookSticker',
    section: 7,
    title: 'Notebook Name Stickers',
    desc:
        'Design school book label stickers with student photo, emblem & A4 10-up cut sheet PDF or crisp PNG.',
    cta: 'Make Stickers',
    doing: 'Building stickers',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Notebook Name Stickers from Tools.'),
  ),
  ToolDef(
    id: 'coverLetter',
    section: 7,
    title: 'Job Cover Letter Maker',
    desc:
        'Generate 4 ATS-ready job cover letters in seconds, copy text or export a clean A4 vector PDF.',
    cta: 'Write Cover Letter',
    doing: 'Generating PDF',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Job Cover Letter Maker from Tools.'),
  ),
  ToolDef(
    id: 'farmerDirectory',
    section: 7,
    title: 'AgriStack & Farmer Portals',
    desc:
        'Official mKisan & state AgriStack Farmer Registry quick links directory with instant search & CSC ID shortcut.',
    cta: 'Open Portals',
    doing: 'Loading directory',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open AgriStack & Farmer Portals from Tools.'),
  ),
  ToolDef(
    id: 'selfDeclaration',
    section: 7,
    title: 'Self Declaration PDF',
    desc:
        'Create Income, Residence, Age/DOB, Missing Doc or Name Variation Swaghoshna Patra with Aadhaar masking & PDF.',
    cta: 'Make Declaration',
    doing: 'Generating PDF',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Self Declaration PDF from Tools.'),
  ),
  ToolDef(
    id: 'cscAffidavit',
    section: 7,
    title: 'CSC Affidavit Generator',
    desc:
        'Name change, Address, DOB, Education or Passport correction affidavits sized for ₹10/₹20/₹50/₹100 stamp paper.',
    cta: 'Make Affidavit',
    doing: 'Generating PDF',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open CSC Affidavit Generator from Tools.'),
  ),
  ToolDef(
    id: 'salarySlip',
    section: 7,
    title: 'Salary Slip Maker',
    desc:
        'Generate itemized monthly Payslips with Earnings, PF/TDS/PTax deductions, Net Salary in Indian words & A4 PDF.',
    cta: 'Build Payslip',
    doing: 'Generating PDF',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Salary Slip Maker from Tools.'),
  ),
  ToolDef(
    id: 'whatsappDirect',
    section: 7,
    title: 'WhatsApp Direct & Bulk',
    desc:
        'Chat without saving contact, send CSC Doc Ready/Due templates, generate WhatsApp QR card & bulk broadcast links.',
    cta: 'Open WhatsApp Tool',
    doing: 'Building link',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open WhatsApp Direct & Bulk from Tools.'),
  ),
  ToolDef(
    id: 'passwordGen',
    section: 7,
    title: 'Password & PIN Gen',
    desc:
        'Cryptographic strong portal passwords, pronounceable passphrases & 4/6-digit ATM/CSC PINs with entropy check.',
    cta: 'Generate Passwords',
    doing: 'Generating',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Password & PIN Gen from Tools.'),
  ),
  ToolDef(
    id: 'typingTest',
    section: 7,
    title: 'CPCT / SSC Typing Test',
    desc:
        'Offline timed typing speed test (30s/60s/120s) with live Gross WPM, Net WPM, accuracy % & CSC exam passages.',
    cta: 'Start Typing Test',
    doing: 'Testing speed',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open CPCT / SSC Typing Test from Tools.'),
  ),
  ToolDef(
    id: 'farmerIdCard',
    section: 7,
    title: 'Farmer / Kisan ID Maker',
    desc:
        'Design AgriStack & Kisan Identity cards with Farmer Photo, Land/Survey table, masked Aadhaar, QR PNG & CR-80 PDF.',
    cta: 'Build Farmer Card',
    doing: 'Generating Card',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Farmer / Kisan ID Maker from Tools.'),
  ),
  ToolDef(
    id: 'colorPicker',
    section: 7,
    title: 'Color Picker & Palette',
    desc:
        'Sample exact HEX, RGB, HSL & HSV from photos or sliders, check WCAG contrast vs white/black & extract image palettes.',
    cta: 'Open Color Picker',
    doing: 'Extracting palette',
    input: ToolInputKind.images,
    run: (_, __, ___) async => failUser('Open Color Picker & Palette from Tools.'),
  ),
];
