# Tap-to-log downtime and OEE tracker for small machine shops

A tablet beside each machine, or the operator's phone. When the machine stops, the operator taps
why: **no material, tool change, no power, breakdown, no operator**, and a few more. At the end
of the shift someone enters parts made and parts rejected. The app works out
**OEE = availability × performance × quality** and a **Pareto of the loss reasons**, so the
owner can finally see where the output goes. It is offline, there is no account, and the data
stays on the device.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) ·
explainer site: <https://sreenivas-sadhu-prabhakara.github.io/tap-log-downtime-oee-tracker/>

## What it does

- **One-tap stops.** Each machine has a screen of big reason buttons. One tap opens a stop.
  **Running again** closes it. Tapping a different reason closes the current stop and opens the
  next, so a machine is never stopped for two reasons at once. Tapping the same reason twice
  does nothing.
- **Status at a glance.** Green when running, red when stopped (with the reason and how long),
  grey for a planned break or when no shift is running. The home screen lists every machine.
- **Shifts.** Start a 4, 6, 8, 10 or 12-hour shift, end it early if needed, and enter part
  counts at any point.
- **OEE per shift and per period.** Live for the running shift. The report covers today, the
  last 7 days or the last 30 days, for one machine or all of them, with machines listed lowest
  OEE first.
- **Loss Pareto.** Unplanned downtime per reason, plus speed loss and quality loss as minutes,
  ranked biggest first with share, running total and number of stops.
- **CSV export** of every stop and every shift (with its OEE), copied to the clipboard.

## Who it's for

Machine shops in India and the Philippines with 3 to 30 machines (lathes, VMCs, presses,
moulding machines) where the owner knows output is low but nobody records why machines stand
idle. It is built for a cheap Android tablet left open beside a machine: large type, 64-px
tap targets, readable from a step away.

## The rules it implements

No statute or regulation governs OEE. It is a management measure. The app implements the
standard TPM definitions:

| Rule | Formula | Where |
| --- | --- | --- |
| Planned production time | shift time − planned stops (planned break, planned maintenance) | `lib/domain/oee.dart` `OeeResult.plannedProductionMs` |
| Run time | planned production time − unplanned stops | `OeeResult.runMs` |
| Availability | run time ÷ planned production time | `OeeResult.availability` |
| Performance | ideal cycle time × parts made ÷ run time | `OeeResult.performance` |
| Quality | good parts ÷ parts made | `OeeResult.quality` |
| OEE | A × P × Q = ideal cycle time × good parts ÷ planned production time | `OeeResult.oee` |
| Speed loss | run time − ideal cycle time × parts made | `OeeResult.speedLossMs` |
| Quality loss | ideal cycle time × rejected parts | `OeeResult.qualityLossMs` |
| Pareto | losses sorted descending, share and cumulative share | `pareto()` |
| Stops in a window | each stop cut to the shift; overlaps counted once, for the earlier stop | `slicesInWindow()` |

Times are whole milliseconds (`int`) throughout. The ratios are only formed at the end, for
display. When shifts on machines with different cycle times are added together, quality is
weighted by ideal time (good ideal time ÷ total ideal time). That equals good ÷ total for a
single machine and keeps A × P × Q exactly equal to OEE.

### Worked example (a unit test in `test/oee_test.dart`)

Shift 06:00–14:00, ideal cycle 30 s, 600 parts, 24 rejects. Stops: no material 40 min, tool
change 15 + 10 min, planned break 30 min, breakdown 45 min.

Planned production time is 450 min and run time 340 min. Availability is 75.6%,
performance 88.2% and quality 96.0%, so **OEE is 64.0%**. The Pareto of the 162 lost minutes:
breakdown 45, no material 40, speed loss 40, tool change 25, quality loss 12.

## Install and run

Flutter 3.44 or newer (Dart 3.12).

```sh
flutter pub get
flutter run                 # on a connected phone/tablet or emulator

flutter test                # OEE, Pareto, model, storage, CSV and widget tests
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
```

### Code layout

```
lib/domain/   pure Dart, no Flutter imports (a test enforces it)
  reasons.dart   the reason codes, planned vs unplanned
  model.dart     Machine, Shift, DowntimeEvent, Plant, and the tap actions
  oee.dart       slicing stops into shifts, OEE, Pareto, reports
  format.dart    parsing cycle times and counts exactly; durations and percentages
  export.dart    CSV (spreadsheet-formula-safe)
lib/data/     one JSON document in shared_preferences, and the ChangeNotifier store
lib/ui/       home, machine, report and settings screens
test/         unit tests per rule and widget tests of the tap → OEE → report flow
docs/         the explainer site published with GitHub Pages
```

### Dependencies

| Dependency | Why |
| --- | --- |
| `flutter` | The SDK. |
| `shared_preferences` | The smallest well-known on-device store for both platforms. The record is one small JSON document. |
| `flutter_lints` | Lint rules, development only. |

The app has no state-management, HTTP, analytics or crash-reporting package. It makes no network
calls and declares no internet permission in the release Android manifest.

## Scope and accuracy: what it does NOT do

- **It does not read the machine.** There are no sensors and no PLC or spindle-load
  connection, so it knows only about stops someone tapped. Short stops nobody taps show up as
  speed loss, not under a reason.
- **No sync and no backup.** Each device keeps its own record, so with a tablet per machine
  you get a report per tablet. For a whole-shop report, log all machines on one device or
  combine the CSV exports. If a device is wiped, its record is gone.
- **Fixed reason list.** Only *Planned break* and *Planned maintenance* are planned stops.
  Setup/changeover and tool change count as availability losses, which is the common OEE
  convention. Some plants treat changeovers as planned; this app does not offer that switch.
- **One ideal cycle time per machine per shift.** A shift that runs several different parts
  gets an approximate performance figure. Changing a machine's cycle time affects only shifts
  started afterwards.
- **Performance above 100% is flagged, not capped.** It means the ideal cycle time or the count
  is wrong, and the app says so. Speed loss is then left out of the Pareto.
- **A shift without part counts** is left out of OEE, performance and quality, but its stops
  still count in availability-only views and in the downtime Pareto.
- **Stops can be deleted, not edited**, and a stop that was never tapped cannot be added after
  the fact.
- **The report groups shifts by the day they started.** A night shift that crosses midnight
  belongs to the day it began.
- **English-only interface.**
- No regulation applies, and the app files nothing with anyone.

MIT licensed.
