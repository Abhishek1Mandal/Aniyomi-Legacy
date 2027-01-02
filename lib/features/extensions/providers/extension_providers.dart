import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/platform/legacy_extension_bridge.dart';
import '../../settings/settings_store.dart';
import '../data/catalogue_service.dart';
import '../data/repository_store.dart';
import '../models/extension_models.dart';
import '../models/runtime_models.dart';

// ---------------------------------------------------------------------------
// Repository configuration
// ---------------------------------------------------------------------------

/// Repositories for [kind] (`anime` or `manga`). Uses `select` so unrelated
/// settings writes (e.g. sync metadata) do not retrigger catalogue fetches.
final extensionRepositoriesProvider =
    Provider.family<List<ExtensionRepository>, String>((ref, kind) {
  final key = kind == 'anime'
      ? ExtensionRepositoryStore.animeKey
      : ExtensionRepositoryStore.mangaKey;
  ref.watch(settingsStoreProvider.select((s) => s[key]));
  return ExtensionRepositoryStore(ref.read(settingsStoreProvider.notifier))
      .read(key)
      .where((r) => r.enabled)
      .toList();
});

/// Sync metadata (last sync time, last error, entry count, detected format)
/// keyed by repository URL. Stored separately from the repository list so
/// catalogue refreshes do not retrigger repository watches.
final repositorySyncStateProvider = Provider<Map<String, Map<String, Object?>>>(
  (ref) {
    final raw = ref.watch(
      settingsStoreProvider.select((s) => s['extensions.repo_sync']),
    );
    if (raw is! String || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return {
          for (final entry in decoded.entries)
            entry.key.toString(): Map<String, Object?>.from(entry.value as Map),
        };
      }
    } catch (_) {}
    return const {};
  },
);

/// Persists per-repository sync metadata (last sync time, last error,
/// extension count, detected index format) under `extensions.repo_sync`.
Future<void> persistRepositorySyncState(
  SettingsStore store,
  RepositorySyncResult result,
) async {
  final raw = store.getValue<String>('extensions.repo_sync', '{}');
  final map = <String, dynamic>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) map.addAll(decoded.cast<String, dynamic>());
  } catch (_) {}
  map[result.repository.url] = {
    'lastSync': result.repository.lastSync,
    'lastError': result.repository.lastError,
    'extensionCount': result.repository.extensionCount,
    'sourceLabel': result.repository.sourceLabel,
  };
  await store.setValue('extensions.repo_sync', jsonEncode(map));
}

// ---------------------------------------------------------------------------
// Catalogue
// ---------------------------------------------------------------------------

class CatalogueBundle {
  const CatalogueBundle({
    required this.extensions,
    required this.errors,
    required this.syncedAt,
  });

  /// All catalogue entries across enabled repositories, deduplicated by
  /// package name keeping the highest version code.
  final List<CatalogueExtension> extensions;

  /// Per-repository error strings (`repoName: message`).
  final List<String> errors;
  final DateTime syncedAt;
}

final extensionCatalogueServiceProvider =
    Provider<ExtensionCatalogueService>((ref) => ExtensionCatalogueService());

/// Fetches the real extension catalogue for [kind].
final extensionCatalogueProvider =
    FutureProvider.family<CatalogueBundle, String>((ref, kind) async {
  final repos = ref.watch(extensionRepositoriesProvider(kind));
  final service = ref.watch(extensionCatalogueServiceProvider);
  final results = await service.syncAll(repos);

  // Persist sync metadata without touching the repository list keys.
  final store = ref.read(settingsStoreProvider.notifier);
  for (final result in results) {
    await persistRepositorySyncState(store, result);
  }

  final byPackage = <String, CatalogueExtension>{};
  final errors = <String>[];
  for (final result in results) {
    if (!result.ok) {
      errors.add('${result.repository.name}: ${result.error}');
      continue;
    }
    for (final ext in result.extensions) {
      final old = byPackage[ext.packageName];
      if (old == null || ext.versionCode > old.versionCode) {
        byPackage[ext.packageName] = ext;
      }
    }
  }
  final list = byPackage.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  AppLogger.info(
    '[ExtensionCatalogue] $kind catalogue: ${list.length} extensions, '
    '${errors.length} repository errors',
  );
  return CatalogueBundle(
    extensions: list,
    errors: errors,
    syncedAt: DateTime.now(),
  );
});

// ---------------------------------------------------------------------------
// Installed extensions
// ---------------------------------------------------------------------------

final extensionBridgeProvider = Provider<LegacyExtensionBridge>(
  (ref) => LegacyExtensionBridge(),
);

/// Packages detected on the device that declare extension meta-data.
final installedExtensionsProvider =
    FutureProvider<List<InstalledExtension>>((ref) async {
  final bridge = ref.watch(extensionBridgeProvider);
  final rows = await bridge.installedExtensions();
  return rows.map(_installedFromMap).toList();
});

InstalledExtension _installedFromMap(Map<String, Object?> row) {
  return InstalledExtension(
    packageName: (row['packageName'] ?? '').toString(),
    label: (row['label'] ?? row['packageName'] ?? '').toString(),
    versionName: (row['versionName'] ?? '').toString(),
    versionCode: int.tryParse('${row['versionCode'] ?? 0}') ?? 0,
    iconPng: LegacyExtensionBridge.iconBytes(row),
    extensionLibVersion: row['extensionLibVersion']?.toString(),
    extensionClass: row['extensionClass']?.toString(),
    signingFingerprint: row['signingFingerprint']?.toString(),
    apkPath: row['apkPath']?.toString(),
    minSdk: int.tryParse('${row['minSdk'] ?? 0}'),
  );
}

/// Native install/uninstall/package-change events.
final extensionEventsProvider = StreamProvider<Map<String, Object?>>((ref) {
  return ref.watch(extensionBridgeProvider).events;
});

/// All sources registered by installed, loadable extension APKs.
///
/// Each entry was instantiated natively through the Mihon-compatible
/// extension runtime — no repository metadata is required.
final runtimeSourcesProvider = FutureProvider<List<RuntimeSource>>((ref) async {
  final bridge = ref.watch(extensionBridgeProvider);
  final rows = await bridge.runtimeSources();
  final installed = await bridge.installedExtensions();
  final labels = <String, String>{
    for (final e in installed)
      (e['packageName'] ?? '').toString(): (e['label'] ?? '').toString(),
  };
  return rows
      .map((row) => RuntimeSource.fromMap(
            row,
            extensionLabel:
                labels[(row['packageName'] ?? '').toString()] ?? '',
          ))
      .toList();
});

/// All anime sources registered by installed, loadable anime extension APKs
/// (Aniyomi `animesource` ABI, extensions-lib 14/16/17).
final runtimeAnimeSourcesProvider =
    FutureProvider<List<RuntimeSource>>((ref) async {
  final bridge = ref.watch(extensionBridgeProvider);
  final rows = await bridge.animeSources();
  final installed = await bridge.installedExtensions();
  final labels = <String, String>{
    for (final e in installed)
      (e['packageName'] ?? '').toString(): (e['label'] ?? '').toString(),
  };
  return rows
      .map((row) => RuntimeSource.fromMap(
            row,
            extensionLabel:
                labels[(row['packageName'] ?? '').toString()] ?? '',
          ))
      .toList();
});

// ---------------------------------------------------------------------------
// Merged catalogue + installed state
// ---------------------------------------------------------------------------

/// Per-package merged view used by the extension tabs.
class ExtensionStatus {
  const ExtensionStatus({
    required this.catalogue,
    this.installed,
  });

  final CatalogueExtension catalogue;
  final InstalledExtension? installed;

  bool get isInstalled => installed != null;
  bool get hasUpdate =>
      installed != null && catalogue.versionCode > installed!.versionCode;
}

final extensionStatusProvider =
    Provider.family<AsyncValue<List<ExtensionStatus>>, String>((ref, kind) {
  final catalogue = ref.watch(extensionCatalogueProvider(kind));
  final installed = ref.watch(installedExtensionsProvider);
  return catalogue.when(
    data: (bundle) => installed.when(
      data: (packages) {
        final byPackage = {for (final e in packages) e.packageName: e};
        return AsyncValue.data([
          for (final ext in bundle.extensions)
            ExtensionStatus(
              catalogue: ext,
              installed: byPackage[ext.packageName],
            ),
        ]);
      },
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.data([
        for (final ext in bundle.extensions) ExtensionStatus(catalogue: ext),
      ]),
    ),
    loading: () => const AsyncValue.loading(),
    error: (e, st) => AsyncValue.error(e, st),
  );
});

// ---------------------------------------------------------------------------
// Download + install
// ---------------------------------------------------------------------------

/// Outcome of an install attempt.
class InstallOutcome {
  const InstallOutcome({required this.status, this.message, this.packageName});

  /// `pending_user_confirmation`, `success`, `failure`, ...
  final String status;
  final String? message;
  final String? packageName;

  bool get needsUserConfirmation => status == 'pending_user_confirmation';
  bool get succeeded => status == 'success';
}

enum InstallStage { downloading, verifying, installing, done, failed }

class InstallProgress {
  const InstallProgress({
    required this.stage,
    this.received = 0,
    this.total = 0,
    this.message,
  });

  final InstallStage stage;
  final int received;
  final int total;
  final String? message;

  double get fraction =>
      total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0;
}

/// Downloads catalogue APKs, verifies them against catalogue metadata and
/// repo signing keys, then hands them to the Android PackageInstaller.
class ExtensionInstaller {
  ExtensionInstaller({LegacyExtensionBridge? bridge, Dio? dio})
      : _bridge = bridge ?? LegacyExtensionBridge(),
        _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(minutes: 5),
            ));

  final LegacyExtensionBridge _bridge;
  final Dio _dio;

  Future<Directory> _apkDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'extension_apks'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Downloads [extension.apkUrl] to app storage with progress callbacks.
  Future<String> downloadApk(
    CatalogueExtension extension, {
    void Function(InstallProgress)? onProgress,
  }) async {
    final dir = await _apkDirectory();
    final safeName = extension.packageName.replaceAll(
      RegExp(r'[^a-zA-Z0-9._-]'),
      '_',
    );
    final fileName = '$safeName-${extension.versionCode}.apk';
    final target = File(p.join(dir.path, fileName));

    AppLogger.info(
      '[ExtensionDownload] ${extension.packageName} -> ${extension.apkUrl}',
    );
    onProgress?.call(const InstallProgress(
      stage: InstallStage.downloading,
      message: 'Downloading…',
    ));

    try {
      await _dio.download(
        extension.apkUrl,
        target.path,
        onReceiveProgress: (received, total) {
          onProgress?.call(InstallProgress(
            stage: InstallStage.downloading,
            received: received,
            total: total,
            message: total > 0
                ? '${(received / total * 100).toStringAsFixed(0)}%'
                : null,
          ));
        },
      );
    } on DioException catch (e) {
      AppLogger.warning(
        '[ExtensionDownload] ${extension.packageName} failed: '
        '${e.message} (${e.response?.statusCode})',
      );
      throw ExtensionInstallException(
        'Download failed (${e.response?.statusCode ?? 'network error'}): '
        '${e.message ?? 'network error'}\nURL: ${extension.apkUrl}',
      );
    }

    // Basic integrity check: ZIP magic + AndroidManifest entry.
    final length = await target.length();
    if (length < 22) {
      await target.delete().catchError((_) => target);
      throw const ExtensionInstallException(
          'Downloaded file is too small to be an APK.');
    }
    final header = await target.openRead(0, 4).fold<List<int>>(
      <int>[],
      (acc, chunk) => acc..addAll(chunk),
    );
    if (header.length < 4 || !(header[0] == 0x50 && header[1] == 0x4B)) {
      await target.delete().catchError((_) => target);
      throw const ExtensionInstallException(
          'Downloaded file is not a valid APK.');
    }
    final hasManifest = await _zipHasEntry(target.path, 'AndroidManifest.xml');
    if (!hasManifest) {
      await target.delete().catchError((_) => target);
      throw const ExtensionInstallException(
          'APK is missing AndroidManifest.xml.');
    }
    return target.path;
  }

  static Future<bool> _zipHasEntry(String path, String name) async {
    try {
      final bytes = await File(path).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      return archive.files.any((f) => f.name == name);
    } catch (_) {
      return false;
    }
  }

  /// Verifies the downloaded APK against catalogue metadata and repo trust
  /// rules, then commits it to the Android package installer.
  Future<InstallOutcome> install(
    CatalogueExtension extension, {
    InstalledExtension? installed,
    void Function(InstallProgress)? onProgress,
  }) async {
    final tag = 'ExtensionInstaller';
    try {
      onProgress?.call(const InstallProgress(
        stage: InstallStage.downloading,
        message: 'Downloading extension…',
      ));
      final apkPath = await downloadApk(extension, onProgress: onProgress);

      onProgress?.call(const InstallProgress(
        stage: InstallStage.verifying,
        message: 'Verifying package…',
      ));
      final meta = await _bridge.verifyApk(apkPath);
      final apkPackage = meta['packageName']?.toString() ?? '';
      final apkVersionCode = int.tryParse('${meta['versionCode'] ?? 0}') ?? 0;
      final apkMinSdk = int.tryParse('${meta['minSdk'] ?? 0}') ?? 0;
      final apkSignature = meta['signingFingerprint']?.toString();

      if (apkPackage != extension.packageName) {
        throw ExtensionInstallException(
          'Package mismatch: catalogue expects ${extension.packageName}, '
          'APK declares $apkPackage.',
        );
      }
      if (extension.versionCode > 0 &&
          apkVersionCode > 0 &&
          apkVersionCode != extension.versionCode) {
        AppLogger.warning(
          '[$tag] ${extension.packageName}: APK versionCode $apkVersionCode '
          'differs from catalogue ${extension.versionCode}',
        );
      }

      // Repository signing-key trust check (Mihon verifies the APK signer
      // against the fingerprint published by the repository).
      final trustedKey = extension.signingKey;
      if (trustedKey != null && trustedKey.isNotEmpty) {
        final expected = _normalizeFingerprint(trustedKey);
        final actual =
            apkSignature == null ? null : _normalizeFingerprint(apkSignature);
        if (expected == null || actual == null || actual != expected) {
          AppLogger.warning(
            '[$tag] ${extension.packageName}: signing key mismatch '
            '(expected $expected, got $actual)',
          );
          throw const ExtensionInstallException(
            'APK signature does not match the repository signing key.',
          );
        }
      }

      // Signature stability: an update must keep the same signer.
      if (installed != null &&
          installed.signingFingerprint != null &&
          apkSignature != null &&
          installed.signingFingerprint!.toLowerCase() !=
              apkSignature.toLowerCase()) {
        throw const ExtensionInstallException(
          'Signature mismatch: the installed package was signed by a '
          'different certificate.',
        );
      }

      onProgress?.call(const InstallProgress(
        stage: InstallStage.installing,
        message: 'Opening Android installer…',
      ));
      AppLogger.info(
        '[$tag] installing ${extension.packageName} '
        '(v${meta['versionName']}, code $apkVersionCode, minSdk $apkMinSdk)',
      );

      final result = await _bridge.installApk(
        path: apkPath,
        packageName: extension.packageName,
        signingFingerprint:
            trustedKey == null || trustedKey.isEmpty ? null : trustedKey,
      );
      final status = result['status']?.toString() ?? 'unknown';
      AppLogger.info('[$tag] ${extension.packageName}: $status');
      return InstallOutcome(
        status: status,
        message: result['message']?.toString(),
        packageName: extension.packageName,
      );
    } on ExtensionInstallException catch (e) {
      onProgress?.call(InstallProgress(
        stage: InstallStage.failed,
        message: e.message,
      ));
      return InstallOutcome(status: 'failed', message: e.message);
    } on PlatformException catch (e) {
      final message = e.message ?? 'Platform error';
      onProgress?.call(InstallProgress(
        stage: InstallStage.failed,
        message: message,
      ));
      return InstallOutcome(status: 'failed', message: message);
    } catch (e, st) {
      AppLogger.error('[ExtensionInstaller] install failed',
          error: e, stackTrace: st);
      onProgress?.call(InstallProgress(
        stage: InstallStage.failed,
        message: '$e',
      ));
      return InstallOutcome(status: 'failed', message: '$e');
    }
  }

  Future<void> uninstall(String packageName) =>
      _bridge.uninstallExtension(packageName);
}

class ExtensionInstallException implements Exception {
  const ExtensionInstallException(this.message);
  final String message;
  @override
  String toString() => message;
}

String? _normalizeFingerprint(String value) {
  final cleaned = value.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toLowerCase();
  return cleaned.isEmpty ? null : cleaned;
}
