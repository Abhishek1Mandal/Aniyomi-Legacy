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
