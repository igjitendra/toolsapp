import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'geometry.dart';
import 'models.dart';

/// Pure-Dart CSC Utility Makers engine:
/// 1. Notebook Name Sticker PNG & A4 10-up Print Sheet PDF
/// 2. Job Cover Letter Composer (4 ATS Styles) & A4 Vector PDF
/// 3. CSC Farmer Registration (AgriStack & mKisan) Portal Directory

// ─────────────────────────────────────────────────────────────────────────────
// 1. NOTEBOOK NAME STICKER STUDIO
// ─────────────────────────────────────────────────────────────────────────────

enum StickerThemeStyle {
  crimsonClassic,
  royalBlue,
  emeraldStudy,
  midnightGold,
  cleanPrint,
}

enum StickerEmblem { none, star, crown, shield, book }

class StickerPaletteColors {
  final int primaryRgb;
  final int softRgb;
  final int borderRgb;
  final String label;

  const StickerPaletteColors({
    required this.primaryRgb,
    required this.softRgb,
    required this.borderRgb,
    required this.label,
  });
}

StickerPaletteColors stickerPaletteOf(StickerThemeStyle style) => switch (style) {
      StickerThemeStyle.crimsonClassic => const StickerPaletteColors(
          primaryRgb: 0xB91C1C,
          softRgb: 0xFEF2F2,
          borderRgb: 0x991B1B,
          label: 'Crimson Red',
        ),
      StickerThemeStyle.royalBlue => const StickerPaletteColors(
          primaryRgb: 0x1D4ED8,
          softRgb: 0xEFF6FF,
          borderRgb: 0x1E40AF,
          label: 'Royal Blue',
        ),
      StickerThemeStyle.emeraldStudy => const StickerPaletteColors(
          primaryRgb: 0x047857,
          softRgb: 0xECFDF5,
          borderRgb: 0x065F46,
          label: 'Emerald',
        ),
      StickerThemeStyle.midnightGold => const StickerPaletteColors(
          primaryRgb: 0x1E293B,
          softRgb: 0xF8FAFC,
          borderRgb: 0xB45309,
          label: 'Midnight',
        ),
      StickerThemeStyle.cleanPrint => const StickerPaletteColors(
          primaryRgb: 0x334155,
          softRgb: 0xFFFFFF,
          borderRgb: 0xCBD5E1,
          label: 'Minimal B&W',
        ),
    };

class NotebookStickerData {
  final String studentName;
  final String schoolName;
  final String className;
  final String section;
  final String rollNo;
  final String subject;
  final String sessionYear;
  final bool hinglishLabels;
  final StickerThemeStyle theme;
  final StickerEmblem emblem;
  final int qty; // 1 .. 10 on A4
  final bool showCutGuides;
  final Uint8List? studentPhotoBytes;

  const NotebookStickerData({
    this.studentName = 'Aarav Sharma',
    this.schoolName = 'SARVODAYA PUBLIC SCHOOL',
    this.className = '8th',
    this.section = 'A',
    this.rollNo = '14',
    this.subject = 'Mathematics',
    this.sessionYear = '2026–27',
    this.hinglishLabels = false,
    this.theme = StickerThemeStyle.crimsonClassic,
    this.emblem = StickerEmblem.star,
    this.qty = 10,
    this.showCutGuides = true,
    this.studentPhotoBytes,
  });

  NotebookStickerData copyWith({
    String? studentName,
    String? schoolName,
    String? className,
    String? section,
    String? rollNo,
    String? subject,
    String? sessionYear,
    bool? hinglishLabels,
    StickerThemeStyle? theme,
    StickerEmblem? emblem,
    int? qty,
    bool? showCutGuides,
    Uint8List? studentPhotoBytes,
    bool clearPhoto = false,
  }) =>
      NotebookStickerData(
        studentName: studentName ?? this.studentName,
        schoolName: schoolName ?? this.schoolName,
        className: className ?? this.className,
        section: section ?? this.section,
        rollNo: rollNo ?? this.rollNo,
        subject: subject ?? this.subject,
        sessionYear: sessionYear ?? this.sessionYear,
        hinglishLabels: hinglishLabels ?? this.hinglishLabels,
        theme: theme ?? this.theme,
        emblem: emblem ?? this.emblem,
        qty: qty ?? this.qty,
        showCutGuides: showCutGuides ?? this.showCutGuides,
        studentPhotoBytes: clearPhoto ? null : (studentPhotoBytes ?? this.studentPhotoBytes),
      );
}

img.ColorRgb8 _rgb8(int hex) =>
    img.ColorRgb8((hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF);

PdfColor _pdfRgb(int hex) => PdfColor.fromInt(0xFF000000 | hex);

(String cls, String sec, String roll, String sub) _stickerFieldLabels(bool hinglish) =>
    hinglish
        ? ('Kaksha / Class:', 'Varg / Sec:', 'Roll No:', 'Vishay / Subject:')
        : ('Class:', 'Sec:', 'Roll:', 'Subject:');

void _drawEmblemOnImage(img.Image canvas, StickerEmblem emblem, int cx, int cy, int r, img.ColorRgb8 color) {
  if (emblem == StickerEmblem.none) return;
  switch (emblem) {
    case StickerEmblem.none:
      return;
    case StickerEmblem.star:
      for (var i = 0; i < 5; i++) {
        final a1 = (i * 72 - 90) * math.pi / 180.0;
        final a2 = ((i * 72 + 144) - 90) * math.pi / 180.0;
        img.drawLine(
          canvas,
          x1: cx + (math.cos(a1) * r).round(),
          y1: cy + (math.sin(a1) * r).round(),
          x2: cx + (math.cos(a2) * r).round(),
          y2: cy + (math.sin(a2) * r).round(),
          color: color,
          thickness: 3,
        );
      }
    case StickerEmblem.crown:
      img.drawLine(canvas, x1: cx - r, y1: cy + r ~/ 2, x2: cx + r, y2: cy + r ~/ 2, color: color, thickness: 4);
      img.drawLine(canvas, x1: cx - r, y1: cy + r ~/ 2, x2: cx - r, y2: cy - r ~/ 2, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx - r, y1: cy - r ~/ 2, x2: cx - r ~/ 3, y2: cy, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx - r ~/ 3, y1: cy, x2: cx, y2: cy - r, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx, y1: cy - r, x2: cx + r ~/ 3, y2: cy, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx + r ~/ 3, y1: cy, x2: cx + r, y2: cy - r ~/ 2, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx + r, y1: cy - r ~/ 2, x2: cx + r, y2: cy + r ~/ 2, color: color, thickness: 3);
    case StickerEmblem.shield:
      img.drawRect(canvas, x1: cx - r, y1: cy - r, x2: cx + r, y2: cy + r ~/ 3, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx - r, y1: cy + r ~/ 3, x2: cx, y2: cy + r, color: color, thickness: 3);
      img.drawLine(canvas, x1: cx + r, y1: cy + r ~/ 3, x2: cx, y2: cy + r, color: color, thickness: 3);
    case StickerEmblem.book:
      img.drawRect(canvas, x1: cx - r, y1: cy - r * 2 ~/ 3, x2: cx, y2: cy + r * 2 ~/ 3, color: color, thickness: 3);
      img.drawRect(canvas, x1: cx, y1: cy - r * 2 ~/ 3, x2: cx + r, y2: cy + r * 2 ~/ 3, color: color, thickness: 3);
  }
}

/// Renders a crisp single `960 × 540` px notebook name sticker PNG offline.
Uint8List buildNotebookStickerPng(NotebookStickerData data) {
  final name = winAnsi(data.studentName.trim());
  if (name.isEmpty) {
    failUser('Enter Student Name to generate a notebook sticker.');
  }
  final pal = stickerPaletteOf(data.theme);
  final primary = _rgb8(pal.primaryRgb);
  final soft = _rgb8(pal.softRgb);
  final border = _rgb8(pal.borderRgb);
  final ink = img.ColorRgb8(15, 23, 42);
  final sub = img.ColorRgb8(71, 85, 105);

  const w = 960;
  const h = 540;
  final canvas = img.Image(width: w, height: h, numChannels: 3);
  img.fill(canvas, color: soft);

  // Outer card frame + inner accent rule
  img.drawRect(canvas, x1: 12, y1: 12, x2: w - 13, y2: h - 13, color: border, thickness: 6);
  img.drawRect(canvas, x1: 24, y1: 24, x2: w - 25, y2: h - 25, color: primary, thickness: 2);

  // Header band
  img.fillRect(canvas, x1: 26, y1: 26, x2: w - 27, y2: 112, color: primary);
  final school = winAnsi(
    data.schoolName.trim().isEmpty ? 'PRO CSC PUBLIC SCHOOL' : data.schoolName.trim().toUpperCase(),
  );
  img.drawString(
    canvas,
    school.length > 34 ? school.substring(0, 34) : school,
    font: img.arial24,
    x: 48,
    y: 54,
    color: img.ColorRgb8(255, 255, 255),
  );
  final yearTxt = winAnsi(data.sessionYear.trim());
  if (yearTxt.isNotEmpty) {
    img.drawString(
      canvas,
      yearTxt,
      font: img.arial24,
      x: w - 165,
      y: 54,
      color: img.ColorRgb8(255, 255, 255),
    );
  }

  // Optional student photo on left
  var contentLeft = 52;
  if (data.studentPhotoBytes != null && data.studentPhotoBytes!.isNotEmpty) {
    final decoded = img.decodeImage(data.studentPhotoBytes!);
    if (decoded != null && decoded.width > 0 && decoded.height > 0) {
      final baked = img.bakeOrientation(decoded);
      const boxS = 200;
      final side = math.min(baked.width, baked.height);
      final cx = (baked.width - side) ~/ 2;
      final cy = (baked.height - side) ~/ 2;
      final sq = img.copyCrop(baked, x: cx, y: cy, width: side, height: side);
      final resized = img.copyResize(sq, width: boxS, height: boxS, interpolation: img.Interpolation.cubic);
      img.fillRect(canvas, x1: 44, y1: 146, x2: 256, y2: 358, color: img.ColorRgb8(255, 255, 255));
      img.drawRect(canvas, x1: 44, y1: 146, x2: 256, y2: 358, color: primary, thickness: 4);
      img.compositeImage(canvas, resized, dstX: 50, dstY: 152);
      contentLeft = 288;
    }
  }

  // Student name highlight
  img.drawString(canvas, 'NAME', font: img.arial14, x: contentLeft, y: 146, color: primary);
  img.drawString(canvas, name, font: img.arial48, x: contentLeft, y: 168, color: ink);
  img.drawLine(
    canvas,
    x1: contentLeft,
    y1: 228,
    x2: w - 130,
    y2: 228,
    color: border,
    thickness: 2,
  );

  final (lblCls, lblSec, lblRoll, lblSub) = _stickerFieldLabels(data.hinglishLabels);
  img.drawString(canvas, '$lblCls ${winAnsi(data.className)}', font: img.arial24, x: contentLeft, y: 258, color: ink);
  img.drawString(canvas, '$lblSec ${winAnsi(data.section)}', font: img.arial24, x: contentLeft + 270, y: 258, color: ink);
  img.drawString(canvas, '$lblRoll ${winAnsi(data.rollNo)}', font: img.arial24, x: contentLeft, y: 314, color: ink);
  img.drawString(canvas, '$lblSub ${winAnsi(data.subject)}', font: img.arial24, x: contentLeft, y: 370, color: sub);

  // Decorative emblem badge on bottom-right
  _drawEmblemOnImage(canvas, data.emblem, w - 82, h - 82, 34, primary);

  // Clean footer strip
  img.fillRect(canvas, x1: 26, y1: h - 54, x2: w - 27, y2: h - 27, color: img.ColorRgb8(255, 255, 255));
  img.drawString(canvas, 'NOTEBOOK LABEL · PRO CSC TOOLS', font: img.arial14, x: 48, y: h - 46, color: sub);

  return Uint8List.fromList(img.encodePng(canvas));
}

/// Builds an A4 printable PDF (`2 × 5` grid = up to 10 stickers) cleanly offline.
Future<Uint8List> buildNotebookStickerSheetPdf(NotebookStickerData data) async {
  final name = winAnsi(data.studentName.trim());
  if (name.isEmpty) {
    failUser('Enter Student Name to generate the A4 sticker sheet.');
  }

  final qty = data.qty.clamp(1, 10).toInt();
  final pal = stickerPaletteOf(data.theme);
  final primary = _pdfRgb(pal.primaryRgb);
  final soft = _pdfRgb(pal.softRgb);
  final border = _pdfRgb(pal.borderRgb);
  final (lblCls, lblSec, lblRoll, lblSub) = _stickerFieldLabels(data.hinglishLabels);

  pw.MemoryImage? photoMem;
  if (data.studentPhotoBytes != null && data.studentPhotoBytes!.isNotEmpty) {
    final decoded = img.decodeImage(data.studentPhotoBytes!);
    if (decoded != null) {
      final baked = img.bakeOrientation(decoded);
      final side = math.min(baked.width, baked.height);
      final sq = img.copyCrop(
        baked,
        x: (baked.width - side) ~/ 2,
        y: (baked.height - side) ~/ 2,
        width: side,
        height: side,
      );
      photoMem = pw.MemoryImage(Uint8List.fromList(img.encodeJpg(sq, quality: 92)));
    }
  }

  final school = winAnsi(
    data.schoolName.trim().isEmpty ? 'PRO CSC PUBLIC SCHOOL' : data.schoolName.trim().toUpperCase(),
  );
  final yearTxt = winAnsi(data.sessionYear.trim());
  final fontBold = pw.Font.helveticaBold();
  final fontReg = pw.Font.helvetica();

  pw.Widget buildCard() {
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: soft,
        border: pw.Border.all(color: border, width: 1.4),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: pw.BoxDecoration(
              color: primary,
              borderRadius: const pw.BorderRadius.only(
                topLeft: pw.Radius.circular(5),
                topRight: pw.Radius.circular(5),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    school,
                    maxLines: 1,
                    style: pw.TextStyle(font: fontBold, fontSize: 8.5, color: PdfColors.white),
                  ),
                ),
                if (yearTxt.isNotEmpty)
                  pw.Text(
                    yearTxt,
                    style: pw.TextStyle(font: fontReg, fontSize: 7.5, color: PdfColors.white),
                  ),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (photoMem != null) ...[
                    pw.Container(
                      width: 48,
                      height: 54,
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: primary, width: 1.1),
                        borderRadius: pw.BorderRadius.circular(4),
                        color: PdfColors.white,
                      ),
                      child: pw.Image(photoMem, fit: pw.BoxFit.cover),
                    ),
                    pw.SizedBox(width: 8),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        pw.Text(
                          name,
                          maxLines: 1,
                          style: pw.TextStyle(
                            font: fontBold,
                            fontSize: 13.5,
                            color: PdfColor.fromInt(0xFF0F172A),
                          ),
                        ),
                        pw.Container(
                          margin: const pw.EdgeInsets.symmetric(vertical: 3),
                          height: 0.8,
                          color: border,
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(
                              child: pw.Text(
                                '$lblCls ${winAnsi(data.className)}',
                                style: pw.TextStyle(font: fontReg, fontSize: 8.5, color: PdfColor.fromInt(0xFF1E293B)),
                              ),
                            ),
                            pw.Text(
                              '$lblSec ${winAnsi(data.section)}',
                              style: pw.TextStyle(font: fontReg, fontSize: 8.5, color: PdfColor.fromInt(0xFF1E293B)),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          '$lblRoll ${winAnsi(data.rollNo)}',
                          style: pw.TextStyle(font: fontReg, fontSize: 8.5, color: PdfColor.fromInt(0xFF1E293B)),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          '$lblSub ${winAnsi(data.subject)}',
                          maxLines: 1,
                          style: pw.TextStyle(font: fontBold, fontSize: 8.5, color: primary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  final doc = pw.Document(compress: true);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (_) {
        final rows = <pw.Widget>[];
        for (var r = 0; r < 5; r++) {
          final leftIdx = r * 2;
          final rightIdx = leftIdx + 1;
          if (leftIdx >= qty) break;
          rows.add(
            pw.Expanded(
              child: pw.Row(
                children: [
                  pw.Expanded(child: buildCard()),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: rightIdx < qty
                        ? buildCard()
                        : pw.Container(
                            decoration: data.showCutGuides
                                ? pw.BoxDecoration(
                                    border: pw.Border.all(
                                      color: PdfColor.fromInt(0xFFE2E8F0),
                                      width: 0.6,
                                      style: pw.BorderStyle.dashed,
                                    ),
                                  )
                                : null,
                          ),
                  ),
                ],
              ),
            ),
          );
          if (r < 4 && (r + 1) * 2 < qty) {
            rows.add(pw.SizedBox(height: 10));
          }
        }
        return pw.Column(children: rows);
      },
    ),
  );
  return Uint8List.fromList(await doc.save());
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. JOB COVER LETTER GENERATOR & A4 PDF
// ─────────────────────────────────────────────────────────────────────────────

enum CoverLetterStyle { professional, modernAccent, executiveClassic, minimalClean }

class CoverLetterData {
  final String fullName;
  final String email;
  final String phone;
  final String location;
  final String linkedinOrPortfolio;
  final String jobTitle;
  final String companyName;
  final String hiringManager;
  final String experienceYears;
  final String currentRole;
  final String skills;
  final String achievement;
  final String additionalInfo;
  final String dateLabel;
  final CoverLetterStyle style;

  const CoverLetterData({
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.location = '',
    this.linkedinOrPortfolio = '',
    this.jobTitle = '',
    this.companyName = '',
    this.hiringManager = 'Hiring Manager',
    this.experienceYears = '2',
    this.currentRole = '',
    this.skills = '',
    this.achievement = '',
    this.additionalInfo = '',
    this.dateLabel = '',
    this.style = CoverLetterStyle.professional,
  });

  CoverLetterData copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? location,
    String? linkedinOrPortfolio,
    String? jobTitle,
    String? companyName,
    String? hiringManager,
    String? experienceYears,
    String? currentRole,
    String? skills,
    String? achievement,
    String? additionalInfo,
    String? dateLabel,
    CoverLetterStyle? style,
  }) =>
      CoverLetterData(
        fullName: fullName ?? this.fullName,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        location: location ?? this.location,
        linkedinOrPortfolio: linkedinOrPortfolio ?? this.linkedinOrPortfolio,
        jobTitle: jobTitle ?? this.jobTitle,
        companyName: companyName ?? this.companyName,
        hiringManager: hiringManager ?? this.hiringManager,
        experienceYears: experienceYears ?? this.experienceYears,
        currentRole: currentRole ?? this.currentRole,
        skills: skills ?? this.skills,
        achievement: achievement ?? this.achievement,
        additionalInfo: additionalInfo ?? this.additionalInfo,
        dateLabel: dateLabel ?? this.dateLabel,
        style: style ?? this.style,
      );
}

class GeneratedCoverLetter {
  final String salutation;
  final List<String> paragraphs;
  final String closing;
  final String fullPlainText;
  final int wordCount;

  const GeneratedCoverLetter({
    required this.salutation,
    required this.paragraphs,
    required this.closing,
    required this.fullPlainText,
    required this.wordCount,
  });
}

GeneratedCoverLetter composeCoverLetter(CoverLetterData data) {
  final name = data.fullName.trim();
  final role = data.jobTitle.trim();
  final company = data.companyName.trim();
  if (name.isEmpty || role.isEmpty || company.isEmpty) {
    failUser('Full Name, Job Title, and Company Name are required.');
  }

  final manager = data.hiringManager.trim().isEmpty ? 'Hiring Manager' : data.hiringManager.trim();
  final exp = data.experienceYears.trim().isEmpty ? '1+' : data.experienceYears.trim();
  final curRole = data.currentRole.trim();
  final skillsList = data.skills
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final skillsText = skillsList.isEmpty ? 'communication, operations, and problem-solving' : skillsList.join(', ');
  final ach = data.achievement.trim();
  final extra = data.additionalInfo.trim();

  final salutation = 'Dear $manager,';

  final String intro;
  switch (data.style) {
    case CoverLetterStyle.professional:
      intro = curRole.isNotEmpty
          ? 'I am writing to express my strong interest in the $role position at $company. Currently working as $curRole with $exp years of hands-on experience, I am confident in my ability to deliver immediate value to your team.'
          : 'I am writing to express my strong interest in the $role position at $company. With $exp years of practical experience, I look forward to contributing reliably to your team goals.';
    case CoverLetterStyle.modernAccent:
      intro =
          'Your search for a dedicated $role at $company strongly aligns with my $exp years of experience${curRole.isNotEmpty ? ' as $curRole' : ''}. I thrive on turning daily challenges into measurable outcomes.';
    case CoverLetterStyle.executiveClassic:
      intro =
          'Please accept this application for the $role opening at $company. Backed by $exp years of leadership and execution${curRole.isNotEmpty ? ' in my capacity as $curRole' : ''}, I bring disciplined focus and accountability.';
    case CoverLetterStyle.minimalClean:
      intro =
          'I am excited to apply for $role at $company. Over the past $exp years${curRole.isNotEmpty ? ' as $curRole' : ''}, I have built deep expertise in $skillsText.';
  }

  final body = 'Throughout my career, I have developed strong proficiency in $skillsText. '
      '${ach.isNotEmpty ? 'A highlight of my recent work was achieving $ach, which reinforced my focus on quality and speed. ' : ''}'
      'I admire $company\'s reputation for excellence and would welcome the opportunity to support upcoming initiatives.';

  final closingPara = extra.isNotEmpty
      ? '$extra Thank you for considering my application. I welcome a discussion at your convenience regarding how I can contribute to $company.'
      : 'Thank you for reviewing my application. I look forward to speaking with you soon about how my background fits $company\'s goals.';

  final closing = 'Sincerely,\n$name';
  final paras = [intro, body, closingPara];
  final fullText = [
    name,
    [data.location.trim(), data.phone.trim(), data.email.trim()].where((e) => e.isNotEmpty).join(' | '),
    if (data.dateLabel.trim().isNotEmpty) data.dateLabel.trim(),
    salutation,
    ...paras,
    closing,
  ].where((s) => s.trim().isNotEmpty).join('\n\n');

  final words = fullText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  return GeneratedCoverLetter(
    salutation: salutation,
    paragraphs: paras,
    closing: closing,
    fullPlainText: fullText,
    wordCount: words,
  );
}

/// Generates a formatted A4 PDF of the cover letter strictly offline.
Future<Uint8List> buildCoverLetterPdfBytes(CoverLetterData data) async {
  final letter = composeCoverLetter(data);
  final fontBold = pw.Font.helveticaBold();
  final fontReg = pw.Font.helvetica();
  final accent = switch (data.style) {
    CoverLetterStyle.professional => PdfColor.fromInt(0xFF1E3A8A),
    CoverLetterStyle.modernAccent => PdfColor.fromInt(0xFFB91C1C),
    CoverLetterStyle.executiveClassic => PdfColor.fromInt(0xFF1F2937),
    CoverLetterStyle.minimalClean => PdfColor.fromInt(0xFF0F172A),
  };

  final contactParts = [
    data.location.trim(),
    data.phone.trim(),
    data.email.trim(),
    data.linkedinOrPortfolio.trim(),
  ].where((s) => s.isNotEmpty).map(winAnsi).toList();

  final doc = pw.Document(compress: true);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(48, 48, 48, 48),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 12),
            decoration: pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: accent, width: 2.0)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  winAnsi(data.fullName.trim().toUpperCase()),
                  style: pw.TextStyle(font: fontBold, fontSize: 20, color: accent),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  winAnsi('Application for ${data.jobTitle.trim()} — ${data.companyName.trim()}'),
                  style: pw.TextStyle(font: fontBold, fontSize: 11, color: PdfColor.fromInt(0xFF334155)),
                ),
                if (contactParts.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    contactParts.join('  •  '),
                    style: pw.TextStyle(font: fontReg, fontSize: 9.5, color: PdfColor.fromInt(0xFF475569)),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 22),
          if (data.dateLabel.trim().isNotEmpty) ...[
            pw.Text(
              winAnsi(data.dateLabel.trim()),
              style: pw.TextStyle(font: fontReg, fontSize: 10.5, color: PdfColor.fromInt(0xFF475569)),
            ),
            pw.SizedBox(height: 14),
          ],
          pw.Text(
            winAnsi(letter.salutation),
            style: pw.TextStyle(font: fontBold, fontSize: 11.5, color: PdfColor.fromInt(0xFF0F172A)),
          ),
          pw.SizedBox(height: 14),
          for (final para in letter.paragraphs) ...[
            pw.Text(
              winAnsi(para),
              style: pw.TextStyle(
                font: fontReg,
                fontSize: 11,
                lineSpacing: 4.5,
                color: PdfColor.fromInt(0xFF1E293B),
              ),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 12),
          ],
          pw.SizedBox(height: 10),
          pw.Text(
            'Sincerely,',
            style: pw.TextStyle(font: fontReg, fontSize: 11, color: PdfColor.fromInt(0xFF334155)),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            winAnsi(data.fullName.trim()),
            style: pw.TextStyle(font: fontBold, fontSize: 12, color: accent),
          ),
        ],
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. CSC FARMER REGISTRATION (AGRISTACK & MKISAN) PORTAL DIRECTORY
// ─────────────────────────────────────────────────────────────────────────────

class FarmerPortalEntry {
  final String id;
  final String title;
  final String subtitle;
  final String url;
  final bool isNational;
  final String keywords;

  const FarmerPortalEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.url,
    this.isNational = false,
    required this.keywords,
  });
}

const List<FarmerPortalEntry> farmerRegistryPortals = [
  FarmerPortalEntry(
    id: 'mkisan',
    title: 'Farmer Registration (National)',
    subtitle: 'mKisan Portal · Government of India',
    url: 'https://www.mkisan.gov.in/Home/FarmerRegistration',
    isNational: true,
    keywords: 'national farmer registration mkisan india central',
  ),
  FarmerPortalEntry(
    id: 'agristack',
    title: 'AgriStack Portal (National)',
    subtitle: 'agristack.gov.in · Farmer ID Hub',
    url: 'https://agristack.gov.in/',
    isNational: true,
    keywords: 'agristack national central kisan id portal',
  ),
  FarmerPortalEntry(
    id: 'up',
    title: 'Uttar Pradesh',
    subtitle: 'UP Farmer Registry (upfr.agristack.gov.in)',
    url: 'https://upfr.agristack.gov.in/farmer-registry-up/',
    keywords: 'uttar pradesh up lucknow kisan registry',
  ),
  FarmerPortalEntry(
    id: 'mp',
    title: 'Madhya Pradesh',
    subtitle: 'MP Farmer Registry (mpfr.agristack.gov.in)',
    url: 'https://mpfr.agristack.gov.in/',
    keywords: 'madhya pradesh mp bhopal kisan',
  ),
  FarmerPortalEntry(
    id: 'mh',
    title: 'Maharashtra',
    subtitle: 'MH Farmer Registry (mhfr.agristack.gov.in)',
    url: 'https://mhfr.agristack.gov.in/farmer-registry-mh/',
    keywords: 'maharashtra mh pune mumbai kisan',
  ),
  FarmerPortalEntry(
    id: 'hp',
    title: 'Himachal Pradesh',
    subtitle: 'HP Farmer Registry (hpfr.agristack.gov.in)',
    url: 'https://hpfr.agristack.gov.in/farmer-registry-hp/',
    keywords: 'himachal pradesh hp shimla',
  ),
  FarmerPortalEntry(
    id: 'hr',
    title: 'Haryana',
    subtitle: 'HR Farmer Registry (hrfr.agristack.gov.in)',
    url: 'https://hrfr.agristack.gov.in/farmer-registry-hr/',
    keywords: 'haryana hr chandigarh',
  ),
  FarmerPortalEntry(
    id: 'od',
    title: 'Odisha',
    subtitle: 'OD Farmer Registry (odfr.agristack.gov.in)',
    url: 'https://odfr.agristack.gov.in/farmer-registry-od/',
    keywords: 'odisha orissa od bhubaneswar',
  ),
  FarmerPortalEntry(
    id: 'ap',
    title: 'Andhra Pradesh',
    subtitle: 'AP Farmer Registry (apfr.agristack.gov.in)',
    url: 'https://apfr.agristack.gov.in/farmer-registry-ap/',
    keywords: 'andhra pradesh ap amaravati',
  ),
];

List<FarmerPortalEntry> filterFarmerPortals(String query) {
  final tokens = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return farmerRegistryPortals;
  return farmerRegistryPortals.where((entry) {
    final hay = '${entry.title} ${entry.subtitle} ${entry.keywords}'.toLowerCase();
    return tokens.every(hay.contains);
  }).toList();
}
