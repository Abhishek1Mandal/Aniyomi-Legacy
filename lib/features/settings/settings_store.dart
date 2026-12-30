import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final settingsStoreProvider =
    StateNotifierProvider<SettingsStore, Map<String, Object?>>((ref) {
  throw StateError('SettingsStore must be initialized in main.dart');
});

class SettingsStore extends StateNotifier<Map<String, Object?>> {
  SettingsStore(this._preferences) : super(_readAll(_preferences));

  final SharedPreferences _preferences;

  static Map<String, Object?> _readAll(SharedPreferences preferences) {
    final values = <String, Object?>{};
    for (final key in preferences.getKeys()) {
      values[key] = preferences.get(key);
    }
    return values;
  }

  T getValue<T>(String key, T fallback) {
    final value = state[key];
    return value is T ? value : fallback;
  }

  Future<void> setValue(String key, Object value) async {
    final ok = await _write(key, value);
    if (ok) state = {...state, key: value};
  }

  Future<bool> _write(String key, Object value) {
    if (value is bool) return _preferences.setBool(key, value);
    if (value is int) return _preferences.setInt(key, value);
    if (value is double) return _preferences.setDouble(key, value);
    if (value is String) return _preferences.setString(key, value);
    if (value is List<String>) return _preferences.setStringList(key, value);
    throw ArgumentError.value(value, 'value', 'Unsupported preference type');
  }

  Future<void> resetKeys(Iterable<String> keys) async {
    for (final key in keys) {
      await _preferences.remove(key);
    }
    final next = {...state};
    for (final key in keys) {
      next.remove(key);
    }
    state = next;
  }
}
