import 'package:flutter_test/flutter_test.dart';
import 'package:tapoee/domain/model.dart';
import 'package:tapoee/domain/oee.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 8, h, m);
const int min = 60000;

int _n = 0;
DowntimeEvent stop(
  String reason,
  DateTime start, [
  DateTime? end,
  String machine = 'm1',
]) => DowntimeEvent(
  id: 'd${_n++}',
  machineId: machine,
  reasonCode: reason,
  start: start,
  end: end,
);

/// The worked example from the README and the explainer site.
///
/// Shift 06:00–14:00, ideal cycle 30 s, 600 parts made, 24 rejected.
/// Planned break 10:00–10:30. Unplanned: no material 40 min, tool change
/// 15 + 10 min, breakdown 45 min.
Shift exampleShift({int? total = 600, int rejects = 24}) => Shift(
  id: 's1',
  machineId: 'm1',
  start: at(6),
  end: at(14),
  idealCycleMs: 30000,
  ended: true,
  totalCount: total,
  rejectCount: total == null ? 0 : rejects,
);

final List<DowntimeEvent> exampleStops = [
  stop('no_material', at(7), at(7, 40)),
  stop('tool_change', at(9), at(9, 15)),
  stop('break', at(10), at(10, 30)),
  stop('breakdown', at(11), at(11, 45)),
  stop('tool_change', at(12, 30), at(12, 40)),
];

void main() {
  group('the worked example', () {
    final r = shiftOee(exampleShift(), exampleStops, at(20));

    test('times', () {
      expect(r.shiftMs, 480 * min);
      expect(r.plannedStopMs, 30 * min);
      expect(r.plannedProductionMs, 450 * min);
      expect(r.downtimeMs, 110 * min);
      expect(r.runMs, 340 * min);
      expect(r.idealRunMs, 300 * min);
      expect(r.idealGoodMs, 288 * min);
    });

    test('the three factors and OEE', () {
      expect(r.availability, closeTo(340 / 450, 1e-12));
      expect(r.performance, closeTo(300 / 340, 1e-12));
      expect(r.quality, closeTo(0.96, 1e-12));
      expect(r.oee, closeTo(0.64, 1e-12));
      expect(
        r.availability! * r.performance! * r.quality!,
        closeTo(r.oee!, 1e-12),
      );
      expect(r.performanceSuspect, isFalse);
    });

    test('downtime per reason, planned break excluded', () {
      expect(r.downtimeByReason, {
        'no_material': 40 * min,
        'tool_change': 25 * min,
        'breakdown': 45 * min,
      });
      expect(r.stopsByReason['tool_change'], 2);
      expect(r.downtimeByReason.containsKey('break'), isFalse);
    });

    test('the loss Pareto, biggest first, adds up to every lost minute', () {
      final report = Report(counted: r, all: r, uncountedShifts: 0);
      final rows = report.lossPareto();
      expect(rows.map((x) => x.key), [
        'breakdown',
        'no_material', // ties with speed loss at 40 min; label order
        speedLossKey,
        'tool_change',
        qualityLossKey,
      ]);
      expect(rows.map((x) => x.ms ~/ min), [45, 40, 40, 25, 12]);
      final lost = rows.fold<int>(0, (t, x) => t + x.ms);
      expect(lost, r.plannedProductionMs - r.idealGoodMs);
      expect(rows.first.share, closeTo(45 / 162, 1e-12));
      expect(rows[1].cumulative, closeTo(85 / 162, 1e-12));
      expect(rows.last.cumulative, closeTo(1, 1e-12));
      expect(rows[3].stops, 2);
      expect(rows[2].stops, isNull);
    });
  });

  group('cutting stops to the shift', () {
    test('a stop that began before the shift counts from the shift start', () {
      final s = slicesInWindow(
        [stop('breakdown', at(4), at(7))],
        at(6),
        at(14),
        at(20),
      );
      expect(s.single.start, at(6));
      expect(s.single.ms, 60 * min);
    });

    test('a stop running past the end counts up to the end', () {
      final s = slicesInWindow(
        [stop('no_power', at(13), at(16))],
        at(6),
        at(14),
        at(20),
      );
      expect(s.single.ms, 60 * min);
    });

    test('an open stop counts up to now', () {
      final s = slicesInWindow(
        [stop('no_operator', at(9))],
        at(6),
        at(14),
        at(9, 20),
      );
      expect(s.single.ms, 20 * min);
    });

    test('stops wholly outside the window are ignored', () {
      final s = slicesInWindow(
        [stop('no_power', at(2), at(3)), stop('no_power', at(15), at(16))],
        at(6),
        at(14),
        at(20),
      );
      expect(s, isEmpty);
    });

    test('overlapping stops are counted once, for the earlier one', () {
      final s = slicesInWindow(
        [
          stop('breakdown', at(8), at(9)),
          stop('no_material', at(8, 30), at(9, 30)),
          stop('tool_change', at(8, 40), at(8, 50)), // fully inside
        ],
        at(6),
        at(14),
        at(20),
      );
      expect(s.map((x) => x.reasonCode), ['breakdown', 'no_material']);
      expect(s.map((x) => x.ms ~/ min), [60, 30]);
    });

    test('downtime never exceeds the shift', () {
      final r = shiftOee(exampleShift(), [
        stop('breakdown', at(0), at(23)),
        stop('no_power', at(7), at(8)),
      ], at(23));
      expect(r.downtimeMs, 480 * min);
      expect(r.availability, 0);
      expect(r.performance, isNull);
    });

    test('stops of other machines are ignored', () {
      final r = shiftOee(exampleShift(), [
        stop('breakdown', at(7), at(8), 'm2'),
      ], at(20));
      expect(r.downtimeMs, 0);
    });

    test('an unknown reason code is still a loss', () {
      final r = shiftOee(exampleShift(), [
        stop('coolant_leak', at(7), at(7, 10)),
      ], at(20));
      expect(r.downtimeByReason, {'coolant_leak': 10 * min});
    });
  });

  group('a shift still running', () {
    test('is measured up to now', () {
      final s = exampleShift().copyWith(ended: false);
      final r = shiftOee(s, [stop('no_material', at(7))], at(8));
      expect(r.shiftMs, 120 * min);
      expect(r.downtimeMs, 60 * min);
      expect(r.availability, closeTo(0.5, 1e-12));
    });

    test('that has not started has no window', () {
      final s = exampleShift().copyWith(ended: false);
      final r = shiftOee(s, const [], at(5));
      expect(r.shiftMs, 0);
      expect(r.availability, isNull);
      expect(r.oee, isNull);
    });

    test('past its planned end stops at the planned end', () {
      final s = exampleShift().copyWith(ended: false);
      expect(shiftOee(s, const [], at(22)).shiftMs, 480 * min);
    });
  });

  test('performance over 100% is flagged, not hidden', () {
    final r = shiftOee(exampleShift(total: 2000, rejects: 0), const [], at(20));
    expect(r.performanceSuspect, isTrue);
    expect(r.performance!, greaterThan(1));
    expect(r.speedLossMs, isNegative);
    final rows = Report(counted: r, all: r, uncountedShifts: 0).lossPareto();
    expect(rows.where((x) => x.key == speedLossKey), isEmpty);
  });

  group('reports over many shifts', () {
    Plant plant() {
      var p = Plant(
        machines: [
          Machine(id: 'm1', name: 'Lathe', idealCycleMs: 30000),
          Machine(id: 'm2', name: 'Press', idealCycleMs: 6000),
        ],
        shifts: [
          exampleShift(),
          Shift(
            id: 's2',
            machineId: 'm2',
            start: at(6),
            end: at(10),
            idealCycleMs: 6000,
            ended: true,
            totalCount: 2000,
            rejectCount: 100,
          ),
          Shift(
            id: 's3',
            machineId: 'm2',
            start: at(10),
            end: at(14),
            idealCycleMs: 6000,
            ended: true,
          ),
          // Yesterday: outside a "today" report.
          Shift(
            id: 's0',
            machineId: 'm1',
            start: at(6).subtract(const Duration(days: 1)),
            end: at(14).subtract(const Duration(days: 1)),
            idealCycleMs: 30000,
            ended: true,
            totalCount: 1,
          ),
        ],
        events: [
          ...exampleStops,
          stop('no_material', at(8), at(8, 20), 'm2'),
          stop('breakdown', at(11), at(12), 'm2'), // in the uncounted shift
        ],
      );
      return p;
    }

    final today = buildReport(plant(), from: at(0), to: at(24), now: at(20));

    test('only shifts that started in the period', () {
      expect(today.shiftCount, 3);
      expect(today.uncountedShifts, 1);
      expect(today.counted.shiftCount, 2);
    });

    test(
      'OEE comes from counted shifts only, and A × P × Q still equals it',
      () {
        final c = today.counted;
        // Lathe 450 min planned + press 240 min planned.
        expect(c.plannedProductionMs, 690 * min);
        // Lathe 288 min fully productive + press 1900 × 6 s = 190 min.
        expect(c.idealGoodMs, 478 * min);
        expect(c.oee, closeTo(478 / 690, 1e-12));
        expect(
          c.availability! * c.performance! * c.quality!,
          closeTo(c.oee!, 1e-12),
        );
      },
    );

    test('the uncounted shift still puts its downtime in the Pareto', () {
      final rows = today.lossPareto();
      final breakdown = rows.firstWhere((r) => r.key == 'breakdown');
      expect(breakdown.ms, 105 * min); // 45 on the lathe + 60 on the press
      expect(breakdown.stops, 2);
    });

    test('one machine at a time', () {
      final press = buildReport(
        plant(),
        from: at(0),
        to: at(24),
        now: at(20),
        machineId: 'm2',
      );
      expect(press.shiftCount, 2);
      expect(press.counted.availability, closeTo(220 / 240, 1e-12));
    });

    test('a period with no counts shows availability only', () {
      final p = Plant(
        machines: [Machine(id: 'm1', name: 'Lathe', idealCycleMs: 30000)],
        shifts: [exampleShift(total: null)],
        events: exampleStops,
      );
      final r = buildReport(p, from: at(0), to: at(24), now: at(20));
      expect(r.hasOee, isFalse);
      expect(r.headline.availability, closeTo(340 / 450, 1e-12));
      expect(r.lossPareto().map((x) => x.key), [
        'breakdown',
        'no_material',
        'tool_change',
      ]);
    });

    test('an empty period is empty, not an error', () {
      final r = buildReport(Plant.empty, from: at(0), to: at(24), now: at(20));
      expect(r.shiftCount, 0);
      expect(r.headline.oee, isNull);
      expect(r.lossPareto(), isEmpty);
    });
  });
}
