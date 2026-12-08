import 'package:flutter_test/flutter_test.dart';
import 'package:tapoee/domain/format.dart';

void main() {
  test('cycle seconds are parsed exactly, without floats', () {
    expect(parseCycleSeconds('45'), 45000);
    expect(parseCycleSeconds('12.5'), 12500);
    expect(parseCycleSeconds('0.1'), 100);
    expect(parseCycleSeconds('0,75'), 750);
    expect(parseCycleSeconds(' 3.125 '), 3125);
    for (final bad in [
      '',
      '0',
      '0.000',
      '-5',
      '1.2345',
      'abc',
      '1e3',
      '90000',
    ]) {
      expect(parseCycleSeconds(bad), isNull, reason: bad);
    }
  });

  test('cycle seconds round-trip to text', () {
    for (final ms in [45000, 12500, 100, 3125, 75, 86400000]) {
      expect(parseCycleSeconds(cycleSecondsText(ms)), ms);
    }
    expect(cycleSecondsText(12500), '12.5');
    expect(cycleSecondsText(75), '0.075');
  });

  test('part counts', () {
    expect(parseCount('600'), 600);
    expect(parseCount('1,200'), 1200);
    expect(parseCount('0'), 0);
    for (final bad in ['', '-1', '1.5', 'ten', '99999999']) {
      expect(parseCount(bad), isNull, reason: bad);
    }
  });

  test('durations', () {
    expect(formatDuration(0), '0 s');
    expect(formatDuration(45000), '45 s');
    expect(formatDuration(60000), '1 min');
    expect(formatDuration(89999), '1 min');
    expect(formatDuration(90000), '2 min');
    expect(formatDuration(125 * 60000), '2 h 05 min');
    expect(formatDuration(-60000), '−1 min');
  });

  test('percentages', () {
    expect(formatPercent(0.64), '64.0%');
    expect(formatPercent(340 / 450), '75.6%');
    expect(formatPercent(1.1764), '117.6%');
    expect(formatPercent(null), '—');
    expect(formatPercent(double.nan), '—');
  });

  test('clock and day', () {
    final t = DateTime(2026, 12, 8, 6, 5);
    expect(formatClock(t), '06:05');
    expect(formatDay(t), '8 Dec');
  });
}
