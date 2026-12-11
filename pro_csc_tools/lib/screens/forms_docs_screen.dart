import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

enum FormsDocMode { declaration, affidavit, salarySlip }

// Top-level isolate launchers prevent capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateBuildDeclPdf(SelfDeclarationData d) =>
    Isolate.run(() => buildSelfDeclarationPdfBytes(d));

Future<Uint8List> _isolateBuildAffidavitPdf(AffidavitData d) =>
    Isolate.run(() => buildAffidavitPdfBytes(d));

Future<Uint8List> _isolateBuildSalaryPdf(SalarySlipData d) =>
    Isolate.run(() => buildSalarySlipPdfBytes(d));

class FormsDocsScreen extends StatefulWidget {
  final AppState appState;
  final FormsDocMode initialMode;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const FormsDocsScreen({
    super.key,
    required this.appState,
    this.initialMode = FormsDocMode.declaration,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<FormsDocsScreen> createState() => _FormsDocsScreenState();
}

class _FormsDocsScreenState extends State<FormsDocsScreen> {
  late FormsDocMode _mode;
  bool _busy = false;

  // ── 1. Self Declaration State ──
  SelfDeclarationPurpose _declPurpose = SelfDeclarationPurpose.income;
  String _declRel = 'S/o';
  bool _maskAadhaar = true;
  Uint8List? _declSignBytes;
  final _declNameCtrl = TextEditingController(text: 'Ramesh Kumar');
  final _declGuardCtrl = TextEditingController(text: 'Suresh Kumar');
  final _declAgeCtrl = TextEditingController(text: '28');
  final _declOccCtrl = TextEditingController(text: 'Self-Employed');
  final _declAddrCtrl = TextEditingController(text: 'Gomti Nagar, Lucknow, UP');
  final _declIdCtrl = TextEditingController();
  final _declPlaceCtrl = TextEditingController(text: 'Lucknow');
  final _declDateCtrl = TextEditingController();
  final _declExtraCtrl = TextEditingController(text: 'Rs. 90,000 per annum');

  // ── 2. Affidavit State ──
  AffidavitType _affType = AffidavitType.nameChange;
  StampPaperMode _stampMode = StampPaperMode.stamp50;
  bool _affLeaveBlankTop = true;
  String _affRel = 'S/o';
  final _affNameCtrl = TextEditingController(text: 'Ramesh Kumar');
  final _affGuardCtrl = TextEditingController(text: 'Suresh Kumar');
  final _affAgeCtrl = TextEditingController(text: '28');
  final _affAddrCtrl = TextEditingController(text: 'Gomti Nagar, Lucknow, UP');
  final _affOldCtrl = TextEditingController(text: 'Ramesh Kumarr');
  final _affNewCtrl = TextEditingController(text: 'Ramesh Kumar');
  final _affPlaceCtrl = TextEditingController(text: 'Lucknow');
  final _affDateCtrl = TextEditingController();
  final _affCustomCtrl = TextEditingController();

  // ── 3. Salary Slip State ──
  final _coNameCtrl = TextEditingController(text: 'ProCsc Digital Services');
  final _coAddrCtrl = TextEditingController(text: 'Station Road, Lucknow, UP');
  final _empNameCtrl = TextEditingController(text: 'Amit Verma');
  final _empIdCtrl = TextEditingController(text: 'EMP-102');
  final _empDesigCtrl = TextEditingController(text: 'CSC Operator');
  final _empDeptCtrl = TextEditingController(text: 'Operations');
  final _payPeriodCtrl = TextEditingController(text: 'November 2026');
  final _dojCtrl = TextEditingController(text: '01-04-2024');
  final _bankCtrl = TextEditingController();
  final _basicCtrl = TextEditingController(text: '18000');
  final _hraCtrl = TextEditingController(text: '6000');
  final _daCtrl = TextEditingController(text: '0');
  final _convCtrl = TextEditingController(text: '1600');
  final _medCtrl = TextEditingController(text: '1250');
  final _otherAllowCtrl = TextEditingController(text: '0');
  final _pfCtrl = TextEditingController(text: '1800');
  final _esiCtrl = TextEditingController(text: '0');
  final _tdsCtrl = TextEditingController(text: '0');
  final _ptaxCtrl = TextEditingController(text: '200');
  final _otherDedCtrl = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final today = _todayStr();
    _declDateCtrl.text = today;
    _affDateCtrl.text = today;
  }

  @override
  void dispose() {
    _declNameCtrl.dispose();
    _declGuardCtrl.dispose();
    _declAgeCtrl.dispose();
    _declOccCtrl.dispose();
    _declAddrCtrl.dispose();
    _declIdCtrl.dispose();
    _declPlaceCtrl.dispose();
    _declDateCtrl.dispose();
    _declExtraCtrl.dispose();
    _affNameCtrl.dispose();
    _affGuardCtrl.dispose();
    _affAgeCtrl.dispose();
    _affAddrCtrl.dispose();
    _affOldCtrl.dispose();
    _affNewCtrl.dispose();
    _affPlaceCtrl.dispose();
    _affDateCtrl.dispose();
    _affCustomCtrl.dispose();
    _coNameCtrl.dispose();
    _coAddrCtrl.dispose();
    _empNameCtrl.dispose();
    _empIdCtrl.dispose();
    _empDesigCtrl.dispose();
    _empDeptCtrl.dispose();
    _payPeriodCtrl.dispose();
    _dojCtrl.dispose();
    _bankCtrl.dispose();
    _basicCtrl.dispose();
    _hraCtrl.dispose();
    _daCtrl.dispose();
    _convCtrl.dispose();
    _medCtrl.dispose();
    _otherAllowCtrl.dispose();
    _pfCtrl.dispose();
    _esiCtrl.dispose();
    _tdsCtrl.dispose();
    _ptaxCtrl.dispose();
    _otherDedCtrl.dispose();
    super.dispose();
  }

  static String _todayStr() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}-${now.year}';
  }

  Directory get _outDir {
    final d = Directory(p.join(widget.appState.storage.rootFolder.path, 'CSC Forms'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = PaletteScope.of(context);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: AppType.small(Colors.white)),
          backgroundColor: error ? c.accent : c.ink,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  SelfDeclarationData _declData() => SelfDeclarationData(
        applicantName: _declNameCtrl.text.trim(),
        relationType: _declRel,
        guardianName: _declGuardCtrl.text.trim(),
        ageYears: _declAgeCtrl.text.trim(),
        occupation: _declOccCtrl.text.trim(),
        address: _declAddrCtrl.text.trim(),
        aadhaarOrId: _declIdCtrl.text.trim(),
        place: _declPlaceCtrl.text.trim(),
        dateLabel: _declDateCtrl.text.trim(),
        purpose: _declPurpose,
        customDetails: _declExtraCtrl.text.trim(),
        maskAadhaar: _maskAadhaar,
        signatureBytes: _declSignBytes,
      );

  AffidavitData _affData() => AffidavitData(
        type: _affType,
        stampMode: _stampMode,
        leaveBlankTopForPhysicalStamp: _affLeaveBlankTop,
        deponentName: _affNameCtrl.text.trim(),
        relationType: _affRel,
        guardianName: _affGuardCtrl.text.trim(),
        ageYears: _affAgeCtrl.text.trim(),
        address: _affAddrCtrl.text.trim(),
        oldOrIncorrect: _affOldCtrl.text.trim(),
        newOrCorrect: _affNewCtrl.text.trim(),
        place: _affPlaceCtrl.text.trim(),
        dateLabel: _affDateCtrl.text.trim(),
        customBody: _affCustomCtrl.text.trim(),
      );

  SalarySlipData _slipData() => SalarySlipData(
        companyName: _coNameCtrl.text.trim(),
        companyAddress: _coAddrCtrl.text.trim(),
        employeeName: _empNameCtrl.text.trim(),
        employeeId: _empIdCtrl.text.trim(),
        designation: _empDesigCtrl.text.trim(),
        department: _empDeptCtrl.text.trim(),
        payPeriod: _payPeriodCtrl.text.trim(),
        dateOfJoining: _dojCtrl.text.trim(),
        bankOrUan: _bankCtrl.text.trim(),
        basicPaise: parseRupeesToPaise(_basicCtrl.text),
        hraPaise: parseRupeesToPaise(_hraCtrl.text),
        daPaise: parseRupeesToPaise(_daCtrl.text),
        conveyancePaise: parseRupeesToPaise(_convCtrl.text),
        medicalPaise: parseRupeesToPaise(_medCtrl.text),
        otherAllowPaise: parseRupeesToPaise(_otherAllowCtrl.text),
        pfPaise: parseRupeesToPaise(_pfCtrl.text),
        esiPaise: parseRupeesToPaise(_esiCtrl.text),
        tdsPaise: parseRupeesToPaise(_tdsCtrl.text),
        profTaxPaise: parseRupeesToPaise(_ptaxCtrl.text),
        otherDedPaise: parseRupeesToPaise(_otherDedCtrl.text),
      );

  Future<void> _pickSignature() async {
    try {
      final shot = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92);
      if (shot == null) return;
      final b = await shot.readAsBytes();
      if (b.isEmpty || !mounted) return;
      setState(() => _declSignBytes = b);
    } catch (e) {
      _toast('Signature image error: $e', error: true);
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _busy = true);
    try {
      final Uint8List bytes;
      final String stem;
      switch (_mode) {
        case FormsDocMode.declaration:
          bytes = await _isolateBuildDeclPdf(_declData());
          stem = 'Self_Declaration';
        case FormsDocMode.affidavit:
          bytes = await _isolateBuildAffidavitPdf(_affData());
          stem = 'Affidavit_${_affType.name}';
        case FormsDocMode.salarySlip:
          bytes = await _isolateBuildSalaryPdf(_slipData());
          stem = 'Salary_Slip';
      }
      final f = widget.appState.storage.freeFile(stem, 'pdf', _outDir);
      await f.writeAsBytes(bytes, flush: true);
      widget.appState.storage.notifyChanged();
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onOpenViewer(f.path, p.basename(f.path));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('$e', error: true);
      }
    }
  }

  Widget _field(
    AppPalette c,
    TextEditingController ctrl,
    String label, {
    bool num = false,
    int maxLines = 1,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: num ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      style: AppType.body(c.ink),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            Row(
              children: [
                BackHeader('Back', onBack: () => Navigator.of(context).pop()),
                const Spacer(),
                FilterChipPill('Saved Files', false, onTap: widget.onOpenFiles),
              ],
            ),
            const SizedBox(height: 6),
            SegmentedPill<FormsDocMode>(
              items: const [
                (FormsDocMode.declaration, 'Declaration'),
                (FormsDocMode.affidavit, 'Affidavit'),
                (FormsDocMode.salarySlip, 'Salary Slip'),
              ],
              value: _mode,
              onChanged: (m) => setState(() => _mode = m),
            ),
            const SizedBox(height: 12),
            if (_mode == FormsDocMode.declaration) _buildDeclarationTab(c),
            if (_mode == FormsDocMode.affidavit) _buildAffidavitTab(c),
            if (_mode == FormsDocMode.salarySlip) _buildSalarySlipTab(c),
          ],
        ),
      ),
    );
  }

  Widget _buildDeclarationTab(AppPalette c) {
    String? previewText;
    try {
      previewText = composeSelfDeclarationText(_declData());
    } catch (_) {
      previewText = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Declaration Purpose', first: true),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final pVal in SelfDeclarationPurpose.values)
              FilterChipPill(
                selfDeclarationPurposeLabel(pVal),
                _declPurpose == pVal,
                onTap: () => setState(() => _declPurpose = pVal),
              ),
          ],
        ),
        const GroupLabel('Applicant Details'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _field(c, _declNameCtrl, 'Applicant Name *'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final rel in const ['S/o', 'D/o', 'W/o']) ...[
                        FilterChipPill(
                          rel,
                          _declRel == rel,
                          onTap: () => setState(() => _declRel = rel),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(child: _field(c, _declGuardCtrl, 'Father / Husband Name *')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(width: 90, child: _field(c, _declAgeCtrl, 'Age', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _declOccCtrl, 'Occupation')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _field(c, _declAddrCtrl, 'Full Residential Address', maxLines: 2),
                  const SizedBox(height: 10),
                  _field(c, _declIdCtrl, 'Aadhaar / ID No. (Optional)'),
                  const SizedBox(height: 10),
                  _field(c, _declExtraCtrl, 'Specific Statement / Income / Doc Detail', maxLines: 2),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _declPlaceCtrl, 'Place')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _declDateCtrl, 'Date')),
                    ],
                  ),
                ],
              ),
            ),
            ListRow(
              title: 'Mask 12-Digit Aadhaar (XXXX-XXXX-1234)',
              trailing: Switch(
                value: _maskAadhaar,
                onChanged: (v) => setState(() => _maskAadhaar = v),
              ),
            ),
            ListRow(
              title: _declSignBytes == null ? 'Attach Signature Image (Optional)' : 'Signature Attached',
              leading: MdiIcon(Mdi.drawPen, color: c.accent),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilterChipPill('Pick', false, onTap: _pickSignature),
                  if (_declSignBytes != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () => setState(() => _declSignBytes = null),
                      icon: MdiIcon(Mdi.deleteOutline, size: 19, color: c.accent),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (previewText != null) ...[
          const GroupLabel('Declaration Preview'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(previewText, style: AppType.small(c.ink).copyWith(height: 1.45)),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        AppBtn(
          'Export Self-Declaration A4 PDF',
          icon: Mdi.filePdfBox,
          kind: BtnKind.accent,
          busy: _busy,
          onTap: _exportPdf,
        ),
        if (previewText != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppBtn(
                  'Copy Text',
                  icon: Mdi.clipboardListOutline,
                  kind: BtnKind.secondary,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: previewText!));
                    _toast('Copied to clipboard');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppBtn(
                  'Share Text',
                  icon: Mdi.shareVariantOutline,
                  kind: BtnKind.secondary,
                  onTap: () => PlatformFiles.shareText(previewText!),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildAffidavitTab(AppPalette c) {
    ({String title, List<String> paragraphs, String verification})? content;
    try {
      content = composeAffidavitContent(_affData());
    } catch (_) {
      content = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Affidavit Format', first: true),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in AffidavitType.values)
              FilterChipPill(
                affidavitTypeLabel(t),
                _affType == t,
                onTap: () => setState(() => _affType = t),
              ),
          ],
        ),
        const GroupLabel('Stamp Paper Layout'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final s in StampPaperMode.values)
              FilterChipPill(
                stampModeLabel(s),
                _stampMode == s,
                onTap: () => setState(() => _stampMode = s),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GroupCard(
          children: [
            if (_stampMode != StampPaperMode.plainA4)
              ListRow(
                title: 'Leave Blank Top Space for Stamp Paper',
                subtitle: 'Adds top margin (230 pt) so text prints below e-Stamp header',
                trailing: Switch(
                  value: _affLeaveBlankTop,
                  onChanged: (v) => setState(() => _affLeaveBlankTop = v),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _field(c, _affNameCtrl, 'Deponent Full Name *'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final rel in const ['S/o', 'D/o', 'W/o']) ...[
                        FilterChipPill(
                          rel,
                          _affRel == rel,
                          onTap: () => setState(() => _affRel = rel),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(child: _field(c, _affGuardCtrl, 'Father / Guardian *')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(width: 90, child: _field(c, _affAgeCtrl, 'Age', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _affPlaceCtrl, 'Verification Place')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _affDateCtrl, 'Date')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _field(c, _affAddrCtrl, 'Current Residential Address', maxLines: 2),
                  const SizedBox(height: 10),
                  if (_affType != AffidavitType.general && _affType != AffidavitType.custom) ...[
                    _field(c, _affOldCtrl, 'Existing / Old / Incorrect Detail'),
                    const SizedBox(height: 10),
                    _field(c, _affNewCtrl, 'Corrected / New Detail'),
                  ] else
                    _field(c, _affCustomCtrl, 'Custom Affidavit Clauses', maxLines: 3),
                ],
              ),
            ),
          ],
        ),
        if (content != null) ...[
          const GroupLabel('Affidavit Preview'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(content.title, style: AppType.bold(c.accent)),
                    const SizedBox(height: 8),
                    for (final p in content.paragraphs) ...[
                      Text(p, style: AppType.small(c.ink).copyWith(height: 1.4)),
                      const SizedBox(height: 6),
                    ],
                    const Divider(),
                    Text(content.verification, style: AppType.small(c.sub).copyWith(height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        AppBtn(
          'Export Affidavit A4 PDF',
          icon: Mdi.filePdfBox,
          kind: BtnKind.accent,
          busy: _busy,
          onTap: _exportPdf,
        ),
      ],
    );
  }

  Widget _buildSalarySlipTab(AppPalette c) {
    final slip = _slipData();
    final sum = summarizeSalarySlip(slip);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlowSurface(
          colors: c.hero,
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NET SALARY PAYABLE', style: AppType.caption(Colors.white.withValues(alpha: 0.8))),
                const SizedBox(height: 4),
                Text(
                  formatInr(sum.netPayablePaise),
                  style: AppType.title(Colors.white).copyWith(fontSize: 25),
                ),
                const SizedBox(height: 4),
                Text(
                  sum.netPayableWords,
                  style: AppType.small(Colors.white.withValues(alpha: 0.88)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'Gross: ${formatInr(sum.grossEarningsPaise, compactWhole: true)}',
                      style: AppType.label(Colors.white),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      'Deductions: ${formatInr(sum.totalDeductionsPaise, compactWhole: true)}',
                      style: AppType.label(BrandColors.cool),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const GroupLabel('Company & Employee Details'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _field(c, _coNameCtrl, 'Company / Shop Name *'),
                  const SizedBox(height: 10),
                  _field(c, _coAddrCtrl, 'Company Address'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _empNameCtrl, 'Employee Name *')),
                      const SizedBox(width: 8),
                      SizedBox(width: 110, child: _field(c, _empIdCtrl, 'Emp ID')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _empDesigCtrl, 'Designation')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _empDeptCtrl, 'Department')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _payPeriodCtrl, 'Pay Month / Year')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _dojCtrl, 'Date of Joining')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _field(c, _bankCtrl, 'Bank A/C or UAN Ref (Optional)'),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Earnings (₹)'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: _field(c, _basicCtrl, 'Basic (₹)', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _hraCtrl, 'HRA (₹)', num: true)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _daCtrl, 'DA (₹)', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _convCtrl, 'Conveyance (₹)', num: true)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _medCtrl, 'Medical (₹)', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _otherAllowCtrl, 'Other Allow (₹)', num: true)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Deductions (₹)'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: _field(c, _pfCtrl, 'PF (₹)', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _esiCtrl, 'ESI (₹)', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _ptaxCtrl, 'Prof Tax (₹)', num: true)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _tdsCtrl, 'TDS / Tax (₹)', num: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _otherDedCtrl, 'Other Ded (₹)', num: true)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppBtn(
          'Export A4 Salary Slip PDF',
          icon: Mdi.filePdfBox,
          kind: BtnKind.accent,
          busy: _busy,
          onTap: _exportPdf,
        ),
      ],
    );
  }
}
