import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

enum _CalcKind { age, gst, emi, cgpa, percent, dateDiff }

class CalculatorsScreen extends StatefulWidget {
  final AppState appState;

  const CalculatorsScreen({super.key, required this.appState});

  @override
  State<CalculatorsScreen> createState() => _CalculatorsScreenState();
}

class _CalculatorsScreenState extends State<CalculatorsScreen> {
  _CalcKind _kind = _CalcKind.age;

  // ── 1. Age Cutoff state ──
  DateTime _dob = DateTime(2000, 1, 15);
  DateTime _asOn = DateTime.now();
  bool _checkEligibility = true;
  final _minAgeCtrl = TextEditingController(text: '18');
  final _maxAgeCtrl = TextEditingController(text: '30');

  // ── 2. GST state ──
  final _gstAmountCtrl = TextEditingController(text: '1000');
  final _gstCustomRateCtrl = TextEditingController(text: '18');
  int _gstRateBps = 1800; // 18%
  bool _gstInclusive = false;
  bool _gstInterState = false;

  // ── 3. Loan EMI state ──
  final _emiPrincipalCtrl = TextEditingController(text: '500000');
  double _emiRatePct = 9.5;
  int _emiTenureVal = 5;
  bool _emiTenureYears = true;
  bool _showSchedule = false;

  // ── 4. CGPA state ──
  final _quickCgpaCtrl = TextEditingController(text: '8.5');
  double _cgpaMultiplier = 9.5;
  final List<CgpaSubject> _subjects = [
    const CgpaSubject(name: 'Mathematics', credits: 4, gradePoint: 9.0),
    const CgpaSubject(name: 'Physics / Core', credits: 3, gradePoint: 8.0),
    const CgpaSubject(name: 'Computer Science', credits: 3, gradePoint: 10.0),
  ];

  // ── 5. Percentage state ──
  PercentageMode _pctMode = PercentageMode.marksScore;
  final _pctACtrl = TextEditingController(text: '435');
  final _pctBCtrl = TextEditingController(text: '500');

  // ── 6. Date Difference state ──
  DateTime _diffStart = DateTime.now().subtract(const Duration(days: 30));
  DateTime _diffEnd = DateTime.now();

  @override
  void dispose() {
    _minAgeCtrl.dispose();
    _maxAgeCtrl.dispose();
    _gstAmountCtrl.dispose();
    _gstCustomRateCtrl.dispose();
    _emiPrincipalCtrl.dispose();
    _quickCgpaCtrl.dispose();
    _pctACtrl.dispose();
    _pctBCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  Future<void> _pickDate({
    required DateTime initial,
    required ValueChanged<DateTime> onPicked,
    DateTime? firstDate,
    DateTime? lastDate,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(1930, 1, 1),
      lastDate: lastDate ?? DateTime(2100, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => onPicked(picked));
    }
  }

  void _toast(String msg) {
    final c = PaletteScope.of(context);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: AppType.small(Colors.white)),
          backgroundColor: c.ink,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  String _buildShareSummary() {
    switch (_kind) {
      case _CalcKind.age:
        final res = _safeAge();
        if (res == null) return 'Age Cutoff Calculation';
        return 'DOB: ${_fmtDate(_dob)}\nCutoff Date: ${_fmtDate(_asOn)}\nAge: ${res.years} Years, ${res.months} Months, ${res.days} Days\nTotal Days: ${res.totalDays}${res.eligibilityStatus != null ? '\nStatus: ${res.eligibilityStatus}' : ''}';
      case _CalcKind.gst:
        final r = _safeGst();
        final taxLine = _gstInterState
            ? 'IGST: ${formatInr(r.igstPaise)}'
            : 'CGST: ${formatInr(r.cgstPaise)} | SGST: ${formatInr(r.sgstPaise)}';
        return 'GST Calculation (${(_gstRateBps / 100.0).toStringAsFixed(1)}% ${_gstInclusive ? 'Inclusive' : 'Exclusive'})\nNet Base: ${formatInr(r.netBasePaise)}\n$taxLine\nTotal GST: ${formatInr(r.gstPaise)}\nGross Payable: ${formatInr(r.totalGrossPaise)}';
      case _CalcKind.emi:
        final r = _safeEmi();
        if (r == null) return 'Loan EMI Calculation';
        return 'Loan Amount: ${formatInr(r.principalPaise, compactWhole: true)}\nRate: ${_emiRatePct.toStringAsFixed(2)}% p.a. | Tenure: ${r.tenureMonths} mos\nMonthly EMI: ${formatInr(r.emiPaise)}\nTotal Interest: ${formatInr(r.totalInterestPaise)}\nTotal Payable: ${formatInr(r.totalPayablePaise)}';
      case _CalcKind.cgpa:
        final r = calculateCgpa(subjects: _subjects, percentMultiplier: _cgpaMultiplier);
        return 'Weighted CGPA: ${r.cgpa.toStringAsFixed(2)} (${r.totalCredits.toStringAsFixed(1)} credits)\nEquivalent % (${_cgpaMultiplier}x): ${r.equivalentPercent.toStringAsFixed(2)}%\nDivision: ${r.divisionLabel}';
      case _CalcKind.percent:
        final r = _safePercent();
        return r == null ? 'Percentage Calculation' : '${r.formulaText}${r.divisionBadge != null ? '\n${r.divisionBadge}' : ''}';
      case _CalcKind.dateDiff:
        final r = calculateDateDifference(_diffStart, _diffEnd);
        return 'From ${_fmtDate(_diffStart)} to ${_fmtDate(_diffEnd)}\nSpan: ${r.years}Y ${r.months}M ${r.days}D (${r.totalDays} days)\nWorking Days (Mon-Fri): ${r.workingDaysMonFri} | (Mon-Sat): ${r.workingDaysMonSat}';
    }
  }

  AgeCalcResult? _safeAge() {
    try {
      final minY = _checkEligibility ? int.tryParse(_minAgeCtrl.text.trim()) : null;
      final maxY = _checkEligibility ? int.tryParse(_maxAgeCtrl.text.trim()) : null;
      return calculateExamAge(_dob, _asOn, minAgeYears: minY, maxAgeYears: maxY);
    } catch (_) {
      return null;
    }
  }

  GstCalcResult _safeGst() {
    final amtPaise = parseRupeesToPaise(_gstAmountCtrl.text.trim());
    return calculateGstPaise(
      amountPaise: amtPaise,
      gstRateBps: _gstRateBps,
      inclusive: _gstInclusive,
      interState: _gstInterState,
    );
  }

  LoanEmiResult? _safeEmi() {
    final pPaise = parseRupeesToPaise(_emiPrincipalCtrl.text.trim());
    if (pPaise <= 0) return null;
    final months = _emiTenureYears ? _emiTenureVal * 12 : _emiTenureVal;
    return calculateLoanEmi(
      principalPaise: pPaise,
      annualRateBps: (_emiRatePct * 100).round(),
      tenureMonths: months,
    );
  }

  PercentageCalcResult? _safePercent() {
    final a = double.tryParse(_pctACtrl.text.trim()) ?? 0;
    final b = double.tryParse(_pctBCtrl.text.trim()) ?? 0;
    try {
      return calculatePercentage(mode: _pctMode, a: a, b: b);
    } catch (_) {
      return null;
    }
  }

  (String headline, String subline, String badge) _heroSummary() {
    switch (_kind) {
      case _CalcKind.age:
        final r = _safeAge();
        if (r == null) return ('Invalid Date Range', 'DOB must be on or before Cutoff Date', 'AGE');
        return (
          '${r.years} Yrs · ${r.months} Mos · ${r.days} Days',
          '${r.totalDays} total days · Next birthday in ${r.nextBirthdayDays} day(s)',
          r.eligibilityStatus ?? 'AGE',
        );
      case _CalcKind.gst:
        final r = _safeGst();
        return (
          formatInr(r.totalGrossPaise),
          'Base ${formatInr(r.netBasePaise)} + GST ${formatInr(r.gstPaise)}',
          'GST ${(_gstRateBps / 100.0).toStringAsFixed(1)}%',
        );
      case _CalcKind.emi:
        final r = _safeEmi();
        if (r == null) return ('Enter Principal', 'Loan amount must be > ₹0', 'EMI');
        return (
          '${formatInr(r.emiPaise, compactWhole: true)} / mo',
          'Interest ${formatInr(r.totalInterestPaise, compactWhole: true)} · Total ${formatInr(r.totalPayablePaise, compactWhole: true)}',
          '${r.tenureMonths} MOS',
        );
      case _CalcKind.cgpa:
        final r = calculateCgpa(subjects: _subjects, percentMultiplier: _cgpaMultiplier);
        return (
          '${r.cgpa.toStringAsFixed(2)} CGPA',
          '${r.equivalentPercent.toStringAsFixed(2)}% (${_cgpaMultiplier}×) · ${r.divisionLabel}',
          '${r.totalCredits.toStringAsFixed(0)} CR',
        );
      case _CalcKind.percent:
        final r = _safePercent();
        if (r == null) return ('Enter Valid Values', 'Total divisor must be > 0', '%');
        return (
          r.headline,
          r.divisionBadge ?? r.formulaText,
          'CALC',
        );
      case _CalcKind.dateDiff:
        final r = calculateDateDifference(_diffStart, _diffEnd);
        return (
          '${r.years}Y · ${r.months}M · ${r.days}D',
          '${r.totalDays} days · ${r.workingDaysMonSat} Mon-Sat workdays',
          'DAYS',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final (headline, subline, badge) = _heroSummary();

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
                FilterChipPill(
                  'Copy',
                  false,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _buildShareSummary()));
                    _toast('Summary copied to clipboard');
                  },
                ),
                const SizedBox(width: 6),
                FilterChipPill(
                  'Share',
                  false,
                  onTap: () => PlatformFiles.shareText(_buildShareSummary()),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GlowSurface(
              colors: c.hero,
              radius: 20,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(badge, style: AppType.caption(Colors.white)),
                        ),
                        const Spacer(),
                        const MdiIcon(Mdi.chartBar, size: 20, color: Colors.white),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      headline,
                      style: AppType.title(Colors.white).copyWith(fontSize: 23),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subline,
                      style: AppType.small(Colors.white.withValues(alpha: 0.88)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in const [
                    (_CalcKind.age, 'Age Cutoff'),
                    (_CalcKind.gst, 'GST Tax'),
                    (_CalcKind.emi, 'Loan EMI'),
                    (_CalcKind.cgpa, 'CGPA ↔ %'),
                    (_CalcKind.percent, 'Percentage'),
                    (_CalcKind.dateDiff, 'Date Diff'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChipPill(
                        item.$2,
                        _kind == item.$1,
                        onTap: () => setState(() => _kind = item.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (_kind == _CalcKind.age) _buildAgeCalculator(c),
            if (_kind == _CalcKind.gst) _buildGstCalculator(c),
            if (_kind == _CalcKind.emi) _buildEmiCalculator(c),
            if (_kind == _CalcKind.cgpa) _buildCgpaCalculator(c),
            if (_kind == _CalcKind.percent) _buildPercentCalculator(c),
            if (_kind == _CalcKind.dateDiff) _buildDateDiffCalculator(c),
          ],
        ),
      ),
    );
  }

  Widget _buildAgeCalculator(AppPalette c) {
    final res = _safeAge();
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Dates & Exam Cutoff'),
        GroupCard(
          children: [
            ListRow(
              title: 'Date of Birth (DOB)',
              value: _fmtDate(_dob),
              chevron: true,
              onTap: () => _pickDate(
                initial: _dob,
                lastDate: DateTime.now(),
                onPicked: (d) => _dob = d,
              ),
            ),
            ListRow(
              title: 'Age As On / Cutoff Date',
              value: _fmtDate(_asOn),
              chevron: true,
              onTap: () => _pickDate(
                initial: _asOn,
                onPicked: (d) => _asOn = d,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilterChipPill(
                    'Today',
                    _fmtDate(_asOn) == _fmtDate(now),
                    onTap: () => setState(() => _asOn = now),
                  ),
                  FilterChipPill(
                    '01 Jan ${now.year + 1}',
                    _asOn.month == 1 && _asOn.day == 1 && _asOn.year == now.year + 1,
                    onTap: () => setState(() => _asOn = DateTime(now.year + 1, 1, 1)),
                  ),
                  FilterChipPill(
                    '01 Jul ${now.year}',
                    _asOn.month == 7 && _asOn.day == 1 && _asOn.year == now.year,
                    onTap: () => setState(() => _asOn = DateTime(now.year, 7, 1)),
                  ),
                  FilterChipPill(
                    '01 Aug ${now.year}',
                    _asOn.month == 8 && _asOn.day == 1 && _asOn.year == now.year,
                    onTap: () => setState(() => _asOn = DateTime(now.year, 8, 1)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Exam Age Limit Check'),
        GroupCard(
          children: [
            ListRow(
              title: 'Check Min / Max Eligibility',
              trailing: Switch(
                value: _checkEligibility,
                onChanged: (v) => setState(() => _checkEligibility = v),
              ),
            ),
            if (_checkEligibility)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minAgeCtrl,
                        keyboardType: TextInputType.number,
                        style: AppType.body(c.ink),
                        decoration: const InputDecoration(
                          labelText: 'Min Years',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _maxAgeCtrl,
                        keyboardType: TextInputType.number,
                        style: AppType.body(c.ink),
                        decoration: const InputDecoration(
                          labelText: 'Max Years',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (res != null) ...[
          const GroupLabel('Complete Breakdown'),
          GroupCard(
            children: [
              ListRow(title: 'Exact Age', value: '${res.years}Y ${res.months}M ${res.days}D'),
              ListRow(title: 'Total Months', value: '${res.totalMonths} mos'),
              ListRow(title: 'Total Weeks', value: '${res.totalWeeks} wks'),
              ListRow(title: 'Total Days Lived', value: '${res.totalDays} days'),
              ListRow(title: 'Next Birthday In', value: '${res.nextBirthdayDays} day(s)'),
              if (res.eligibilityStatus != null)
                ListRow(
                  title: 'Exam Status',
                  value: res.eligibilityStatus!,
                  titleColor: res.eligibilityStatus == 'Eligible' ? c.ink : c.accent,
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildGstCalculator(AppPalette c) {
    final res = _safeGst();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Amount & Tax Mode'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _gstAmountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  SegmentedPill<bool>(
                    items: const [
                      (false, 'Exclusive (+GST)'),
                      (true, 'Inclusive (Incl.)'),
                    ],
                    value: _gstInclusive,
                    onChanged: (v) => setState(() => _gstInclusive = v),
                  ),
                  const SizedBox(height: 10),
                  SegmentedPill<bool>(
                    items: const [
                      (false, 'Intra-State (CGST+SGST)'),
                      (true, 'Inter-State (IGST)'),
                    ],
                    value: _gstInterState,
                    onChanged: (v) => setState(() => _gstInterState = v),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('GST Slab', style: AppType.label(c.sub)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final pct in const [0, 5, 12, 18, 28])
                        FilterChipPill(
                          '$pct%',
                          _gstRateBps == pct * 100,
                          onTap: () => setState(() {
                            _gstRateBps = pct * 100;
                            _gstCustomRateCtrl.text = '$pct';
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _gstCustomRateCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Custom GST Rate (%)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      final r = double.tryParse(v.trim());
                      if (r != null && r >= 0 && r <= 100) {
                        setState(() => _gstRateBps = (r * 100).round());
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const GroupLabel('Tax Invoice Breakdown'),
        GroupCard(
          children: [
            ListRow(title: 'Taxable Base Amount', value: formatInr(res.netBasePaise)),
            if (!_gstInterState) ...[
              ListRow(
                title: 'CGST (${(_gstRateBps / 200.0).toStringAsFixed(2)}%)',
                value: formatInr(res.cgstPaise),
              ),
              ListRow(
                title: 'SGST (${(_gstRateBps / 200.0).toStringAsFixed(2)}%)',
                value: formatInr(res.sgstPaise),
              ),
            ] else
              ListRow(
                title: 'IGST (${(_gstRateBps / 100.0).toStringAsFixed(2)}%)',
                value: formatInr(res.igstPaise),
              ),
            ListRow(title: 'Total GST Tax', value: formatInr(res.gstPaise)),
            ListRow(
              title: 'Total Payable Amount',
              value: formatInr(res.totalGrossPaise),
              titleColor: c.accent,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmiCalculator(AppPalette c) {
    final res = _safeEmi();
    final principalRatio = (res == null || res.totalPayablePaise <= 0)
        ? 0.7
        : (res.principalPaise / res.totalPayablePaise).clamp(0.05, 0.98).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Loan Inputs'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _emiPrincipalCtrl,
                    keyboardType: TextInputType.number,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Loan Principal (₹)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final amt in const [
                        ('₹1L', '100000'),
                        ('₹3L', '300000'),
                        ('₹5L', '500000'),
                        ('₹10L', '1000000'),
                        ('₹25L', '2500000'),
                      ])
                        FilterChipPill(
                          amt.$1,
                          _emiPrincipalCtrl.text.trim() == amt.$2,
                          onTap: () => setState(() => _emiPrincipalCtrl.text = amt.$2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('Interest Rate (% p.a.)', style: AppType.label(c.ink)),
                      const Spacer(),
                      Text('${_emiRatePct.toStringAsFixed(1)}%', style: AppType.bold(c.accent)),
                    ],
                  ),
                  Slider(
                    value: _emiRatePct,
                    min: 0.0,
                    max: 24.0,
                    divisions: 48,
                    onChanged: (v) => setState(() => _emiRatePct = v),
                  ),
                  SegmentedPill<bool>(
                    items: const [(true, 'Years'), (false, 'Months')],
                    value: _emiTenureYears,
                    onChanged: (yrs) => setState(() {
                      if (yrs == _emiTenureYears) return;
                      _emiTenureYears = yrs;
                      _emiTenureVal = yrs
                          ? math.max(1, (_emiTenureVal / 12).round()).clamp(1, 30).toInt()
                          : (_emiTenureVal * 12).clamp(1, 360).toInt();
                    }),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text('Tenure', style: AppType.label(c.ink)),
                      const Spacer(),
                      Text(
                        '$_emiTenureVal ${_emiTenureYears ? 'Years' : 'Months'}',
                        style: AppType.bold(c.ink),
                      ),
                    ],
                  ),
                  Slider(
                    value: _emiTenureVal.toDouble(),
                    min: 1,
                    max: _emiTenureYears ? 30 : 360,
                    divisions: _emiTenureYears ? 29 : 71,
                    onChanged: (v) => setState(() => _emiTenureVal = v.round()),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (res != null) ...[
          const GroupLabel('Principal vs Interest Split'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Row(
                        children: [
                          Expanded(
                            flex: (principalRatio * 100).round().clamp(1, 99).toInt(),
                            child: Container(height: 10, color: c.ink),
                          ),
                          Expanded(
                            flex: ((1 - principalRatio) * 100).round().clamp(1, 99).toInt(),
                            child: Container(height: 10, color: c.accent),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          'Principal: ${(principalRatio * 100).toStringAsFixed(0)}%',
                          style: AppType.small(c.ink),
                        ),
                        const Spacer(),
                        Text(
                          'Interest: ${((1 - principalRatio) * 100).toStringAsFixed(0)}%',
                          style: AppType.small(c.accent),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ListRow(
                title: 'Monthly EMI',
                value: formatInr(res.emiPaise, compactWhole: true),
                titleColor: c.accent,
              ),
              ListRow(
                title: 'Total Interest',
                value: formatInr(res.totalInterestPaise, compactWhole: true),
              ),
              ListRow(
                title: 'Total Payable',
                value: formatInr(res.totalPayablePaise, compactWhole: true),
              ),
              ListRow(
                title: _showSchedule ? 'Hide Yearly Schedule' : 'View Yearly Amortization (${res.yearlySchedule.length} Yrs)',
                chevron: true,
                onTap: () => setState(() => _showSchedule = !_showSchedule),
              ),
              if (_showSchedule)
                for (final row in res.yearlySchedule)
                  ListRow(
                    title: 'Year ${row.yearIndex}',
                    subtitle:
                        'Prin: ${formatInr(row.principalPaidPaise, compactWhole: true)} · Int: ${formatInr(row.interestPaidPaise, compactWhole: true)}',
                    value: 'Bal ${formatInr(row.closingBalancePaise, compactWhole: true)}',
                  ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildCgpaCalculator(AppPalette c) {
    final quickCgpa = double.tryParse(_quickCgpaCtrl.text.trim()) ?? 0.0;
    final quickPct = (quickCgpa * _cgpaMultiplier).clamp(0.0, 100.0).toDouble();
    final res = calculateCgpa(subjects: _subjects, percentMultiplier: _cgpaMultiplier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Instant CGPA to Percentage'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _quickCgpaCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Enter CGPA (0–10)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Equivalent %', style: AppType.caption(c.sub)),
                              Text('${quickPct.toStringAsFixed(2)}%', style: AppType.bold(c.accent)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedPill<double>(
                    items: const [
                      (9.5, '9.5× (CBSE / AICTE)'),
                      (10.0, '10.0× (Direct)'),
                    ],
                    value: _cgpaMultiplier,
                    onChanged: (v) => setState(() => _cgpaMultiplier = v),
                  ),
                ],
              ),
            ),
          ],
        ),
        GroupLabel(
          'Semester Subjects (${_subjects.length})',
          actionLabel: '+ Add Subject',
          onAction: () => setState(
            () => _subjects.add(
              CgpaSubject(
                name: 'Subject ${_subjects.length + 1}',
                credits: 3,
                gradePoint: 8.0,
              ),
            ),
          ),
        ),
        GroupCard(
          children: [
            for (var i = 0; i < _subjects.length; i++)
              ListRow(
                title: _subjects[i].name,
                subtitle: 'Credits: ${_subjects[i].credits.toStringAsFixed(0)} · Grade Pt: ${_subjects[i].gradePoint.toStringAsFixed(0)}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButton<double>(
                      value: _subjects[i].gradePoint,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final e in indianGradeScale.entries)
                          DropdownMenuItem(value: e.value, child: Text(e.key)),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _subjects[i] = _subjects[i].copyWith(gradePoint: val));
                        }
                      },
                    ),
                    if (_subjects.length > 1)
                      IconButton(
                        onPressed: () => setState(() => _subjects.removeAt(i)),
                        icon: MdiIcon(Mdi.deleteOutline, size: 19, color: c.accent),
                      ),
                  ],
                ),
              ),
            ListRow(
              title: 'Weighted SGPA / CGPA',
              value: '${res.cgpa.toStringAsFixed(2)} (${res.equivalentPercent.toStringAsFixed(2)}%)',
              titleColor: c.accent,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPercentCalculator(AppPalette c) {
    final res = _safePercent();
    final (labelA, labelB) = switch (_pctMode) {
      PercentageMode.ofNumber => ('Percentage (%)', 'Of Number'),
      PercentageMode.marksScore => ('Marks Obtained', 'Total Marks'),
      PercentageMode.increase => ('Original Value', 'New Value'),
      PercentageMode.decrease => ('Original Price (₹)', 'Discount (%)'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Calculation Mode'),
        SegmentedPill<PercentageMode>(
          items: const [
            (PercentageMode.marksScore, 'Marks %'),
            (PercentageMode.ofNumber, 'X% of Y'),
            (PercentageMode.increase, '% Change'),
            (PercentageMode.decrease, 'Discount'),
          ],
          value: _pctMode,
          onChanged: (m) => setState(() => _pctMode = m),
        ),
        const SizedBox(height: 12),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _pctACtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: AppType.body(c.ink),
                      decoration: InputDecoration(
                        labelText: labelA,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _pctBCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: AppType.body(c.ink),
                      decoration: InputDecoration(
                        labelText: labelB,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
            if (res != null) ...[
              ListRow(title: 'Result', value: res.headline, titleColor: c.accent),
              ListRow(title: 'Formula', subtitle: res.formulaText),
              if (res.divisionBadge != null)
                ListRow(title: 'Indian Board Division', value: res.divisionBadge!),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildDateDiffCalculator(AppPalette c) {
    final res = calculateDateDifference(_diffStart, _diffEnd);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Select Date Span'),
        GroupCard(
          children: [
            ListRow(
              title: 'Start Date',
              value: _fmtDate(_diffStart),
              chevron: true,
              onTap: () => _pickDate(
                initial: _diffStart,
                onPicked: (d) => _diffStart = d,
              ),
            ),
            ListRow(
              title: 'End Date',
              value: _fmtDate(_diffEnd),
              chevron: true,
              onTap: () => _pickDate(
                initial: _diffEnd,
                onPicked: (d) => _diffEnd = d,
              ),
            ),
            ListRow(
              title: 'Swap Dates',
              leading: MdiIcon(Mdi.swapHorizontal, color: c.accent),
              onTap: () => setState(() {
                final tmp = _diffStart;
                _diffStart = _diffEnd;
                _diffEnd = tmp;
              }),
            ),
          ],
        ),
        const GroupLabel('Working Days & Duration'),
        GroupCard(
          children: [
            ListRow(title: 'Calendar Span', value: '${res.years}Y ${res.months}M ${res.days}D'),
            ListRow(title: 'Total Days', value: '${res.totalDays} days'),
            ListRow(title: 'Weeks + Days', value: '${res.weeks} wks ${res.remDays} days'),
            ListRow(title: 'Office Workdays (Mon–Fri)', value: '${res.workingDaysMonFri} days'),
            ListRow(title: 'CSC Workdays (Mon–Sat)', value: '${res.workingDaysMonSat} days'),
            ListRow(title: 'Sundays in Span', value: '${res.sundaysCount}'),
          ],
        ),
      ],
    );
  }
}
