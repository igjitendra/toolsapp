import 'dart:math' as math;
import 'dart:typed_data';

import 'models.dart';
import 'qr_ops.dart';

/// Pure-Dart Quick Utility Studio engine:
/// 1. WhatsApp Direct Chat, CSC Templates, Bulk Link Formatter & QR Card PNG
/// 2. Cryptographic Password & CSC PIN Generator + Entropy/Strength Evaluator
/// 3. Offline CPCT / SSC / CSC WPM & Accuracy Typing Speed Test Engine

// ─────────────────────────────────────────────────────────────────────────────
// 1. WHATSAPP DIRECT CHAT, TEMPLATES & BULK LINK BUILDER
// ─────────────────────────────────────────────────────────────────────────────

class CscWhatsappTemplate {
  final String id;
  final String title;
  final String message;

  const CscWhatsappTemplate({
    required this.id,
    required this.title,
    required this.message,
  });
}

const List<CscWhatsappTemplate> cscWhatsappTemplates = [
  CscWhatsappTemplate(
    id: 'doc_ready',
    title: 'Document Ready',
    message:
        'Namaste! Aapka document / certificate ready ho gaya hai. Kripya CSC Center se collect karein. Dhanyavaad.',
  ),
  CscWhatsappTemplate(
    id: 'khata_due',
    title: 'Payment Due Reminder',
    message:
        'Namaste! Aapka CSC service balance due hai. Kripya UPI ya cash dwara settlement karein. Dhanyavaad.',
  ),
  CscWhatsappTemplate(
    id: 'app_submitted',
    title: 'Application Submitted',
    message:
        'Namaste! Aapka online form successfully submit ho gaya hai. Status check karne ke liye receipt sambhal kar rakhein.',
  ),
  CscWhatsappTemplate(
    id: 'reverify',
    title: 'OTP / Document Required',
    message:
        'Namaste! Aapke aavedan me document verification / OTP ki avashyakta hai. Kripya jald center par sampark karein.',
  ),
];

/// Normalizes [rawPhone] with optional [countryCode] into clean E.164 digits (`wa.me` format).
String normalizeWhatsappPhone(String rawPhone, {String countryCode = '91'}) {
  final cc = countryCode.replaceAll(RegExp(r'[^0-9]'), '');
  var digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  }
  if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length == 10 && cc.isNotEmpty) {
    digits = '$cc$digits';
  }
  if (digits.length < 7 || digits.length > 15) {
    failUser('Enter a valid 10-digit mobile number or international digits.');
  }
  return digits;
}

String buildWhatsappUrl({
  required String rawPhone,
  String countryCode = '91',
  String message = '',
}) {
  final digits = normalizeWhatsappPhone(rawPhone, countryCode: countryCode);
  final msg = message.trim();
  if (msg.isEmpty) return 'https://wa.me/$digits';
  return 'https://wa.me/$digits?text=${Uri.encodeComponent(msg)}';
}

({List<({String phone, String url})> valid, int invalidCount})
    buildWhatsappBroadcastLinks(
  String rawBulkPhones, {
  String countryCode = '91',
  String message = '',
}) {
  final tokens = rawBulkPhones
      .split(RegExp(r'[\n,;]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final out = <({String phone, String url})>[];
  var invalid = 0;
  for (final tok in tokens) {
    try {
      final norm = normalizeWhatsappPhone(tok, countryCode: countryCode);
      out.add(
        (
          phone: norm,
          url: buildWhatsappUrl(rawPhone: tok, countryCode: countryCode, message: message),
        ),
      );
    } catch (_) {
      invalid++;
    }
  }
  return (valid: out, invalidCount: invalid);
}

/// Renders a branded Crimson/Dark-Red WhatsApp Quick Chat QR PNG reusing [renderQrPngBytes].
Uint8List buildWhatsappQrCardPng({
  required String rawPhone,
  String countryCode = '91',
  String message = '',
  String businessName = 'ProCsc Center',
}) {
  final url = buildWhatsappUrl(
    rawPhone: rawPhone,
    countryCode: countryCode,
    message: message,
  );
  return renderQrPngBytes(
    url,
    QrStudioConfig(
      sizePx: 600,
      fgHex: '#B91C1C',
      bgHex: '#FFFFFF',
      showBanner: true,
      bannerTitle: businessName.trim().isEmpty ? 'WhatsApp Direct' : businessName.trim(),
      bannerSubtitle: 'Scan to chat on WhatsApp',
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. SECURE PASSWORD & CSC PIN GENERATOR
// ─────────────────────────────────────────────────────────────────────────────

class PasswordOptions {
  final int length;
  final bool upper;
  final bool lower;
  final bool numbers;
  final bool symbols;
  final bool pronounceable;
  final bool pinOnly;
  final bool excludeSimilar;
  final bool excludeAmbiguous;

  const PasswordOptions({
    this.length = 14,
    this.upper = true,
    this.lower = true,
    this.numbers = true,
    this.symbols = true,
    this.pronounceable = false,
    this.pinOnly = false,
    this.excludeSimilar = true,
    this.excludeAmbiguous = true,
  });

  PasswordOptions copyWith({
    int? length,
    bool? upper,
    bool? lower,
    bool? numbers,
    bool? symbols,
    bool? pronounceable,
    bool? pinOnly,
    bool? excludeSimilar,
    bool? excludeAmbiguous,
  }) =>
      PasswordOptions(
        length: length ?? this.length,
        upper: upper ?? this.upper,
        lower: lower ?? this.lower,
        numbers: numbers ?? this.numbers,
        symbols: symbols ?? this.symbols,
        pronounceable: pronounceable ?? this.pronounceable,
        pinOnly: pinOnly ?? this.pinOnly,
        excludeSimilar: excludeSimilar ?? this.excludeSimilar,
        excludeAmbiguous: excludeAmbiguous ?? this.excludeAmbiguous,
      );
}

class PasswordResult {
  final String value;
  final double entropyBits;
  final String strengthLabel;

  const PasswordResult({
    required this.value,
    required this.entropyBits,
    required this.strengthLabel,
  });
}

const _upperChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _lowerChars = 'abcdefghijklmnopqrstuvwxyz';
const _numChars = '0123456789';
const _symChars = '!@#\$%^&*-_=+[]{}|;:,.<>?/';
const _similarSet = 'O0lI1';
const _ambigSet = r"{}[]()/'\`~;:,.<>";
const _consonants = 'bcdfghjklmnpqrstvwxyz';
const _vowels = 'aeiou';

String _filterChars(String raw, bool noSimilar, bool noAmbig) {
  final buf = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (noSimilar && _similarSet.contains(ch)) continue;
    if (noAmbig && _ambigSet.contains(ch)) continue;
    buf.write(ch);
  }
  return buf.toString();
}

({double bits, String label}) evaluatePasswordStrength(String pwd) {
  if (pwd.isEmpty) return (bits: 0.0, label: 'Weak');
  var pool = 0;
  if (RegExp(r'[a-z]').hasMatch(pwd)) pool += 26;
  if (RegExp(r'[A-Z]').hasMatch(pwd)) pool += 26;
  if (RegExp(r'[0-9]').hasMatch(pwd)) pool += 10;
  if (RegExp(r'[^a-zA-Z0-9]').hasMatch(pwd)) pool += 24;
  if (pool <= 0) pool = 10;
  final bits = pwd.length * (math.log(pool) / math.ln2);
  final label = switch (bits) {
    >= 80 => 'Very Strong',
    >= 58 => 'Strong',
    >= 38 => 'Moderate',
    _ => 'Weak',
  };
  return (bits: bits, label: label);
}

PasswordResult generatePassword([PasswordOptions opts = const PasswordOptions()]) {
  final rng = math.Random.secure();
  final len = opts.length.clamp(4, 48).toInt();

  if (opts.pinOnly) {
    final buf = StringBuffer();
    for (var i = 0; i < len; i++) {
      buf.write(rng.nextInt(10));
    }
    final pin = buf.toString();
    final st = evaluatePasswordStrength(pin);
    return PasswordResult(value: pin, entropyBits: st.bits, strengthLabel: st.label);
  }

  if (opts.pronounceable) {
    final buf = StringBuffer();
    for (var i = 0; i < len; i++) {
      var ch = (i % 2 == 0)
          ? _consonants[rng.nextInt(_consonants.length)]
          : _vowels[rng.nextInt(_vowels.length)];
      if (opts.upper && i == 0) ch = ch.toUpperCase();
      buf.write(ch);
    }
    var out = buf.toString();
    if (opts.numbers && len >= 6) {
      out = '${out.substring(0, len - 2)}${10 + rng.nextInt(89)}';
    }
    if (opts.symbols && len >= 8) {
      out = '${out.substring(0, len - 1)}@';
    }
    final st = evaluatePasswordStrength(out);
    return PasswordResult(value: out, entropyBits: st.bits, strengthLabel: st.label);
  }

  final buckets = <String>[];
  if (opts.upper) {
    final u = _filterChars(_upperChars, opts.excludeSimilar, opts.excludeAmbiguous);
    if (u.isNotEmpty) buckets.add(u);
  }
  if (opts.lower) {
    final l = _filterChars(_lowerChars, opts.excludeSimilar, opts.excludeAmbiguous);
    if (l.isNotEmpty) buckets.add(l);
  }
  if (opts.numbers) {
    final n = _filterChars(_numChars, opts.excludeSimilar, opts.excludeAmbiguous);
    if (n.isNotEmpty) buckets.add(n);
  }
  if (opts.symbols) {
    final s = _filterChars(_symChars, opts.excludeSimilar, opts.excludeAmbiguous);
    if (s.isNotEmpty) buckets.add(s);
  }
  if (buckets.isEmpty) {
    failUser('Enable at least one character class (Letters, Numbers, or Symbols).');
  }

  final combined = buckets.join();
  final chars = <String>[];
  for (final b in buckets) {
    if (chars.length < len) {
      chars.add(b[rng.nextInt(b.length)]);
    }
  }
  while (chars.length < len) {
    chars.add(combined[rng.nextInt(combined.length)]);
  }
  chars.shuffle(rng);
  final out = chars.join();
  final st = evaluatePasswordStrength(out);
  return PasswordResult(value: out, entropyBits: st.bits, strengthLabel: st.label);
}

List<PasswordResult> generatePasswordBatch(
  PasswordOptions opts, {
  int count = 5,
}) =>
    [for (var i = 0; i < count.clamp(1, 20).toInt(); i++) generatePassword(opts)];

// ─────────────────────────────────────────────────────────────────────────────
// 3. CPCT / SSC / CSC TYPING SPEED TEST ENGINE
// ─────────────────────────────────────────────────────────────────────────────

const List<String> typingTestPassages = [
  'The Government of India has launched digital initiatives to make public services accessible to citizens in rural areas through Common Service Centres. People apply for certificates, pay utility bills, and use banking facilities without travelling long distances.',
  'With the growth of unified digital payments, customers can transfer money safely using mobile devices within seconds. This convenience has encouraged citizens to adopt cashless transactions and build transparent local records across small businesses.',
  'Agriculture supports millions of families across India. Farmers increasingly check weather forecasts, soil testing reports, and market price updates to plan harvests better and secure fair value for every crop season.',
  'Strong communication and accurate typing speed are vital skills for computer operators and government exam candidates. Regular daily practice improves focus, lowers error rates, and boosts overall net speed during timed examinations.',
];

class TypingMetrics {
  final int grossWpm;
  final int netWpm;
  final double accuracyPct;
  final int correctChars;
  final int wrongChars;
  final int totalTyped;

  const TypingMetrics({
    required this.grossWpm,
    required this.netWpm,
    required this.accuracyPct,
    required this.correctChars,
    required this.wrongChars,
    required this.totalTyped,
  });
}

TypingMetrics evaluateTypingSession({
  required String targetText,
  required String typedText,
  required int elapsedSeconds,
}) {
  final total = typedText.length;
  if (total == 0) {
    return const TypingMetrics(
      grossWpm: 0,
      netWpm: 0,
      accuracyPct: 100.0,
      correctChars: 0,
      wrongChars: 0,
      totalTyped: 0,
    );
  }

  var correct = 0;
  var wrong = 0;
  for (var i = 0; i < total; i++) {
    if (i < targetText.length && typedText[i] == targetText[i]) {
      correct++;
    } else {
      wrong++;
    }
  }

  final minutes = math.max(1, elapsedSeconds) / 60.0;
  final gross = ((total / 5.0) / minutes).round();
  final net = math.max(0, (((correct - wrong) / 5.0) / minutes).round());
  final acc = (correct / total) * 100.0;

  return TypingMetrics(
    grossWpm: gross,
    netWpm: net,
    accuracyPct: acc,
    correctChars: correct,
    wrongChars: wrong,
    totalTyped: total,
  );
}
