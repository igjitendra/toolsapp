import 'dart:math' as math;

import 'models.dart';

/// Standard portrait page sizes in PDF points (1 pt = 1/72 inch).
const Map<String, (double, double)> standardPageSizes = {
  'A4': (595.28, 841.89),
  'A5': (419.53, 595.28),
  'Letter': (612.0, 792.0),
  'Legal': (612.0, 1008.0),
};

const (double, double) a4Size = (595.28, 841.89);

const Map<String, String> scanKindLabels = {
  'whiteboard': 'Whiteboard',
  'book': 'Book',
  'doc': 'Document',
  'id': 'ID card',
  'card': 'Business card',
};

const List<(String, String)> scanFilters = [
  ('original', 'Original color'),
  ('auto', 'Auto-color'),
  ('light', 'Light text'),
  ('gray', 'Grayscale'),
  ('whiteboard', 'Whiteboard'),
];

const List<(String, String)> scanPageSizes = [
  ('fit', 'Original size'),
  ('A4-portrait', 'A4 Portrait'),
  ('A4-landscape', 'A4 Landscape'),
  ('A5-portrait', 'A5 Portrait'),
  ('A5-landscape', 'A5 Landscape'),
  ('Letter-portrait', 'Letter Portrait'),
  ('Letter-landscape', 'Letter Landscape'),
  ('Legal-portrait', 'Legal Portrait'),
  ('Legal-landscape', 'Legal Landscape'),
];

/// Parses `"1-3, 5, 8-"` against [pageCount] into 0-based page index groups.
List<List<int>> parseRanges(String str, int pageCount) {
  if (pageCount <= 0) failUser('This PDF has no pages.');
  final parts = str
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) failUser('Enter page ranges, e.g. 1-3, 5');
  return parts.map((part) {
    final ab = part.split('-').map((s) => s.trim()).toList();
    if (ab.length > 2 || ab[0].isEmpty) {
      failUser('Invalid range "$part". Use e.g. 1-3, 5.');
    }
    final rawStart = int.tryParse(ab[0]);
    if (rawStart == null) failUser('Invalid range "$part".');
    int? rawEnd;
    if (ab.length == 2 && ab[1].isNotEmpty) {
      rawEnd = int.tryParse(ab[1]);
      if (rawEnd == null) failUser('Invalid range "$part".');
    }
    final start = math.max(1, rawStart);
    final end = math.min(
      pageCount,
      ab.length < 2 ? start : (rawEnd ?? pageCount),
    );
    if (rawStart < 1 || start > end) {
      failUser('"$part" is outside pages 1–$pageCount');
    }
    return [for (var p = start - 1; p < end; p++) p];
  }).toList();
}

/// Converts a display-space normalized `[x, y, w, h]` box (y from top) back to
/// stored PDF page fractions (y from bottom) accounting for `/Rotate`.
List<double> unrotateBox(List<double> box, int rot) {
  final x = box[0];
  final y = box[1];
  final w = box[2];
  final h = box[3];
  return switch (((rot % 360) + 360) % 360) {
    90 => [y, x, h, w],
    180 => [1 - x - w, y, w, h],
    270 => [1 - y - h, 1 - x - w, h, w],
    _ => [x, 1 - y - h, w, h],
  };
}

class Placement {
  final double x;
  final double y;
  final double w;
  final double h;
  const Placement(this.x, this.y, this.w, this.h);
}

Placement placeOnPage(List<double> rect, int rot, double width, double height) {
  final u = unrotateBox(rect, rot);
  final x = u[0] * width;
  final y = u[1] * height;
  final rw = u[2] * width;
  final rh = u[3] * height;
  return switch (((rot % 360) + 360) % 360) {
    90 => Placement(x + rw, y, rh, rw),
    180 => Placement(x + rw, y + rh, rw, rh),
    270 => Placement(x, y + rh, rh, rw),
    _ => Placement(x, y, rw, rh),
  };
}

class TurnedPlacement {
  final double x;
  final double y;
  final double rotateDeg;
  const TurnedPlacement(this.x, this.y, this.rotateDeg);
}

TurnedPlacement placeTurned(
  double x,
  double y,
  double w,
  double h,
  double oy,
  double angleDeg,
  int rot,
  double storedW,
  double storedH,
) {
  final normRot = ((rot % 360) + 360) % 360;
  final dw = normRot % 180 != 0 ? storedH : storedW;
  final dh = normRot % 180 != 0 ? storedW : storedH;
  final cx = x * dw + w / 2;
  final cy = dh - y * dh - h / 2;
  final t = -angleDeg * math.pi / 180;
  final lx = -w / 2;
  final ly = oy - h / 2;
  final rx = cx + lx * math.cos(t) - ly * math.sin(t);
  final ry = cy + lx * math.sin(t) + ly * math.cos(t);
  final (u, v) = switch (normRot) {
    90 => (storedW - ry, rx),
    180 => (storedW - rx, storedH - ry),
    270 => (ry, storedH - rx),
    _ => (rx, ry),
  };
  return TurnedPlacement(u, v, normRot - angleDeg);
}

/// Folds characters unsupported by WinAnsi/Helvetica Type1 fonts.
String winAnsi(String s) {
  final replaced = s
      .replaceAll(RegExp('[‘’]'), "'")
      .replaceAll(RegExp('[“”]'), '"')
      .replaceAll(RegExp('[–—]'), '-')
      .replaceAll(RegExp(r'₹\s?'), 'Rs. ');
  final buf = StringBuffer();
  for (final code in replaced.runes) {
    if ((code >= 0x20 && code <= 0x7E) || (code >= 0xA0 && code <= 0xFF)) {
      buf.writeCharCode(code);
    }
  }
  return buf.toString();
}

class WatermarkLayout {
  final double angleRad;
  final double fontSize;
  final double textWidth;
  const WatermarkLayout(this.angleRad, this.fontSize, this.textWidth);
}

WatermarkLayout watermarkLayout(
  String text,
  double width,
  double height,
  double scale,
) {
  // Approximate Helvetica-Bold average advance ratio (~0.62 em per char).
  final w1 = math.max(0.5, text.length * 0.62);
  final k = scale > 0 ? scale : 1.0;
  final diag = math.sqrt(width * width + height * height);
  final size = math.min(110.0 * k, diag * 0.65 * k / w1);
  return WatermarkLayout(math.atan2(height, width), size, w1 * size);
}

const double _isoCardW = 85.6 * 2.8346;
const double _scanMargin = 24.0;
const ScanCrop _fullCrop = ScanCrop(0, 0, 1, 1);

/// Computes PDF sheet layout for scanned pages (`doc`, `book`, `id`, `card`, `whiteboard`).
List<ScanSheet> layoutScanPage(
  String kind,
  String size,
  List<(int, int)> imgs,
) {
  if (imgs.isEmpty) return const [];
  final fw = imgs.first.$1.toDouble();
  final fh = imgs.first.$2.toDouble();
  (double, double)? paper;
  if (size != 'fit') {
    final parts = size.split('-');
    final name = parts[0];
    final orient = parts.length > 1 ? parts[1] : 'portrait';
    final (a, b) = standardPageSizes[name] ?? a4Size;
    paper = orient == 'landscape' ? (b, a) : (a, b);
  }

  ScanSheet single(
    ScanCrop crop,
    double aw,
    double ah, {
    double fitW = 595.28,
  }) {
    if (paper == null) {
      return ScanSheet(
        fitW,
        fitW * ah / aw,
        [ScanPlaced(0, crop, 0, 0, fitW, fitW * ah / aw)],
      );
    }
    final (w, h) = paper;
    final k = math.min((w - 2 * _scanMargin) / aw, (h - 2 * _scanMargin) / ah);
    return ScanSheet(
      w,
      h,
      [
        ScanPlaced(
          0,
          crop,
          (w - aw * k) / 2,
          (h - ah * k) / 2,
          aw * k,
          ah * k,
        ),
      ],
    );
  }

  return switch (kind) {
    'book' => [
        single(const ScanCrop(0, 0, 0.5, 1), fw / 2, fh),
        single(const ScanCrop(0.5, 0, 0.5, 1), fw / 2, fh),
      ],
    'card' => [single(_fullCrop, fw, fh, fitW: 252.0)],
    'id' => () {
        final (w, h) = paper ?? a4Size;
        final cw = math.min(_isoCardW, w - 2 * _scanMargin);
        final items = <ScanPlaced>[];
        for (var i = 0; i < imgs.length; i++) {
          final (iw, ih) = imgs[i];
          final ch = cw * ih / iw;
          items.add(
            ScanPlaced(
              i,
              _fullCrop,
              (w - cw) / 2,
              i == 0 ? h / 2 + 12 : h / 2 - 12 - ch,
              cw,
              ch,
            ),
          );
        }
        return [ScanSheet(w, h, items)];
      }(),
    _ => [single(_fullCrop, fw, fh)],
  };
}

// ── Formatting & naming helpers ──────────────────────────────────────────────

final RegExp _illegalChars = RegExp(r'[\\/:*?"<>|]+');

String cleanFileName(String s) => s.replaceAll(_illegalChars, '_').trim();

String stripPdfExt(String name) =>
    name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

String stemName(String name) =>
    name.replaceAll(RegExp(r'\.(pdf|docx|jpg|jpeg|png|zip|txt|md)$', caseSensitive: false), '');

String pluralize(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

String formatSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1048576) return '${(bytes / 1024).round()} KB';
  return '${(bytes / 1048576).toStringAsFixed(1)} MB';
}

String pad2(int n) => n.toString().padLeft(2, '0');

String formatTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${pad2(d.hour)}:${pad2(d.minute)}';
}

String formatDay(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${pad2(d.day)}/${pad2(d.month)}/${d.year}';
}

int _daysAgo(int ms) {
  final now = DateTime.now();
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final todayNoon = DateTime(now.year, now.month, now.day, 12);
  final thenNoon = DateTime(d.year, d.month, d.day, 12);
  return (todayNoon.difference(thenNoon).inHours / 24).round();
}

String formatDate(int ms) => _daysAgo(ms) == 0 ? formatTime(ms) : formatDay(ms);

const List<String> _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String dayLabel(int ms) {
  final days = _daysAgo(ms);
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final word = switch (days) {
    0 => 'Today',
    1 => 'Yesterday',
    >= 2 && <= 6 => _weekdays[d.weekday - 1],
    _ => '',
  };
  return word.isNotEmpty ? '$word · ${formatDay(ms)}' : formatDay(ms);
}

List<(String, List<T>)> groupByDay<T>(
  List<T> items,
  int Function(T) modifiedMs,
) {
  final out = <(String, List<T>)>[];
  for (final item in items) {
    final label = dayLabel(modifiedMs(item));
    if (out.isEmpty || out.last.$1 != label) {
      out.add((label, [item]));
    } else {
      out.last.$2.add(item);
    }
  }
  return out;
}

String uid() {
  final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final rng = math.Random();
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final suffix = List.generate(5, (_) => chars[rng.nextInt(chars.length)]).join();
  return '$ts$suffix';
}
