import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/legacy_extension_bridge.dart';
import 'models/extension_models.dart';
import 'providers/extension_providers.dart';
import 'ui/extension_details_screen.dart';
import 'ui/extension_diagnostics_screen.dart';
import 'ui/source_browser_screen.dart';

/// Browse mirrors Mihon's Browse structure. Extension tabs display the real
/// catalogue fetched from configured repositories; source tabs list the
/// sources exposed by installed extension packages.
class BrowseScreen extends ConsumerWidget {
  const BrowseScreen({super.key});

  static const _tabs = <String>[
    'Anime Sources',
    'Manga Sources',
    'Anime Extensions',
    'Manga Extensions',
    'Migrate Anime',
    'Migrate Manga',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Refresh installed-package state whenever the native side reports an
    // install/uninstall/package-change event.
    ref.listen(extensionEventsProvider, (previous, next) {
      if (next is AsyncData) {
        ref.invalidate(installedExtensionsProvider);
      }
    });

    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Browse'),
          actions: [
            IconButton(
              tooltip: 'Extension diagnostics',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ExtensionDiagnosticsScreen(),
                ),
              ),
              icon: const Icon(Icons.monitor_heart_outlined),
            ),
            IconButton(
              tooltip: 'Manage repositories',
              onPressed: () => context.push('/settings/browse'),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final title in _tabs) Tab(text: title)],
          ),
        ),
        body: const TabBarView(children: [
          _SourceTab(kind: 'Anime', kindKey: 'anime'),
          _SourceTab(kind: 'Manga', kindKey: 'manga'),
          _ExtensionTab(kind: 'Anime', kindKey: 'anime'),
          _ExtensionTab(kind: 'Manga', kindKey: 'manga'),
          _MigrationTab(kind: 'Anime'),
          _MigrationTab(kind: 'Manga'),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sources tab — sources registered by installed extension packages
// ---------------------------------------------------------------------------

class _SourceTab extends ConsumerWidget {
  const _SourceTab({required this.kind, required this.kindKey});
  final String kind;
  final String kindKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // The native runtime currently executes Mihon/Tachiyomi manga
    // extensions only; anime sources use a different extension ecosystem.
    if (kindKey != 'manga') {
      return _EmptyBrowseState(
        icon: Icons.travel_explore_outlined,
        title: 'No $kind sources available',
        message:
            'The bundled extension runtime executes Mihon/Tachiyomi manga '
            'extensions. Anime extension packages are not supported yet.',
      );
    }

    final sources = ref.watch(runtimeSourcesProvider);
    final installed = ref.watch(installedExtensionsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(runtimeSourcesProvider);
        ref.invalidate(installedExtensionsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(
              child: Text(
                '$kind Sources',
                style: theme.textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Manage repositories',
              onPressed: () => context.push('/settings/browse'),
              icon: const Icon(Icons.settings_outlined),
            ),
          ]),
          const SizedBox(height: 8),
          sources.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => _EmptyBrowseState(
              icon: Icons.error_outline,
              title: 'Extension runtime error',
              message: '$e',
            ),
            data: (list) {
              if (list.isEmpty) {
                return installed.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, __) => const _EmptyBrowseState(
                    icon: Icons.extension_off_outlined,
                    title: 'No manga extensions installed',
                    message:
                        'Install a manga extension from the Manga Extensions tab. Its sources will be listed here and can be browsed immediately.',
                  ),
                  data: (packages) => _EmptyBrowseState(
                    icon: Icons.extension_off_outlined,
                    title: packages.isEmpty
                        ? 'No manga extensions installed'
                        : 'No sources could be loaded',
                    message: packages.isEmpty
                        ? 'Install a manga extension from the Manga Extensions tab. Its sources will be listed here and can be browsed immediately.'
                        : '${packages.length} extension package(s) detected, but none produced a loadable source. Check the extension diagnostics screen for details.',
                  ),
                );
              }
              final sorted = [...list]
                ..sort((a, b) => a.name.toLowerCase().compareTo(
                    b.name.toLowerCase()));
              return Column(children: [
                for (final source in sorted)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.travel_explore_outlined),
                      ),
                      title: Text(source.name),
                      subtitle: Text(
                        [
                          source.extensionLabel.isNotEmpty
                              ? source.extensionLabel
                              : source.packageName,
                          source.lang.toUpperCase(),
                          if (source.nsfw) 'NSFW',
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SourceBrowserScreen(source: source),
                        ),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Extensions tab — real repository catalogue
// ---------------------------------------------------------------------------

enum _SortMode { name, language }

enum _StatusFilter { all, installed, notInstalled }

class _ExtensionTab extends ConsumerStatefulWidget {
  const _ExtensionTab({required this.kind, required this.kindKey});
  final String kind;
  final String kindKey;

  @override
  ConsumerState<_ExtensionTab> createState() => _ExtensionTabState();
}

class _ExtensionTabState extends ConsumerState<_ExtensionTab> {
  String _query = '';
  String? _languageFilter;
  _SortMode _sort = _SortMode.name;
  _StatusFilter _statusFilter = _StatusFilter.all;

  Future<void> _refresh() async {
    ref.invalidate(extensionCatalogueProvider(widget.kindKey));
    ref.invalidate(installedExtensionsProvider);
    await ref.read(extensionCatalogueProvider(widget.kindKey).future);
  }

  List<ExtensionStatus> _applyFilters(List<ExtensionStatus> all) {
    final query = _query.toLowerCase();
    final filtered = all.where((status) {
      final ext = status.catalogue;
      if (_statusFilter == _StatusFilter.installed && !status.isInstalled) {
        return false;
      }
      if (_statusFilter == _StatusFilter.notInstalled && status.isInstalled) {
        return false;
      }
      if (_languageFilter != null && !ext.languages.contains(_languageFilter)) {
        return false;
      }
      if (query.isEmpty) return true;
      return ext.name.toLowerCase().contains(query) ||
          ext.packageName.toLowerCase().contains(query) ||
          ext.repositoryName.toLowerCase().contains(query) ||
          ext.sources.any(
            (s) => s.name.toLowerCase().contains(query),
          );
    }).toList();

    filtered.sort((a, b) {
      if (_sort == _SortMode.language) {
        final langA = a.catalogue.languages.first;
        final langB = b.catalogue.languages.first;
        final byLang = langA.compareTo(langB);
        if (byLang != 0) return byLang;
      }
      return a.catalogue.name
          .toLowerCase()
          .compareTo(b.catalogue.name.toLowerCase());
    });
    return filtered;
  }

  Future<void> _install(ExtensionStatus status) async {
    final package = status.catalogue.packageName;
    if (_installingPackages.contains(package)) return;
    setState(() => _installingPackages.add(package));
    try {
      await _runInstall(status);
    } finally {
      if (mounted) setState(() => _installingPackages.remove(package));
    }
  }

  Future<void> _runInstall(ExtensionStatus status) async {
    final bridge = ref.read(extensionBridgeProvider);
    if (!await bridge.canInstallPackages()) {
      if (!mounted) return;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Install permission required'),
          content: const Text(
            'Android needs permission to install apps from this source. '
            'Open Settings to grant it?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
      if (open == true) {
        await bridge.openInstallPermissionSettings();
      }
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InstallProgressDialog(
        status: status,
        bridge: bridge,
      ),
    );
    if (!mounted) return;
    ref.invalidate(installedExtensionsProvider);
    ref.invalidate(extensionCatalogueProvider(widget.kindKey));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final asyncStatus = ref.watch(extensionStatusProvider(widget.kindKey));
    final repos = ref.watch(extensionRepositoriesProvider(widget.kindKey));

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(children: [
          Expanded(
            child: Text(
              '${widget.kind} Extensions',
              style: theme.textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: 'Refresh extension list',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Manage repositories',
            onPressed: () => context.push('/settings/browse'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Search extensions',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
      ),
      _filterBar(asyncStatus.valueOrNull ?? const []),
      Expanded(
        child: asyncStatus.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _EmptyBrowseState(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load extensions',
            message:
                '$error\n\nCheck the repository URL and your internet connection.',
            action: _refresh,
          ),
          data: (all) {
            if (repos.isEmpty) {
              return _EmptyBrowseState(
                icon: Icons.extension_outlined,
                title: 'No ${widget.kind.toLowerCase()} extension repositories',
                message:
                    'Add an extension repository in Browse settings, then refresh this page.',
                action: () => context.push('/settings/browse'),
              );
            }
            final filtered = _applyFilters(all);
            if (filtered.isEmpty) {
              return _EmptyBrowseState(
                icon: Icons.search_off_outlined,
                title: 'No extensions found',
                message: all.isEmpty
                    ? 'The configured repositories returned no extension packages.'
                    : 'No extensions match the current filters.',
              );
            }
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) =>
                    _extensionCard(filtered[index]),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _filterBar(List<ExtensionStatus> all) {
    final languages = <String>{
      for (final s in all) ...s.catalogue.languages,
    }.toList()
      ..sort();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          _filterChip(
            label: 'Status: ${_statusFilter.name}',
            selected: _statusFilter != _StatusFilter.all,
            onTap: () => _cycleStatus(),
          ),
          const SizedBox(width: 8),
          _filterChip(
            label: 'Language: ${_languageFilter ?? 'all'}',
            selected: _languageFilter != null,
            onTap: () => _pickLanguage(languages),
          ),
          const SizedBox(width: 8),
          _filterChip(
            label: 'Sort: ${_sort.name}',
            selected: false,
            onTap: () => setState(() {
              _sort =
                  _sort == _SortMode.name ? _SortMode.language : _SortMode.name;
            }),
          ),
        ]),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
      avatar: selected ? const Icon(Icons.check, size: 16) : null,
      visualDensity: VisualDensity.compact,
    );
  }

  void _cycleStatus() {
    setState(() {
      _statusFilter = switch (_statusFilter) {
        _StatusFilter.all => _StatusFilter.installed,
        _StatusFilter.installed => _StatusFilter.notInstalled,
        _StatusFilter.notInstalled => _StatusFilter.all,
      };
    });
  }

  Future<void> _pickLanguage(List<String> languages) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('All languages'),
              onTap: () => Navigator.pop(ctx, ''),
            ),
            for (final lang in languages)
              ListTile(
                title: Text(lang),
                onTap: () => Navigator.pop(ctx, lang),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _languageFilter = picked.isEmpty ? null : picked);
  }

  Widget _extensionCard(ExtensionStatus status) {
    final ext = status.catalogue;
    final installed = status.installed;
    final busy = _installingPackages.contains(ext.packageName);
    final languages = ext.languages.join(', ');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ExtensionDetailsScreen(status: status),
          ),
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: _CatalogueIcon(ext: ext, installed: installed),
          title: Text(ext.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$languages  •  ${ext.versionName} (${ext.versionCode})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                ext.repositoryName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              Row(children: [
                if (ext.nsfw)
                  Text(
                    'NSFW',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                if (status.hasUpdate)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      'Update available',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                  ),
                if (installed != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      'Installed',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context).colorScheme.secondary,
                          ),
                    ),
                  ),
              ]),
            ],
          ),
          trailing: busy
              ? const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : FilledButton.tonal(
                  onPressed: () => _install(status),
                  child: Text(
                    installed == null
                        ? 'Install'
                        : status.hasUpdate
                            ? 'Update'
                            : 'Installed',
                  ),
                ),
        ),
      ),
    );
  }

  final Set<String> _installingPackages = {};
}

class _CatalogueIcon extends StatelessWidget {
  const _CatalogueIcon({required this.ext, this.installed});
  final CatalogueExtension ext;
  final InstalledExtension? installed;

  @override
  Widget build(BuildContext context) {
    final iconBytes = installed?.iconPng;
    if (iconBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child:
            Image.memory(iconBytes, width: 48, height: 48, fit: BoxFit.cover),
      );
    }
    final url = ext.iconUrl;
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: CachedNetworkImage(
          imageUrl: url,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => _fallback(context),
          placeholder: (_, __) => _fallback(context),
        ),
      );
    }
    return _fallback(context);
  }

  Widget _fallback(BuildContext context) => CircleAvatar(
        child: Icon(
          Icons.extension_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
      );
}

/// Modal progress dialog driving [ExtensionInstaller].
class _InstallProgressDialog extends ConsumerStatefulWidget {
  const _InstallProgressDialog({required this.status, required this.bridge});

  final ExtensionStatus status;
  final LegacyExtensionBridge bridge;

  @override
  ConsumerState<_InstallProgressDialog> createState() =>
      _InstallProgressDialogState();
}

class _InstallProgressDialogState
    extends ConsumerState<_InstallProgressDialog> {
  InstallProgress _progress = const InstallProgress(
    stage: InstallStage.downloading,
    message: 'Preparing…',
  );
  InstallOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final installer = ExtensionInstaller(bridge: widget.bridge);
    final outcome = await installer.install(
      widget.status.catalogue,
      installed: widget.status.installed,
      onProgress: (progress) {
        if (mounted) setState(() => _progress = progress);
      },
    );
    if (mounted) setState(() => _outcome = outcome);
  }

  @override
  Widget build(BuildContext context) {
    final outcome = _outcome;
    return AlertDialog(
      title: Text(widget.status.catalogue.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (outcome == null) ...[
            if (_progress.stage == InstallStage.downloading)
              LinearProgressIndicator(
                  value: _progress.fraction > 0 ? _progress.fraction : null)
            else
              const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(_progress.message ?? _progress.stage.name),
          ] else ...[
            Icon(
              outcome.succeeded || outcome.needsUserConfirmation
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              size: 40,
              color: outcome.succeeded || outcome.needsUserConfirmation
                  ? Colors.green
                  : Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 8),
            Text(
              outcome.needsUserConfirmation
                  ? 'Confirm the installation in the Android package installer.'
                  : (outcome.message ?? outcome.status),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
      actions: [
        if (outcome != null)
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Migration tabs
// ---------------------------------------------------------------------------

class _MigrationTab extends StatelessWidget {
  const _MigrationTab({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Migrate $kind', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      const _EmptyBrowseState(
        icon: Icons.swap_horiz_rounded,
        title: 'No migration sources available',
        message:
            'Install and enable compatible extensions first. Their sources will be available for migration here.',
      ),
    ]);
  }
}

class _EmptyBrowseState extends StatelessWidget {
  const _EmptyBrowseState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Icon(icon,
                    size: 42, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                Text(title,
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium),
                if (action != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.tonal(
                    onPressed: action,
                    child: const Text('Open settings'),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
}
