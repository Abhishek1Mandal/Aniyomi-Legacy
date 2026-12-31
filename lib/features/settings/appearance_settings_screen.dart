import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import 'appearance_runtime.dart';
import 'settings_store.dart';
import '../../localization/aniyomi_strings.dart';

class AppearanceSettingsScreen extends ConsumerWidget {
  const AppearanceSettingsScreen({super.key});

  static const _themes = <(String, String)>[
    ('default', 'Default'), ('monet', 'Monet'), ('cloudflare', 'Cloudflare'),
    ('cottoncandy', 'Cotton Candy'), ('doom', 'Doom'), ('green_apple', 'Green Apple'),
    ('lavender', 'Lavender'), ('matrix', 'Matrix'), ('midnight_dusk', 'Midnight Dusk'),
    ('mocha', 'Mocha'), ('sapphire', 'Sapphire'), ('nord', 'Nord'),
    ('strawberry_daiquiri', 'Strawberry Daiquiri'), ('tako', 'Tako'),
    ('teal_turquoise', 'Teal Turquoise'), ('tidal_wave', 'Tidal Wave'),
    ('yinyang', 'Yin Yang'), ('yotsuba', 'Yotsuba'), ('monochrome', 'Monochrome'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AniyomiStrings.of(context)!;
    final values = ref.watch(settingsStoreProvider);
    final store = ref.read(settingsStoreProvider.notifier);
    final themeMode = values['appearance.theme_mode'] as String? ?? 'system';
    final appTheme = values['appearance.app_theme'] as String? ?? 'default';
    final pureBlack = values['appearance.pure_black'] as bool? ?? false;
    final language = values['appearance.language'] as String? ?? 'system';
    final tablet = values['appearance.tablet_ui'] as String? ?? 'automatic';
    final start = values['appearance.start_screen'] as String? ?? 'ANIME';
    final nav = values['appearance.navigation_style'] as String? ?? 'MOVE_MANGA_TO_MORE';
    final dateFormat = values['appearance.date_format'] as String? ?? '';
    final relative = values['appearance.relative_time'] as bool? ?? true;
    final locale = language == 'system' ? Localizations.localeOf(context).languageCode : language;
    final now = DateTime.now();
    final previewDate = now.subtract(const Duration(days: 1));
    final absoluteDatePreview = AppearanceRuntime.formatDate(previewDate, dateFormat, locale);
    final relativeDatePreview = AppearanceRuntime.formatRelativeDate(previewDate, now, locale);
    final activeDatePreview = relative ? relativeDatePreview : absoluteDatePreview;

    Future<void> set(String key, Object value) => store.setValue(key, value);

    return Scaffold(
      appBar: AppBar(title: Text(strings.appearance)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        children: [
          _header(context, strings.theme),
          Card(
            child: Column(children: [
              ListTile(title: Text(strings.themeMode), subtitle: Text(_themeModeLabel(strings, themeMode))),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'system', label: Text(strings.followSystem), icon: const Icon(Icons.brightness_auto)),
                    ButtonSegment(value: 'light', label: Text(strings.light), icon: const Icon(Icons.light_mode)),
                    ButtonSegment(value: 'dark', label: Text(strings.dark), icon: const Icon(Icons.dark_mode)),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (selection) => set('appearance.theme_mode', selection.first),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(title: Text(strings.appTheme), subtitle: Text(strings.themePresets)),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  scrollDirection: Axis.horizontal,
                  itemCount: _themes.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final item = _themes[index];
                    final selected = appTheme == item.$1;
                    final color = AppTheme.seedFor(item.$1);
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => set('appearance.app_theme', item.$1),
                      child: Container(
                        width: 94,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: selected ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor, width: selected ? 2.5 : 1),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          CircleAvatar(backgroundColor: color, child: selected ? const Icon(Icons.check, color: Colors.white) : null),
                          const SizedBox(height: 6),
                          Text(item.$2, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              SwitchListTile(
                title: Text(strings.pureBlack),
                subtitle: Text(strings.pureBlackSummary),
                value: pureBlack,
                onChanged: themeMode == 'light' ? null : (value) => set('appearance.pure_black', value),
              ),
            ]),
          ),
          _header(context, strings.display),
          Card(child: Column(children: [
            ListTile(
              title: Text(strings.language),
              subtitle: Text(_languageLabel(strings, language)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/appearance/language'),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _choice(context, title: strings.tabletMode, value: tablet, options: [
              ('automatic', strings.automatic), ('always', strings.always), ('landscape', strings.landscape), ('never', strings.never),
            ], onChanged: (v) => set('appearance.tablet_ui', v)),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _choice(context, title: strings.startScreen, subtitle: strings.startScreenSummary, value: start, options: [
              ('ANIME', strings.animeStart), ('MANGA', strings.mangaStart), ('UPDATES', strings.updatesStart), ('HISTORY', strings.historyStart), ('BROWSE', strings.browseStart),
            ], onChanged: (v) async {
              await set('appearance.start_screen', v);
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings.startRequiresRestart)));
            }),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _choice(context, title: strings.navigationStyle, value: nav, options: [
              ('MOVE_MANGA_TO_MORE', strings.moveManga), ('MOVE_UPDATES_TO_MORE', strings.moveUpdates), ('MOVE_HISTORY_TO_MORE', strings.moveHistory), ('MOVE_BROWSE_TO_MORE', strings.moveBrowse),
            ], onChanged: (v) => set('appearance.navigation_style', v)),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _choice(context, title: strings.dateFormat, value: dateFormat, options: [
              ('', 'Default (${AppearanceRuntime.formatDate(now, '', locale)})'),
              ('MM/dd/yy', 'MM/dd/yy'), ('dd/MM/yy', 'dd/MM/yy'), ('yyyy-MM-dd', 'yyyy-MM-dd'),
              ('dd MMM yyyy', 'dd MMM yyyy'), ('MMM dd, yyyy', 'MMM dd, yyyy'),
            ], onChanged: (v) => set('appearance.date_format', v)),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              title: Text(strings.relativeTime),
              subtitle: Text('${strings.relativeTimeSummary}\nActive preview: $activeDatePreview\nDate format preview: $absoluteDatePreview'),
              value: relative,
              onChanged: (value) => set('appearance.relative_time', value),
            ),
          ])),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
    child: Text(label.toUpperCase(), style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary, letterSpacing: 1.1)),
  );

  Widget _choice(BuildContext context, {required String title, String? subtitle, required String value, required List<(String, String)> options, required ValueChanged<String> onChanged}) {
    final selected = options.where((e) => e.$1 == value).firstOrNull ?? options.first;
    return ListTile(
      title: Text(title),
      subtitle: Text(subtitle ?? selected.$2),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Text(title, style: Theme.of(sheetContext).textTheme.titleLarge)),
            for (final option in options)
              RadioListTile<String>(
                value: option.$1, groupValue: value, title: Text(option.$2),
                onChanged: (v) { if (v != null) { Navigator.pop(sheetContext); onChanged(v); } },
              ),
          ]),
        ),
      ),
    );
  }

  String _themeModeLabel(AniyomiStrings s, String value) => switch (value) { 'light' => s.light, 'dark' => s.dark, _ => s.followSystem };
  String _languageLabel(AniyomiStrings s, String value) => switch (value) { 'en' => s.english, 'hi' => s.hindi, 'te' => s.telugu, _ => s.systemDefault };
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
