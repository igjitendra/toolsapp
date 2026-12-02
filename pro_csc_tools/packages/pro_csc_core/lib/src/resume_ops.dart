import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'geometry.dart';
import 'models.dart';

/// Pure-Dart CSC Resume & CV Builder models, draft persistence, and multi-page A4 vector PDF generator.

enum ResumeTemplateStyle { classicBiodata, modernBanner, minimalAts }

enum ResumeSectionKind {
  personalHeader,
  paragraph,
  qualificationTable,
  bulletList,
  personalInfoGrid,
  declaration,
  signatureBlock,
  customFields,
}

enum ResumeFontFamily { serif, sansSerif, monospace }

class ResumeField {
  final String id;
  final String label;
  final String value;
  final bool multiline;

  const ResumeField({
    required this.id,
    required this.label,
    required this.value,
    this.multiline = false,
  });

  ResumeField copyWith({
    String? label,
    String? value,
    bool? multiline,
  }) =>
      ResumeField(
        id: id,
        label: label ?? this.label,
        value: value ?? this.value,
        multiline: multiline ?? this.multiline,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'value': value,
        'multiline': multiline,
      };

  static ResumeField fromJson(Map<String, Object?> j) => ResumeField(
        id: (j['id'] as String?) ?? 'f',
        label: (j['label'] as String?) ?? '',
        value: (j['value'] as String?) ?? '',
        multiline: (j['multiline'] as bool?) ?? false,
      );
}

class ResumeSection {
  final String id;
  final String name;
  final ResumeSectionKind kind;
  final List<ResumeField> fields;

  const ResumeSection({
    required this.id,
    required this.name,
    required this.kind,
    required this.fields,
  });

  ResumeSection copyWith({
    String? name,
    ResumeSectionKind? kind,
    List<ResumeField>? fields,
  }) =>
      ResumeSection(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        fields: fields ?? this.fields,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'fields': fields.map((f) => f.toJson()).toList(),
      };

  static ResumeSection fromJson(Map<String, Object?> j) => ResumeSection(
        id: (j['id'] as String?) ?? 'sec',
        name: (j['name'] as String?) ?? 'Section',
        kind: ResumeSectionKind.values.firstWhere(
          (k) => k.name == j['kind'],
          orElse: () => ResumeSectionKind.customFields,
        ),
        fields: ((j['fields'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ResumeField.fromJson(e.cast<String, Object?>()))
            .toList(),
      );
}

class ResumeStyleConfig {
  final ResumeTemplateStyle template;
  final String titleText; // RESUME | CURRICULUM VITAE | BIODATA
  final int accentColorRgb; // 0xFFRRGGBB
  final ResumeFontFamily headingFont;
  final int headingSizePt; // 18..30
  final ResumeFontFamily bodyFont;
  final int bodySizePt; // 9..13

  const ResumeStyleConfig({
    this.template = ResumeTemplateStyle.classicBiodata,
    this.titleText = 'RESUME',
    this.accentColorRgb = 0xFFB91C1C,
    this.headingFont = ResumeFontFamily.serif,
    this.headingSizePt = 22,
    this.bodyFont = ResumeFontFamily.serif,
    this.bodySizePt = 11,
  });

  ResumeStyleConfig copyWith({
    ResumeTemplateStyle? template,
    String? titleText,
    int? accentColorRgb,
    ResumeFontFamily? headingFont,
    int? headingSizePt,
    ResumeFontFamily? bodyFont,
    int? bodySizePt,
  }) =>
      ResumeStyleConfig(
        template: template ?? this.template,
        titleText: titleText ?? this.titleText,
        accentColorRgb: accentColorRgb ?? this.accentColorRgb,
        headingFont: headingFont ?? this.headingFont,
        headingSizePt: headingSizePt ?? this.headingSizePt,
        bodyFont: bodyFont ?? this.bodyFont,
        bodySizePt: bodySizePt ?? this.bodySizePt,
      );

  Map<String, Object?> toJson() => {
        'template': template.name,
        'titleText': titleText,
        'accentColorRgb': accentColorRgb,
        'headingFont': headingFont.name,
        'headingSizePt': headingSizePt,
        'bodyFont': bodyFont.name,
        'bodySizePt': bodySizePt,
      };

  static ResumeStyleConfig fromJson(Map<String, Object?> j) => ResumeStyleConfig(
        template: ResumeTemplateStyle.values.firstWhere(
          (e) => e.name == j['template'],
          orElse: () => ResumeTemplateStyle.classicBiodata,
        ),
        titleText: (j['titleText'] as String?) ?? 'RESUME',
        accentColorRgb: (j['accentColorRgb'] as num?)?.toInt() ?? 0xFFB91C1C,
        headingFont: ResumeFontFamily.values.firstWhere(
          (e) => e.name == j['headingFont'],
          orElse: () => ResumeFontFamily.serif,
        ),
        headingSizePt: (j['headingSizePt'] as num?)?.toInt() ?? 22,
        bodyFont: ResumeFontFamily.values.firstWhere(
          (e) => e.name == j['bodyFont'],
          orElse: () => ResumeFontFamily.serif,
        ),
        bodySizePt: (j['bodySizePt'] as num?)?.toInt() ?? 11,
      );
}

class ResumeDocument {
  final String id;
  final String draftName;
  final List<ResumeSection> sections;
  final ResumeStyleConfig style;
  final Uint8List? photoBytes;
  final Uint8List? signatureBytes;
  final int updatedAt;

  const ResumeDocument({
    required this.id,
    this.draftName = 'New Resume',
    required this.sections,
    this.style = const ResumeStyleConfig(),
    this.photoBytes,
    this.signatureBytes,
    required this.updatedAt,
  });

  ResumeDocument copyWith({
    String? id,
    String? draftName,
    List<ResumeSection>? sections,
    ResumeStyleConfig? style,
    Uint8List? photoBytes,
    bool clearPhoto = false,
    Uint8List? signatureBytes,
    bool clearSignature = false,
    int? updatedAt,
  }) =>
      ResumeDocument(
        id: id ?? this.id,
        draftName: draftName ?? this.draftName,
        sections: sections ?? this.sections,
        style: style ?? this.style,
        photoBytes: clearPhoto ? null : (photoBytes ?? this.photoBytes),
        signatureBytes:
            clearSignature ? null : (signatureBytes ?? this.signatureBytes),
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'draftName': draftName,
        'sections': sections.map((s) => s.toJson()).toList(),
        'style': style.toJson(),
        'photoBase64': photoBytes != null ? base64Encode(photoBytes!) : null,
        'signatureBase64':
            signatureBytes != null ? base64Encode(signatureBytes!) : null,
        'updatedAt': updatedAt,
      };

  static ResumeDocument fromJson(Map<String, Object?> j) {
    Uint8List? tryB64(String key) {
      final raw = j[key] as String?;
      if (raw == null || raw.isEmpty) return null;
      try {
        return base64Decode(raw);
      } catch (_) {
        return null;
      }
    }

    return ResumeDocument(
      id: (j['id'] as String?) ?? 'draft_default',
      draftName: (j['draftName'] as String?) ?? 'Saved Resume',
      sections: ((j['sections'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => ResumeSection.fromJson(e.cast<String, Object?>()))
          .toList(),
      style: j['style'] is Map
          ? ResumeStyleConfig.fromJson(
              (j['style'] as Map).cast<String, Object?>(),
            )
          : const ResumeStyleConfig(),
      photoBytes: tryB64('photoBase64'),
      signatureBytes: tryB64('signatureBase64'),
      updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Pre-seeded Indian Job / Govt Biodata resume matching `procsctools.in/tools/resume-builder/`.
ResumeDocument defaultResumeDocument({String? id}) {
  final now = DateTime.now();
  final todayStr =
      '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
  return ResumeDocument(
    id: id ?? 'resume_${now.microsecondsSinceEpoch}',
    draftName: 'Indian Biodata Resume',
    updatedAt: now.millisecondsSinceEpoch,
    sections: [
      const ResumeSection(
        id: 'sec1',
        name: 'Personal Details',
        kind: ResumeSectionKind.personalHeader,
        fields: [
          ResumeField(id: 'f1', label: 'Full Name', value: 'Rajesh Kumar'),
          ResumeField(
            id: 'f2',
            label: 'Address',
            value: 'Ward 4, Main Market Road, Lucknow - 226001',
          ),
          ResumeField(id: 'f3', label: 'Contact Number', value: '+91 9876543210'),
          ResumeField(id: 'f4', label: 'Email ID', value: 'rajesh.kumar@example.com'),
        ],
      ),
      const ResumeSection(
        id: 'sec2',
        name: 'Career Objective',
        kind: ResumeSectionKind.paragraph,
        fields: [
          ResumeField(
            id: 'f5',
            label: 'Objective',
            value:
                'To secure a challenging position in a reputed organization where I can utilize my skills and contribute to organizational growth while enhancing my knowledge.',
            multiline: true,
          ),
        ],
      ),
      const ResumeSection(
        id: 'sec3',
        name: 'Academic Qualification',
        kind: ResumeSectionKind.qualificationTable,
        fields: [
          ResumeField(id: 'f6', label: '10th', value: 'CBSE | 2016 | 85% | First Division'),
          ResumeField(id: 'f7', label: '12th', value: 'CBSE | 2018 | 78% | First Division'),
          ResumeField(
            id: 'f8',
            label: 'B.Com',
            value: 'Lucknow University | 2021 | 72% | First Division',
          ),
        ],
      ),
      const ResumeSection(
        id: 'sec4',
        name: 'Professional Qualification',
        kind: ResumeSectionKind.qualificationTable,
        fields: [
          ResumeField(
            id: 'f9',
            label: 'DCA / CCC',
            value: 'NIELIT | 2020 | A Grade',
          ),
        ],
      ),
      const ResumeSection(
        id: 'sec5',
        name: 'Extra Qualification',
        kind: ResumeSectionKind.bulletList,
        fields: [
          ResumeField(
            id: 'f10',
            label: 'Skills',
            value: 'Typing Speed 40 WPM, MS Office, Tally Prime, Online Form & Portal Work',
            multiline: true,
          ),
        ],
      ),
      const ResumeSection(
        id: 'sec6',
        name: 'Work Experience',
        kind: ResumeSectionKind.paragraph,
        fields: [
          ResumeField(
            id: 'f11',
            label: 'Experience',
            value:
                'Computer Operator at Digital Seva Kendra (2022 - 2025): Handled documentation, GST billing and online govt portal applications.',
            multiline: true,
          ),
        ],
      ),
      const ResumeSection(
        id: 'sec7',
        name: 'Personal Information',
        kind: ResumeSectionKind.personalInfoGrid,
        fields: [
          ResumeField(id: 'f12', label: "Father's Name", value: 'Shri Rameshwar Prasad'),
          ResumeField(id: 'f13', label: 'Date of Birth', value: '15/08/1999'),
          ResumeField(id: 'f14', label: 'Gender', value: 'Male'),
          ResumeField(id: 'f15', label: 'Marital Status', value: 'Unmarried'),
          ResumeField(id: 'f16', label: 'Nationality', value: 'Indian'),
          ResumeField(id: 'f17', label: 'Languages Known', value: 'Hindi, English'),
        ],
      ),
      const ResumeSection(
        id: 'sec8',
        name: 'Declaration',
        kind: ResumeSectionKind.declaration,
        fields: [
          ResumeField(
            id: 'f18',
            label: 'Declaration',
            value:
                'I hereby declare that the above information is true and correct to the best of my knowledge and belief.',
            multiline: true,
          ),
        ],
      ),
      ResumeSection(
        id: 'sec9',
        name: 'Signature Details',
        kind: ResumeSectionKind.signatureBlock,
        fields: [
          const ResumeField(id: 'f19', label: 'Place', value: 'Lucknow'),
          ResumeField(id: 'f20', label: 'Date', value: todayStr),
          const ResumeField(id: 'f21', label: 'Signature', value: 'Rajesh Kumar'),
        ],
      ),
    ],
  );
}

// ── Saved Customer Resume Draft Store ────────────────────────────────────────

List<ResumeDocument> listResumeDrafts(Directory resumesDir) {
  if (!resumesDir.existsSync()) return const [];
  final out = <ResumeDocument>[];
  for (final f in resumesDir.listSync().whereType<File>()) {
    if (!f.path.toLowerCase().endsWith('.json')) continue;
    try {
      final raw =
          (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();
      out.add(ResumeDocument.fromJson(raw));
    } catch (_) {}
  }
  out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  return out;
}

void saveResumeDraft(Directory resumesDir, ResumeDocument doc) {
  if (!resumesDir.existsSync()) resumesDir.createSync(recursive: true);
  final safeId = cleanFileName(doc.id).isEmpty ? 'draft' : cleanFileName(doc.id);
  final tmp = File(p.join(resumesDir.path, '$safeId.tmp'));
  final dst = File(p.join(resumesDir.path, '$safeId.json'));
  tmp.writeAsStringSync(jsonEncode(doc.toJson()));
  if (dst.existsSync()) dst.deleteSync();
  tmp.renameSync(dst.path);
}

void deleteResumeDraft(Directory resumesDir, String id) {
  final safeId = cleanFileName(id);
  if (safeId.isEmpty) return;
  final dst = File(p.join(resumesDir.path, '$safeId.json'));
  if (dst.existsSync()) dst.deleteSync();
}

// ── Offline Multi-Page Vector A4 PDF Builder ──────────────────────────────────

(pw.Font regular, pw.Font bold) _resolvePdfFonts(ResumeFontFamily fam) => switch (fam) {
      ResumeFontFamily.serif => (pw.Font.times(), pw.Font.timesBold()),
      ResumeFontFamily.sansSerif => (pw.Font.helvetica(), pw.Font.helveticaBold()),
      ResumeFontFamily.monospace => (pw.Font.courier(), pw.Font.courierBold()),
    };

String _safePdf(String s) {
  final w = winAnsi(s).trim();
  return w;
}

/// Generates a multi-page selectable vector A4 PDF resume offline cleanly.
Future<Uint8List> buildResumePdfBytes(ResumeDocument doc) async {
  final pdfDoc = pw.Document();
  final style = doc.style;
  final (headReg, headBold) = _resolvePdfFonts(style.headingFont);
  final (bodyReg, bodyBold) = _resolvePdfFonts(style.bodyFont);
  final headSize = style.headingSizePt.clamp(16, 30).toDouble();
  final bodySize = style.bodySizePt.clamp(9, 14).toDouble();

  final accent = PdfColor.fromInt(0xFF000000 | (style.accentColorRgb & 0x00FFFFFF));
  final isMinimal = style.template == ResumeTemplateStyle.minimalAts;
  final isModern = style.template == ResumeTemplateStyle.modernBanner;

  final headStyle = pw.TextStyle(font: headBold, fontSize: headSize, color: isModern ? PdfColors.white : PdfColors.grey900);
  final bodyStyle = pw.TextStyle(font: bodyReg, fontSize: bodySize, color: PdfColors.grey900, lineSpacing: 2.2);
  final bodyBoldStyle = pw.TextStyle(font: bodyBold, fontSize: bodySize, color: PdfColors.grey900);
  final mutedStyle = pw.TextStyle(font: bodyReg, fontSize: bodySize - 0.5, color: PdfColors.grey700);

  pw.MemoryImage? photoImg;
  if (doc.photoBytes != null && doc.photoBytes!.isNotEmpty) {
    try {
      photoImg = pw.MemoryImage(doc.photoBytes!);
    } catch (_) {}
  }

  pw.MemoryImage? sigImg;
  if (doc.signatureBytes != null && doc.signatureBytes!.isNotEmpty) {
    try {
      sigImg = pw.MemoryImage(doc.signatureBytes!);
    } catch (_) {}
  }

  // Extract header info from Personal Details section
  String fullName = '';
  String address = '';
  String contact = '';
  String email = '';
  final extraHeaderFields = <ResumeField>[];
  for (final sec in doc.sections) {
    if (sec.kind != ResumeSectionKind.personalHeader) continue;
    for (final f in sec.fields) {
      final low = f.label.trim().toLowerCase();
      if (low.contains('name') && fullName.isEmpty) {
        fullName = f.value;
      } else if (low.contains('address') && address.isEmpty) {
        address = f.value;
      } else if ((low.contains('contact') || low.contains('phone') || low.contains('mobile')) && contact.isEmpty) {
        contact = f.value;
      } else if (low.contains('email') && email.isEmpty) {
        email = f.value;
      } else if (f.value.trim().isNotEmpty) {
        extraHeaderFields.add(f);
      }
    }
  }

  pw.Widget buildHeader() {
    final nameWidget = pw.Text(
      _safePdf(fullName.isEmpty ? 'Your Name' : fullName),
      style: headStyle,
    );
    final contactLines = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (address.trim().isNotEmpty)
          pw.Text(
            _safePdf('Address: $address'),
            style: isModern ? bodyStyle.copyWith(color: PdfColors.white) : bodyStyle,
          ),
        if (contact.trim().isNotEmpty)
          pw.Text(
            _safePdf('Contact: $contact'),
            style: isModern ? bodyStyle.copyWith(color: PdfColors.white) : bodyStyle,
          ),
        if (email.trim().isNotEmpty)
          pw.Text(
            _safePdf('Email: $email'),
            style: isModern ? bodyStyle.copyWith(color: PdfColors.white) : bodyStyle,
          ),
        for (final ef in extraHeaderFields)
          pw.Text(
            _safePdf('${ef.label}: ${ef.value}'),
            style: isModern ? bodyStyle.copyWith(color: PdfColors.white) : bodyStyle,
          ),
      ],
    );

    final photoBox = photoImg == null
        ? null
        : pw.Container(
            width: 72,
            height: 86,
            padding: const pw.EdgeInsets.all(2),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(
                color: isModern ? PdfColors.white : accent,
                width: 1,
              ),
              borderRadius: pw.BorderRadius.circular(3),
            ),
            child: pw.Image(photoImg, fit: pw.BoxFit.cover),
          );

    if (isModern) {
      return pw.Container(
        padding: const pw.EdgeInsets.all(14),
        margin: const pw.EdgeInsets.only(bottom: 10),
        decoration: pw.BoxDecoration(
          color: accent,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (style.titleText.trim().isNotEmpty)
                    pw.Text(
                      _safePdf(style.titleText.toUpperCase()),
                      style: pw.TextStyle(
                        font: bodyBold,
                        fontSize: 8.5,
                        letterSpacing: 1.5,
                        color: PdfColors.white,
                      ),
                    ),
                  pw.SizedBox(height: 2),
                  nameWidget,
                  pw.SizedBox(height: 5),
                  contactLines,
                ],
              ),
            ),
            if (photoBox != null) ...[
              pw.SizedBox(width: 12),
              photoBox,
            ],
          ],
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        if (style.titleText.trim().isNotEmpty)
          pw.Center(
            child: pw.Text(
              _safePdf(style.titleText.toUpperCase()),
              style: pw.TextStyle(
                font: headBold,
                fontSize: math.max(14.0, headSize - 4),
                letterSpacing: 1.8,
                color: isMinimal ? PdfColors.black : accent,
              ),
            ),
          ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 10),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(
                color: isMinimal ? PdfColors.grey800 : accent,
                width: 1.6,
              ),
            ),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _safePdf(fullName.isEmpty ? 'Your Name' : fullName),
                      style: pw.TextStyle(
                        font: headBold,
                        fontSize: headSize,
                        color: PdfColors.black,
                      ),
                    ),
                    pw.SizedBox(height: 5),
                    contactLines,
                  ],
                ),
              ),
              if (photoBox != null) ...[
                pw.SizedBox(width: 12),
                photoBox,
              ],
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget buildSectionHeading(String title) {
    if (isMinimal) {
      return pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 5),
        padding: const pw.EdgeInsets.only(bottom: 2),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: PdfColors.grey700, width: 0.9),
          ),
        ),
        child: pw.Text(
          _safePdf(title.toUpperCase()),
          style: pw.TextStyle(
            font: headBold,
            fontSize: bodySize + 0.5,
            letterSpacing: 0.6,
            color: PdfColors.black,
          ),
        ),
      );
    }

    return pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 10, bottom: 6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: pw.BoxDecoration(
        color: accent,
        borderRadius: pw.BorderRadius.circular(2),
      ),
      child: pw.Text(
        _safePdf(title.toUpperCase()),
        style: pw.TextStyle(
          font: headBold,
          fontSize: bodySize,
          letterSpacing: 0.6,
          color: PdfColors.white,
        ),
      ),
    );
  }

  final flowWidgets = <pw.Widget>[buildHeader()];

  for (final sec in doc.sections) {
    if (sec.kind == ResumeSectionKind.personalHeader) continue;
    if (sec.fields.isEmpty) continue;

    flowWidgets.add(buildSectionHeading(sec.name));

    switch (sec.kind) {
      case ResumeSectionKind.personalHeader:
        break;
      case ResumeSectionKind.paragraph:
      case ResumeSectionKind.declaration:
        for (final f in sec.fields) {
          if (f.value.trim().isEmpty) continue;
          final lines = f.value.split('\n').where((l) => l.trim().isNotEmpty);
          for (final l in lines) {
            flowWidgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Text(_safePdf(l), style: bodyStyle),
              ),
            );
          }
        }
      case ResumeSectionKind.qualificationTable:
        final rows = <pw.TableRow>[
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: pw.Text('Qualification / Course', style: bodyBoldStyle),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: pw.Text('Board / University / Year / Result', style: bodyBoldStyle),
              ),
            ],
          ),
          for (final f in sec.fields)
            pw.TableRow(
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: pw.Text(_safePdf(f.label), style: bodyBoldStyle),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: pw.Text(_safePdf(f.value), style: bodyStyle),
                ),
              ],
            ),
        ];
        flowWidgets.add(
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.6),
            columnWidths: const {
              0: pw.FlexColumnWidth(2),
              1: pw.FlexColumnWidth(5),
            },
            children: rows,
          ),
        );
      case ResumeSectionKind.bulletList:
        for (final f in sec.fields) {
          final tokens = f.value
              .split(RegExp(r'[,;\n]+'))
              .map((t) => t.trim())
              .where((t) => t.isNotEmpty);
          for (final item in tokens) {
            flowWidgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('- ', style: bodyBoldStyle),
                    pw.Expanded(child: pw.Text(_safePdf(item), style: bodyStyle)),
                  ],
                ),
              ),
            );
          }
        }
      case ResumeSectionKind.personalInfoGrid:
        final half = (sec.fields.length / 2).ceil();
        final leftCol = sec.fields.take(half).toList();
        final rightCol = sec.fields.skip(half).toList();
        pw.Widget colWidget(List<ResumeField> list) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final f in list)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          pw.TextSpan(
                            text: _safePdf('${f.label}: '),
                            style: bodyBoldStyle,
                          ),
                          pw.TextSpan(
                            text: _safePdf(f.value),
                            style: bodyStyle,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
        flowWidgets.add(
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: colWidget(leftCol)),
              pw.SizedBox(width: 16),
              pw.Expanded(child: colWidget(rightCol)),
            ],
          ),
        );
      case ResumeSectionKind.signatureBlock:
        var place = '';
        var date = '';
        var signName = '';
        for (final f in sec.fields) {
          final low = f.label.toLowerCase();
          if (low.contains('place')) {
            place = f.value;
          } else if (low.contains('date')) {
            date = f.value;
          } else if (low.contains('sign')) {
            signName = f.value;
          }
        }
        flowWidgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(_safePdf('Place: $place'), style: bodyStyle),
                    pw.SizedBox(height: 3),
                    pw.Text(_safePdf('Date: $date'), style: bodyStyle),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (sigImg != null)
                      pw.Container(
                        width: 110,
                        height: 36,
                        margin: const pw.EdgeInsets.only(bottom: 2),
                        child: pw.Image(sigImg, fit: pw.BoxFit.contain),
                      ),
                    pw.Text(
                      _safePdf(
                        signName.trim().isEmpty ? '(Signature)' : '($signName)',
                      ),
                      style: bodyBoldStyle,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      case ResumeSectionKind.customFields:
        for (final f in sec.fields) {
          flowWidgets.add(
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.RichText(
                text: pw.TextSpan(
                  children: [
                    if (f.label.trim().isNotEmpty)
                      pw.TextSpan(
                        text: _safePdf('${f.label}: '),
                        style: bodyBoldStyle,
                      ),
                    pw.TextSpan(text: _safePdf(f.value), style: bodyStyle),
                  ],
                ),
              ),
            ),
          );
        }
    }
  }

  flowWidgets.add(pw.SizedBox(height: 12));
  flowWidgets.add(
    pw.Center(
      child: pw.Text(
        'Prepared with ProCscTools',
        style: mutedStyle.copyWith(fontSize: 7.5),
      ),
    ),
  );

  pdfDoc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 26),
      build: (_) => flowWidgets,
    ),
  );

  return Uint8List.fromList(await pdfDoc.save());
}
