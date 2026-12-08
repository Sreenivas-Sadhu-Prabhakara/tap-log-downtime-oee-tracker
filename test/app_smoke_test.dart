import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tapoee/data/plant_repository.dart';
import 'package:tapoee/data/plant_store.dart';
import 'package:tapoee/main.dart';

/// The real widget tree over a plant held in memory, with a clock the test
/// moves by hand. `PlantRepository.unavailable()` keeps it off the storage
/// plugin; the store, screens and arithmetic are the real ones.
class Harness {
  DateTime now = DateTime(2026, 12, 8, 6, 0);
  late final PlantStore store = PlantStore(
    PlantRepository.unavailable(),
    clock: () => now,
  );
}

Future<Harness> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1280); // a cheap 10" tablet
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final h = Harness();
  await tester.pumpWidget(TapOeeApp(store: h.store));
  await tester.pumpAndSettle();
  return h;
}

Future<void> addMachine(WidgetTester tester, String name, String cycle) async {
  await tester.tap(find.text('Add your first machine'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), name);
  await tester.enterText(find.byType(TextField).at(1), cycle);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty plant invites the first machine', (tester) async {
    await pumpApp(tester);
    expect(find.text('No machines yet'), findsOneWidget);
    expect(find.textContaining('no storage'), findsOneWidget);
  });

  testWidgets('a bad cycle time cannot be saved', (tester) async {
    final h = await pumpApp(tester);
    await tester.tap(find.text('Add your first machine'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Lathe');
    await tester.enterText(find.byType(TextField).at(1), 'fast');
    await tester.pumpAndSettle();
    expect(find.text('Seconds per part, like 45 or 12.5'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(h.store.plant.machines, isEmpty);
  });

  testWidgets('a shift, one-tap stops, counts, and the report', (tester) async {
    final h = await pumpApp(tester);
    await addMachine(tester, 'CNC lathe 2', '30');
    expect(find.text('CNC lathe 2'), findsOneWidget);
    expect(find.text('No shift running'), findsOneWidget);

    await tester.tap(find.text('CNC lathe 2'));
    await tester.pumpAndSettle();

    // Start an 8-hour shift at 06:00.
    await tester.tap(find.text('Start shift'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 hours'));
    await tester.pumpAndSettle();
    expect(find.text('Running'), findsOneWidget);

    // 07:00 — one tap: no material.
    h.now = DateTime(2026, 12, 8, 7, 0);
    await tester.tap(find.text('No material'));
    await tester.pumpAndSettle();
    expect(find.text('Down — No material · 0 s'), findsOneWidget);
    expect(
      h.store.plant.openEvent(h.store.plant.machines.single.id),
      isNotNull,
    );

    // 07:40 — running again.
    h.now = DateTime(2026, 12, 8, 7, 40);
    await tester.tap(find.text('Running again'));
    await tester.pumpAndSettle();
    expect(find.text('Running'), findsOneWidget);
    expect(find.textContaining('07:00–07:40 · 40 min'), findsOneWidget);

    // 14:00 — enter the counts: 600 made, 24 rejected.
    h.now = DateTime(2026, 12, 8, 14, 0);
    final total = find.widgetWithText(TextField, 'Parts made (good + bad)');
    await tester.scrollUntilVisible(
      total,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(total, '600');
    await tester.enterText(find.widgetWithText(TextField, 'Rejected'), '700');
    await tester.pumpAndSettle();
    expect(find.text('More rejects than parts made.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Rejected'), '24');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save counts'));
    await tester.pumpAndSettle();

    final shift = h.store.plant.shifts.single;
    expect(shift.totalCount, 600);
    expect(shift.rejectCount, 24);
    // 480 planned, 40 down: A 91.7%, P 300/440 = 68.2%, Q 96%, OEE 60.0%.
    expect(find.text('60.0%'), findsWidgets);
    expect(find.text('91.7%'), findsWidgets);

    // The report, from home.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Report'));
    await tester.pumpAndSettle();
    expect(find.text('60.0%'), findsOneWidget);
    expect(find.text('Where the time went'), findsOneWidget);
    // Speed loss 140 min outranks the 40-min material stop.
    expect(find.text('Slow running (speed loss)'), findsOneWidget);
    expect(find.text('No material'), findsOneWidget);
    final speedY = tester.getTopLeft(find.text('Slow running (speed loss)')).dy;
    final materialY = tester.getTopLeft(find.text('No material')).dy;
    expect(speedY, lessThan(materialY));
  });

  testWidgets('settings say what the app will not do', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Copy every stop (CSV)'), findsOneWidget);
    expect(find.textContaining('no cloud backup'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('What this app does not do'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('no sensors, no PLC'), findsOneWidget);
  });
}
