import 'package:flutter/foundation.dart';

import '../domain/model.dart';
import 'plant_repository.dart';

/// Holds the plant the app is showing and writes every change straight to
/// the device.
///
/// All the rules live in [Plant]; this class only decides when to save, where
/// new ids come from, and what "now" is (injectable, so tests control time).
class PlantStore extends ChangeNotifier {
  PlantStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _plant = _repository.load();

  final PlantRepository _repository;
  final DateTime Function() _clock;

  Plant _plant;
  Plant get plant => _plant;

  DateTime now() => _clock();

  bool get isPersistent => _repository.isPersistent;

  /// Set when the last write could not be stored, so the UI can say so
  /// instead of pretending the record is safe.
  String? _saveError;
  String? get saveError => _saveError;

  int _sequence = 0;

  /// Ids only need to be unique on one device: clock plus a counter.
  String _newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  Future<void> _commit(Plant next) async {
    if (identical(next, _plant)) return;
    _plant = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok ? null : 'This device would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  Future<Machine> addMachine(String name, int idealCycleMs) async {
    final m = Machine(id: _newId('m'), name: name, idealCycleMs: idealCycleMs);
    await _commit(_plant.withMachine(m));
    return m;
  }

  Future<void> updateMachine(Machine m) => _commit(_plant.withMachine(m));

  Future<void> deleteMachine(String id) => _commit(_plant.withoutMachine(id));

  Future<void> startStop(String machineId, String reasonCode) => _commit(
    _plant.startStop(
      machineId: machineId,
      reasonCode: reasonCode,
      at: now(),
      id: _newId('d'),
    ),
  );

  Future<void> endStop(String machineId) =>
      _commit(_plant.endStop(machineId, now()));

  Future<void> deleteStop(String id) => _commit(_plant.withoutEvent(id));

  Future<void> startShift(String machineId, Duration length) => _commit(
    _plant.startShift(
      machineId: machineId,
      at: now(),
      length: length,
      id: _newId('s'),
    ),
  );

  Future<void> endShift(String shiftId) =>
      _commit(_plant.endShift(shiftId, now()));

  /// Throws [ArgumentError] for counts that cannot be true; the form checks
  /// first, so this is the last line of defence.
  Future<void> setCounts(String shiftId, int total, int rejects) =>
      _commit(_plant.setCounts(shiftId, total: total, rejects: rejects));

  /// Wipes the device. There is no copy anywhere else, so the caller must
  /// confirm first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _plant = Plant.empty;
    notifyListeners();
  }
}
