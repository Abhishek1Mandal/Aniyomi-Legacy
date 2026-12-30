import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'settings_catalog.dart';
import 'settings_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _items = [
    _SettingsEntry('Appearance', 'Theme, language and interface preferences', Icons.palette_outlined, '/settings/appearance', 'System, light and dark themes'),
    _SettingsEntry('Library', 'Categories, updates and library behaviour', Icons.library_books_outlined, '/settings/library', 'Category management and update rules'),
    _SettingsEntry('Reader', 'Reading modes, navigation and image rendering', Icons.menu_book_outlined, '/settings/reader', 'Pager, webtoon, display and gestures'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Text('Reading experience', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        for (final item in _items)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(item.icon, color: Theme.of(context).colorScheme.onPrimaryContainer)),
              title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(item.subtitle)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(item.route),
            ),
          ),
        const SizedBox(height: 12),
        const _SettingsInfoCard(),
      ],
    ),
  );
}

class _SettingsEntry {
  const _SettingsEntry(this.title, this.subtitle, this.icon, this.route, this.detail);
  final String title, subtitle, route, detail;
  final IconData icon;
}

class _SettingsInfoCard extends StatelessWidget {
  const _SettingsInfoCard();
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_outline),
        const SizedBox(width: 12),
        Expanded(child: Text('These preferences are saved on this device. Some reader and library options take effect when their corresponding features are connected in later conversion phases.', style: Theme.of(context).textTheme.bodySmall)),
      ]),
    ),
  );
}

class SettingsCategoryScreen extends ConsumerWidget {
  const SettingsCategoryScreen({required this.title, required this.groups, super.key});
  final String title;
  final Map<String, List<SettingDefinition>> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(settingsStoreProvider);
    final store = ref.read(settingsStoreProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        children: [
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
              child: Text(entry.key.toUpperCase(), style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary, letterSpacing: 1.1)),
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < entry.value.length; i++) ...[
                  _PreferenceControl(definition: entry.value[i], values: values, store: store),
                  if (i != entry.value.length - 1) const Divider(height: 1, indent: 16, endIndent: 16),
                ],
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreferenceControl extends StatelessWidget {
  const _PreferenceControl({required this.definition, required this.values, required this.store});
  final SettingDefinition definition;
  final Map<String, Object?> values;
  final SettingsStore store;

  @override
  Widget build(BuildContext context) {
    final d = definition;
    final current = values[d.key] ?? d.defaultValue;
    switch (d.type) {
      case SettingType.toggle:
        return SwitchListTile(
          title: Text(d.title),
          subtitle: d.description == null ? null : Text(d.description!),
          value: current as bool? ?? false,
          onChanged: (value) => store.setValue(d.key, value),
        );
      case SettingType.choice:
        final selected = current?.toString() ?? (d.options.isEmpty ? '' : d.options.first.value);
        final label = d.options.where((o) => o.value == selected).map((o) => o.label).firstOrNull ?? selected;
        return ListTile(
          title: Text(d.title),
          subtitle: Text(d.description ?? label),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final result = await showModalBottomSheet<String>(
              context: context,
              showDragHandle: true,
              builder: (sheetContext) => SafeArea(
                child: RadioGroup<String>(
                  groupValue: selected,
                  onChanged: (value) => Navigator.pop(sheetContext, value),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Text(d.title, style: Theme.of(sheetContext).textTheme.titleLarge)),
                      for (final option in d.options)
                        RadioListTile<String>(
                          value: option.value,
                          title: Text(option.label),
                        ),
                    ],
                  ),
                ),
              ),
            );
            if (result != null) await store.setValue(d.key, result);
          },
        );
      case SettingType.multiChoice:
        final selected = (current is List<String>) ? current : <String>[];
        final summary = selected.isEmpty ? 'None selected' : selected.map((v) => d.options.where((o) => o.value == v).map((o) => o.label).firstOrNull ?? v).join(', ');
        return ListTile(
          title: Text(d.title),
          subtitle: Text(d.description ?? summary, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final result = await showDialog<List<String>>(
              context: context,
              builder: (dialogContext) => _MultiChoiceDialog(title: d.title, options: d.options, initial: selected),
            );
            if (result != null) await store.setValue(d.key, result);
          },
        );
      case SettingType.slider:
        final value = (current as num?)?.toDouble() ?? d.min;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(d.title)), Text(value.toStringAsFixed(0), style: Theme.of(context).textTheme.labelLarge)]),
            if (d.description != null) Text(d.description!, style: Theme.of(context).textTheme.bodySmall),
            Slider(
              value: value.clamp(d.min, d.max).toDouble(),
              min: d.min,
              max: d.max,
              divisions: ((d.max - d.min) / d.step).round().clamp(1, 1000).toInt(),
              label: value.toStringAsFixed(0),
              onChanged: (v) => store.setValue(d.key, v.round()),
            ),
          ]),
        );
      case SettingType.text:
        return ListTile(title: Text(d.title), subtitle: Text(current?.toString() ?? ''), onTap: () async {
          final controller = TextEditingController(text: current?.toString() ?? '');
          final result = await showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
            title: Text(d.title),
            content: TextField(controller: controller, autofocus: true),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('Save'))],
          ));
          if (result != null) await store.setValue(d.key, result);
        });
    }
  }
}

class _MultiChoiceDialog extends StatefulWidget {
  const _MultiChoiceDialog({required this.title, required this.options, required this.initial});
  final String title;
  final List<SettingOption> options;
  final List<String> initial;
  @override
  State<_MultiChoiceDialog> createState() => _MultiChoiceDialogState();
}

class _MultiChoiceDialogState extends State<_MultiChoiceDialog> {
  late final Set<String> selected = {...widget.initial};
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(width: double.maxFinite, child: ListView(
      shrinkWrap: true,
      children: [for (final option in widget.options) CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(option.label),
        value: selected.contains(option.value),
        onChanged: (value) => setState(() => value == true ? selected.add(option.value) : selected.remove(option.value)),
      )],
    )),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(onPressed: () => setState(selected.clear), child: const Text('Clear')),
      FilledButton(onPressed: () => Navigator.pop(context, selected.toList()), child: const Text('Apply')),
    ],
  );
}

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => const SettingsCategoryScreen(title: 'Appearance', groups: appearanceGroups);
}

class ReaderSettingsScreen extends StatelessWidget {
  const ReaderSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => const SettingsCategoryScreen(title: 'Reader', groups: readerGroups);
}

class LibrarySettingsScreen extends ConsumerWidget {
  const LibrarySettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(settingsStoreProvider);
    final store = ref.read(settingsStoreProvider.notifier);
    final manga = values['library.manga_categories'] as List<String>? ?? ['Reading', 'Plan to read', 'Completed', 'On hold'];
    final anime = values['library.anime_categories'] as List<String>? ?? ['Watching', 'Plan to watch', 'Completed', 'On hold'];
    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        children: [
          _groupHeader(context, 'GENERAL CATEGORIES'),
          Card(child: Column(children: [
            ListTile(title: const Text('Edit anime categories'), subtitle: Text('${anime.length} categories'), trailing: const Icon(Icons.chevron_right), onTap: () => _editCategories(context, store, 'Anime categories', 'library.anime_categories', anime)),
            const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(title: const Text('Edit manga categories'), subtitle: Text('${manga.length} categories'), trailing: const Icon(Icons.chevron_right), onTap: () => _editCategories(context, store, 'Manga categories', 'library.manga_categories', manga)),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _PreferenceControl(definition: libraryGroups['General categories']![2], values: values, store: store),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _PreferenceControl(definition: libraryGroups['General categories']![3], values: values, store: store),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _PreferenceControl(definition: libraryGroups['General categories']![0], values: values, store: store),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _PreferenceControl(definition: libraryGroups['General categories']![1], values: values, store: store),
          ])),
          for (final group in libraryGroups.entries.skip(1)) ...[
            _groupHeader(context, group.key.toUpperCase()),
            Card(child: Column(children: [
              for (var i = 0; i < group.value.length; i++) ...[
                _PreferenceControl(definition: group.value[i], values: values, store: store),
                if (i != group.value.length - 1) const Divider(height: 1, indent: 16, endIndent: 16),
              ],
            ])),
          ],
          const SizedBox(height: 12),
          const Card(child: ListTile(leading: Icon(Icons.info_outline), title: Text('Library data protection'), subtitle: Text('Category definitions and preferences are stored locally. These settings do not delete library entries, reading progress, bookmarks or downloaded files.'))),
        ],
      ),
    );
  }

  Widget _groupHeader(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
    child: Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary, letterSpacing: 1.1)),
  );

  Future<void> _editCategories(BuildContext context, SettingsStore store, String title, String key, List<String> current) async {
    final result = await showDialog<List<String>>(context: context, builder: (dialogContext) => _CategoryEditorDialog(title: title, initial: current));
    if (result != null) await store.setValue(key, result);
  }
}

class _CategoryEditorDialog extends StatefulWidget {
  const _CategoryEditorDialog({required this.title, required this.initial});
  final String title;
  final List<String> initial;
  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}
class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  late final List<String> items = [...widget.initial];
  final input = TextEditingController();
  @override
  void dispose() { input.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(width: double.maxFinite, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [Expanded(child: TextField(controller: input, decoration: const InputDecoration(hintText: 'New category', isDense: true), onSubmitted: (_) => _add())), IconButton(onPressed: _add, icon: const Icon(Icons.add_circle_outline))]),
      const SizedBox(height: 12),
      SizedBox(height: 280, child: ReorderableListView(
        shrinkWrap: true,
        children: [for (final item in items) ListTile(
          key: ValueKey(item),
          title: Text(item),
          leading: const Icon(Icons.drag_handle),
          trailing: PopupMenuButton<String>(
            onSelected: (action) async {
              if (action == 'delete') {
                setState(() => items.remove(item));
              } else if (action == 'rename') {
                final controller = TextEditingController(text: item);
                final renamed = await showDialog<String>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Rename category'),
                    content: TextField(controller: controller, autofocus: true),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
                    ],
                  ),
                );
                if (renamed != null && renamed.isNotEmpty && !items.contains(renamed)) {
                  final index = items.indexOf(item);
                  setState(() => items[index] = renamed);
                }
                controller.dispose();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        )],
        onReorder: (oldIndex, newIndex) => setState(() { if (newIndex > oldIndex) newIndex--; final item = items.removeAt(oldIndex); items.insert(newIndex, item); }),
      )),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, items), child: const Text('Save'))],
  );
  void _add() { final value = input.text.trim(); if (value.isNotEmpty && !items.contains(value)) setState(() { items.add(value); input.clear(); }); }
}

extension _FirstOrNullExtension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
