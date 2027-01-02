import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../settings/settings_store.dart';
import '../settings/browse_storage_settings_screen.dart';

class BrowseScreen extends ConsumerWidget {
  const BrowseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(settingsStoreProvider);
    final animeRepos = _repoCount(values['browse.anime_stores']);
    final mangaRepos = _repoCount(values['browse.manga_repositories']);
    final sections = <_BrowseItem>[
      _BrowseItem(
          'Anime Sources',
          'Explore sources provided by your anime repositories.',
          null,
          '/browse/anime-sources',
          animeRepos),
      _BrowseItem(
          'Manga Sources',
          'Explore manga sources provided by your repositories.',
          null,
          '/browse/manga-sources',
          mangaRepos),
      const _BrowseItem('Anime Extensions', 'View and manage extensions for anime sources.', Icons.extension_outlined, '/browse/anime-extensions'),
      const _BrowseItem('Manga Extensions', 'View and manage extensions for manga sources.', Icons.extension, '/browse/manga-extensions'),
      const _BrowseItem(
          'Migrate Anime',
          'Transfer your anime library from another app or backup.',
          null,
          '/browse/migrate-anime'),
      const _BrowseItem(
          'Migrate Manga',
          'Transfer your manga library from another app or backup.',
          null,
          '/browse/migrate-manga'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Browse'), actions: [
        IconButton(
          tooltip: 'Browse settings and repositories',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrowseSettingsScreen())),
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Text('Discover', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('Browse sources, manage extensions, or migrate your library.', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          for (final item in sections)
            Card(
              clipBehavior: Clip.antiAlias,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                leading: item.icon == null
                    ? null
                    : CircleAvatar(
                  backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                  foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                  child: Icon(item.icon),
                ),
                title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(item.description),
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (item.count != null) Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Chip(label: Text('${item.count} repos'), visualDensity: VisualDensity.compact),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
                onTap: () => context.push(item.route),
              ),
            ),
        ],
      ),
    );
  }

  int _repoCount(Object? raw) {
    if (raw is! String || raw.isEmpty) return 0;
    try {
      return (jsonDecode(raw) as List).length;
    } catch (_) {
      return 0;
    }
  }
}

class _BrowseItem {
  const _BrowseItem(this.title, this.description, this.icon, this.route, [this.count]);
  final String title, description, route;
  final IconData? icon;
  final int? count;
}
