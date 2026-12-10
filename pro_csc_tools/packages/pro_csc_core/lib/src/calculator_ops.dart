import 'dart:math' as math;

import 'erp_models.dart';
import 'models.dart';

/// Pure-Dart CSC Calculators Suite engine (`age`, `dateDiff`, `gst`, `loanEmi`,
/// `percentage`, and `cgpa`) adhering strictly to integer-paise monetary rules.

// ─────────────────────────────────────────────────────────────────────────────
// 1. EXAM AGE & CUTOFF CALCULATOR
// ─────────────────────────────────────────────────────────────────────────────

class AgeCalcResult {
  final int years;
  final int months;
  final int days;
  final int totalMonths;
  final int totalWeeks;
  final int totalDays;
  final int nextBirthdayDays;
  final String? eligibilityStatus; // 'Eligible' | 'Under-Age' | 'Over-Age'

  const AgeCalcResult({
    required this.years,
    required this.months,
    required this.days,
    required this.totalMonths,
    required this.totalWeeks,
    required this.totalDays,
    required this.nextBirthdayDays,
    this.eligibilityStatus,
  });
}

int _daysInMonthUtc(int year, int month) => DateTime.utc(year, month + 1, 0).day;

DateTime _safeDateUtc(int year, int month, int day) {
  final maxD = _daysInMonthUtc(year, month);
  return DateTime.utc(year, month, day.clamp(1, maxD).toInt());
}

AgeCalcResult calculateExamAge(
  DateTime dob,
  DateTime asOn, {
  int? minAgeYears,
  int? maxAgeYears,
}) {
  final b = DateTime.utc(dob.year, dob.month, dob.day);
  final t = DateTime.utc(asOn.year, asOn.month, asOn.day);
  if (b.isAfter(t)) {
    failUser('Date of Birth cannot be after the Cutoff Date.');
  }

  var y = t.year - b.year;
  var m = t.month - b.month;
  var d = t.day - b.day;

  if (d < 0) {
    m--;
    final prevMonth = t.month == 1 ? 12 : t.month - 1;
    final prevYear = t.month == 1 ? t.year - 1 : t.year;
    d += _daysInMonthUtc(prevYear, prevMonth);
  }
  if (m < 0) {
    y--;
    m += 12;
  }

  final totalDays = t.difference(b).inDays;
  final totalMonths = y * 12 + m;
  final totalWeeks = totalDays ~/ 7;

  var nextBday = _safeDateUtc(t.year, b.month, b.day);
  if (!nextBday.isAfter(t)) {
    nextBday = _safeDateUtc(t.year + 1, b.month, b.day);
  }
  final nextBirthdayDays = nextBday.difference(t).inDays;

  String? status;
  if (minAgeYears != null || maxAgeYears != null) {
    if (minAgeYears != null && y < minAgeYears) {
      status = 'Under-Age (Min $minAgeYears yrs)';
    } else if (maxAgeYears != null && (y > maxAgeYears || (y == maxAgeYears && (m > 0 || d > 0)))) {
      status = 'Over-Age (Max $maxAgeYears yrs)';
    } else {
      status = 'Eligible';
    }
  }

  return AgeCalcResult(
    years: y,
    months: m,
    days: d,
    totalMonths: totalMonths,
    totalWeeks: totalWeeks,
    totalDays: totalDays,
    nextBirthdayDays: nextBirthdayDays,
    eligibilityStatus: status,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. DATE DIFFERENCE & WORKING DAYS CALCULATOR
// ─────────────────────────────────────────────────────────────────────────────

class DateDiffResult {
  final int years;
  final int months;
  final int days;
  final int totalDays;
  final int weeks;
  final int remDays;
  final int workingDaysMonFri;
  final int workingDaysMonSat;
  final int sundaysCount;
  final bool swapped;

  const DateDiffResult({
    required this.years,
    required this.months,
    required this.days,
    required this.totalDays,
    required this.weeks,
    required this.remDays,
    required this.workingDaysMonFri,
    required this.workingDaysMonSat,
    required this.sundaysCount,
    this.swapped = false,
  });
}

DateDiffResult calculateDateDifference(DateTime start, DateTime end) {
  var a = DateTime.utc(start.year, start.month, start.day);
  var b = DateTime.utc(end.year, end.month, end.day);
  var swapped = false;
  if (a.isAfter(b)) {
    final tmp = a;
    a = b;
    b = tmp;
    swapped = true;
  }

  final age = calculateExamAge(a, b);
  final totalDays = b.difference(a).inDays;
  final spanDaysInclusive = totalDays + 1;

  // Fast O(1) weekday & Sunday count across full weeks + remainder
  final fullWeeks = spanDaysInclusive ~/ 7;
  final rem = spanDaysInclusive % 7;
  var monFri = fullWeeks * 5;
  var monSat = fullWeeks * 6;
  var sundays = fullWeeks;

  for (var i = 0; i < rem; i++) {
    final wd = a.add(Duration(days: i)).weekday; // 1=Mon..7=Sun
    if (wd == DateTime.sunday) {
      sundays++;
    } else {
      monSat++;
      if (wd != DateTime.saturday) {
        monFri++;
      }
    }
  }

  return DateDiffResult(
    years: age.years,
    months: age.months,
    days: age.days,
    totalDays: totalDays,
    weeks: totalDays ~/ 7,
    remDays: totalDays % 7,
    workingDaysMonFri: monFri,
    workingDaysMonSat: monSat,
    sundaysCount: sundays,
    swapped: swapped,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. INDIAN GST CALCULATOR (INTEGER PAISE STRICT)
// ─────────────────────────────────────────────────────────────────────────────

class GstCalcResult {
  final int netBasePaise;
  final int gstPaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int totalGrossPaise;
  final int gstRateBps;
  final bool inclusive;
  final bool interState;

  const GstCalcResult({
    required this.netBasePaise,
    required this.gstPaise,
    required this.cgstPaise,
    required this.sgstPaise,
    required this.igstPaise,
    required this.totalGrossPaise,
    required this.gstRateBps,
    required this.inclusive,
    required this.interState,
  });
}

GstCalcResult calculateGstPaise({
  required int amountPaise,
  required int gstRateBps,
  bool inclusive = false,
  bool interState = false,
}) {
  if (amountPaise < 0) failUser('Amount cannot be negative.');
  final safeRate = gstRateBps.clamp(0, 10000).toInt();

  final int netBase;
  final int totalGross;
  final int gst;

  if (!inclusive) {
    netBase = amountPaise;
    gst = computeTaxPaise(netBase, safeRate);
    totalGross = netBase + gst;
  } else {
    totalGross = amountPaise;
    final denom = 10000 + safeRate;
    netBase = (amountPaise * 10000 + denom ~/ 2) ~/ denom;
    gst = totalGross - netBase;
  }

  final (cgst, sgst) = interState ? (0, 0) : splitCgstSgst(gst);
  final igst = interState ? gst : 0;

  return GstCalcResult(
    netBasePaise: netBase,
    gstPaise: gst,
    cgstPaise: cgst,
    sgstPaise: sgst,
    igstPaise: igst,
    totalGrossPaise: totalGross,
    gstRateBps: safeRate,
    inclusive: inclusive,
    interState: interState,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 4. LOAN EMI & AMORTIZATION CALCULATOR (INTEGER PAISE STRICT)
// ─────────────────────────────────────────────────────────────────────────────

class LoanYearSummary {
  final int yearIndex;
  final int principalPaidPaise;
  final int interestPaidPaise;
  final int totalPaidPaise;
  final int closingBalancePaise;

  const LoanYearSummary({
    required this.yearIndex,
    required this.principalPaidPaise,
    required this.interestPaidPaise,
    required this.totalPaidPaise,
    required this.closingBalancePaise,
  });
}

class LoanEmiResult {
  final int principalPaise;
  final int annualRateBps;
  final int tenureMonths;
  final int emiPaise;
  final int totalInterestPaise;
  final int totalPayablePaise;
  final List<LoanYearSummary> yearlySchedule;

  const LoanEmiResult({
    required this.principalPaise,
    required this.annualRateBps,
    required this.tenureMonths,
    required this.emiPaise,
    required this.totalInterestPaise,
    required this.totalPayablePaise,
    required this.yearlySchedule,
  });
}

LoanEmiResult calculateLoanEmi({
  required int principalPaise,
  required int annualRateBps,
  required int tenureMonths,
}) {
  if (principalPaise <= 0) failUser('Loan amount must be greater than zero.');
  final n = tenureMonths.clamp(1, 600).toInt();
  final rateBps = annualRateBps.clamp(0, 10000).toInt();

  final int emi;
  if (rateBps == 0) {
    emi = (principalPaise + n ~/ 2) ~/ n;
  } else {
    final monthlyRate = (rateBps / 10000.0) / 12.0;
    final factor = math.pow(1.0 + monthlyRate, n);
    emi = ((principalPaise * monthlyRate * factor) / (factor - 1.0)).round();
  }

  var balance = principalPaise;
  var totalInterest = 0;
  var totalPrincipalPaid = 0;
  final years = <LoanYearSummary>[];

  var yearPrincipal = 0;
  var yearInterest = 0;

  for (var m = 1; m <= n; m++) {
    final interest = rateBps == 0
        ? 0
        : ((balance * (rateBps / 12.0)) + 5000) ~/ 10000;
    var principalPart = emi - interest;
    if (m == n || principalPart > balance) {
      principalPart = balance;
    }
    balance -= principalPart;
    yearPrincipal += principalPart;
    yearInterest += interest;
    totalPrincipalPaid += principalPart;
    totalInterest += interest;

    if (m % 12 == 0 || m == n) {
      years.add(
        LoanYearSummary(
          yearIndex: ((m - 1) ~/ 12) + 1,
          principalPaidPaise: yearPrincipal,
          interestPaidPaise: yearInterest,
          totalPaidPaise: yearPrincipal + yearInterest,
          closingBalancePaise: balance,
        ),
      );
      yearPrincipal = 0;
      yearInterest = 0;
    }
  }

  return LoanEmiResult(
    principalPaise: principalPaise,
    annualRateBps: rateBps,
    tenureMonths: n,
    emiPaise: emi,
    totalInterestPaise: totalInterest,
    totalPayablePaise: totalPrincipalPaid + totalInterest,
    yearlySchedule: years,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 5. PERCENTAGE & INDIAN EXAM MARKS CALCULATOR
// ─────────────────────────────────────────────────────────────────────────────

enum PercentageMode { ofNumber, marksScore, increase, decrease }

class PercentageCalcResult {
  final double primaryValue;
  final double secondaryValue; // e.g., new value or delta
  final String headline;
  final String formulaText;
  final String? divisionBadge;

  const PercentageCalcResult({
    required this.primaryValue,
    required this.secondaryValue,
    required this.headline,
    required this.formulaText,
    this.divisionBadge,
  });
}

String _indianDivisionForPercent(double pct) {
  if (pct >= 75.0) return 'Distinction (>= 75%)';
  if (pct >= 60.0) return '1st Division (>= 60%)';
  if (pct >= 45.0) return '2nd Division (>= 45%)';
  if (pct >= 33.0) return '3rd Division / Pass (>= 33%)';
  return 'Below Pass (< 33%)';
}

PercentageCalcResult calculatePercentage({
  required PercentageMode mode,
  required double a,
  required double b,
}) {
  switch (mode) {
    case PercentageMode.ofNumber:
      final val = (a * b) / 100.0;
      return PercentageCalcResult(
        primaryValue: val,
        secondaryValue: b + val,
        headline: '${val.toStringAsFixed(2)}',
        formulaText: '${a.toStringAsFixed(2)}% of ${b.toStringAsFixed(2)} = ${val.toStringAsFixed(2)}',
      );
    case PercentageMode.marksScore:
      if (b <= 0) failUser('Total marks must be greater than zero.');
      final pct = (a / b) * 100.0;
      return PercentageCalcResult(
        primaryValue: pct,
        secondaryValue: a,
        headline: '${pct.toStringAsFixed(2)}%',
        formulaText: '(${a.toStringAsFixed(1)} ÷ ${b.toStringAsFixed(1)}) × 100 = ${pct.toStringAsFixed(2)}%',
        divisionBadge: _indianDivisionForPercent(pct),
      );
    case PercentageMode.increase:
      if (a == 0) failUser('Starting value cannot be zero.');
      final delta = b - a;
      final pct = (delta / a) * 100.0;
      return PercentageCalcResult(
        primaryValue: pct,
        secondaryValue: delta,
        headline: '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%',
        formulaText: 'Change ${delta.toStringAsFixed(2)} on ${a.toStringAsFixed(2)}',
      );
    case PercentageMode.decrease:
      final discount = (a * b) / 100.0;
      final finalVal = a - discount;
      return PercentageCalcResult(
        primaryValue: finalVal,
        secondaryValue: discount,
        headline: finalVal.toStringAsFixed(2),
        formulaText: '${a.toStringAsFixed(2)} − ${b.toStringAsFixed(2)}% (${discount.toStringAsFixed(2)})',
      );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 6. CGPA / GPA & GRADE CONVERTER
// ─────────────────────────────────────────────────────────────────────────────

const Map<String, double> indianGradeScale = {
  'O (10)': 10.0,
  'A+ (9)': 9.0,
  'A (8)': 8.0,
  'B+ (7)': 7.0,
  'B (6)': 6.0,
  'C (5)': 5.0,
  'P (4)': 4.0,
  'F (0)': 0.0,
};

class CgpaSubject {
  final String name;
  final double credits;
  final double gradePoint;

  const CgpaSubject({
    required this.name,
    required this.credits,
    required this.gradePoint,
  });

  CgpaSubject copyWith({String? name, double? credits, double? gradePoint}) =>
      CgpaSubject(
        name: name ?? this.name,
        credits: credits ?? this.credits,
        gradePoint: gradePoint ?? this.gradePoint,
      );
}

class CgpaCalcResult {
  final double cgpa;
  final double totalCredits;
  final double equivalentPercent;
  final String divisionLabel;

  const CgpaCalcResult({
    required this.cgpa,
    required this.totalCredits,
    required this.equivalentPercent,
    required this.divisionLabel,
  });
}

CgpaCalcResult calculateCgpa({
  required List<CgpaSubject> subjects,
  double percentMultiplier = 9.5,
}) {
  var totalCredits = 0.0;
  var weighted = 0.0;
  for (final s in subjects) {
    if (s.credits <= 0) continue;
    totalCredits += s.credits;
    weighted += s.credits * s.gradePoint.clamp(0.0, 10.0).toDouble();
  }
  final cgpa = totalCredits > 0 ? weighted / totalCredits : 0.0;
  final pct = (cgpa * percentMultiplier).clamp(0.0, 100.0).toDouble();
  return CgpaCalcResult(
    cgpa: cgpa,
    totalCredits: totalCredits,
    equivalentPercent: pct,
    divisionLabel: _indianDivisionForPercent(pct),
  );
}
