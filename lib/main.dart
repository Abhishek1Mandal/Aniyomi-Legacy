import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_theme.dart';
import 'features/extensions/extensions_screen.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/settings/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final settingsStore = SettingsStore(preferences);
  runApp(ProviderScope(
    overrides: [settingsStoreProvider.overrideWith((ref) => settingsStore)],
    child: const AniyomiLegacyApp(),
  ));
}

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/library', builder: (_, __) => const LibraryScreen()),
        GoRoute(path: '/extensions', builder: (_, __) => const ExtensionsScreen()),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen(), routes: [
          GoRoute(path: 'appearance', builder: (_, __) => const AppearanceSettingsScreen()),
          GoRoute(path: 'library', builder: (_, __) => const LibrarySettingsScreen()),
          GoRoute(path: 'reader', builder: (_, __) => const ReaderSettingsScreen()),
        ]),
      ],
    ),
  ],
);

class AniyomiLegacyApp extends ConsumerWidget {
  const AniyomiLegacyApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeModeValue = ref.watch(settingsStoreProvider.select((state) => state['appearance.theme_mode'])) as String? ?? 'system';
    final pureBlack = ref.watch(settingsStoreProvider.select((state) => state['appearance.pure_black'])) as bool? ?? false;
    final themeMode = switch (themeModeValue) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return MaterialApp.router(
      title: 'Aniyomi Legacy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightFor(ref.watch(settingsStoreProvider.select((state) => state['appearance.app_theme'])) as String? ?? 'default'),
      darkTheme: pureBlack ? AppTheme.pureBlackFor(ref.watch(settingsStoreProvider.select((state) => state['appearance.app_theme'])) as String? ?? 'default') : AppTheme.darkFor(ref.watch(settingsStoreProvider.select((state) => state['appearance.app_theme'])) as String? ?? 'default'),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}

class AppShell extends StatelessWidget {
  const AppShell({required this.location, required this.child, super.key});
  final String location;
  final Widget child;
  static const _items = [
    (label: 'Home', icon: Icons.home_rounded, path: '/'),
    (label: 'Library', icon: Icons.collections_bookmark_rounded, path: '/library'),
    (label: 'Extensions', icon: Icons.extension_rounded, path: '/extensions'),
    (label: 'Settings', icon: Icons.settings_rounded, path: '/settings'),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: child),
    bottomNavigationBar: NavigationBar(
      selectedIndex: location.startsWith('/settings') ? 3 : _items.indexWhere((e) => e.path == location).clamp(0, 3),
      onDestinationSelected: (index) => context.go(_items[index].path),
      destinations: [for (final item in _items) NavigationDestination(icon: Icon(item.icon), label: item.label)],
    ),
  );
}
