import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/storage/cache_cleanup.dart';

import 'app/app_shell.dart';
import 'core/theme/app_theme.dart';
import 'features/library/library_screen.dart';
import 'features/library/library_database.dart';
import 'features/library/library_providers.dart';
import 'features/extensions/extensions_screen.dart';
import 'features/extensions/browse_screen.dart';
import 'features/more/more_screen.dart';
import 'features/placeholder/destination_screen.dart';
import 'features/reader/reader_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/settings/appearance_settings_screen.dart';
import 'features/settings/appearance_language_screen.dart';
import 'features/settings/library_settings_screen.dart';
import 'features/settings/settings_store.dart';
import 'features/settings/player_settings_screen.dart';
import 'features/settings/tracking_settings_screen.dart';
import 'features/settings/browse_storage_settings_screen.dart';
import 'localization/aniyomi_strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final preferences = await SharedPreferences.getInstance();
  await CacheCleanup.run();
  final settingsStore = SettingsStore(preferences);
  final libraryDatabase = LibraryDatabase();
  final currentValues = settingsStore.values;
  final migratedDefaults = await libraryDatabase.migrateLegacyPreferences(currentValues);
  for (final entry in migratedDefaults.entries) {
    if (currentValues[entry.key] == null) {
      await settingsStore.setValue(entry.key, entry.value);
    }
  }
  final start = settingsStore.getValue<String>('appearance.start_screen', 'ANIME');
  final initialLocation = switch (start) {
    'MANGA' => '/library',
    'UPDATES' => '/updates',
    'HISTORY' => '/history',
    'BROWSE' => '/browse',
    _ => '/',
  };
  runApp(ProviderScope(
    overrides: [
      settingsStoreProvider.overrideWith((ref) => settingsStore),
      libraryDatabaseProvider.overrideWith((ref) => libraryDatabase),
    ],
    child: AniyomiLegacyApp(initialLocation: initialLocation),
  ));
}

class AniyomiLegacyApp extends ConsumerStatefulWidget {
  const AniyomiLegacyApp({required this.initialLocation, super.key});
  final String initialLocation;

  @override
  ConsumerState<AniyomiLegacyApp> createState() => _AniyomiLegacyAppState();
}

class _AniyomiLegacyAppState extends ConsumerState<AniyomiLegacyApp> with WidgetsBindingObserver {
  late final GoRouter _router;
  StreamSubscription<Uri>? _deepLinks;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _deepLinks = AppLinks().uriLinkStream.handleError((_) {}).listen(_handleDeepLink);
      unawaited(AppLinks().getInitialLink().then((uri) {
        if (uri != null) _handleDeepLink(uri);
      }).catchError((_) {}));
    } catch (_) {}
    _router = GoRouter(
      initialLocation: widget.initialLocation,
      redirect: (context, state) {
        final scheme = state.uri.scheme;
        if (scheme.isEmpty || scheme == 'http' || scheme == 'https') return null;
        final config = _router.routerDelegate.currentConfiguration;
        var location = config.lastOrNull?.matchedLocation ?? '';
        if (location.isEmpty) {
          final pending = ref.read(settingsStoreProvider)['tracking.oauth_service'];
          location = pending == null ? '/' : '/settings/tracking';
        }
        return location;
      },
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
          routes: [
            GoRoute(path: '/', builder: (_, __) => const LibraryScreen(kind: 'anime')),
            GoRoute(path: '/library', builder: (_, __) => const LibraryScreen(kind: 'manga')),
            GoRoute(path: '/extensions', builder: (_, __) => const ExtensionsScreen()),
            GoRoute(path: '/browse', builder: (_, __) => const BrowseScreen()),
            GoRoute(path: '/updates', builder: (context, __) => DestinationScreen(title: AniyomiStrings.of(context)!.updates)),
            GoRoute(path: '/history', builder: (context, __) => DestinationScreen(title: AniyomiStrings.of(context)!.history)),
            GoRoute(path: '/more', builder: (_, __) => const MoreScreen()),
            GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen(), routes: [
              GoRoute(path: 'appearance', builder: (_, __) => const AppearanceSettingsScreen(), routes: [
                GoRoute(path: 'language', builder: (_, __) => const AppearanceLanguageScreen()),
              ]),
              GoRoute(path: 'library', builder: (_, __) => const LibrarySettingsScreen()),
              GoRoute(path: 'reader', builder: (_, __) => const ReaderSettingsScreen()),
              GoRoute(path: 'tracking', builder: (_, __) => const TrackingSettingsScreen()),
              GoRoute(path: 'browse', builder: (_, __) => const BrowseSettingsScreen()),
              GoRoute(path: 'data-storage', builder: (_, __) => const DataStorageSettingsScreen()),
              GoRoute(path: 'player', builder: (_, __) => const PlayerSettingsScreen(), routes: [
                GoRoute(path: ':category', builder: (_, state) => PlayerSettingsCategoryScreen(category: state.pathParameters['category']!)),
              ]),
            ]),
          ],
        ),
        GoRoute(
          path: '/reader/:entryId',
          builder: (context, state) => ReaderScreen(
            title: state.extra as String? ?? 'Manga',
          ),
        ),
      ],
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(CacheCleanup.run());
    }
  }

  void _handleDeepLink(Uri uri) {
    if (!mounted) return;
    unawaited(handleTrackingDeepLink(uri, ref));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinks?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final values = ref.watch(settingsStoreProvider);
    final themeModeValue = values['appearance.theme_mode'] as String? ?? 'system';
    final appTheme = values['appearance.app_theme'] as String? ?? 'default';
    final pureBlack = values['appearance.pure_black'] as bool? ?? false;
    final language = values['appearance.language'] as String? ?? 'system';
    final themeMode = switch (themeModeValue) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final locale = language == 'system' ? null : Locale(language);

    return MaterialApp.router(
      onGenerateTitle: (context) => AniyomiStrings.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AniyomiStrings.supportedLocales,
      localizationsDelegates: const [
        AniyomiStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightFor(appTheme),
      darkTheme: pureBlack ? AppTheme.pureBlackFor(appTheme) : AppTheme.darkFor(appTheme),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}
