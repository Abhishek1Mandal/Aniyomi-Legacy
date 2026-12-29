import 'package:flutter/services.dart';

/// Flutter-to-Android boundary for the original Aniyomi extension runtime.
///
/// This is intentionally a narrow, versioned contract. The Android host must
/// implement the original extension ABI and return JSON-safe DTOs; Flutter
/// must never attempt to load DEX/APK bytecode itself.
class LegacyExtensionBridge {
  static const _channel = MethodChannel('org.aniyomilegacy/extensions.v1');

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

  Future<List<Map<String, Object?>>> installedExtensions() async {
    final rows = await _channel.invokeListMethod<Object?>('installedExtensions');
    return (rows ?? const []).whereType<Map>().map((row) => Map<String, Object?>.from(row)).toList();
  }
}
