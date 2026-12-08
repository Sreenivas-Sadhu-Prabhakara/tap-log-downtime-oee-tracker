/// CSV of every stop and every shift, for a spreadsheet or for whoever keeps
/// the production records.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'format.dart';
import 'model.dart';
import 'oee.dart';
import 'reasons.dart';

String _cell(Object? v) {
  final s = v?.toString() ?? '';
  // Leading = + - @ would be run as a formula by a spreadsheet.
  final safe = RegExp(r'^[=+\-@]').hasMatch(s) ? "'$s" : s;
  if (!RegExp(r'[",\n\r]').hasMatch(safe)) return safe;
  return '"${safe.replaceAll('"', '""')}"';
}

String _row(List<Object?> cells) => cells.map(_cell).join(',');

String _stamp(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')} ${formatClock(t)}';

/// One line per stop, oldest first. A stop still running has an empty end and
/// is measured up to [now].
String stopsCsv(Plant plant, DateTime now) {
  final events = plant.events.toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  return [
    _row(['machine', 'reason', 'planned', 'start', 'end', 'minutes']),
    for (final e in events)
      _row([
        plant.machineById(e.machineId)?.name ?? e.machineId,
        reasonFor(e.reasonCode).label,
        reasonFor(e.reasonCode).planned ? 'yes' : 'no',
        _stamp(e.start),
        e.end == null ? '' : _stamp(e.end!),
        (e.endAt(now).difference(e.start).inSeconds / 60).toStringAsFixed(1),
      ]),
  ].join('\n');
}

/// One line per shift, oldest first, with its OEE and the three factors.
String shiftsCsv(Plant plant, DateTime now) {
  final shifts = plant.shifts.toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  String pct(double? r) => r == null ? '' : (r * 100).toStringAsFixed(1);
  return [
    _row([
      'machine',
      'start',
      'end',
      'ideal_cycle_s',
      'total_parts',
      'rejects',
      'planned_production_min',
      'downtime_min',
      'availability_pct',
      'performance_pct',
      'quality_pct',
      'oee_pct',
    ]),
    for (final s in shifts)
      () {
        final r = shiftOee(s, plant.events, now);
        final counted = s.hasCounts;
        return _row([
          plant.machineById(s.machineId)?.name ?? s.machineId,
          _stamp(s.start),
          _stamp(s.windowEnd(now)),
          cycleSecondsText(s.idealCycleMs),
          s.totalCount ?? '',
          counted ? s.rejectCount : '',
          (r.plannedProductionMs / 60000).toStringAsFixed(1),
          (r.downtimeMs / 60000).toStringAsFixed(1),
          pct(r.availability),
          counted ? pct(r.performance) : '',
          counted ? pct(r.quality) : '',
          counted ? pct(r.oee) : '',
        ]);
      }(),
  ].join('\n');
}
