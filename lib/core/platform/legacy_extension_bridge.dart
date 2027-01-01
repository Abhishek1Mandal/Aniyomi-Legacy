import 'dart:async';

import 'package:flutter/services.dart';

/// Flutter-to-Android boundary for the Mihon-compatible extension pipeline.
///
/// The Android host ([ExtensionHost] in `MainActivity`) implements package
/// discovery, APK verification, PackageInstaller sessions and result
/// events. Flutter must never attempt to load DEX/APK bytecode itself.
class LegacyExtensionBridge {
  LegacyExtensionBridge();

  static const _channel = MethodChannel('org.aniyomilegacy/extensions.v1');
  static const _events = EventChannel('org.aniyomilegacy/extensions.events');

  /// Human-readable status of the native extension runtime.
  Future<String> getRuntimeStatus() async {
    try {
      final value = await _channel.invokeMethod<String>('runtimeStatus');
      return value ?? 'Native extension bridge returned no status.';
    } on MissingPluginException {
      return 'Native extension bridge is not installed in this build.';
    } on PlatformException catch (error) {
      return 'Native bridge error: ${error.message ?? error.code}';
    }
  }

  /// Lists extension packages detected on the device via Android
  /// PackageManager meta-data markers (`tachiyomi.extension.*`).
  Future<List<Map<String, Object?>>> installedExtensions() async {
    final rows =
        await _channel.invokeListMethod<Object?>('installedExtensions');
    return (rows ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList();
  }

  /// Whether the app may currently install packages (API 26+).
  Future<bool> canInstallPackages() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  /// Opens the system "install unknown apps" settings screen.
  Future<void> openInstallPermissionSettings() =>
      _channel.invokeMethod<void>('openInstallPermissionSettings');

  /// Parses an APK with Android PackageManager and returns its identity
  /// (`packageName`, `versionName`, `versionCode`, `minSdk`,
  /// `signingFingerprint`).
  Future<Map<String, Object?>> verifyApk(String path) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'verifyApk',
      {'path': path},
    );
    return result ?? const {};
  }

  /// Installs an APK through a PackageInstaller session.
  ///
  /// [packageName] and [signingFingerprint] are optional trust checks: when
  /// provided, the native side refuses mismatched APKs.
  /// Returns a map with `sessionId`, `packageName` and `status`.
  Future<Map<String, Object?>> installApk({
    required String path,
    String? packageName,
    String? signingFingerprint,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'installApk',
      {
        'path': path,
        'packageName': packageName,
        'signingFingerprint': signingFingerprint,
      }..removeWhere((_, v) => v == null),
    );
    return result ?? const {};
  }

  /// Legacy picker flow: stages an APK and opens the ACTION_VIEW installer.
  Future<void> installExtensionApk(String path) =>
      _channel.invokeMethod<void>('installExtensionApk', {'path': path});

  /// Requests uninstall of an extension package through PackageInstaller.
  Future<Map<String, Object?>> uninstallExtension(String packageName) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'uninstallExtension',
      {'packageName': packageName},
    );
    return result ?? const {};
  }

  // ------------------------------------------------------------------
  // Extension runtime (executes installed Mihon/Tachiyomi APKs natively)
  // ------------------------------------------------------------------

  /// Loads every installed, loadable extension and returns all of their
  /// registered sources (`id`, `name`, `lang`, `supportsLatest`,
  /// `isConfigurable`, `packageName`, `nsfw`, ...).
  Future<List<Map<String, Object?>>> runtimeSources() async {
    final rows = await _channel.invokeListMethod<Object?>('sources');
    return (rows ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList();
  }

  /// Loads a single extension package and returns its sources.
  Future<List<Map<String, Object?>>> loadSources(String packageName) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'loadSources',
      {'packageName': packageName},
    );
    final rows = result?['sources'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList();
  }

  /// Popular manga for [sourceId] at [page] (1-based).
  /// Returns `{mangas: [...], hasNextPage: bool}`.
  Future<Map<String, Object?>> popularManga(int sourceId, int page) =>
      _mangaPage('popularManga', sourceId, page);

  /// Latest updates for [sourceId] at [page].
  Future<Map<String, Object?>> latestManga(int sourceId, int page) =>
      _mangaPage('latestManga', sourceId, page);

  /// Search/browse [sourceId]. [filterKey] + [selections] apply the filter
  /// state previously returned by [sourceFilters].
  Future<Map<String, Object?>> searchManga(
    int sourceId,
    int page,
    String query, {
    String? filterKey,
    List<Map<String, Object?>>? selections,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'searchManga',
      {
        'sourceId': sourceId,
        'page': page,
        'query': query,
        'filterKey': filterKey,
        'selections': selections,
      }..removeWhere((_, v) => v == null),
    );
    return result ?? const {};
  }

  /// Returns `{key, filters}` where `filters` is the serialized filter tree
  /// and `key` must be passed back to [searchManga].
  Future<Map<String, Object?>> sourceFilters(int sourceId) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'sourceFilters',
      {'sourceId': sourceId},
    );
    return result ?? const {};
  }

  /// Manga details + chapter list for a previously listed manga.
  /// Returns the manga map plus `chapters: [...]` (each with a `key`).
  Future<Map<String, Object?>> mangaDetails(int sourceId, String mangaKey) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'mangaDetails',
      {'sourceId': sourceId, 'mangaKey': mangaKey},
    );
    return result ?? const {};
  }

  /// Pages for a chapter. Returns `{pages: [{index,url,imageUrl,key}]}`.
  Future<Map<String, Object?>> pageList(int sourceId, String chapterKey) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pageList',
      {'sourceId': sourceId, 'chapterKey': chapterKey},
    );
    return result ?? const {};
  }

  /// Direct image URL for a page (may require source headers to load).
  Future<String?> pageImageUrl(int sourceId, String pageKey) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pageImageUrl',
      {'sourceId': sourceId, 'pageKey': pageKey},
    );
    return result?['url']?.toString();
  }

  /// Downloads a page image through the extension's own HTTP stack
  /// (cookies, headers, Cloudflare handling included).
  /// Returns `{bytes: Uint8List, contentType: String}`.
  Future<Map<String, Object?>> pageImage(int sourceId, String pageKey) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pageImage',
      {'sourceId': sourceId, 'pageKey': pageKey},
    );
    return result ?? const {};
  }

  /// Drops all cached manga/chapter/page/filter/source objects.
  Future<void> clearRuntimeCaches() =>
      _channel.invokeMethod<void>('clearRuntimeCaches');

  // ------------------------------------------------------------------
  // Anime extension runtime (Aniyomi `animesource` ABI)
  // ------------------------------------------------------------------

  /// Loads every installed, loadable anime extension and returns all of
  /// their registered sources.
  Future<List<Map<String, Object?>>> animeSources() async {
    final rows = await _channel.invokeListMethod<Object?>('animeSources');
    return (rows ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList();
  }

  /// Loads a single anime extension package and returns its sources.
  Future<List<Map<String, Object?>>> loadAnimeSources(
    String packageName,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'loadAnimeSources',
      {'packageName': packageName},
    );
    final rows = result?['sources'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList();
  }

  /// Popular anime for [sourceId] at [page] (1-based).
  /// Returns `{animes: [...], hasNextPage: bool}`.
  Future<Map<String, Object?>> popularAnime(int sourceId, int page) =>
      _animePage('popularAnime', sourceId, page);

  /// Latest updates for [sourceId] at [page].
  Future<Map<String, Object?>> latestAnime(int sourceId, int page) =>
      _animePage('latestAnime', sourceId, page);

  /// Search/browse [sourceId]. [filterKey] + [selections] apply the filter
  /// state previously returned by [animeSourceFilters].
  Future<Map<String, Object?>> searchAnime(
    int sourceId,
    int page,
    String query, {
    String? filterKey,
    List<Map<String, Object?>>? selections,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'searchAnime',
      {
        'sourceId': sourceId,
        'page': page,
        'query': query,
        'filterKey': filterKey,
        'selections': selections,
      }..removeWhere((_, v) => v == null),
    );
    return result ?? const {};
  }

  /// Returns `{key, filters}` for [sourceId].
  Future<Map<String, Object?>> animeSourceFilters(int sourceId) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeSourceFilters',
      {'sourceId': sourceId},
    );
    return result ?? const {};
  }

  /// Anime details + episode list. Returns the anime map plus
  /// `episodes: [...]` (each with a `key`).
  Future<Map<String, Object?>> animeDetails(
    int sourceId,
    String animeKey,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeDetails',
      {'sourceId': sourceId, 'animeKey': animeKey},
    );
    return result ?? const {};
  }

  /// Episode list only (refresh without details).
  Future<Map<String, Object?>> animeEpisodeList(
    int sourceId,
    String animeKey,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeEpisodeList',
      {'sourceId': sourceId, 'animeKey': animeKey},
    );
    return result ?? const {};
  }

  /// Hosters for an episode. Returns `{hosters: [...]}` (each with a `key`).
  Future<Map<String, Object?>> animeHosterList(
    int sourceId,
    String episodeKey,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeHosterList',
      {'sourceId': sourceId, 'episodeKey': episodeKey},
    );
    return result ?? const {};
  }

  /// Resolved videos for a hoster. Returns `{videos: [...]}`.
  Future<Map<String, Object?>> animeVideoList(
    int sourceId,
    String hosterKey,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeVideoList',
      {'sourceId': sourceId, 'hosterKey': hosterKey},
    );
    return result ?? const {};
  }

  /// Direct videos for lib-14 sources that have no hoster step.
  Future<Map<String, Object?>> animeEpisodeVideos(
    int sourceId,
    String episodeKey,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeEpisodeVideos',
      {'sourceId': sourceId, 'episodeKey': episodeKey},
    );
    return result ?? const {};
  }

  /// Downloads an anime thumbnail through the extension's HTTP stack.
  /// Returns `{bytes: Uint8List, contentType: String}`.
  Future<Map<String, Object?>> animeThumbnail(
    int sourceId,
    String animeKey,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'animeThumbnail',
      {'sourceId': sourceId, 'animeKey': animeKey},
    );
    return result ?? const {};
  }

  /// Drops all cached anime objects.
  Future<void> clearAnimeRuntimeCaches() =>
      _channel.invokeMethod<void>('clearAnimeRuntimeCaches');

  Future<Map<String, Object?>> _animePage(
    String method,
    int sourceId,
    int page,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      method,
      {'sourceId': sourceId, 'page': page},
    );
    return result ?? const {};
  }

  Future<Map<String, Object?>> _mangaPage(
    String method,
    int sourceId,
    int page,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      method,
      {'sourceId': sourceId, 'page': page},
    );
    return result ?? const {};
  }

  /// Stream of install/uninstall results and package-change notifications.
  Stream<Map<String, Object?>> get events => _events
          .receiveBroadcastStream()
          .map((event) => Map<String, Object?>.from(event as Map))
          .handleError((Object error) {
        // Channel errors are surfaced to listeners as empty stream errors.
        throw error;
      });

  /// Converts native icon bytes (`iconPng`) into a usable [Uint8List].
  static Uint8List? iconBytes(Map<String, Object?> row) {
    final value = row['iconPng'];
    if (value is Uint8List) return value;
    if (value is List<int>) return Uint8List.fromList(value);
    return null;
  }
}
