import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final settingsStoreProvider =
    StateNotifierProvider<SettingsStore, Map<String, Object?>>((ref) {
  throw StateError('SettingsStore must be initialized in main.dart');
});

class SettingsStore extends StateNotifier<Map<String, Object?>> {
  SettingsStore(this._preferences) : super(_readAll(_preferences));

  final SharedPreferences _preferences;

  Map<String, Object?> get values => state;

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
    final ok = switch (value) {
      bool v => await _preferences.setBool(key, v),
      int v => await _preferences.setInt(key, v),
      double v => await _preferences.setDouble(key, v),
      String v => await _preferences.setString(key, v),
      List<String> v => await _preferences.setStringList(key, v),
      _ => throw ArgumentError.value(value, 'value', 'Unsupported preference type'),
    };
    if (ok) state = {...state, key: value};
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
