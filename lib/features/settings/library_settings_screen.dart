import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../library/library_database.dart';
import '../library/library_providers.dart';
import 'settings_store.dart';

class LibrarySettingsScreen extends ConsumerWidget {
  const LibrarySettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(settingsStoreProvider.notifier);
    final values = ref.watch(settingsStoreProvider);
    final db = ref.watch(libraryDatabaseProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        children: [
          _header(context, 'GENERAL CATEGORIES'),
          Card(
              child: Column(children: [
            _categoryEditorTile(context, db, 'Anime categories', 'anime'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _defaultCategoryTile(context, db, values, store,
                'Default anime category', 'anime', 'default_anime_category'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _categoryEditorTile(context, db, 'Manga categories', 'manga'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _defaultCategoryTile(context, db, values, store,
                'Default manga category', 'manga', 'default_category'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _switch(
                values,
                store,
                'categorized_display',
                'Categorized display settings',
                'Store independent display preferences for each category.',
                false),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _switch(
                values,
                store,
                'hidden_categories',
                'Hide hidden categories',
                'Do not show hidden categories in the library category selector.',
                true),
          ])),
          _header(context, 'LIBRARY UPDATES'),
          Card(
              child: Column(children: [
            _choice(
                context,
                values,
                store,
                'pref_library_update_interval_key',
                'Automatic update interval',
                const [
                  ('0', 'Never'),
                  ('12', 'Every 12 hours'),
                  ('24', 'Every 24 hours'),
                  ('48', 'Every 48 hours'),
                  ('72', 'Every 72 hours'),
                  ('168', 'Weekly'),
                ],
                '0'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _multi(context, values, store, 'library_update_restriction',
                'Device restrictions', const [
              ('wifi', 'Connected to Wi-Fi'),
              ('network_not_metered', 'Unmetered network'),
              ('ac', 'Charging'),
            ], const [
              'wifi'
            ]),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _categoryUpdateTile(
                context,
                db,
                values,
                store,
                'Anime categories to update',
                'anime',
                'animelib_update_categories',
                'animelib_update_categories_exclude'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _categoryUpdateTile(
                context,
                db,
                values,
                store,
                'Manga categories to update',
                'manga',
                'library_update_categories',
                'library_update_categories_exclude'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _switch(
                values,
                store,
                'auto_update_metadata',
                'Refresh metadata',
                'Refresh title and detail metadata when a library update runs.',
                false),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _multi(context, values, store, 'library_update_manga_restriction',
                'Smart update restrictions', const [
              ('manga_fully_read', 'Only entries with unread / unviewed items'),
              ('manga_started', 'Only started entries'),
              ('manga_ongoing', 'Only non-completed entries'),
              (
                'manga_outside_release_period',
                'Only entries outside release period'
              ),
            ], const [
              'manga_fully_read',
              'manga_ongoing',
              'manga_started',
              'manga_outside_release_period'
            ]),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _switch(
                values,
                store,
                'library_show_updates_count',
                'Show updates tab badge',
                'Display the count of unread manga and unseen anime updates.',
                true),
          ])),
          _header(context, 'SEASON BEHAVIOUR'),
          Card(
              child: Column(children: [
            _switch(values, store, 'pref_update_season_on_refresh',
                'Refresh season metadata', null, false),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _switch(values, store, 'pref_update_season_on_library_update',
                'Update seasons during library update', null, false),
          ])),
          _header(context, 'MANGA BEHAVIOUR'),
          Card(
              child: Column(children: [
            _choice(
                context,
                values,
                store,
                'pref_chapter_swipe_end_action',
                'Chapter swipe start action',
                const [
                  ('Disabled', 'Disabled'),
                  ('ToggleBookmark', 'Bookmark'),
                  ('ToggleRead', 'Mark as read'),
                  ('Download', 'Download'),
                ],
                'ToggleRead'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _choice(
                context,
                values,
                store,
                'pref_chapter_swipe_start_action',
                'Chapter swipe end action',
                const [
                  ('Disabled', 'Disabled'),
                  ('ToggleBookmark', 'Bookmark'),
                  ('ToggleRead', 'Mark as read'),
                  ('Download', 'Download'),
                ],
                'ToggleBookmark'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _multi(context, values, store, 'mark_duplicate_read_chapter_read',
                'Mark duplicate chapters as read', const [
              ('existing', 'Mark existing duplicate chapters as read'),
              ('new', 'Mark new duplicate chapters as read'),
            ], const []),
          ])),
          _header(context, 'ANIME BEHAVIOUR'),
          Card(
              child: Column(children: [
            _choice(
                context,
                values,
                store,
                'pref_episode_swipe_end_action',
                'Episode swipe start action',
                const [
                  ('Disabled', 'Disabled'),
                  ('ToggleBookmark', 'Bookmark'),
                  ('ToggleFillermark', 'Mark as filler'),
                  ('ToggleSeen', 'Mark as seen'),
                  ('Download', 'Download'),
                ],
                'ToggleSeen'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _choice(
                context,
                values,
                store,
                'pref_episode_swipe_start_action',
                'Episode swipe end action',
                const [
                  ('Disabled', 'Disabled'),
                  ('ToggleBookmark', 'Bookmark'),
                  ('ToggleFillermark', 'Mark as filler'),
                  ('ToggleSeen', 'Mark as seen'),
                  ('Download', 'Download'),
                ],
                'ToggleBookmark'),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _multi(context, values, store, 'mark_duplicate_seen_episode_seen',
                'Mark duplicate episodes as seen', const [
              ('existing_episode', 'Mark existing duplicate episodes as seen'),
              ('new_episode', 'Mark new duplicate episodes as seen'),
            ], const []),
          ])),
          const SizedBox(height: 12),
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'Category changes are stored in the on-device SQLite database. Library preferences are stored locally. Automatic update, swipe and duplicate actions are saved and ready for their corresponding manga/anime source and chapter engines; those engines are not included in this conversion stage.'))),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
        child: Text(title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                letterSpacing: 1.1)),
      );

  Widget _categoryEditorTile(BuildContext context, LibraryDatabase db,
          String title, String kind) =>
      FutureBuilder(
        future: db.categories(kind),
        builder: (context, snapshot) {
          final count = snapshot.data?.length ?? 0;
          return ListTile(
              title: Text('Edit $title'),
              subtitle: Text('$count categories'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => _CategoryEditorScreen(
                      db: db, kind: kind, title: title))));
        },
      );

  Widget _defaultCategoryTile(
          BuildContext context,
          LibraryDatabase db,
          Map<String, Object?> values,
          SettingsStore store,
          String title,
          String kind,
          String key) =>
      FutureBuilder(
        future: db.categories(kind),
        builder: (context, snapshot) {
          final categories = snapshot.data ?? const <LibraryCategory>[];
          final selected = values[key] as int? ?? -1;
          final label = selected == -1
              ? 'Default category'
              : categories
                      .where((c) => c.id == selected)
                      .map((c) => c.name)
                      .firstOrNull ??
                  'Default category';
          return ListTile(
              title: Text(title),
              subtitle: Text(label),
              trailing: const Icon(Icons.chevron_right),
              onTap: categories.isEmpty
                  ? null
                  : () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      builder: (sheet) => SafeArea(
                              child: ListView(shrinkWrap: true, children: [
                            RadioListTile<int>(
                                value: -1,
                                groupValue: selected,
                                title: const Text('Default category'),
                                onChanged: (v) {
                                  Navigator.pop(sheet);
                                  store.setValue(key, -1);
                                }),
                            for (final category in categories)
                              RadioListTile<int>(
                                  value: category.id,
                                  groupValue: selected,
                                  title: Text(category.name),
                                  onChanged: (v) {
                                    Navigator.pop(sheet);
                                    store.setValue(key, category.id);
                                  }),
                          ]))));
        },
      );

  Widget _categoryUpdateTile(
          BuildContext context,
          LibraryDatabase db,
          Map<String, Object?> values,
          SettingsStore store,
          String title,
          String kind,
          String includeKey,
          String excludeKey) =>
      FutureBuilder(
        future: db.categories(kind),
        builder: (context, snapshot) {
          final cats = snapshot.data ?? const <LibraryCategory>[];
          final included =
              (values[includeKey] as List<String>?) ?? const <String>[];
          final excluded =
              (values[excludeKey] as List<String>?) ?? const <String>[];
          final summary = included.isEmpty && excluded.isEmpty
              ? 'All categories'
              : '${included.length} included, ${excluded.length} excluded';
          return ListTile(
              title: Text(title),
              subtitle: Text(summary),
              trailing: const Icon(Icons.chevron_right),
              onTap: cats.isEmpty
                  ? null
                  : () => showDialog<void>(
                      context: context,
                      builder: (_) => _CategoryUpdateDialog(
                            title: title,
                            categories: cats,
                            included: included,
                            excluded: excluded,
                            onSave: (inc, exc) async {
                              await store.setValue(includeKey, inc);
                              await store.setValue(excludeKey, exc);
                            },
                          )));
        },
      );

  Widget _switch(Map<String, Object?> values, SettingsStore store, String key,
          String title, String? subtitle, bool fallback) =>
      SwitchListTile(
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        value: values[key] as bool? ?? fallback,
        onChanged: (v) => store.setValue(key, v),
      );

  Widget _choice(
      BuildContext context,
      Map<String, Object?> values,
      SettingsStore store,
      String key,
      String title,
      List<(String, String)> options,
      String fallback) {
    final selected = values[key]?.toString() ?? fallback;
    final label =
        options.where((o) => o.$1 == selected).map((o) => o.$2).firstOrNull ??
            options.first.$2;
    return ListTile(
      title: Text(title),
      subtitle: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(title, style: Theme.of(sheet).textTheme.titleLarge)),
          for (final option in options)
            RadioListTile<String>(
              value: option.$1,
              groupValue: selected,
              title: Text(option.$2),
              onChanged: (v) {
                if (v != null) {
                  Navigator.pop(sheet);
                  store.setValue(key, v);
                }
              },
            ),
        ])),
      ),
    );
  }

  Widget _multi(
      BuildContext context,
      Map<String, Object?> values,
      SettingsStore store,
      String key,
      String title,
      List<(String, String)> options,
      List<String> fallback) {
    final selected = (values[key] as List<String>?) ?? fallback;
    final summary = selected.isEmpty
        ? 'None'
        : options
            .where((o) => selected.contains(o.$1))
            .map((o) => o.$2)
            .join(', ');
    return ListTile(
      title: Text(title),
      subtitle: Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final result = await showDialog<List<String>>(
            context: context,
            builder: (_) => _MultiSelectDialog(
                title: title, options: options, initial: selected));
        if (result != null) await store.setValue(key, result);
      },
    );
  }
}

class _CategoryEditorScreen extends StatefulWidget {
  const _CategoryEditorScreen(
      {required this.db, required this.kind, required this.title});
  final LibraryDatabase db;
  final String kind;
  final String title;
  @override
  State<_CategoryEditorScreen> createState() => _CategoryEditorScreenState();
}

class _CategoryEditorScreenState extends State<_CategoryEditorScreen> {
  List<LibraryCategory> items = [];
  bool loading = true;
  final controller = TextEditingController();
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await widget.db.categories(widget.kind);
    if (mounted)
      setState(() {
        items = rows;
        loading = false;
      });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    try {
      await widget.db.addCategory(widget.kind, controller.text);
      controller.clear();
      await _load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _rename(LibraryCategory item) async {
    final c = TextEditingController(text: item.name);
    final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Rename category'),
                content: TextField(controller: c, autofocus: true),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, c.text.trim()),
                      child: const Text('Save'))
                ]));
    c.dispose();
    if (name != null && name.isNotEmpty && name != item.name) {
      try {
        await widget.db.renameCategory(item.id, name);
        await _load();
      } catch (error) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Could not rename category: $error')));
      }
    }
  }

  Future<void> _delete(LibraryCategory item) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Delete category?'),
              content: Text(
                  'Delete "${item.name}"? Entries in this category become uncategorized.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete'))
              ],
            ));
    if (confirmed == true) {
      await widget.db.deleteCategory(item.id);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                          hintText: 'New category',
                          border: OutlineInputBorder(),
                          isDense: true),
                      onSubmitted: (_) => _add())),
              const SizedBox(width: 8),
              IconButton.filled(
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                  tooltip: 'Add category'),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? Center(
                          child: Text('No categories yet',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)))
                      : ReorderableListView(
                          buildDefaultDragHandles: false,
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            for (var i = 0; i < items.length; i++)
                              ListTile(
                                key: ValueKey(items[i].id),
                                leading: ReorderableDragStartListener(
                                    index: i,
                                    child: const Icon(Icons.drag_handle)),
                                title: Text(items[i].name),
                                subtitle: items[i].isHidden
                                    ? const Text('Hidden')
                                    : (items[i].isSystem
                                        ? const Text('System')
                                        : null),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    if (action == 'hide')
                                      await widget.db.setCategoryHidden(
                                          items[i].id, !items[i].isHidden);
                                    if (action == 'rename')
                                      await _rename(items[i]);
                                    if (action == 'delete')
                                      await _delete(items[i]);
                                    await _load();
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                        value: 'hide',
                                        child: Text(items[i].isHidden
                                            ? 'Show'
                                            : 'Hide')),
                                    const PopupMenuItem(
                                        value: 'rename', child: Text('Rename')),
                                    const PopupMenuItem(
                                        value: 'delete', child: Text('Delete')),
                                  ],
                                ),
                              )
                          ],
                          onReorder: (oldIndex, newIndex) async {
                            if (newIndex > oldIndex) newIndex--;
                            final next = [...items];
                            final moved = next.removeAt(oldIndex);
                            next.insert(newIndex, moved);
                            await widget.db.reorderCategories(
                                widget.kind, next.map((e) => e.id).toList());
                            await _load();
                          },
                        )),
        ]),
      );
}

class _CategoryUpdateDialog extends StatefulWidget {
  const _CategoryUpdateDialog(
      {required this.title,
      required this.categories,
      required this.included,
      required this.excluded,
      required this.onSave});
  final String title;
  final List<LibraryCategory> categories;
  final List<String> included, excluded;
  final Future<void> Function(List<String>, List<String>) onSave;
  @override
  State<_CategoryUpdateDialog> createState() => _CategoryUpdateDialogState();
}

class _CategoryUpdateDialogState extends State<_CategoryUpdateDialog> {
  late Set<String> included = {...widget.included};
  late Set<String> excluded = {...widget.excluded};
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              const Text('Tap a category to cycle: All → Include → Exclude.'),
              for (final c in widget.categories)
                ListTile(
                  title: Text(c.name),
                  leading: Icon(included.contains('${c.id}')
                      ? Icons.check_circle
                      : excluded.contains('${c.id}')
                          ? Icons.remove_circle
                          : Icons.radio_button_unchecked),
                  onTap: () => setState(() {
                    final id = '${c.id}';
                    if (included.remove(id)) {
                      excluded.add(id);
                    } else if (excluded.remove(id)) {
                    } else {
                      included.add(id);
                    }
                  }),
                ),
            ])),
        actions: [
          TextButton(
              onPressed: () => setState(() {
                    included.clear();
                    excluded.clear();
                  }),
              child: const Text('Clear')),
          FilledButton(
              onPressed: () async {
                await widget.onSave(included.toList(), excluded.toList());
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Save')),
        ],
      );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

class _MultiSelectDialog extends StatefulWidget {
  const _MultiSelectDialog(
      {required this.title, required this.options, required this.initial});
  final String title;
  final List<(String, String)> options;
  final List<String> initial;
  @override
  State<_MultiSelectDialog> createState() => _MultiSelectDialogState();
}

class _MultiSelectDialogState extends State<_MultiSelectDialog> {
  late final Set<String> selected = {...widget.initial};
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              for (final option in widget.options)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(option.$2),
                  value: selected.contains(option.$1),
                  onChanged: (value) => setState(() => value == true
                      ? selected.add(option.$1)
                      : selected.remove(option.$1)),
                ),
            ])),
        actions: [
          TextButton(
              onPressed: () => setState(selected.clear),
              child: const Text('Clear')),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, selected.toList()),
              child: const Text('Save')),
        ],
      );
}
