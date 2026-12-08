/// Parsing what people type, and writing times and percentages back out.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'model.dart';

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// `06:05`, 24-hour, as shop-floor clocks and shift boards write it.
String formatClock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// `8 Dec`.
String formatDay(DateTime t) => '${t.day} ${_months[t.month - 1]}';

/// `45 s`, `12 min`, `2 h 05 min`. Rounded to the nearest minute once past a
/// minute, because nobody acts on the seconds of a 3-hour breakdown.
String formatDuration(int ms) {
  if (ms < 0) return '−${formatDuration(-ms)}';
  if (ms < 60000) return '${(ms + 500) ~/ 1000} s';
  final minutes = (ms + 30000) ~/ 60000;
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${_two(minutes % 60)} min';
}

/// `72.4%`, or `—` when the figure cannot be known.
String formatPercent(double? ratio) {
  if (ratio == null || ratio.isNaN || ratio.isInfinite) return '—';
  final tenths = (ratio * 1000).round();
  final sign = tenths < 0 ? '-' : '';
  final abs = tenths.abs();
  return '$sign${abs ~/ 10}.${abs % 10}%';
}

/// Seconds per part as typed (`12`, `12.5`, `0.75`) to whole milliseconds.
///
/// Parsed as text, digit by digit, not through a float, so `0.1` is exactly
/// 100 ms. Returns `null` for anything that is not a positive number of
/// seconds up to a day, or has more than three decimals.
int? parseCycleSeconds(String input) {
  final m = RegExp(r'^(\d{1,5})(?:[.,](\d{1,3}))?$').firstMatch(input.trim());
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = int.parse((m.group(2) ?? '').padRight(3, '0'));
  final ms = whole * 1000 + frac;
  if (ms <= 0 || ms > maxIdealCycleMs) return null;
  return ms;
}

/// Whole milliseconds back to the seconds text [parseCycleSeconds] reads.
String cycleSecondsText(int ms) {
  final frac = ms % 1000;
  if (frac == 0) return '${ms ~/ 1000}';
  final digits = frac.toString().padLeft(3, '0');
  return '${ms ~/ 1000}.${digits.replaceFirst(RegExp(r'0+$'), '')}';
}

/// A part count as typed. Digits only, with optional thousands separators.
int? parseCount(String input) {
  final clean = input.trim().replaceAll(RegExp(r'[,\s]'), '');
  if (!RegExp(r'^\d{1,8}$').hasMatch(clean)) return null;
  final n = int.parse(clean);
  return n > maxCount ? null : n;
}
