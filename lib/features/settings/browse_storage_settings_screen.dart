import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../extensions/data/catalogue_service.dart';
import '../extensions/models/extension_models.dart';
import '../extensions/providers/extension_providers.dart';
import 'settings_store.dart';

class BrowseSettingsScreen extends ConsumerWidget {
  const BrowseSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(settingsStoreProvider.notifier);
    final values = ref.watch(settingsStoreProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Browse')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        _group(context, 'Sources', [
          SwitchListTile(
              title: const Text('Hide items in anime library'),
              value: values['browse.hide_anime'] as bool? ?? false,
              onChanged: (v) => store.setValue('browse.hide_anime', v)),
          const Divider(height: 1),
          SwitchListTile(
              title: const Text('Hide items in manga library'),
              value: values['browse.hide_manga'] as bool? ?? false,
              onChanged: (v) => store.setValue('browse.hide_manga', v)),
        ]),
        _RepositoryCard(
            title: 'Anime extension stores',
            keyName: 'browse.anime_stores',
            store: store),
        _RepositoryCard(
            title: 'Manga extension repositories',
            keyName: 'browse.manga_repositories',
            store: store),
        _group(context, 'NSFW content', [
          SwitchListTile(
              title: const Text('Show NSFW sources'),
              subtitle: const Text(
                  'A restart may be required before this setting takes effect.'),
              value: values['browse.show_nsfw'] as bool? ?? false,
              onChanged: (v) => store.setValue('browse.show_nsfw', v)),
          const ListTile(
              leading: Icon(Icons.restart_alt),
              title: Text('Restart requirement'),
              subtitle: Text(
                  'Restart Manga App after changing NSFW source visibility.')),
        ]),
      ]),
    );
  }
}

Widget _group(BuildContext context, String title, List<Widget> children) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
            child: Text(title.toUpperCase(),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    letterSpacing: 1))),
        Card(clipBehavior: Clip.antiAlias, child: Column(children: children)),
      ]),
    );

class _RepositoryCard extends ConsumerWidget {
  const _RepositoryCard(
      {required this.title, required this.keyName, required this.store});
  final String title, keyName;
  final SettingsStore store;

  List<Map<String, dynamic>> _items() {
    final raw = store.getValue<String>(keyName, '[]');
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<Map<String, dynamic>> items) =>
      store.setValue(keyName, jsonEncode(items));

  Future<void> _edit(BuildContext context,
      {Map<String, dynamic>? item, int? index}) async {
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final url = TextEditingController(text: item?['url']?.toString() ?? '');
    final result = await showDialog<Map<String, String>>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(item == null ? 'Add repository' : 'Edit repository'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: name,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Name')),
                TextField(
                    controller: url,
                    decoration: const InputDecoration(
                        labelText: 'Repository URL',
                        helperText:
                            'https://example.com/repo.json or index URL'),
                    keyboardType: TextInputType.url),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx,
                        {'name': name.text.trim(), 'url': url.text.trim()}),
                    child: const Text('Save'))
              ],
            ));
    if (result == null || result['name']!.isEmpty || result['url']!.isEmpty)
      return;
    if (!_validUrl(result['url']!)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Enter a valid http(s) repository URL.')));
      }
      return;
    }
    final items = _items();
    // Preserve sync metadata and any extra fields already stored on the entry.
    final next = <String, dynamic>{
      ...?item,
      'name': result['name'],
      'url': result['url'],
      'enabled': item?['enabled'] ?? true
    };
    if (index == null) {
      items.add(next);
    } else {
      items[index] = next;
    }
    await _save(items);
  }

  static bool _validUrl(String url) {
    final uri = Uri.tryParse(
        url.trim().startsWith('http') ? url.trim() : 'https://${url.trim()}');
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Future<void> _refreshRepository(
      BuildContext context, WidgetRef ref, Map<String, dynamic> item) async {
    final repo = ExtensionRepository.fromJson(item);
    if (repo.url.isEmpty) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Syncing ${repo.name}…')));
    final service = ExtensionCatalogueService();
    final result = await service.syncRepository(repo);
    await persistRepositorySyncState(
        ref.read(settingsStoreProvider.notifier), result);
    // Update stored extension count/format on the repo entry itself.
    final items = _items();
    for (var i = 0; i < items.length; i++) {
      if (items[i]['url'] == repo.url) {
        items[i]['extensionCount'] = result.repository.extensionCount;
        items[i]['sourceLabel'] = result.repository.sourceLabel;
        items[i].remove('lastSync');
        items[i].remove('lastError');
      }
    }
    await _save(items);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
        result.ok
            ? '${repo.name}: ${result.extensions.length} extensions (${result.format})'
            : '${repo.name}: ${result.error}',
      )));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(settingsStoreProvider);
    final syncState = ref.watch(repositorySyncStateProvider);
    final items = _items();
    return _group(context, title, [
      for (var i = 0; i < items.length; i++) ...[
        Builder(builder: (context) {
          final item = items[i];
          final sync = syncState[item['url']?.toString() ?? ''];
          final statusBits = <String>[
            if (item['sourceLabel'] != null) '${item['sourceLabel']}',
            if (item['extensionCount'] != null)
              '${item['extensionCount']} extensions',
            if (sync?['lastSync'] != null) 'synced ${sync!['lastSync']}',
          ];
          return SwitchListTile(
            title: Text(item['name']?.toString() ?? 'Unnamed repository'),
            subtitle: Text(
              [item['url']?.toString() ?? '', ...statusBits].join('\n'),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            value: item['enabled'] as bool? ?? true,
            onChanged: (v) {
              final next = _items();
              next[i]['enabled'] = v;
              _save(next);
            },
            secondary: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                icon: const Icon(Icons.sync),
                tooltip: 'Refresh repository',
                onPressed: () => _refreshRepository(context, ref, item),
              ),
              IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit',
                  onPressed: () => _edit(context, item: item, index: i)),
            ]),
          );
        }),
        if (items[i]['url'] != null &&
            syncState[items[i]['url'].toString()]?['lastError'] != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Last sync error: ${syncState[items[i]['url'].toString()]!['lastError']}',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.error, fontSize: 12),
              ),
            ),
          ),
        ListTile(
            leading: const SizedBox(width: 40),
            title: const Text('Remove repository'),
            dense: true,
            onTap: () async {
              final next = _items()..removeAt(i);
              await _save(next);
            }),
        if (i != items.length - 1) const Divider(height: 1),
      ],
      ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Add repository/store'),
          onTap: () => _edit(context)),
      if (items.isEmpty)
        const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    'No repositories configured. Add a repository URL to get started.'))),
    ]);
  }
}

class DataStorageSettingsScreen extends ConsumerStatefulWidget {
  const DataStorageSettingsScreen({super.key});
  @override
  ConsumerState<DataStorageSettingsScreen> createState() =>
      _DataStorageSettingsScreenState();
}

class _DataStorageSettingsScreenState
    extends ConsumerState<DataStorageSettingsScreen> {
  String _location = 'Loading…';
  int _cacheBytes = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _runAutomaticCacheCleanup());
  }

  Future<Directory> _cacheDirectory() async {
    final base = await getApplicationCacheDirectory();
    return Directory(p.join(base.path, 'chapter_cache'));
  }

  Future<void> _refresh() async {
    final docs = await getApplicationDocumentsDirectory();
    final cache = await _cacheDirectory();
    var bytes = 0;
    if (await cache.exists()) {
      await for (final entity
          in cache.list(recursive: true, followLinks: false)) {
        if (entity is File) bytes += await entity.length();
      }
    }
    if (mounted)
      setState(() {
        _location = docs.path;
        _cacheBytes = bytes;
      });
  }

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _backup() async {
    setState(() => _busy = true);
    try {
      final docs = await getApplicationDocumentsDirectory();
      final archive = Archive();
      final settingsSnapshot = jsonEncode(ref.read(settingsStoreProvider));
      final settingsBytes = utf8.encode(settingsSnapshot);
      archive.addFile(ArchiveFile(
          'manga_app_settings.json', settingsBytes.length, settingsBytes));
      await for (final entity
          in docs.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final relative = p.relative(entity.path, from: docs.path);
        if (relative.startsWith('..')) continue;
        final bytes = await entity.readAsBytes();
        archive.addFile(ArchiveFile(relative, bytes.length, bytes));
      }
      final encoder = ZipEncoder();
      final encoded = encoder.encode(archive);
      if (encoded == null) throw Exception('Could not create backup archive.');
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save complete Manga App backup',
        fileName:
            'manga_app_full_backup_${DateTime.now().millisecondsSinceEpoch}.zip',
        type: FileType.custom,
        allowedExtensions: ['zip'],
        bytes: Uint8List.fromList(encoded),
      );
      if (path != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Full backup created, including the library database and app-managed files.')),
        );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
        withData: true,
      );
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null)
        throw const FormatException('Could not read selected backup file.');
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);
      final docs = await getApplicationDocumentsDirectory();
      for (final item in archive.files) {
        if (!item.isFile) continue;
        final name = p.normalize(item.name.replaceAll('\\', '/'));
        if (p.isAbsolute(name) ||
            name == '..' ||
            name.startsWith('../') ||
            name.contains('/../')) {
          throw const FormatException('Backup contains an unsafe file path.');
        }
      }
      // Restore app preferences separately; all other entries restore under app documents.
      Map<String, dynamic>? restoredSettings;
      for (final item in archive.files) {
        if (!item.isFile) continue;
        final relative = p.normalize(item.name.replaceAll('\\', '/'));
        final content = item.content as List<int>;
        if (relative == 'manga_app_settings.json') {
          restoredSettings = Map<String, dynamic>.from(
              jsonDecode(utf8.decode(content)) as Map);
          continue;
        }
        final target = File(p.join(docs.path, relative));
        await target.parent.create(recursive: true);
        await target.writeAsBytes(content, flush: true);
      }
      if (restoredSettings != null) {
        final store = ref.read(settingsStoreProvider.notifier);
        for (final entry in restoredSettings.entries) {
          final value = entry.value;
          if (value is bool ||
              value is int ||
              value is double ||
              value is String) {
            await store.setValue(entry.key, value);
          } else if (value is List && value.every((e) => e is String)) {
            await store.setValue(entry.key, value.cast<String>());
          }
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Backup restored. Restart Manga App to reload the restored database and files.')),
        );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runAutomaticCacheCleanup() async {
    final enabled =
        ref.read(settingsStoreProvider)['storage.auto_cache_cleanup']
                as bool? ??
            true;
    if (!enabled) return;
    final dir = await _cacheDirectory();
    if (!await dir.exists()) return;
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final stat = await entity.stat();
        if (stat.modified.isBefore(cutoff)) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    }
    await _refresh();
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Clear chapter cache?'),
              content: const Text(
                  'Cached chapter files in the app cache directory will be deleted. Downloaded chapters and library records are not removed.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Clear cache'))
              ],
            ));
    if (confirmed != true) return;
    final dir = await _cacheDirectory();
    if (await dir.exists()) await dir.delete(recursive: true);
    await _refresh();
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chapter cache cleared.')));
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(settingsStoreProvider);
    final interval = store['storage.backup_interval'] as String? ?? 'weekly';
    return Scaffold(
      appBar: AppBar(title: const Text('Data & Storage')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        _group(context, 'Main', [
          ListTile(
              title: const Text('Storage location'),
              subtitle:
                  Text(_location, maxLines: 2, overflow: TextOverflow.ellipsis),
              leading: const Icon(Icons.folder_outlined)),
          ListTile(
              title: const Text('Storage information'),
              subtitle: const Text('App documents directory and cache usage'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                          title: const Text('Storage information'),
                          content: SelectableText(
                              'App data: $_location\nChapter cache: ${_size(_cacheBytes)}'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close'))
                          ]))),
        ]),
        _group(context, 'Backup', [
          ListTile(
              title: const Text('Backup interval'),
              subtitle: Text(interval == 'never'
                  ? 'Never'
                  : interval[0].toUpperCase() + interval.substring(1)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final result = await showModalBottomSheet<String>(
                    context: context,
                    showDragHandle: true,
                    builder: (ctx) => ListView(shrinkWrap: true, children: [
                          for (final v in [
                            'never',
                            'daily',
                            'weekly',
                            'monthly'
                          ])
                            ListTile(
                                title:
                                    Text(v[0].toUpperCase() + v.substring(1)),
                                onTap: () => Navigator.pop(ctx, v))
                        ]));
                if (result != null)
                  await ref
                      .read(settingsStoreProvider.notifier)
                      .setValue('storage.backup_interval', result);
              }),
          ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Create backup'),
              subtitle: const Text(
                  'Export the library database and app-managed files to ZIP'),
              onTap: _busy ? null : _backup),
          ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('Restore backup'),
              subtitle: const Text('Restore a complete Manga App ZIP backup'),
              onTap: _busy ? null : _restore),
          if (_busy) const LinearProgressIndicator(),
        ]),
        _group(context, 'Storage usage', [
          ListTile(
              title: const Text('Chapter cache usage'),
              subtitle: Text(_size(_cacheBytes))),
          ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Clear chapter cache'),
              onTap: _clearCache),
          SwitchListTile(
              title: const Text('Automatic chapter cache cleanup'),
              subtitle: const Text(
                  'Removes cached files not used for 7 days when Data & Storage opens.'),
              value: store['storage.auto_cache_cleanup'] as bool? ?? true,
              onChanged: (v) => ref
                  .read(settingsStoreProvider.notifier)
                  .setValue('storage.auto_cache_cleanup', v)),
        ]),
      ]),
    );
  }
}
