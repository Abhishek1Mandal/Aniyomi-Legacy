import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CacheCleanup {
  static Future<void> run({Duration maxAge = const Duration(days: 7)}) async {
    final enabled = await _isEnabled();
    if (!enabled) return;
    final base = await getApplicationCacheDirectory();
    final dir = Directory(p.join(base.path, 'chapter_cache'));
    if (!await dir.exists()) return;
    final cutoff = DateTime.now().subtract(maxAge);
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          if ((await entity.stat()).modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {}
      }
    }
  }

  static Future<bool> _isEnabled() async {
    // SettingsStore is backed by SharedPreferences; use its persisted flag.
    // Import lazily is not possible in Dart, so use SharedPreferences directly.
    try {
      final prefs = await SharedPreferencesCompat.instance;
      return prefs;
    } catch (_) {
      return true;
    }
  }
}

/// Small adapter keeps the cleanup utility independent of UI state.
class SharedPreferencesCompat {
  static Future<bool> get instance async {
    final prefs = await _read();
    return prefs.getBool('storage.auto_cache_cleanup') ?? true;
  }

  static Future<dynamic> _read() async {
    return await SharedPreferences.getInstance();
  }
}
