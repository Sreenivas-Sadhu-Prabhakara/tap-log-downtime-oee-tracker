import 'package:flutter_test/flutter_test.dart';
import 'package:tapoee/domain/export.dart';
import 'package:tapoee/domain/model.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 8, h, m);

void main() {
  final plant = Plant(
    machines: [
      Machine(id: 'm1', name: 'Lathe, big', idealCycleMs: 30000),
      Machine(id: 'm2', name: '=HYPERLINK("x")', idealCycleMs: 6000),
    ],
    shifts: [
      Shift(
        id: 's1',
        machineId: 'm1',
        start: at(6),
        end: at(14),
        idealCycleMs: 30000,
        ended: true,
        totalCount: 600,
        rejectCount: 24,
      ),
      Shift(
        id: 's2',
        machineId: 'm2',
        start: at(6),
        end: at(14),
        idealCycleMs: 6000,
        ended: true,
      ),
    ],
    events: [
      DowntimeEvent(
        id: 'd1',
        machineId: 'm1',
        reasonCode: 'breakdown',
        start: at(11),
        end: at(11, 45),
      ),
      DowntimeEvent(
        id: 'd2',
        machineId: 'm1',
        reasonCode: 'break',
        start: at(10),
        end: at(10, 30),
      ),
      DowntimeEvent(
        id: 'd3',
        machineId: 'm2',
        reasonCode: 'no_power',
        start: at(13),
      ),
    ],
  );

  test('stops CSV: oldest first, quoted, open stop has no end', () {
    final lines = stopsCsv(plant, at(13, 30)).split('\n');
    expect(lines.first, 'machine,reason,planned,start,end,minutes');
    expect(
      lines[1],
      '"Lathe, big",Planned break,yes,2026-12-08 10:00,2026-12-08 10:30,30.0',
    );
    expect(
      lines[2],
      '"Lathe, big",Breakdown,no,2026-12-08 11:00,2026-12-08 11:45,45.0',
    );
    // Formula-looking names are defused before a spreadsheet sees them.
    expect(
      lines[3],
      startsWith('"\'=HYPERLINK(""x"")",No power,no,2026-12-08 13:00,,30.0'),
    );
  });

  test('shifts CSV carries OEE only where counts exist', () {
    final lines = shiftsCsv(plant, at(20)).split('\n');
    expect(lines, hasLength(3));
    final lathe = lines.firstWhere((l) => l.startsWith('"Lathe'));
    expect(lathe, endsWith(',30,600,24,450.0,45.0,90.0,74.1,96.0,64.0'));
    final press = lines.firstWhere((l) => l.contains('HYPERLINK'));
    expect(press, endsWith(',,,480.0,60.0,87.5,,,'));
  });
}
