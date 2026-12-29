/// Build-time configuration. Supply values with --dart-define when required.
/// No secret credentials should be embedded in a client application.
abstract final class AppConfig {
  static const appName = 'Aniyomi Legacy';
  static const environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'development',
  );
  static const logNetwork = bool.fromEnvironment(
    'LOG_NETWORK',
    defaultValue: false,
  );
  static const requestTimeoutSeconds = int.fromEnvironment(
    'REQUEST_TIMEOUT_SECONDS',
    defaultValue: 30,
  );

  static bool get isProduction => environment == 'production';
  static bool get isDevelopment => environment == 'development';
}
