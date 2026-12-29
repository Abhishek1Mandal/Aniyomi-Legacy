import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logging/app_logger.dart';

/// Installs process-wide Flutter and platform error reporting hooks.
/// Production telemetry can be connected here later without changing features.
abstract final class ErrorHandler {
  static void install() {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      AppLogger.error(
        'Flutter framework error: ${details.exceptionAsString()}',
        error: details.exception,
        stackTrace: details.stack,
      );
    };

    PlatformDispatcher.instance.onError = (error, stackTrace) {
      AppLogger.error(
        'Uncaught platform error',
        error: error,
        stackTrace: stackTrace,
      );
      return true;
    };

    if (kDebugMode) {
      AppLogger.info('Global error handling installed');
    }
  }

  static Future<void> runGuarded(Future<void> Function() action) async {
    await runZonedGuarded(action, (error, stackTrace) {
      AppLogger.error('Uncaught asynchronous error',
          error: error, stackTrace: stackTrace);
    });
  }
}
