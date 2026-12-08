import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model.dart';

/// Reads and writes everything to the device's own storage: one JSON document
/// under one key. A shop's machines, shifts and stops are small, so a database
/// engine would add moving parts for no gain.
///
/// There is no server and no sync. Nothing in this class opens a socket.
class PlantRepository {
  PlantRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over its storage. The app still runs
  /// and still adds up; it just cannot keep anything, and says so.
  PlantRepository.unavailable() : _prefs = null;

  static const String storageKey = 'tapoee.plant.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing or corrupt document opens as an empty plant rather than an
  /// error: an operator at a stopped machine cannot act on a parse failure.
  Plant load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) return Plant.empty;
    try {
      return Plant.fromJson(jsonDecode(raw));
    } on FormatException {
      return Plant.empty;
    }
  }

  /// Returns false if the platform refused to store it.
  Future<bool> save(Plant plant) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(plant.toJson()));
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
