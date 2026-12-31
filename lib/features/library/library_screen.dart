import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../settings/settings_store.dart';
import 'library_database.dart';
import 'library_providers.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});
  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _kind = 'manga';
  int? _categoryId;

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(libraryDatabaseProvider);
    final settings = ref.watch(settingsStoreProvider);
    final hideHidden = settings['hidden_categories'] as bool? ?? true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: 'Library settings',
            onPressed: () => context.push('/settings/library'),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                  value: 'manga',
                  label: Text('Manga'),
                  icon: Icon(Icons.menu_book_outlined)),
              ButtonSegment(
                  value: 'anime',
                  label: Text('Anime'),
                  icon: Icon(Icons.movie_outlined)),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() {
              _kind = v.first;
              _categoryId = null;
            }),
          ),
        ),
        FutureBuilder<List<LibraryCategory>>(
          key: ValueKey('$_kind-$hideHidden'),
          future: db.categories(_kind, includeHidden: !hideHidden),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            final categories = snapshot.data ?? const <LibraryCategory>[];
            return SizedBox(
              height: 54,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 6),
                      child: ChoiceChip(
                          label: const Text('All'),
                          selected: _categoryId == null,
                          onSelected: (_) =>
                              setState(() => _categoryId = null))),
                  for (final category in categories)
                    Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        child: ChoiceChip(
                          label: Text(category.name),
                          selected: _categoryId == category.id,
                          onSelected: (_) =>
                              setState(() => _categoryId = category.id),
                        )),
                ],
              ),
            );
          },
        ),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder<List<LibraryEntry>>(
            key: ValueKey('entries-$_kind-$_categoryId'),
            future: db.entries(_kind, categoryId: _categoryId),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return Center(
                    child: Text('Could not load library: ${snapshot.error}'));
              final entries = snapshot.data ?? const <LibraryEntry>[];
              if (entries.isEmpty) {
                return Center(
                    child: Padding(
                        padding: const EdgeInsets.all(28),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.collections_bookmark_outlined,
                              size: 54,
                              color: Theme.of(context).colorScheme.secondary),
                          const SizedBox(height: 14),
                          Text(
                              'Your ${_kind == 'manga' ? 'manga' : 'anime'} library is empty',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          const Text(
                              'Add titles from compatible sources after the source and catalogue engine is connected.',
                              textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                              onPressed: () =>
                                  context.push('/settings/library'),
                              icon: const Icon(Icons.category_outlined),
                              label: const Text('Manage categories')),
                        ])));
              }
              return ListView.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final item = entries[index];
                  return ListTile(
                    leading: const CircleAvatar(
                        child: Icon(Icons.menu_book_outlined)),
                    title: Text(item.title),
                    subtitle: Text(item.status),
                    trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                    title: const Text('Remove entry?'),
                                    content: Text(
                                        'Remove "${item.title}" from this local library?'),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Remove'))
                                    ],
                                  ));
                          if (confirmed == true) await db.deleteEntry(item.id);
                          if (mounted) setState(() {});
                        }),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
