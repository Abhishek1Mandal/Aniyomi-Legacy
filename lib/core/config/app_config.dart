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

  static const anilistClientId =
      String.fromEnvironment('ANILIST_CLIENT_ID');

  static const anilistClientSecret =
      String.fromEnvironment('ANILIST_CLIENT_SECRET');

  static const anilistRedirectUri =
      String.fromEnvironment('ANILIST_REDIRECT_URI');

  static const malClientId =
      String.fromEnvironment('MAL_CLIENT_ID');

  static const malRedirectUri =
      String.fromEnvironment('MAL_REDIRECT_URI');

  static const kitsuClientId =
      String.fromEnvironment('KITSU_CLIENT_ID');

  static const shikimoriClientId =
      String.fromEnvironment('SHIKIMORI_CLIENT_ID');

  static const shikimoriRedirectUri =
      String.fromEnvironment('SHIKIMORI_REDIRECT_URI');

  static const shikimoriClientSecret =
      String.fromEnvironment('SHIKIMORI_CLIENT_SECRET');

  static const kitsuUsername =
      String.fromEnvironment('KITSU_USERNAME');

  static const kitsuPassword =
      String.fromEnvironment('KITSU_PASSWORD');

  static const kitsuClientSecret =
      String.fromEnvironment('KITSU_CLIENT_SECRET');

  static bool get isProduction => environment == 'production';
  static bool get isDevelopment => environment == 'development';
}
