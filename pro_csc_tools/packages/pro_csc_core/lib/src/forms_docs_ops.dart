import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'erp_models.dart';
import 'geometry.dart';
import 'models.dart';

/// Pure-Dart CSC Forms & Legal Document PDF engines:
/// 1. Self Declaration Form (Swaghoshna Patra) A4 Vector PDF
/// 2. CSC Affidavit Format Generator (₹10/₹20/₹50/₹100 Stamp Paper Margin) PDF
/// 3. Salary Slip Generator (Strict Integer Paise + Indian Words) PDF

// ─────────────────────────────────────────────────────────────────────────────
// 1. SELF DECLARATION FORM (SWAGHOSHNA PATRA)
// ─────────────────────────────────────────────────────────────────────────────

enum SelfDeclarationPurpose {
  income,
  residence,
  ageDob,
  missingDoc,
  nameSpell,
  general,
}

String selfDeclarationPurposeLabel(SelfDeclarationPurpose p) => switch (p) {
      SelfDeclarationPurpose.income => 'Annual Family Income',
      SelfDeclarationPurpose.residence => 'Residence / Domicile',
      SelfDeclarationPurpose.ageDob => 'Age / Date of Birth',
      SelfDeclarationPurpose.missingDoc => 'Lost / Missing Document',
      SelfDeclarationPurpose.nameSpell => 'Name / Spelling Variation',
      SelfDeclarationPurpose.general => 'General Certificate / Portal',
    };

class SelfDeclarationData {
  final String applicantName;
  final String relationType; // S/o, D/o, W/o
  final String guardianName;
  final String ageYears;
  final String occupation;
  final String address;
  final String aadhaarOrId;
  final String place;
  final String dateLabel;
  final SelfDeclarationPurpose purpose;
  final String customDetails;
  final bool maskAadhaar;
  final Uint8List? signatureBytes;

  const SelfDeclarationData({
    this.applicantName = '',
    this.relationType = 'S/o',
    this.guardianName = '',
    this.ageYears = '26',
    this.occupation = 'Self-Employed',
    this.address = '',
    this.aadhaarOrId = '',
    this.place = '',
    this.dateLabel = '',
    this.purpose = SelfDeclarationPurpose.income,
    this.customDetails = '',
    this.maskAadhaar = true,
    this.signatureBytes,
  });

  SelfDeclarationData copyWith({
    String? applicantName,
    String? relationType,
    String? guardianName,
    String? ageYears,
    String? occupation,
    String? address,
    String? aadhaarOrId,
    String? place,
    String? dateLabel,
    SelfDeclarationPurpose? purpose,
    String? customDetails,
    bool? maskAadhaar,
    Uint8List? signatureBytes,
    bool clearSignature = false,
  }) =>
      SelfDeclarationData(
        applicantName: applicantName ?? this.applicantName,
        relationType: relationType ?? this.relationType,
        guardianName: guardianName ?? this.guardianName,
        ageYears: ageYears ?? this.ageYears,
        occupation: occupation ?? this.occupation,
        address: address ?? this.address,
        aadhaarOrId: aadhaarOrId ?? this.aadhaarOrId,
        place: place ?? this.place,
        dateLabel: dateLabel ?? this.dateLabel,
        purpose: purpose ?? this.purpose,
        customDetails: customDetails ?? this.customDetails,
        maskAadhaar: maskAadhaar ?? this.maskAadhaar,
        signatureBytes: clearSignature ? null : (signatureBytes ?? this.signatureBytes),
      );
}

List<String> _declarationClauses(SelfDeclarationData data) {
  final extra = data.customDetails.trim();
  final specific = switch (data.purpose) {
    SelfDeclarationPurpose.income =>
      'That the total annual income of my family from all sources does not exceed ${extra.isEmpty ? 'the declared limit submitted with this application' : extra}.',
    SelfDeclarationPurpose.residence =>
      'That I have been permanently residing at the address stated above${extra.isEmpty ? ' for official domicile and certificate verification purposes' : ' ($extra)'}.',
    SelfDeclarationPurpose.ageDob =>
      'That my true age / date of birth is as declared in my application${extra.isEmpty ? '' : ' ($extra)'} and all supporting documents attached herewith are genuine.',
    SelfDeclarationPurpose.missingDoc =>
      'That my original document${extra.isEmpty ? '' : ' ($extra)'} has been inadvertently lost/misplaced and has not been pledged or deposited with any authority.',
    SelfDeclarationPurpose.nameSpell =>
      'That the slight variation in name/spelling${extra.isEmpty ? '' : ' ($extra)'} refers to one and the same person, i.e., myself.',
    SelfDeclarationPurpose.general =>
      extra.isEmpty
          ? 'That all particulars, certificates, and enclosures submitted with this form are true, accurate, and genuine.'
          : extra,
  };

  return [
    'I, ${data.applicantName.trim()}, ${data.relationType} ${data.guardianName.trim()}, aged ${data.ageYears.trim().isEmpty ? '__' : data.ageYears.trim()} years, occupation ${data.occupation.trim().isEmpty ? 'Citizen' : data.occupation.trim()}, resident of ${data.address.trim()}, do hereby solemnly affirm and self-declare as under:',
    specific,
    'That I am submitting this Self-Declaration voluntarily for ${selfDeclarationPurposeLabel(data.purpose)} / Govt Portal processing.',
    'That I understand and accept full legal responsibility if any statement or document furnished herein is found false or fabricated under applicable law.',
  ];
}

String composeSelfDeclarationText(SelfDeclarationData data) {
  if (data.applicantName.trim().isEmpty || data.guardianName.trim().isEmpty) {
    failUser('Applicant Name and Father/Guardian Name are required.');
  }
  final idDisplay = data.maskAadhaar ? maskAadhaarText(data.aadhaarOrId.trim()) : data.aadhaarOrId.trim();
  final lines = _declarationClauses(data);
  return [
    'SELF DECLARATION (SWAGHOSHNA PATRA)',
    'Purpose: ${selfDeclarationPurposeLabel(data.purpose)}',
    if (idDisplay.isNotEmpty) 'ID Ref: $idDisplay',
    '',
    lines.first,
    '1. ${lines[1]}',
    '2. ${lines[2]}',
    '3. ${lines[3]}',
    '',
    'Place: ${data.place.trim().isEmpty ? '________' : data.place.trim()}   Date: ${data.dateLabel.trim().isEmpty ? '________' : data.dateLabel.trim()}',
    'Declarant: ${data.applicantName.trim()}',
  ].join('\n');
}

Future<Uint8List> buildSelfDeclarationPdfBytes(SelfDeclarationData data) async {
  if (data.applicantName.trim().isEmpty || data.guardianName.trim().isEmpty) {
    failUser('Applicant Name and Father/Guardian Name are required.');
  }

  final fontBold = pw.Font.helveticaBold();
  final fontReg = pw.Font.helvetica();
  final crimson = PdfColor.fromInt(0xFFB91C1C);
  final slate = PdfColor.fromInt(0xFF1E293B);
  final muted = PdfColor.fromInt(0xFF64748B);
  final clauses = _declarationClauses(data);
  final idDisplay = data.maskAadhaar
      ? maskAadhaarText(data.aadhaarOrId.trim())
      : data.aadhaarOrId.trim();
  final pw.MemoryImage? signMem =
      (data.signatureBytes != null && data.signatureBytes!.isNotEmpty)
          ? pw.MemoryImage(data.signatureBytes!)
          : null;

  final doc = pw.Document(compress: true);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(42),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: crimson, width: 1.5),
              color: PdfColor.fromInt(0xFFFEF2F2),
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  'SELF DECLARATION FORM (SWAGHOSHNA PATRA)',
                  style: pw.TextStyle(font: fontBold, fontSize: 14.5, color: crimson),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  winAnsi('Purpose: ${selfDeclarationPurposeLabel(data.purpose)}'),
                  style: pw.TextStyle(font: fontReg, fontSize: 10, color: slate),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColor.fromInt(0xFFCBD5E1), width: 0.7),
            children: [
              _kvRow(fontBold, fontReg, slate, 'Applicant Name', winAnsi(data.applicantName.trim())),
              _kvRow(fontBold, fontReg, slate, '${data.relationType} Name', winAnsi(data.guardianName.trim())),
              _kvRow(fontBold, fontReg, slate, 'Age / Occupation', winAnsi('${data.ageYears.trim()} Yrs · ${data.occupation.trim()}')),
              _kvRow(fontBold, fontReg, slate, 'Address', winAnsi(data.address.trim().isEmpty ? '-' : data.address.trim())),
              if (idDisplay.isNotEmpty)
                _kvRow(fontBold, fontReg, slate, 'ID Reference', winAnsi(idDisplay)),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            winAnsi(clauses.first),
            style: pw.TextStyle(font: fontReg, fontSize: 11, lineSpacing: 4.2, color: slate),
            textAlign: pw.TextAlign.justify,
          ),
          pw.SizedBox(height: 12),
          for (var i = 1; i < clauses.length; i++) ...[
            pw.Text(
              winAnsi('$i. ${clauses[i]}'),
              style: pw.TextStyle(font: fontReg, fontSize: 11, lineSpacing: 4.2, color: slate),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 10),
          ],
          pw.Spacer(),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      winAnsi('Place: ${data.place.trim().isEmpty ? '________________' : data.place.trim()}'),
                      style: pw.TextStyle(font: fontReg, fontSize: 10.5, color: slate),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      winAnsi('Date: ${data.dateLabel.trim().isEmpty ? '________________' : data.dateLabel.trim()}'),
                      style: pw.TextStyle(font: fontReg, fontSize: 10.5, color: slate),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (signMem != null)
                    pw.Container(
                      width: 120,
                      height: 44,
                      child: pw.Image(signMem, fit: pw.BoxFit.contain),
                    )
                  else
                    pw.SizedBox(height: 40),
                  pw.Container(width: 150, height: 0.8, color: slate),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Signature of Declarant',
                    style: pw.TextStyle(font: fontBold, fontSize: 10, color: slate),
                  ),
                  pw.Text(
                    winAnsi('(${data.applicantName.trim()})'),
                    style: pw.TextStyle(font: fontReg, fontSize: 9, color: muted),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

pw.TableRow _kvRow(
  pw.Font fontBold,
  pw.Font fontReg,
  PdfColor slate,
  String key,
  String val,
) {
  return pw.TableRow(
    children: [
      pw.Container(
        width: 130,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: PdfColor.fromInt(0xFFF8FAFC),
        child: pw.Text(key, style: pw.TextStyle(font: fontBold, fontSize: 9.5, color: slate)),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: pw.Text(val, style: pw.TextStyle(font: fontReg, fontSize: 10, color: slate)),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. CSC AFFIDAVIT FORMAT GENERATOR (STAMP PAPER LAYOUT)
// ─────────────────────────────────────────────────────────────────────────────

enum AffidavitType {
  nameChange,
  addressChange,
  dobCorrection,
  educationCorrection,
  passportCorrection,
  general,
  custom,
}

enum StampPaperMode {
  plainA4,
  stamp10,
  stamp20,
  stamp50,
  stamp100,
}

String affidavitTypeLabel(AffidavitType t) => switch (t) {
      AffidavitType.nameChange => 'Name Change',
      AffidavitType.addressChange => 'Address Change',
      AffidavitType.dobCorrection => 'DOB Correction',
      AffidavitType.educationCorrection => 'Certificate Correction',
      AffidavitType.passportCorrection => 'Passport Details',
      AffidavitType.general => 'General Affidavit',
      AffidavitType.custom => 'Custom Text',
    };

String stampModeLabel(StampPaperMode m) => switch (m) {
      StampPaperMode.plainA4 => 'Plain A4',
      StampPaperMode.stamp10 => '₹10 Stamp',
      StampPaperMode.stamp20 => '₹20 Stamp',
      StampPaperMode.stamp50 => '₹50 Stamp',
      StampPaperMode.stamp100 => '₹100 Stamp',
    };

class AffidavitData {
  final AffidavitType type;
  final StampPaperMode stampMode;
  final bool leaveBlankTopForPhysicalStamp;
  final String deponentName;
  final String relationType;
  final String guardianName;
  final String ageYears;
  final String address;
  final String oldOrIncorrect;
  final String newOrCorrect;
  final String place;
  final String dateLabel;
  final String customBody;

  const AffidavitData({
    this.type = AffidavitType.nameChange,
    this.stampMode = StampPaperMode.stamp50,
    this.leaveBlankTopForPhysicalStamp = true,
    this.deponentName = '',
    this.relationType = 'S/o',
    this.guardianName = '',
    this.ageYears = '25',
    this.address = '',
    this.oldOrIncorrect = '',
    this.newOrCorrect = '',
    this.place = '',
    this.dateLabel = '',
    this.customBody = '',
  });
}

({String title, List<String> paragraphs, String verification}) composeAffidavitContent(
  AffidavitData data,
) {
  final name = data.deponentName.trim();
  final guard = data.guardianName.trim();
  if (name.isEmpty || guard.isEmpty) {
    failUser('Deponent Name and Father/Guardian Name are required.');
  }
  final addr = data.address.trim().isEmpty ? '________________' : data.address.trim();
  final oldV = data.oldOrIncorrect.trim().isEmpty ? '________' : data.oldOrIncorrect.trim();
  final newV = data.newOrCorrect.trim().isEmpty ? '________' : data.newOrCorrect.trim();
  final age = data.ageYears.trim().isEmpty ? '__' : data.ageYears.trim();

  final intro =
      'I, $name, ${data.relationType} $guard, aged about $age years, resident of $addr, do hereby solemnly affirm and state on oath as under:';

  final String title;
  final List<String> clauses;

  switch (data.type) {
    case AffidavitType.nameChange:
      title = 'AFFIDAVIT FOR NAME CHANGE';
      clauses = [
        'That my original name as recorded in my educational certificates and earlier records is "$oldV".',
        'That I wish to change/adopt my name from "$oldV" to "$newV" for all personal, educational, and official purposes.',
        'That I have relinquished claims to the previous spelling/name and published notice as applicable.',
        'That both "$oldV" and "$newV" pertain to one and the same person, namely myself, with no intention to defraud anyone.',
      ];
    case AffidavitType.addressChange:
      title = 'AFFIDAVIT FOR ADDRESS CHANGE';
      clauses = [
        'That my previous residential address recorded earlier was $oldV.',
        'That I have permanently shifted to my present residential address: $addr.',
        'That I am making this affidavit to update my residential address in Aadhaar, Voter ID, Bank, Passport, and Government portals.',
        'That valid documentary proof supporting my current address is annexed herewith.',
      ];
    case AffidavitType.dobCorrection:
      title = 'AFFIDAVIT FOR DATE OF BIRTH CORRECTION';
      clauses = [
        'That in certain documents my Date of Birth has been inadvertently recorded as "$oldV".',
        'That my actual and correct Date of Birth is "$newV" as supported by primary birth/school records.',
        'That I am swearing this affidavit to get my Date of Birth rectified in official records.',
      ];
    case AffidavitType.educationCorrection:
      title = 'AFFIDAVIT FOR EDUCATIONAL RECORD CORRECTION';
      clauses = [
        'That an inadvertent typographical error exists in my educational record showing "$oldV".',
        'That the true and correct entry to be recorded is "$newV".',
        'That the request is genuine and made purely for academic/employment record accuracy.',
      ];
    case AffidavitType.passportCorrection:
      title = 'AFFIDAVIT FOR PASSPORT DETAILS CORRECTION';
      clauses = [
        'That in connection with my Passport application, the existing entry shows "$oldV".',
        'That the correct factual detail to be updated on my Passport record is "$newV".',
        'That no criminal proceedings or concealment of material fact is involved herein.',
      ];
    case AffidavitType.general:
      title = 'GENERAL AFFIDAVIT';
      clauses = [
        if (data.customBody.trim().isNotEmpty)
          data.customBody.trim()
        else
          'That the facts and particulars stated in the attached application are true and correct to the best of my knowledge.',
        'That this affidavit is executed bona fide for submission before the concerned Government / CSC / Institutional authority.',
      ];
    case AffidavitType.custom:
      title = 'AFFIDAVIT';
      clauses = [
        data.customBody.trim().isEmpty
            ? 'That the contents stated herein are true to my personal knowledge and belief.'
            : data.customBody.trim(),
      ];
  }

  final verification =
      'Verified at ${data.place.trim().isEmpty ? '________' : data.place.trim()} on this ${data.dateLabel.trim().isEmpty ? '________' : data.dateLabel.trim()} that the contents of this affidavit are true and correct to the best of my knowledge and belief, and nothing material has been concealed therefrom.';

  return (
    title: title,
    paragraphs: [intro, for (var i = 0; i < clauses.length; i++) '${i + 1}. ${clauses[i]}'],
    verification: verification,
  );
}

Future<Uint8List> buildAffidavitPdfBytes(AffidavitData data) async {
  final content = composeAffidavitContent(data);
  final fontBold = pw.Font.helveticaBold();
  final fontReg = pw.Font.helvetica();
  final slate = PdfColor.fromInt(0xFF0F172A);
  final double topMargin = (data.stampMode != StampPaperMode.plainA4 &&
          data.leaveBlankTopForPhysicalStamp)
      ? 230.0
      : 42.0;

  final doc = pw.Document(compress: true);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.fromLTRB(48, topMargin, 48, 42),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          if (data.stampMode != StampPaperMode.plainA4 &&
              !data.leaveBlankTopForPhysicalStamp)
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 16),
              padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColor.fromInt(0xFFB91C1C), width: 1.2),
                color: PdfColor.fromInt(0xFFFEF2F2),
              ),
              child: pw.Text(
                'INDIA NON JUDICIAL · ${winAnsi(stampModeLabel(data.stampMode).replaceAll('₹', 'RS. ').toUpperCase())} FORMAT REFERENCE',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fontBold,
                  fontSize: 10,
                  color: PdfColor.fromInt(0xFFB91C1C),
                ),
              ),
            ),
          pw.Text(
            winAnsi(content.title),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: fontBold,
              fontSize: 14,
              color: slate,
              decoration: pw.TextDecoration.underline,
            ),
          ),
          pw.SizedBox(height: 16),
          for (final para in content.paragraphs) ...[
            pw.Text(
              winAnsi(para),
              textAlign: pw.TextAlign.justify,
              style: pw.TextStyle(font: fontReg, fontSize: 10.8, lineSpacing: 4.0, color: slate),
            ),
            pw.SizedBox(height: 9),
          ],
          pw.SizedBox(height: 16),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'DEPONENT',
              style: pw.TextStyle(font: fontBold, fontSize: 10.5, color: slate),
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'VERIFICATION',
            style: pw.TextStyle(
              font: fontBold,
              fontSize: 11,
              color: slate,
              decoration: pw.TextDecoration.underline,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            winAnsi(content.verification),
            textAlign: pw.TextAlign.justify,
            style: pw.TextStyle(font: fontReg, fontSize: 10.2, lineSpacing: 3.8, color: slate),
          ),
          pw.Spacer(),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              children: [
                pw.Container(width: 140, height: 0.8, color: slate),
                pw.SizedBox(height: 4),
                pw.Text('DEPONENT', style: pw.TextStyle(font: fontBold, fontSize: 10.5, color: slate)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. SALARY SLIP GENERATOR (STRICT INTEGER PAISE + INDIAN WORDS)
// ─────────────────────────────────────────────────────────────────────────────

class SalarySlipData {
  final String companyName;
  final String companyAddress;
  final String employeeName;
  final String employeeId;
  final String designation;
  final String department;
  final String payPeriod;
  final String dateOfJoining;
  final String bankOrUan;

  // All money fields strictly integer paise (1 Rupee = 100 paise)
  final int basicPaise;
  final int hraPaise;
  final int daPaise;
  final int conveyancePaise;
  final int medicalPaise;
  final int otherAllowPaise;

  final int pfPaise;
  final int esiPaise;
  final int tdsPaise;
  final int profTaxPaise;
  final int otherDedPaise;

  const SalarySlipData({
    this.companyName = '',
    this.companyAddress = '',
    this.employeeName = '',
    this.employeeId = '',
    this.designation = '',
    this.department = '',
    this.payPeriod = '',
    this.dateOfJoining = '',
    this.bankOrUan = '',
    this.basicPaise = 2500000,
    this.hraPaise = 1000000,
    this.daPaise = 0,
    this.conveyancePaise = 160000,
    this.medicalPaise = 125000,
    this.otherAllowPaise = 0,
    this.pfPaise = 180000,
    this.esiPaise = 0,
    this.tdsPaise = 0,
    this.profTaxPaise = 20000,
    this.otherDedPaise = 0,
  });
}

class SalarySlipSummary {
  final int grossEarningsPaise;
  final int totalDeductionsPaise;
  final int netPayablePaise;
  final String netPayableWords;

  const SalarySlipSummary({
    required this.grossEarningsPaise,
    required this.totalDeductionsPaise,
    required this.netPayablePaise,
    required this.netPayableWords,
  });
}

String _underThousandWords(int n) {
  const ones = [
    '',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
    'Ten',
    'Eleven',
    'Twelve',
    'Thirteen',
    'Fourteen',
    'Fifteen',
    'Sixteen',
    'Seventeen',
    'Eighteen',
    'Nineteen',
  ];
  const tens = [
    '',
    '',
    'Twenty',
    'Thirty',
    'Forty',
    'Fifty',
    'Sixty',
    'Seventy',
    'Eighty',
    'Ninety',
  ];
  if (n <= 0) return '';
  if (n < 20) return ones[n];
  if (n < 100) {
    final rem = n % 10;
    return rem == 0 ? tens[n ~/ 10] : '${tens[n ~/ 10]} ${ones[rem]}';
  }
  final rem = n % 100;
  return rem == 0
      ? '${ones[n ~/ 100]} Hundred'
      : '${ones[n ~/ 100]} Hundred ${_underThousandWords(rem)}';
}

/// Strictly integer-paise conversion to Indian Rupee words (Crore / Lakh / Thousand).
String paiseToIndianWords(int paise) {
  if (paise <= 0) return 'Zero Rupees Only';
  var r = paise ~/ 100;
  final p = paise % 100;
  final parts = <String>[];

  if (r >= 10000000) {
    parts.add('${_underThousandWords(r ~/ 10000000)} Crore');
    r %= 10000000;
  }
  if (r >= 100000) {
    parts.add('${_underThousandWords(r ~/ 100000)} Lakh');
    r %= 100000;
  }
  if (r >= 1000) {
    parts.add('${_underThousandWords(r ~/ 1000)} Thousand');
    r %= 1000;
  }
  if (r > 0) {
    parts.add(_underThousandWords(r));
  }

  final rupeePart = parts.isEmpty ? 'Zero Rupees' : '${parts.join(' ')} Rupees';
  if (p > 0) {
    return '$rupeePart and ${_underThousandWords(p)} Paise Only';
  }
  return '$rupeePart Only';
}

SalarySlipSummary summarizeSalarySlip(SalarySlipData d) {
  final gross = d.basicPaise +
      d.hraPaise +
      d.daPaise +
      d.conveyancePaise +
      d.medicalPaise +
      d.otherAllowPaise;
  final ded = d.pfPaise + d.esiPaise + d.tdsPaise + d.profTaxPaise + d.otherDedPaise;
  final net = (gross - ded) < 0 ? 0 : (gross - ded);
  return SalarySlipSummary(
    grossEarningsPaise: gross,
    totalDeductionsPaise: ded,
    netPayablePaise: net,
    netPayableWords: paiseToIndianWords(net),
  );
}

Future<Uint8List> buildSalarySlipPdfBytes(SalarySlipData d) async {
  if (d.companyName.trim().isEmpty || d.employeeName.trim().isEmpty) {
    failUser('Company Name and Employee Name are required.');
  }
  final sum = summarizeSalarySlip(d);
  final fontBold = pw.Font.helveticaBold();
  final fontReg = pw.Font.helvetica();
  final crimson = PdfColor.fromInt(0xFFB91C1C);
  final slate = PdfColor.fromInt(0xFF0F172A);
  final border = PdfColor.fromInt(0xFFCBD5E1);

  final earnings = <(String, int)>[
    ('Basic Salary', d.basicPaise),
    ('House Rent Allowance (HRA)', d.hraPaise),
    if (d.daPaise > 0) ('Dearness Allowance (DA)', d.daPaise),
    if (d.conveyancePaise > 0) ('Conveyance Allowance', d.conveyancePaise),
    if (d.medicalPaise > 0) ('Medical Allowance', d.medicalPaise),
    if (d.otherAllowPaise > 0) ('Other Allowances', d.otherAllowPaise),
  ];

  final deductions = <(String, int)>[
    if (d.pfPaise > 0) ('Provident Fund (PF)', d.pfPaise),
    if (d.esiPaise > 0) ('ESI Contribution', d.esiPaise),
    if (d.tdsPaise > 0) ('Income Tax / TDS', d.tdsPaise),
    if (d.profTaxPaise > 0) ('Professional Tax', d.profTaxPaise),
    if (d.otherDedPaise > 0) ('Other Deductions', d.otherDedPaise),
  ];

  final rowCount = earnings.length > deductions.length ? earnings.length : deductions.length;

  final doc = pw.Document(compress: true);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            color: crimson,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  winAnsi(d.companyName.trim().toUpperCase()),
                  style: pw.TextStyle(font: fontBold, fontSize: 16, color: PdfColors.white),
                ),
                if (d.companyAddress.trim().isNotEmpty)
                  pw.Text(
                    winAnsi(d.companyAddress.trim()),
                    style: pw.TextStyle(font: fontReg, fontSize: 9.5, color: PdfColors.white),
                  ),
                pw.SizedBox(height: 6),
                pw.Text(
                  winAnsi('PAYSLIP FOR ${d.payPeriod.trim().isEmpty ? 'CURRENT MONTH' : d.payPeriod.trim().toUpperCase()}'),
                  style: pw.TextStyle(font: fontBold, fontSize: 11, color: PdfColors.white),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Table(
            border: pw.TableBorder.all(color: border, width: 0.7),
            children: [
              _kvRow(fontBold, fontReg, slate, 'Employee Name', winAnsi(d.employeeName.trim())),
              _kvRow(fontBold, fontReg, slate, 'Employee ID / Dept', winAnsi('${d.employeeId.trim()} · ${d.department.trim()}')),
              _kvRow(fontBold, fontReg, slate, 'Designation / DOJ', winAnsi('${d.designation.trim()} · ${d.dateOfJoining.trim()}')),
              if (d.bankOrUan.trim().isNotEmpty)
                _kvRow(fontBold, fontReg, slate, 'Bank / UAN Ref', winAnsi(d.bankOrUan.trim())),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Table(
            border: pw.TableBorder.all(color: border, width: 0.7),
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F5F9)),
                children: [
                  _cell(fontBold, slate, 'EARNINGS'),
                  _cell(fontBold, slate, 'AMOUNT', right: true),
                  _cell(fontBold, slate, 'DEDUCTIONS'),
                  _cell(fontBold, slate, 'AMOUNT', right: true),
                ],
              ),
              for (var i = 0; i < rowCount; i++)
                pw.TableRow(
                  children: [
                    _cell(fontReg, slate, i < earnings.length ? earnings[i].$1 : ''),
                    _cell(
                      fontReg,
                      slate,
                      i < earnings.length ? formatInr(earnings[i].$2, symbol: 'Rs. ') : '',
                      right: true,
                    ),
                    _cell(fontReg, slate, i < deductions.length ? deductions[i].$1 : ''),
                    _cell(
                      fontReg,
                      slate,
                      i < deductions.length ? formatInr(deductions[i].$2, symbol: 'Rs. ') : '',
                      right: true,
                    ),
                  ],
                ),
              pw.TableRow(
                decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFFEF2F2)),
                children: [
                  _cell(fontBold, slate, 'Gross Earnings'),
                  _cell(fontBold, crimson, formatInr(sum.grossEarningsPaise, symbol: 'Rs. '), right: true),
                  _cell(fontBold, slate, 'Total Deductions'),
                  _cell(fontBold, crimson, formatInr(sum.totalDeductionsPaise, symbol: 'Rs. '), right: true),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFFEF2F2),
              border: pw.Border.all(color: crimson, width: 1.2),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  children: [
                    pw.Text('NET SALARY PAYABLE', style: pw.TextStyle(font: fontBold, fontSize: 12, color: slate)),
                    pw.Spacer(),
                    pw.Text(
                      formatInr(sum.netPayablePaise, symbol: 'Rs. '),
                      style: pw.TextStyle(font: fontBold, fontSize: 15, color: crimson),
                    ),
                  ],
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  winAnsi('In Words: ${sum.netPayableWords}'),
                  style: pw.TextStyle(font: fontReg, fontSize: 9.5, color: slate),
                ),
              ],
            ),
          ),
          pw.Spacer(),
          pw.Row(
            children: [
              pw.Text(
                'This is a computer-generated salary slip.',
                style: pw.TextStyle(font: fontReg, fontSize: 8.5, color: PdfColor.fromInt(0xFF64748B)),
              ),
              pw.Spacer(),
              pw.Text(
                'Authorized Signatory',
                style: pw.TextStyle(font: fontBold, fontSize: 10, color: slate),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

pw.Widget _cell(pw.Font font, PdfColor color, String text, {bool right = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: pw.Text(
      winAnsi(text),
      textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      style: pw.TextStyle(font: font, fontSize: 9.5, color: color),
    ),
  );
}
