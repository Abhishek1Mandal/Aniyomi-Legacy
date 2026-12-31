import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/platform/legacy_extension_bridge.dart';
import '../settings/settings_store.dart';

class BrowseSectionScreen extends ConsumerStatefulWidget {
  const BrowseSectionScreen({required this.section, super.key});
  final String section;

  @override
  ConsumerState<BrowseSectionScreen> createState() => _BrowseSectionScreenState();
}

class _BrowseSectionScreenState extends ConsumerState<BrowseSectionScreen> {
  List<Map<String, dynamic>> _extensions = const [];
  String? _runtimeMessage;

  bool get _anime => widget.section.startsWith('anime');
  bool get _sources => widget.section.endsWith('sources');
  bool get _extensionsPage => widget.section.endsWith('extensions');
  String get _repoKey => _anime ? 'browse.anime_stores' : 'browse.manga_repositories';
  String get _title => switch (widget.section) {
    'anime-sources' => 'Anime Sources',
    'manga-sources' => 'Manga Sources',
    'anime-extensions' => 'Anime Extensions',
    'manga-extensions' => 'Manga Extensions',
    'migrate-anime' => 'Migrate Anime',
    'migrate-manga' => 'Migrate Manga',
    _ => 'Browse',
  };

  @override
  void initState() {
    super.initState();
    if (_extensionsPage) _loadExtensions();
  }

  Future<void> _loadExtensions() async {
    try {
      final items = await LegacyExtensionBridge().installedExtensions();
      if (mounted) setState(() { _extensions = items; _runtimeMessage = null; });
    } catch (e) {
      if (mounted) setState(() => _runtimeMessage = 'Extension runtime is not available: $e');
    }
  }

  List<Map<String, dynamic>> _repositories(Object? raw) {
    if (raw is! String || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).where((e) => e['enabled'] != false).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final values = ref.watch(settingsStoreProvider);
    final repos = _repositories(values[_repoKey]);
    return Scaffold(
      appBar: AppBar(title: Text(_title), actions: [
        if (_sources)
          IconButton(
            tooltip: 'Manage repositories',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings/browse'),
          ),
        if (_extensionsPage)
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _loadExtensions),
      ]),
      body: _sources ? _buildSources(repos) : _extensionsPage ? _buildExtensions() : _buildMigration(),
    );
  }

  Widget _buildSources(List<Map<String, dynamic>> repos) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Repositories', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 6),
      Text('Enabled ${_anime ? 'anime' : 'manga'} repositories configured in Browse settings.'),
      const SizedBox(height: 14),
      if (repos.isEmpty)
        _empty(Icons.source_outlined, 'No repositories added', 'Add a repository URL in Browse settings. Enabled repositories will appear here.', action: 'Manage repositories', onTap: () => context.push('/settings/browse'))
      else ...[
        for (final repo in repos)
          Card(child: ListTile(
            leading: const Icon(Icons.source_outlined),
            title: Text(repo['name']?.toString() ?? 'Unnamed repository'),
            subtitle: Text(repo['url']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.check_circle_outline),
          )),
        const SizedBox(height: 12),
        const _Notice(text: 'Repository configuration is visible here. Source catalogues require the compatible extension parser runtime; adding a repository alone does not download or execute extensions.'),
      ],
    ]);
  }

  Widget _buildExtensions() {
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (_extensions.isNotEmpty)
        for (final extension in _extensions)
          Card(child: ListTile(
            leading: const Icon(Icons.extension_outlined),
            title: Text(extension['name']?.toString() ?? extension['pkgName']?.toString() ?? 'Installed extension'),
            subtitle: Text(extension['version']?.toString() ?? ''),
          ))
      else
        _empty(Icons.extension_outlined, 'No extensions available', 'Extensions will be listed here when the Aniyomi-compatible extension runtime is connected.'),
      const SizedBox(height: 12),
      _Notice(text: _runtimeMessage ?? 'The current Flutter build does not yet expose a working Aniyomi extension parser. Installing an APK through Android does not by itself make its sources usable in this app.'),
    ]);
  }

  Widget _buildMigration() {
    final kind = _anime ? 'anime' : 'manga';
    return ListView(padding: const EdgeInsets.all(16), children: [
      _empty(Icons.drive_file_move_outline, 'Migrate ${_anime ? 'anime' : 'manga'} library', 'Import your $kind library from a supported backup or source app.'),
      const SizedBox(height: 12),
      const _Notice(text: 'Migration import is not connected yet. This screen is the navigation entry point; no files or library records will be changed.'),
    ]);
  }

  Widget _empty(IconData icon, String title, String message, {String? action, VoidCallback? onTap}) => Card(
    child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [
      Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 12),
      Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: 6),
      Text(message, textAlign: TextAlign.center),
      if (action != null) ...[
        const SizedBox(height: 14),
        FilledButton.tonal(onPressed: onTap, child: Text(action)),
      ],
    ])),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.info_outline),
      const SizedBox(width: 10),
      Expanded(child: Text(text)),
    ])),
  );
}
