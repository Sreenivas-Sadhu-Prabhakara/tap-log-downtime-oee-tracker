/// Machines, shifts and stops: everything the app records, and the only ways
/// it changes.
///
/// Times are wall-clock [DateTime]s stored as milliseconds since the epoch.
/// Durations are whole milliseconds (`int`), never floating point.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The longest ideal cycle the app accepts: one part a day.
const int maxIdealCycleMs = 24 * 60 * 60 * 1000;

/// The largest part count the app accepts for one shift.
const int maxCount = 10000000;

/// One machine on the shop floor.
class Machine {
  /// Throws [ArgumentError] for an empty name or a cycle outside
  /// 1 ms .. [maxIdealCycleMs].
  Machine({required this.id, required String name, required this.idealCycleMs})
    : name = name.trim() {
    if (this.name.isEmpty) throw ArgumentError.value(name, 'name', 'empty');
    if (idealCycleMs <= 0 || idealCycleMs > maxIdealCycleMs) {
      throw ArgumentError.value(idealCycleMs, 'idealCycleMs', 'out of range');
    }
  }

  final String id;
  final String name;

  /// The fastest the machine can make one part, in milliseconds. The basis of
  /// performance: it is what "running at full speed" means for this machine.
  final int idealCycleMs;

  Machine copyWith({String? name, int? idealCycleMs}) => Machine(
    id: id,
    name: name ?? this.name,
    idealCycleMs: idealCycleMs ?? this.idealCycleMs,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'idealCycleMs': idealCycleMs,
  };

  static Machine? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], name = raw['name'], cycle = raw['idealCycleMs'];
    if (id is! String || name is! String || cycle is! int) return null;
    try {
      return Machine(id: id, name: name, idealCycleMs: cycle);
    } on ArgumentError {
      return null;
    }
  }
}

/// One shift on one machine: the planned production window, and the part
/// counts for it.
class Shift {
  /// Throws [ArgumentError] when [end] is before [start], or the counts are
  /// impossible (negative, or more rejects than parts).
  Shift({
    required this.id,
    required this.machineId,
    required this.start,
    required this.end,
    required this.idealCycleMs,
    this.ended = false,
    this.totalCount,
    this.rejectCount = 0,
  }) {
    if (end.isBefore(start)) throw ArgumentError('shift ends before it starts');
    if (idealCycleMs <= 0 || idealCycleMs > maxIdealCycleMs) {
      throw ArgumentError.value(idealCycleMs, 'idealCycleMs', 'out of range');
    }
    final total = totalCount;
    if (total != null && (total < 0 || total > maxCount)) {
      throw ArgumentError.value(total, 'totalCount', 'out of range');
    }
    if (rejectCount < 0 || rejectCount > (total ?? 0)) {
      throw ArgumentError.value(rejectCount, 'rejectCount', 'more than made');
    }
  }

  final String id;
  final String machineId;
  final DateTime start;

  /// The planned end, or the moment the shift was ended early.
  final DateTime end;

  /// Copied from the machine when the shift starts, so editing a machine later
  /// does not rewrite the history of shifts already run.
  final int idealCycleMs;

  /// Set when someone pressed "End shift".
  final bool ended;

  /// Parts made in the shift, good and bad. `null` until someone enters it —
  /// which is not the same as zero.
  final int? totalCount;

  /// Parts scrapped or sent for rework.
  final int rejectCount;

  bool get hasCounts => totalCount != null;

  int get goodCount => (totalCount ?? 0) - rejectCount;

  /// Running now: started, not ended, and the planned end not yet reached.
  bool isActiveAt(DateTime now) =>
      !ended && !now.isBefore(start) && now.isBefore(end);

  /// The end of the window to measure: the planned end once it has passed,
  /// otherwise now. A shift that has not started yet has no window.
  DateTime windowEnd(DateTime now) {
    if (ended || !now.isBefore(end)) return end;
    return now.isBefore(start) ? start : now;
  }

  Shift copyWith({
    DateTime? end,
    bool? ended,
    int? totalCount,
    int? rejectCount,
  }) => Shift(
    id: id,
    machineId: machineId,
    start: start,
    end: end ?? this.end,
    idealCycleMs: idealCycleMs,
    ended: ended ?? this.ended,
    totalCount: totalCount ?? this.totalCount,
    rejectCount: rejectCount ?? this.rejectCount,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'machineId': machineId,
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'idealCycleMs': idealCycleMs,
    if (ended) 'ended': true,
    if (totalCount != null) 'totalCount': totalCount,
    if (rejectCount != 0) 'rejectCount': rejectCount,
  };

  static Shift? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], machineId = raw['machineId'];
    final start = raw['start'], end = raw['end'], cycle = raw['idealCycleMs'];
    final total = raw['totalCount'], rejects = raw['rejectCount'] ?? 0;
    if (id is! String || machineId is! String) return null;
    if (start is! int || end is! int || cycle is! int || rejects is! int) {
      return null;
    }
    if (total != null && total is! int) return null;
    try {
      return Shift(
        id: id,
        machineId: machineId,
        start: DateTime.fromMillisecondsSinceEpoch(start),
        end: DateTime.fromMillisecondsSinceEpoch(end),
        idealCycleMs: cycle,
        ended: raw['ended'] == true,
        totalCount: total as int?,
        rejectCount: rejects,
      );
    } on ArgumentError {
      return null;
    }
  }
}

/// One stop: a machine idle for one reason, from one tap to the next.
class DowntimeEvent {
  DowntimeEvent({
    required this.id,
    required this.machineId,
    required this.reasonCode,
    required this.start,
    this.end,
  }) {
    final e = end;
    if (e != null && e.isBefore(start)) {
      throw ArgumentError('stop ends before it starts');
    }
  }

  final String id;
  final String machineId;
  final String reasonCode;
  final DateTime start;

  /// `null` while the machine is still stopped.
  final DateTime? end;

  bool get isOpen => end == null;

  /// When the stop ended, or [now] if it has not.
  DateTime endAt(DateTime now) {
    final e = end;
    if (e != null) return e;
    return now.isBefore(start) ? start : now;
  }

  DowntimeEvent closedAt(DateTime at) => DowntimeEvent(
    id: id,
    machineId: machineId,
    reasonCode: reasonCode,
    start: start,
    end: at.isBefore(start) ? start : at,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'machineId': machineId,
    'reason': reasonCode,
    'start': start.millisecondsSinceEpoch,
    if (end != null) 'end': end!.millisecondsSinceEpoch,
  };

  static DowntimeEvent? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], machineId = raw['machineId'], reason = raw['reason'];
    final start = raw['start'], end = raw['end'];
    if (id is! String || machineId is! String || reason is! String) {
      return null;
    }
    if (start is! int || (end != null && end is! int)) return null;
    try {
      return DowntimeEvent(
        id: id,
        machineId: machineId,
        reasonCode: reason,
        start: DateTime.fromMillisecondsSinceEpoch(start),
        end: end == null ? null : DateTime.fromMillisecondsSinceEpoch(end),
      );
    } on ArgumentError {
      return null;
    }
  }
}

/// Everything recorded on this device. Immutable: every change returns a new
/// [Plant], so the store can write the whole thing in one go.
class Plant {
  Plant({
    List<Machine> machines = const [],
    List<Shift> shifts = const [],
    List<DowntimeEvent> events = const [],
  }) : machines = List.unmodifiable(machines),
       shifts = List.unmodifiable(shifts),
       events = List.unmodifiable(events);

  static final Plant empty = Plant();

  /// Storage format version, so a later change can migrate instead of guess.
  static const int formatVersion = 1;

  final List<Machine> machines;
  final List<Shift> shifts;
  final List<DowntimeEvent> events;

  Machine? machineById(String id) {
    for (final m in machines) {
      if (m.id == id) return m;
    }
    return null;
  }

  Shift? shiftById(String id) {
    for (final s in shifts) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<DowntimeEvent> eventsFor(String machineId) =>
      events.where((e) => e.machineId == machineId).toList();

  /// The machine's shifts, newest first.
  List<Shift> shiftsFor(String machineId) =>
      shifts.where((s) => s.machineId == machineId).toList()
        ..sort((a, b) => b.start.compareTo(a.start));

  Shift? activeShift(String machineId, DateTime now) {
    for (final s in shiftsFor(machineId)) {
      if (s.isActiveAt(now)) return s;
    }
    return null;
  }

  Shift? latestShift(String machineId) {
    final list = shiftsFor(machineId);
    return list.isEmpty ? null : list.first;
  }

  /// The stop the machine is in right now, if any.
  DowntimeEvent? openEvent(String machineId) {
    for (final e in events) {
      if (e.machineId == machineId && e.isOpen) return e;
    }
    return null;
  }

  Plant _copy({
    List<Machine>? machines,
    List<Shift>? shifts,
    List<DowntimeEvent>? events,
  }) => Plant(
    machines: machines ?? this.machines,
    shifts: shifts ?? this.shifts,
    events: events ?? this.events,
  );

  /// Adds the machine, or replaces the one with the same id.
  Plant withMachine(Machine m) => _copy(
    machines: [
      for (final x in machines)
        if (x.id != m.id) x,
      m,
    ],
  );

  /// Removes the machine together with its shifts and stops.
  Plant withoutMachine(String id) => _copy(
    machines: machines.where((m) => m.id != id).toList(),
    shifts: shifts.where((s) => s.machineId != id).toList(),
    events: events.where((e) => e.machineId != id).toList(),
  );

  Plant _withShift(Shift s) => _copy(
    shifts: [
      for (final x in shifts)
        if (x.id != s.id) x,
      s,
    ],
  );

  Plant _withEvent(DowntimeEvent e) => _copy(
    events: [
      for (final x in events)
        if (x.id != e.id) x,
      e,
    ],
  );

  Plant withoutEvent(String id) =>
      _copy(events: events.where((e) => e.id != id).toList());

  /// The one-tap action: the machine has stopped for [reasonCode].
  ///
  /// If it was already stopped for another reason, that stop ends now and the
  /// new one begins — a machine is idle for one reason at a time. Tapping the
  /// reason it is already stopped for changes nothing.
  Plant startStop({
    required String machineId,
    required String reasonCode,
    required DateTime at,
    required String id,
  }) {
    if (machineById(machineId) == null) return this;
    var next = this;
    final open = openEvent(machineId);
    if (open != null) {
      if (open.reasonCode == reasonCode) return this;
      next = next._withEvent(open.closedAt(at));
    }
    return next._withEvent(
      DowntimeEvent(
        id: id,
        machineId: machineId,
        reasonCode: reasonCode,
        start: at,
      ),
    );
  }

  /// The machine is running again.
  Plant endStop(String machineId, DateTime at) {
    final open = openEvent(machineId);
    return open == null ? this : _withEvent(open.closedAt(at));
  }

  /// Starts a shift of [length] on the machine. Refused (returns `this`) if
  /// the machine already has a shift running.
  ///
  /// A stop that is still open carries straight into the new shift: a machine
  /// broken down overnight is still broken down at 6 a.m., and that time is
  /// lost from the new shift too.
  Plant startShift({
    required String machineId,
    required DateTime at,
    required Duration length,
    required String id,
  }) {
    final machine = machineById(machineId);
    if (machine == null || length <= Duration.zero) return this;
    if (activeShift(machineId, at) != null) return this;
    return _withShift(
      Shift(
        id: id,
        machineId: machineId,
        start: at,
        end: at.add(length),
        idealCycleMs: machine.idealCycleMs,
      ),
    );
  }

  /// Ends the shift now. If it is ended before its planned end, the rest of
  /// the planned time is no longer planned production time.
  Plant endShift(String shiftId, DateTime at) {
    final s = shiftById(shiftId);
    if (s == null || s.ended) return this;
    var end = s.end;
    if (at.isBefore(end)) end = at.isBefore(s.start) ? s.start : at;
    return _withShift(s.copyWith(end: end, ended: true));
  }

  /// Records the part counts for a shift. Throws [ArgumentError] for counts
  /// that cannot be true.
  Plant setCounts(String shiftId, {required int total, required int rejects}) {
    final s = shiftById(shiftId);
    if (s == null) return this;
    return _withShift(
      Shift(
        id: s.id,
        machineId: s.machineId,
        start: s.start,
        end: s.end,
        idealCycleMs: s.idealCycleMs,
        ended: s.ended,
        totalCount: total,
        rejectCount: rejects,
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'version': formatVersion,
    'machines': [for (final m in machines) m.toJson()],
    'shifts': [for (final s in shifts) s.toJson()],
    'events': [for (final e in events) e.toJson()],
  };

  /// Reads the stored document. Records that cannot be read are skipped, and
  /// shifts or stops pointing at a machine that is gone are dropped, so one bad
  /// line never costs the whole record.
  static Plant fromJson(Object? raw) {
    if (raw is! Map) return Plant.empty;
    List<T> read<T>(String key, T? Function(Object?) parse) {
      final list = raw[key];
      if (list is! List) return <T>[];
      return [for (final x in list) ?parse(x)];
    }

    final machines = read('machines', Machine.fromJson);
    final ids = {for (final m in machines) m.id};
    return Plant(
      machines: machines,
      shifts: read(
        'shifts',
        Shift.fromJson,
      ).where((s) => ids.contains(s.machineId)).toList(),
      events: read(
        'events',
        DowntimeEvent.fromJson,
      ).where((e) => ids.contains(e.machineId)).toList(),
    );
  }
}
