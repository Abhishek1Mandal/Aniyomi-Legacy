import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/settings_store.dart';
import '../models/extension_models.dart';

/// Persistence for configured extension repositories.
///
/// Reuses the existing settings keys (`browse.anime_stores`,
/// `browse.manga_repositories`) so repositories configured before this
/// refactor keep working; entries are stored as a JSON list of
/// [ExtensionRepository] objects.
class ExtensionRepositoryStore {
  ExtensionRepositoryStore(this._store);

  final SettingsStore _store;

  static const animeKey = 'browse.anime_stores';
  static const mangaKey = 'browse.manga_repositories';

  List<ExtensionRepository> read(String key) {
    final raw = _store.getValue<String>(key, '[]');
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
              (e) => ExtensionRepository.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> write(String key, List<ExtensionRepository> repos) {
    return _store.setValue(
      key,
      jsonEncode([for (final r in repos) r.toJson()]),
    );
  }

  List<ExtensionRepository> get anime => read(animeKey);
  List<ExtensionRepository> get manga => read(mangaKey);

  /// Adds or replaces a repository. Returns false when the URL is invalid
  /// or already configured.
  Future<bool> upsert(
    String key,
    ExtensionRepository repository,
  ) async {
    if (!_isValidUrl(repository.url)) return false;
    final repos = read(key);
    final index = repos.indexWhere((r) => r.url == repository.url);
    if (index >= 0) {
      repos[index] = repository;
    } else {
      repos.add(repository);
    }
    await write(key, repos);
    return true;
  }

  Future<void> remove(String key, String url) async {
    final repos = read(key)..removeWhere((r) => r.url == url);
    await write(key, repos);
  }

  Future<void> setEnabled(String key, String url, bool enabled) async {
    final repos = read(key);
    for (var i = 0; i < repos.length; i++) {
      if (repos[i].url == url) {
        repos[i] = repos[i].copyWith(enabled: enabled);
      }
    }
    await write(key, repos);
  }

  /// Persists the sync outcome (last sync time / error / extension count)
  /// back onto the repository entry.
  Future<void> applySyncResult(RepositorySyncResult result) async {
    final key = _keyForUrl(result.repository.url);
    if (key == null) return;
    final repos = read(key);
    var changed = false;
    for (var i = 0; i < repos.length; i++) {
      if (repos[i].url == result.repository.url) {
        repos[i] = result.repository;
        changed = true;
      }
    }
    if (changed) await write(key, repos);
  }

  String? _keyForUrl(String url) {
    if (anime.any((r) => r.url == url)) return animeKey;
    if (manga.any((r) => r.url == url)) return mangaKey;
    return null;
  }

  static bool _isValidUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(
      trimmed.startsWith('http') ? trimmed : 'https://$trimmed',
    );
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}

final extensionRepositoryStoreProvider = Provider<ExtensionRepositoryStore>(
  (ref) => ExtensionRepositoryStore(ref.watch(settingsStoreProvider.notifier)),
);
