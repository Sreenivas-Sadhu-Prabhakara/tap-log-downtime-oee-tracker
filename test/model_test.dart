import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tapoee/domain/model.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 8, h, m);

Plant onePlant() => Plant(
  machines: [Machine(id: 'm1', name: 'VMC 1', idealCycleMs: 45000)],
);

void main() {
  group('one-tap stops', () {
    test('a tap opens a stop', () {
      final p = onePlant().startStop(
        machineId: 'm1',
        reasonCode: 'no_material',
        at: at(7),
        id: 'd1',
      );
      expect(p.openEvent('m1')?.reasonCode, 'no_material');
      expect(p.openEvent('m1')?.start, at(7));
    });

    test('tapping another reason closes the first and opens the next', () {
      final p = onePlant()
          .startStop(
            machineId: 'm1',
            reasonCode: 'no_material',
            at: at(7),
            id: 'd1',
          )
          .startStop(
            machineId: 'm1',
            reasonCode: 'tool_change',
            at: at(7, 20),
            id: 'd2',
          );
      expect(p.events, hasLength(2));
      final first = p.events.firstWhere((e) => e.id == 'd1');
      expect(first.end, at(7, 20));
      expect(p.openEvent('m1')?.id, 'd2');
    });

    test('tapping the same reason again changes nothing', () {
      final a = onePlant().startStop(
        machineId: 'm1',
        reasonCode: 'breakdown',
        at: at(7),
        id: 'd1',
      );
      final b = a.startStop(
        machineId: 'm1',
        reasonCode: 'breakdown',
        at: at(8),
        id: 'd2',
      );
      expect(identical(a, b), isTrue);
    });

    test('running again closes the stop', () {
      final p = onePlant()
          .startStop(
            machineId: 'm1',
            reasonCode: 'breakdown',
            at: at(7),
            id: 'd1',
          )
          .endStop('m1', at(7, 45));
      expect(p.openEvent('m1'), isNull);
      expect(p.events.single.end, at(7, 45));
    });

    test('a clock that went backwards cannot make a negative stop', () {
      final p = onePlant()
          .startStop(
            machineId: 'm1',
            reasonCode: 'breakdown',
            at: at(7),
            id: 'd1',
          )
          .endStop('m1', at(6));
      expect(p.events.single.end, at(7));
    });

    test('an unknown machine is ignored', () {
      final p = onePlant().startStop(
        machineId: 'nope',
        reasonCode: 'breakdown',
        at: at(7),
        id: 'd1',
      );
      expect(p.events, isEmpty);
    });
  });

  group('shifts', () {
    test('start, and refuse a second while one is running', () {
      final p = onePlant().startShift(
        machineId: 'm1',
        at: at(6),
        length: const Duration(hours: 8),
        id: 's1',
      );
      expect(p.activeShift('m1', at(7))?.end, at(14));
      expect(p.shifts.single.idealCycleMs, 45000);
      final again = p.startShift(
        machineId: 'm1',
        at: at(7),
        length: const Duration(hours: 8),
        id: 's2',
      );
      expect(again.shifts, hasLength(1));
    });

    test('ending early cuts the planned time', () {
      final p = onePlant()
          .startShift(
            machineId: 'm1',
            at: at(6),
            length: const Duration(hours: 8),
            id: 's1',
          )
          .endShift('s1', at(12));
      expect(p.shifts.single.end, at(12));
      expect(p.shifts.single.ended, isTrue);
      expect(p.activeShift('m1', at(12, 30)), isNull);
    });

    test('ending after the planned end keeps the planned end', () {
      final p = onePlant()
          .startShift(
            machineId: 'm1',
            at: at(6),
            length: const Duration(hours: 8),
            id: 's1',
          )
          .endShift('s1', at(15));
      expect(p.shifts.single.end, at(14));
    });

    test('a later machine edit does not rewrite a running shift', () {
      var p = onePlant().startShift(
        machineId: 'm1',
        at: at(6),
        length: const Duration(hours: 8),
        id: 's1',
      );
      p = p.withMachine(p.machineById('m1')!.copyWith(idealCycleMs: 30000));
      expect(p.shifts.single.idealCycleMs, 45000);
    });

    test('counts', () {
      var p = onePlant().startShift(
        machineId: 'm1',
        at: at(6),
        length: const Duration(hours: 8),
        id: 's1',
      );
      expect(p.shifts.single.hasCounts, isFalse);
      p = p.setCounts('s1', total: 500, rejects: 12);
      expect(p.shifts.single.goodCount, 488);
      expect(
        () => p.setCounts('s1', total: 10, rejects: 11),
        throwsArgumentError,
      );
      expect(
        () => p.setCounts('s1', total: -1, rejects: 0),
        throwsArgumentError,
      );
    });
  });

  test('machines refuse empty names and impossible cycle times', () {
    expect(
      () => Machine(id: 'x', name: '  ', idealCycleMs: 1000),
      throwsArgumentError,
    );
    expect(
      () => Machine(id: 'x', name: 'A', idealCycleMs: 0),
      throwsArgumentError,
    );
    expect(
      () => Machine(id: 'x', name: 'A', idealCycleMs: maxIdealCycleMs + 1),
      throwsArgumentError,
    );
  });

  test('deleting a machine deletes its shifts and stops', () {
    final p = onePlant()
        .withMachine(Machine(id: 'm2', name: 'Press', idealCycleMs: 5000))
        .startShift(
          machineId: 'm1',
          at: at(6),
          length: const Duration(hours: 8),
          id: 's1',
        )
        .startStop(
          machineId: 'm1',
          reasonCode: 'breakdown',
          at: at(7),
          id: 'd1',
        )
        .startStop(
          machineId: 'm2',
          reasonCode: 'breakdown',
          at: at(7),
          id: 'd2',
        )
        .withoutMachine('m1');
    expect(p.machines.map((m) => m.id), ['m2']);
    expect(p.shifts, isEmpty);
    expect(p.events.map((e) => e.id), ['d2']);
  });

  group('storage', () {
    test('round-trips through JSON text', () {
      final p = onePlant()
          .startShift(
            machineId: 'm1',
            at: at(6),
            length: const Duration(hours: 8),
            id: 's1',
          )
          .setCounts('s1', total: 300, rejects: 4)
          .startStop(
            machineId: 'm1',
            reasonCode: 'no_power',
            at: at(9),
            id: 'd1',
          )
          .endStop('m1', at(9, 30))
          .startStop(
            machineId: 'm1',
            reasonCode: 'no_operator',
            at: at(11),
            id: 'd2',
          );
      final back = Plant.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(jsonEncode(back.toJson()), jsonEncode(p.toJson()));
      expect(back.openEvent('m1')?.id, 'd2');
      expect(back.shifts.single.rejectCount, 4);
    });

    test(
      'bad records are skipped, orphans dropped, junk is an empty plant',
      () {
        final raw = {
          'machines': [
            {'id': 'm1', 'name': 'Lathe', 'idealCycleMs': 30000},
            {'id': 'm2', 'name': '', 'idealCycleMs': 30000},
            'junk',
          ],
          'shifts': [
            {
              'id': 's1',
              'machineId': 'm1',
              'start': 0,
              'end': 1000,
              'idealCycleMs': 1,
            },
            {
              'id': 's2',
              'machineId': 'gone',
              'start': 0,
              'end': 1000,
              'idealCycleMs': 1,
            },
            {
              'id': 's3',
              'machineId': 'm1',
              'start': 0,
              'end': 1000,
              'idealCycleMs': 1,
              'totalCount': 1,
              'rejectCount': 5,
            },
          ],
          'events': [
            {'id': 'd1', 'machineId': 'm1', 'reason': 'breakdown', 'start': 10},
            {
              'id': 'd2',
              'machineId': 'm1',
              'reason': 'breakdown',
              'start': 10,
              'end': 5,
            },
          ],
        };
        final p = Plant.fromJson(raw);
        expect(p.machines.map((m) => m.id), ['m1']);
        expect(p.shifts.map((s) => s.id), ['s1']);
        expect(p.events.map((e) => e.id), ['d1']);
        expect(Plant.fromJson('nonsense').machines, isEmpty);
        expect(Plant.fromJson(null).events, isEmpty);
      },
    );
  });
}
