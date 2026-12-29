import 'dart:developer' as developer;

import '../config/app_config.dart';

enum LogLevel { debug, info, warning, error }

/// Small logging facade so the app can change its logging backend centrally.
abstract final class AppLogger {
  static void debug(String message, {Object? error, StackTrace? stackTrace}) {
    if (!AppConfig.isProduction) {
      _write(LogLevel.debug, message, error, stackTrace);
    }
  }

  static void info(String message) =>
      _write(LogLevel.info, message, null, null);

  static void warning(String message, {Object? error, StackTrace? stackTrace}) =>
      _write(LogLevel.warning, message, error, stackTrace);

  static void error(String message, {Object? error, StackTrace? stackTrace}) =>
      _write(LogLevel.error, message, error, stackTrace);

  static void _write(
    LogLevel level,
    String message,
    Object? error,
    StackTrace? stackTrace,
  ) {
    developer.log(
      message,
      name: 'AniyomiLegacy.${level.name}',
      error: error,
      stackTrace: stackTrace,
      level: switch (level) {
        LogLevel.debug => 500,
        LogLevel.info => 800,
        LogLevel.warning => 900,
        LogLevel.error => 1000,
      },
    );
  }
}
