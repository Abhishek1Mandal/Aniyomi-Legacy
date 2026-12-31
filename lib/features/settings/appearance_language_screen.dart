import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../localization/aniyomi_strings.dart';
import 'settings_store.dart';

class AppearanceLanguageScreen extends ConsumerWidget {
  const AppearanceLanguageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AniyomiStrings.of(context)!;
    final selected = ref.watch(settingsStoreProvider)['appearance.language'] as String? ?? 'system';
    final store = ref.read(settingsStoreProvider.notifier);
    final options = <(String, String, String)>[
      ('system', s.systemDefault, 'Use device language'),
      ('en', s.english, 'English'),
      ('hi', s.hindi, 'हिन्दी'),
      ('te', s.telugu, 'తెలుగు'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.language)),
      body: ListView(
        children: [
          for (final option in options)
            RadioListTile<String>(
              value: option.$1,
              groupValue: selected,
              title: Text(option.$2),
              subtitle: Text(option.$3),
              onChanged: (value) {
                if (value != null) store.setValue('appearance.language', value);
              },
            ),
        ],
      ),
    );
  }
}
