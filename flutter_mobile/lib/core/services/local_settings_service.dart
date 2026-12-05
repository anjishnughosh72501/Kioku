/// LocalSettingsService — Drift-backed local key-value store for non-sensitive UI preferences.
/// Replaces SharedPreferences so all local app state lives in the app's own database.
library;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_mobile/core/database/database.dart';

class LocalSettingsService {
  LocalSettingsService._();
  static final LocalSettingsService instance = LocalSettingsService._();

  AppDatabase? _db;
  final Map<String, String> _cache = {};
  bool _loadedFromDb = false;

  /// Attach the Drift database and load persisted settings into the in-memory cache.
  Future<void> attachDatabase(AppDatabase db) async {
    _db = db;
    await _loadAll();
  }

  Future<void> _loadAll() async {
    final db = _db;
    if (db == null || _loadedFromDb) return;
    try {
      final rows = await db.select(db.appSettings).get();
      for (final r in rows) {
        _cache[r.key] = r.value;
      }
      _loadedFromDb = true;
    } catch (_) {}
  }

  Future<String?> getString(String key) async {
    await _loadAll();
    return _cache[key];
  }

  Future<bool?> getBool(String key) async {
    final v = await getString(key);
    if (v == null) return null;
    if (v == 'true') return true;
    if (v == 'false') return false;
    return null;
  }

  Future<int?> getInt(String key) async {
    final v = await getString(key);
    if (v == null) return null;
    return int.tryParse(v);
  }

  Future<bool> containsKey(String key) async {
    await _loadAll();
    return _cache.containsKey(key);
  }

  Future<void> setString(String key, String value) async {
    _cache[key] = value;
    final db = _db;
    if (db != null) {
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion(
              key: Value(key),
              value: Value(value),
            ),
          );
    }
  }

  Future<void> setBool(String key, bool value) =>
      setString(key, value ? 'true' : 'false');

  Future<void> setInt(String key, int value) =>
      setString(key, value.toString());

  Future<void> remove(String key) async {
    _cache.remove(key);
    final db = _db;
    if (db != null) {
      await (db.delete(db.appSettings)..where((t) => t.key.equals(key))).go();
    }
  }

  @visibleForTesting
  void setMockInitialValues(Map<String, Object> values) {
    _db = null;
    _loadedFromDb = false;
    _cache.clear();
    for (final entry in values.entries) {
      _cache[entry.key] = entry.value.toString();
    }
  }
}
