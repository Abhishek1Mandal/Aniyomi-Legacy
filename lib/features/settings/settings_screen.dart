import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'settings_catalog.dart';
import 'browse_storage_settings_screen.dart';
import 'settings_store.dart';
import '../../localization/aniyomi_strings.dart';


class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AniyomiStrings.of(context)!;
    final items = [
      _SettingsEntry(s.appearance, s.settingsDescription, Icons.palette_outlined, '/settings/appearance', s.theme),
      _SettingsEntry(s.library, s.librarySubtitle, Icons.library_books_outlined, '/settings/library', s.librarySubtitle),
      _SettingsEntry(s.reader, s.readerSubtitle, Icons.menu_book_outlined, '/settings/reader', s.readerSubtitle),
      const _SettingsEntry('Player', 'Video player configuration and playback controls', Icons.play_circle_outline, '/settings/player', 'Player'),
      const _SettingsEntry('Tracking', 'Tracking services and synchronization', Icons.sync_alt, '/settings/tracking', 'Tracking'),
      const _SettingsEntry('Browse', 'Sources, extension stores and repositories', Icons.explore_outlined, '/settings/browse', 'Browse'),
      const _SettingsEntry('Data & Storage', 'Storage, backup and restore', Icons.storage_outlined, '/settings/data-storage', 'Data & Storage'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Text(s.readingExperience, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          for (final item in items)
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
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.info_outline),
            const SizedBox(width: 12),
            Expanded(child: Text(s.settingsIntro, style: Theme.of(context).textTheme.bodySmall)),
          ]))),
        ],
      ),
    );
  }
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
  const SettingsCategoryScreen({required this.title, required this.groups, this.actions = const [], super.key});
  final String title;
  final Map<String, List<SettingDefinition>> groups;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(settingsStoreProvider);
    final store = ref.read(settingsStoreProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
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
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Text(d.title, style: Theme.of(sheetContext).textTheme.titleLarge)),
                    for (final option in d.options)
                      RadioListTile<String>(
                        value: option.value,
                        groupValue: selected,
                        title: Text(option.label),
                        onChanged: (value) => Navigator.pop(sheetContext, value),
                      ),
                  ],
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
            content: TextField(controller: controller, autofocus: true, minLines: d.key == 'player.torrents.trackers' ? 5 : 1, maxLines: d.key == 'player.torrents.trackers' ? 12 : 1, keyboardType: d.key == 'player.torrents.trackers' ? TextInputType.multiline : TextInputType.text),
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

class ReaderSettingsScreen extends StatelessWidget {
  const ReaderSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => const SettingsCategoryScreen(title: 'Reader', groups: readerGroups);
}

extension _FirstOrNullExtension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
