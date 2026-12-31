import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'settings_catalog.dart';
import 'settings_screen.dart';
import 'settings_store.dart';

class PlayerSettingsScreen extends StatelessWidget {
  const PlayerSettingsScreen({super.key});

  static const categories = <_PlayerCategory>[
    _PlayerCategory('internal', 'Internal Player', 'Playback behaviour, controls, display and external player.', Icons.play_circle_outline),
    _PlayerCategory('gestures', 'Gestures', 'Configure seeking, double tap and media control gestures.', Icons.gesture),
    _PlayerCategory('decoder', 'Decoder', 'Hardware decoding and video processing preferences.', Icons.memory_outlined),
    _PlayerCategory('subtitles', 'Subtitles', 'Preferred subtitle languages and filtering.', Icons.subtitles_outlined),
    _PlayerCategory('audio', 'Audio', 'Audio language, pitch correction and output settings.', Icons.graphic_eq),
    _PlayerCategory('custom-buttons', 'Custom Buttons', 'Create and configure custom playback buttons.', Icons.smart_button_outlined),
    _PlayerCategory('editor', 'Editor', 'Manage player scripts and editor preferences.', Icons.code),
    _PlayerCategory('torrents', 'Torrents', 'Torrent server, trackers and proxy configuration.', Icons.cloud_download_outlined),
    _PlayerCategory('advanced', 'Advanced Player Settings', 'MPV user files and custom configuration.', Icons.settings_suggest_outlined),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Player Settings')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
              child: Text(
                'Video player configuration and playback controls',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
            for (final category in categories)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    child: Icon(category.icon, color: Theme.of(context).colorScheme.onPrimaryContainer),
                  ),
                  title: Text(category.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(category.description),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/settings/player/${category.id}'),
                ),
              ),
          ],
        ),
      );
}

class PlayerSettingsCategoryScreen extends StatelessWidget {
  const PlayerSettingsCategoryScreen({required this.category, super.key});
  final String category;

  @override
  Widget build(BuildContext context) {
    if (category == 'custom-buttons') return const _CustomButtonsScreen();
    if (category == 'editor') return const _PlayerEditorScreen();

    final config = _playerGroups[category];
    final matching = PlayerSettingsScreen.categories.where((item) => item.id == category);
    final title = matching.isEmpty ? 'Player Settings' : matching.first.title;
    if (config == null) {
      return Scaffold(appBar: AppBar(title: Text(title)), body: const Center(child: Text('Settings category not found.')));
    }
    return SettingsCategoryScreen(
      title: title,
      groups: config,
      actions: category == 'torrents'
          ? [
              Consumer(builder: (context, ref, _) => IconButton(
                    tooltip: 'Reset trackers',
                    icon: const Icon(Icons.restart_alt),
                    onPressed: () => ref.read(settingsStoreProvider.notifier).setValue(
                      'player.torrents.trackers',
                      'udp://tracker.opentrackr.org:1337/announce\nudp://open.tracker.cl:1337/announce\nhttps://tracker.tamersunion.org:443/announce',
                    ),
                  )),
            ]
          : const [],
    );
  }
}

const _playerGroups = <String, Map<String, List<SettingDefinition>>>{
  'internal': {
    'Playback': [
      SettingDefinition(key: 'player.internal.mark_seen', title: 'Mark progress as seen', description: 'Automatically mark an episode as seen when playback reaches the configured completion point.', defaultValue: true),
      SettingDefinition(key: 'player.internal.preserve_position', title: 'Preserve watching position', description: 'Resume playback from the last saved position.', defaultValue: true),
      SettingDefinition(key: 'player.internal.orientation', title: 'Player orientation', type: SettingType.choice, defaultValue: 'automatic', options: [SettingOption('automatic', 'Automatic'), SettingOption('portrait', 'Portrait'), SettingOption('landscape', 'Landscape'), SettingOption('sensor', 'Sensor'), SettingOption('locked', 'Lock current')]),
    ],
    'Controls': [
      SettingDefinition(key: 'player.internal.gestures_in_panels', title: 'Allow gestures in panels', defaultValue: true),
      SettingDefinition(key: 'player.internal.loading_indicator', title: 'Show loading indicator', defaultValue: true),
      SettingDefinition(key: 'player.internal.chapter_indicator', title: 'Show chapter indicator', defaultValue: true),
      SettingDefinition(key: 'player.internal.remember_brightness', title: 'Remember brightness', defaultValue: true),
      SettingDefinition(key: 'player.internal.remember_volume', title: 'Remember volume', defaultValue: true),
    ],
    'Hosters': [
      SettingDefinition(key: 'player.internal.show_failed_hosters', title: 'Show failed hosters', defaultValue: true),
      SettingDefinition(key: 'player.internal.show_empty_hosters', title: 'Show empty hosters', defaultValue: false),
    ],
    'Display': [
      SettingDefinition(key: 'player.internal.fullscreen', title: 'Fullscreen', defaultValue: true),
      SettingDefinition(key: 'player.internal.hide_controls', title: 'Hide controls', defaultValue: false),
      SettingDefinition(key: 'player.internal.volume_percentage', title: 'Display volume percentage', defaultValue: true),
      SettingDefinition(key: 'player.internal.system_bar', title: 'Show system bar', defaultValue: false),
      SettingDefinition(key: 'player.internal.reduce_motion', title: 'Reduce motion', defaultValue: false),
      SettingDefinition(key: 'player.internal.controls_timeout', title: 'Control disappearance time', type: SettingType.slider, defaultValue: 3, min: 1, max: 15),
      SettingDefinition(key: 'player.internal.panel_opacity', title: 'Panel opacity', type: SettingType.slider, defaultValue: 80, min: 20, max: 100),
    ],
    'Intro skip': [
      SettingDefinition(key: 'player.internal.intro_skip', title: 'Enable intro skip', defaultValue: true),
      SettingDefinition(key: 'player.internal.auto_aniskip', title: 'Auto-skip AniSkip', defaultValue: false),
      SettingDefinition(key: 'player.internal.netflix_aniskip', title: 'Netflix-style AniSkip', defaultValue: false),
      SettingDefinition(key: 'player.internal.aniskip_wait', title: 'AniSkip waiting time', type: SettingType.slider, defaultValue: 3, min: 0, max: 15),
      SettingDefinition(key: 'player.internal.enable_aniskip', title: 'Enable AniSkip', defaultValue: true),
      SettingDefinition(key: 'player.internal.disable_aniskip_chapter', title: 'Disable AniSkip per chapter', defaultValue: false),
    ],
    'Picture-in-picture': [
      SettingDefinition(key: 'player.internal.pip', title: 'Enable PiP', defaultValue: true),
      SettingDefinition(key: 'player.internal.episode_notifications', title: 'Episode notifications', defaultValue: true),
      SettingDefinition(key: 'player.internal.pip_on_exit', title: 'PiP on exit', defaultValue: true),
      SettingDefinition(key: 'player.internal.replace_previous_episode', title: 'Replace with previous episode', defaultValue: false),
    ],
    'External player': [
      SettingDefinition(key: 'player.internal.external_always', title: 'Always use external player', defaultValue: false),
      SettingDefinition(key: 'player.internal.external_player', title: 'Select external player', type: SettingType.choice, defaultValue: 'system', options: [SettingOption('system', 'System default'), SettingOption('vlc', 'VLC'), SettingOption('mpv', 'MPV'), SettingOption('mx', 'MX Player')]),
    ],
  },
  'gestures': {
    'Volume and brightness sliders': [
      SettingDefinition(key: 'player.gestures.volume_brightness', title: 'Enable volume/brightness gestures', defaultValue: true),
      SettingDefinition(key: 'player.gestures.swap_volume_brightness', title: 'Swap volume and brightness', defaultValue: false),
    ],
    'Seeking': [
      SettingDefinition(key: 'player.gestures.horizontal_seek', title: 'Enable horizontal seek', defaultValue: true),
      SettingDefinition(key: 'player.gestures.show_seek_bar', title: 'Show seek bar', defaultValue: true),
      SettingDefinition(key: 'player.gestures.default_intro_length', title: 'Default intro length (seconds)', type: SettingType.slider, defaultValue: 90, min: 0, max: 300, step: 5),
      SettingDefinition(key: 'player.gestures.skip_length', title: 'Skip length (seconds)', type: SettingType.slider, defaultValue: 85, min: 5, max: 300, step: 5),
      SettingDefinition(key: 'player.gestures.smooth_seek', title: 'Smooth seeking', defaultValue: true),
    ],
    'Double tap': [
      SettingDefinition(key: 'player.gestures.double_left', title: 'Left double tap action', type: SettingType.choice, defaultValue: 'seek_backward', options: [SettingOption('seek_backward', 'Seek backward'), SettingOption('previous', 'Previous episode'), SettingOption('none', 'None')]),
      SettingDefinition(key: 'player.gestures.double_center', title: 'Centre double tap action', type: SettingType.choice, defaultValue: 'play_pause', options: [SettingOption('play_pause', 'Play / pause'), SettingOption('none', 'None')]),
      SettingDefinition(key: 'player.gestures.double_right', title: 'Right double tap action', type: SettingType.choice, defaultValue: 'seek_forward', options: [SettingOption('seek_forward', 'Seek forward'), SettingOption('next', 'Next episode'), SettingOption('none', 'None')]),
    ],
    'Media controls': [
      SettingDefinition(key: 'player.gestures.previous_action', title: 'Previous action', type: SettingType.choice, defaultValue: 'previous_episode', options: [SettingOption('previous_episode', 'Previous episode'), SettingOption('seek_backward', 'Seek backward'), SettingOption('none', 'None')]),
      SettingDefinition(key: 'player.gestures.play_pause_action', title: 'Play/pause action', type: SettingType.choice, defaultValue: 'play_pause', options: [SettingOption('play_pause', 'Play / pause'), SettingOption('none', 'None')]),
      SettingDefinition(key: 'player.gestures.next_action', title: 'Next action', type: SettingType.choice, defaultValue: 'next_episode', options: [SettingOption('next_episode', 'Next episode'), SettingOption('seek_forward', 'Seek forward'), SettingOption('none', 'None')]),
    ],
  },
  'decoder': {
    'Video decoder': [
      SettingDefinition(key: 'player.decoder.hardware', title: 'Try hardware decoding', defaultValue: true),
      SettingDefinition(key: 'player.decoder.gpu_next', title: 'GPU Next', defaultValue: false, description: 'Use the GPU Next rendering path when supported by the playback engine.'),
      SettingDefinition(key: 'player.decoder.debanding', title: 'Video debanding', defaultValue: false),
      SettingDefinition(key: 'player.decoder.yuv420p', title: 'Use YUV420P', defaultValue: false),
    ],
  },
  'subtitles': {
    'Language': [
      SettingDefinition(key: 'player.subtitles.preferred_languages', title: 'Preferred subtitle languages', type: SettingType.multiChoice, defaultValue: <String>['en'], options: [SettingOption('en', 'English'), SettingOption('ja', 'Japanese'), SettingOption('hi', 'Hindi'), SettingOption('te', 'Telugu'), SettingOption('ko', 'Korean'), SettingOption('zh', 'Chinese'), SettingOption('es', 'Spanish'), SettingOption('fr', 'French'), SettingOption('de', 'German'), SettingOption('pt', 'Portuguese'), SettingOption('ar', 'Arabic')]),
    ],
    'Subtitle filtering': [
      SettingDefinition(key: 'player.subtitles.whitelist', title: 'Subtitle whitelist', type: SettingType.text, defaultValue: ''),
      SettingDefinition(key: 'player.subtitles.blacklist', title: 'Subtitle blacklist', type: SettingType.text, defaultValue: ''),
    ],
  },
  'audio': {
    'Language': [
      SettingDefinition(key: 'player.audio.preferred_languages', title: 'Preferred audio languages', type: SettingType.multiChoice, defaultValue: <String>['ja', 'en'], options: [SettingOption('ja', 'Japanese'), SettingOption('en', 'English'), SettingOption('hi', 'Hindi'), SettingOption('te', 'Telugu'), SettingOption('ko', 'Korean'), SettingOption('zh', 'Chinese'), SettingOption('es', 'Spanish'), SettingOption('fr', 'French'), SettingOption('de', 'German'), SettingOption('pt', 'Portuguese'), SettingOption('ar', 'Arabic')]),
    ],
    'Audio processing': [
      SettingDefinition(key: 'player.audio.pitch_correction', title: 'Enable pitch correction', defaultValue: true),
      SettingDefinition(key: 'player.audio.channels', title: 'Audio channels', type: SettingType.choice, defaultValue: 'auto', options: [SettingOption('auto', 'Auto'), SettingOption('mono', 'Mono'), SettingOption('stereo', 'Stereo'), SettingOption('5.1', '5.1 surround'), SettingOption('7.1', '7.1 surround')]),
      SettingDefinition(key: 'player.audio.volume_boost', title: 'Volume boost cap', type: SettingType.slider, defaultValue: 100, min: 100, max: 300, step: 10),
    ],
  },
  'torrents': {
    'Torrent server': [
      SettingDefinition(key: 'player.torrents.enabled', title: 'Torrent server enable', description: 'Enable the local torrent server. The server must be provided by a playback backend.', defaultValue: false),
      SettingDefinition(key: 'player.torrents.port', title: 'Server port', type: SettingType.slider, defaultValue: 8080, min: 1024, max: 65535, step: 1),
      SettingDefinition(key: 'player.torrents.proxy_mode', title: 'Proxy mode', type: SettingType.choice, defaultValue: 'none', options: [SettingOption('none', 'Disabled'), SettingOption('http', 'HTTP'), SettingOption('socks5', 'SOCKS5')]),
      SettingDefinition(key: 'player.torrents.proxy_url', title: 'Proxy URL', type: SettingType.text, defaultValue: ''),
    ],
    'Trackers': [
      SettingDefinition(key: 'player.torrents.trackers', title: 'Tracker list', type: SettingType.text, defaultValue: 'udp://tracker.opentrackr.org:1337/announce\nudp://open.tracker.cl:1337/announce\nhttps://tracker.tamersunion.org:443/announce'),
    ],
  },
  'advanced': {
    'MPV user files': [
      SettingDefinition(key: 'player.advanced.enable_user_files', title: 'Enable MPV user files', defaultValue: false),
      SettingDefinition(key: 'player.advanced.config_file', title: 'MPV configuration file', type: SettingType.text, defaultValue: ''),
      SettingDefinition(key: 'player.advanced.input_config', title: 'MPV input configuration', type: SettingType.text, defaultValue: ''),
    ],
  },
};

class _PlayerCategory {
  const _PlayerCategory(this.id, this.title, this.description, this.icon);
  final String id;
  final String title;
  final String description;
  final IconData icon;
}

class _CustomButtonsScreen extends ConsumerWidget {
  const _CustomButtonsScreen();

  List<Map<String, String>> _read(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((item) => item.map((key, value) => MapEntry(key.toString(), value.toString())))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, {Map<String, String>? existing, int? index}) async {
    final name = TextEditingController(text: existing?['name'] ?? '');
    var action = existing?['action'] ?? 'play_pause';
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add custom button' : 'Edit custom button'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Button name')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: action,
              decoration: const InputDecoration(labelText: 'Button action'),
              items: const [
                DropdownMenuItem(value: 'play_pause', child: Text('Play / pause')),
                DropdownMenuItem(value: 'seek_forward', child: Text('Seek forward')),
                DropdownMenuItem(value: 'seek_backward', child: Text('Seek backward')),
                DropdownMenuItem(value: 'next_episode', child: Text('Next episode')),
                DropdownMenuItem(value: 'previous_episode', child: Text('Previous episode')),
                DropdownMenuItem(value: 'toggle_subtitles', child: Text('Toggle subtitles')),
                DropdownMenuItem(value: 'toggle_audio', child: Text('Toggle audio track')),
              ],
              onChanged: (value) => setDialogState(() => action = value ?? action),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              if (name.text.trim().isEmpty) return;
              Navigator.pop(dialogContext, {'name': name.text.trim(), 'action': action});
            }, child: const Text('Save')),
          ],
        ),
      ),
    );
    name.dispose();
    if (result == null) return;
    final values = ref.read(settingsStoreProvider);
    final buttons = _read(values['player.custom_buttons'] as String?);
    if (index == null) {
      buttons.add(result);
    } else {
      buttons[index] = result;
    }
    await ref.read(settingsStoreProvider.notifier).setValue('player.custom_buttons', jsonEncode(buttons));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(settingsStoreProvider);
    final buttons = _read(values['player.custom_buttons'] as String?);
    return Scaffold(
      appBar: AppBar(title: const Text('Custom Buttons'), actions: [
        IconButton(tooltip: 'Add custom button', onPressed: () => _edit(context, ref), icon: const Icon(Icons.add)),
      ]),
      body: buttons.isEmpty
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.smart_button_outlined, size: 52),
              const SizedBox(height: 12),
              const Text('No custom buttons'),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: () => _edit(context, ref), icon: const Icon(Icons.add), label: const Text('Add custom button')),
            ]))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (var i = 0; i < buttons.length; i++)
                  Card(child: ListTile(
                    leading: const Icon(Icons.smart_button_outlined),
                    title: Text(buttons[i]['name'] ?? 'Custom button'),
                    subtitle: Text((buttons[i]['action'] ?? 'play_pause').replaceAll('_', ' ')),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'edit') {
                          await _edit(context, ref, existing: buttons[i], index: i);
                        } else if (value == 'delete') {
                          final updated = [...buttons]..removeAt(i);
                          await ref.read(settingsStoreProvider.notifier).setValue('player.custom_buttons', jsonEncode(updated));
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  )),
              ],
            ),
      floatingActionButton: buttons.isEmpty ? null : FloatingActionButton(
        onPressed: () => _edit(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _PlayerEditorScreen extends ConsumerStatefulWidget {
  const _PlayerEditorScreen();

  @override
  ConsumerState<_PlayerEditorScreen> createState() => _PlayerEditorScreenState();
}

class _PlayerEditorScreenState extends ConsumerState<_PlayerEditorScreen> {
  late final TextEditingController _code;
  String _type = 'javascript';
  bool _showPreview = false;

  @override
  void initState() {
    super.initState();
    final values = ref.read(settingsStoreProvider);
    _type = values['player.editor.type'] as String? ?? 'javascript';
    _code = TextEditingController(text: values['player.editor.script'] as String? ?? '// Write your player script here\n');
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = ref.read(settingsStoreProvider.notifier);
    await store.setValue('player.editor.type', _type);
    await store.setValue('player.editor.script', _code.text);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Script saved')));
  }

  TextSpan _highlight(String source, TextStyle base) {
    final pattern = RegExp(r"""("[^"]*"|'[^']*'|//.*|\b(?:const|let|var|function|return|if|else|true|false|null)\b|\b\d+\b)""");
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(source)) {
      if (match.start > cursor) spans.add(TextSpan(text: source.substring(cursor, match.start), style: base));
      final token = match.group(0)!;
      final color = token.startsWith('//')
          ? Colors.green
          : token.startsWith('"') || token.startsWith("'")
              ? Colors.orange
              : Colors.lightBlueAccent;
      spans.add(TextSpan(text: token, style: base.copyWith(color: color, fontWeight: FontWeight.w600)));
      cursor = match.end;
    }
    if (cursor < source.length) spans.add(TextSpan(text: source.substring(cursor), style: base));
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Editor'),
          actions: [
            IconButton(tooltip: 'Save script', onPressed: _save, icon: const Icon(Icons.save_outlined)),
            IconButton(
              tooltip: _showPreview ? 'Edit code' : 'Syntax preview',
              onPressed: () => setState(() => _showPreview = !_showPreview),
              icon: Icon(_showPreview ? Icons.edit_outlined : Icons.visibility_outlined),
            ),
          ],
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: DropdownButtonFormField<String>(
              value: _type,
              decoration: const InputDecoration(labelText: 'Editor type', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'javascript', child: Text('JavaScript')),
                DropdownMenuItem(value: 'lua', child: Text('Lua')),
                DropdownMenuItem(value: 'json', child: Text('JSON')),
                DropdownMenuItem(value: 'text', child: Text('Plain text')),
              ],
              onChanged: (value) => setState(() => _type = value ?? _type),
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(12),
              child: _showPreview
                  ? SingleChildScrollView(child: SelectableText.rich(_highlight(_code.text, const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.5))))
                  : TextField(
                      controller: _code,
                      expands: true,
                      minLines: null,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.5),
                      decoration: const InputDecoration(border: InputBorder.none, hintText: 'Write or edit your script...'),
                    ),
            ),
          ),
        ]),
      );
}
