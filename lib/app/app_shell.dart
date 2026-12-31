import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/settings/settings_store.dart';
import '../localization/aniyomi_strings.dart';

class AppShell extends ConsumerWidget {
  const AppShell({required this.location, required this.child, super.key});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AniyomiStrings.of(context)!;
    final values = ref.watch(settingsStoreProvider);
    final navStyle = values['appearance.navigation_style'] as String? ?? 'MOVE_MANGA_TO_MORE';
    final tabletMode = values['appearance.tablet_ui'] as String? ?? 'automatic';

    final all = <_Destination>[
      _Destination(s.anime, Icons.movie_outlined, '/'),
      _Destination(s.manga, Icons.menu_book_outlined, '/library'),
      _Destination(s.updates, Icons.update, '/updates'),
      _Destination(s.history, Icons.history, '/history'),
      _Destination(s.browse, Icons.explore_outlined, '/extensions'),
    ];
    final hiddenPath = switch (navStyle) {
      'MOVE_UPDATES_TO_MORE' => '/updates',
      'MOVE_HISTORY_TO_MORE' => '/history',
      'MOVE_BROWSE_TO_MORE' => '/extensions',
      _ => '/library',
    };
    final visible = all.where((d) => d.path != hiddenPath).toList();
    final more = _Destination(s.more, Icons.more_horiz, '/more');
    final isHiddenRoute = location == hiddenPath;
    final destinations = [...visible, more];
    final selectedIndex = isHiddenRoute || location.startsWith('/settings') || location == '/more'
        ? destinations.length - 1
        : destinations.indexWhere((d) => d.path == location).clamp(0, destinations.length - 1).toInt();

    return LayoutBuilder(builder: (context, constraints) {
      final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
      final useTablet = switch (tabletMode) {
        'always' => true,
        'landscape' => landscape,
        'never' => false,
        _ => constraints.maxWidth >= 700,
      };
      return Scaffold(
        body: SafeArea(
          child: useTablet
              ? Row(children: [
                  NavigationRail(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (i) => context.go(destinations[i].path),
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final d in destinations)
                        NavigationRailDestination(icon: Icon(d.icon), label: Text(d.label)),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: child),
                ])
              : child,
        ),
        bottomNavigationBar: useTablet
            ? null
            : NavigationBar(
                selectedIndex: selectedIndex,
                onDestinationSelected: (i) => context.go(destinations[i].path),
                destinations: [
                  for (final d in destinations)
                    NavigationDestination(icon: Icon(d.icon), label: d.label),
                ],
              ),
      );
    });
  }
}

class _Destination {
  const _Destination(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}
