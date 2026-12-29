import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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
  Widget build(BuildContext context) {
    final selected = _items.indexWhere((item) => item.path == location);
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected < 0 ? 0 : selected,
        onDestinationSelected: (index) => context.go(_items[index].path),
        destinations: [
          for (final item in _items)
            NavigationDestination(
              icon: Icon(item.icon),
              label: item.label,
            ),
        ],
      ),
    );
  }
}
