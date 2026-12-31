import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../settings/settings_store.dart';
import '../../localization/aniyomi_strings.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AniyomiStrings.of(context)!;
    final nav = ref.watch(settingsStoreProvider)['appearance.navigation_style'] as String? ?? 'MOVE_MANGA_TO_MORE';
    final hidden = switch (nav) {
      'MOVE_UPDATES_TO_MORE' => (s.updates, Icons.update, '/updates'),
      'MOVE_HISTORY_TO_MORE' => (s.history, Icons.history, '/history'),
      'MOVE_BROWSE_TO_MORE' => (s.browse, Icons.explore_outlined, '/extensions'),
      _ => (s.manga, Icons.menu_book_outlined, '/library'),
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.more)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: ListTile(leading: Icon(hidden.$2), title: Text(hidden.$1), trailing: const Icon(Icons.chevron_right), onTap: () => context.go(hidden.$3))),
        Card(child: ListTile(leading: const Icon(Icons.settings_outlined), title: Text(s.settings), subtitle: Text(s.settingsDescription), trailing: const Icon(Icons.chevron_right), onTap: () => context.go('/settings'))),
      ]),
    );
  }
}
