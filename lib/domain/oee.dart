/// OEE = availability × performance × quality, worked out from the stops the
/// operators tapped and the part counts they entered.
///
/// The definitions are the standard ones (Nakajima, as used in TPM):
///
/// * planned production time = shift time − planned stops
/// * run time                = planned production time − unplanned stops
/// * availability            = run time ÷ planned production time
/// * performance             = (ideal cycle time × total parts) ÷ run time
/// * quality                 = good parts ÷ total parts
/// * OEE                     = availability × performance × quality
///                           = (ideal cycle time × good parts)
///                             ÷ planned production time
///
/// Every time is a whole number of milliseconds; the four ratios are only
/// formed at the very end, for display.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'model.dart';
import 'reasons.dart';

/// The part of one stop that falls inside a measuring window.
class StopSlice {
  const StopSlice(this.reasonCode, this.start, this.end);

  final String reasonCode;
  final DateTime start;
  final DateTime end;

  int get ms => end.difference(start).inMilliseconds;
}

/// Cuts one machine's stops to the window `[from, to)`.
///
/// A stop that began before the window or runs past it counts only for the
/// part inside. Where two stops overlap (an edited or imported record), the
/// overlapping time is counted once, for the stop that started first, so
/// downtime can never add up to more than the clock allows.
List<StopSlice> slicesInWindow(
  Iterable<DowntimeEvent> events,
  DateTime from,
  DateTime to,
  DateTime now,
) {
  final sorted = events.toList()
    ..sort((a, b) {
      final c = a.start.compareTo(b.start);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final out = <StopSlice>[];
  var cursor = from;
  for (final e in sorted) {
    final start = e.start.isAfter(cursor) ? e.start : cursor;
    final rawEnd = e.endAt(now);
    final end = rawEnd.isBefore(to) ? rawEnd : to;
    if (end.isAfter(start)) {
      out.add(StopSlice(e.reasonCode, start, end));
      cursor = end;
    }
  }
  return out;
}

/// The sums behind an OEE figure, for one shift or for many added together.
class OeeResult {
  const OeeResult({
    this.shiftCount = 0,
    this.shiftMs = 0,
    this.plannedStopMs = 0,
    this.downtimeMs = 0,
    this.idealRunMs = 0,
    this.idealGoodMs = 0,
    this.totalCount = 0,
    this.goodCount = 0,
    this.downtimeByReason = const {},
    this.stopsByReason = const {},
  });

  static const OeeResult zero = OeeResult();

  final int shiftCount;

  /// Length of the shift windows measured.
  final int shiftMs;

  /// Planned breaks and planned maintenance inside those windows.
  final int plannedStopMs;

  /// Unplanned stops inside those windows: the availability loss.
  final int downtimeMs;

  /// Ideal cycle time × total parts: how long the output *should* have taken.
  final int idealRunMs;

  /// Ideal cycle time × good parts: the fully productive time.
  final int idealGoodMs;

  final int totalCount;
  final int goodCount;

  /// Unplanned downtime per reason code, in milliseconds.
  final Map<String, int> downtimeByReason;

  /// How many separate unplanned stops per reason code.
  final Map<String, int> stopsByReason;

  int get plannedProductionMs => shiftMs - plannedStopMs;

  int get runMs => plannedProductionMs - downtimeMs;

  int get rejectCount => totalCount - goodCount;

  /// Time lost to running slower than the ideal cycle (minor stops and slow
  /// cycles). Negative means the counts or the ideal cycle are wrong.
  int get speedLossMs => runMs - idealRunMs;

  /// Time spent making parts that were rejected.
  int get qualityLossMs => idealRunMs - idealGoodMs;

  double? get availability =>
      plannedProductionMs <= 0 ? null : runMs / plannedProductionMs;

  double? get performance => runMs <= 0 ? null : idealRunMs / runMs;

  /// Good ÷ total for one machine. Across machines with different cycle times
  /// it is weighted by ideal time, which keeps A × P × Q equal to OEE.
  double? get quality => idealRunMs <= 0 ? null : idealGoodMs / idealRunMs;

  /// Fully productive time ÷ planned production time. Equal to
  /// availability × performance × quality whenever all three exist.
  double? get oee =>
      plannedProductionMs <= 0 ? null : idealGoodMs / plannedProductionMs;

  /// Performance over 100 % cannot happen. It means the ideal cycle time is
  /// set slower than the machine really runs, or the count is wrong.
  bool get performanceSuspect => runMs > 0 && idealRunMs > runMs;

  OeeResult operator +(OeeResult o) => OeeResult(
    shiftCount: shiftCount + o.shiftCount,
    shiftMs: shiftMs + o.shiftMs,
    plannedStopMs: plannedStopMs + o.plannedStopMs,
    downtimeMs: downtimeMs + o.downtimeMs,
    idealRunMs: idealRunMs + o.idealRunMs,
    idealGoodMs: idealGoodMs + o.idealGoodMs,
    totalCount: totalCount + o.totalCount,
    goodCount: goodCount + o.goodCount,
    downtimeByReason: _sum(downtimeByReason, o.downtimeByReason),
    stopsByReason: _sum(stopsByReason, o.stopsByReason),
  );

  static Map<String, int> _sum(Map<String, int> a, Map<String, int> b) {
    final out = Map<String, int>.of(a);
    b.forEach((k, v) => out[k] = (out[k] ?? 0) + v);
    return Map.unmodifiable(out);
  }
}

/// Measures one shift, up to [now] if it is still running.
///
/// [events] may hold every stop of the machine; only the parts inside the
/// shift window count. A shift without counts still has its time and stops
/// measured, but contributes no ideal time — see [Report] for how that is
/// kept out of the OEE figure.
OeeResult shiftOee(Shift shift, Iterable<DowntimeEvent> events, DateTime now) {
  final to = shift.windowEnd(now);
  var planned = 0, down = 0;
  final byReason = <String, int>{}, stops = <String, int>{};
  for (final s in slicesInWindow(
    events.where((e) => e.machineId == shift.machineId),
    shift.start,
    to,
    now,
  )) {
    if (reasonFor(s.reasonCode).planned) {
      planned += s.ms;
    } else {
      down += s.ms;
      byReason[s.reasonCode] = (byReason[s.reasonCode] ?? 0) + s.ms;
      stops[s.reasonCode] = (stops[s.reasonCode] ?? 0) + 1;
    }
  }
  final total = shift.totalCount ?? 0;
  return OeeResult(
    shiftCount: 1,
    shiftMs: to.difference(shift.start).inMilliseconds,
    plannedStopMs: planned,
    downtimeMs: down,
    idealRunMs: shift.idealCycleMs * total,
    idealGoodMs: shift.idealCycleMs * shift.goodCount,
    totalCount: total,
    goodCount: shift.goodCount,
    downtimeByReason: Map.unmodifiable(byReason),
    stopsByReason: Map.unmodifiable(stops),
  );
}

/// One bar of the Pareto chart.
class ParetoRow {
  const ParetoRow({
    required this.key,
    required this.label,
    required this.ms,
    required this.stops,
    required this.share,
    required this.cumulative,
  });

  /// A reason code, or [speedLossKey] / [qualityLossKey].
  final String key;
  final String label;
  final int ms;

  /// Number of separate stops; `null` for speed and quality loss.
  final int? stops;

  /// This row's part of all the lost time, 0..1.
  final double share;

  /// Running total of [share] down to and including this row.
  final double cumulative;
}

const String speedLossKey = '_speed';
const String qualityLossKey = '_quality';

/// Sorts lost time from biggest to smallest, with each row's share and the
/// running total — the classic Pareto: the top one or two rows are usually
/// most of the problem.
///
/// Rows of zero are left out. Ties keep a stable order by label.
List<ParetoRow> pareto(
  Map<String, int> lossMs, {
  Map<String, int> stops = const {},
}) {
  final entries = lossMs.entries.where((e) => e.value > 0).toList()
    ..sort((a, b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : _label(a.key).compareTo(_label(b.key));
    });
  final total = entries.fold<int>(0, (t, e) => t + e.value);
  var running = 0;
  return [
    for (final e in entries)
      ParetoRow(
        key: e.key,
        label: _label(e.key),
        ms: e.value,
        stops: e.key.startsWith('_') ? null : (stops[e.key] ?? 0),
        share: e.value / total,
        cumulative: (running += e.value) / total,
      ),
  ];
}

String _label(String key) => switch (key) {
  speedLossKey => 'Slow running (speed loss)',
  qualityLossKey => 'Rejected parts (quality loss)',
  _ => reasonFor(key).label,
};

/// The OEE and loss Pareto for a set of shifts.
class Report {
  const Report({
    required this.counted,
    required this.all,
    required this.uncountedShifts,
  });

  /// Shifts with part counts entered. OEE, performance and quality come only
  /// from these, so a shift nobody has counted yet cannot drag OEE to zero.
  final OeeResult counted;

  /// Every shift, counted or not. Downtime is real whether or not anyone
  /// counted parts, so the downtime Pareto uses all of them.
  final OeeResult all;

  final int uncountedShifts;

  int get shiftCount => all.shiftCount;

  /// The figures to show: the counted shifts when there are any; otherwise
  /// all shifts, which still give availability.
  OeeResult get headline => counted.shiftCount > 0 ? counted : all;

  bool get hasOee => counted.shiftCount > 0;

  /// Downtime reasons from every shift, plus speed and quality loss from the
  /// counted ones, as lost time.
  List<ParetoRow> lossPareto() {
    final loss = Map<String, int>.of(all.downtimeByReason);
    if (hasOee) {
      final speed = counted.speedLossMs, quality = counted.qualityLossMs;
      if (speed > 0) loss[speedLossKey] = speed;
      if (quality > 0) loss[qualityLossKey] = quality;
    }
    return pareto(loss, stops: all.stopsByReason);
  }
}

/// Builds the report for every shift that *started* in `[from, to)`, for one
/// machine or (when [machineId] is null) for all of them.
Report buildReport(
  Plant plant, {
  required DateTime from,
  required DateTime to,
  required DateTime now,
  String? machineId,
}) {
  var counted = OeeResult.zero, all = OeeResult.zero;
  var uncounted = 0;
  for (final s in plant.shifts) {
    if (machineId != null && s.machineId != machineId) continue;
    if (s.start.isBefore(from) || !s.start.isBefore(to)) continue;
    if (s.start.isAfter(now)) continue;
    final r = shiftOee(s, plant.events, now);
    all += r;
    if (s.hasCounts) {
      counted += r;
    } else {
      uncounted++;
    }
  }
  return Report(counted: counted, all: all, uncountedShifts: uncounted);
}
