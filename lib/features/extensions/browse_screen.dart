import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/legacy_extension_bridge.dart';
import 'models/extension_models.dart';
import 'providers/extension_providers.dart';
import 'ui/extension_details_screen.dart';
import 'ui/extension_diagnostics_screen.dart';
import 'ui/anime_source_browser_screen.dart';
import 'ui/source_browser_screen.dart';

/// Browse mirrors Mihon's Browse structure. Extension tabs display the real
/// catalogue fetched from configured repositories; source tabs list the
/// sources exposed by installed extension packages.
class BrowseScreen extends ConsumerStatefulWidget {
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
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen>
    with SingleTickerProviderStateMixin {
  static const _tabs = BrowseScreen._tabs;

  late final TabController _tabController;
  final _animeControls = _ExtensionControls();
  final _mangaControls = _ExtensionControls();
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this)
      ..addListener(() {
        final index = _tabController.index;
        if (index != _currentIndex) {
          setState(() => _currentIndex = index);
        }
      });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _animeControls.dispose();
    _mangaControls.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Refresh installed-package state whenever the native side reports an
    // install/uninstall/package-change event.
    ref.listen(extensionEventsProvider, (previous, next) {
      if (next is AsyncData) {
        ref.invalidate(installedExtensionsProvider);
      }
    });

    return Scaffold(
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
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final title in _tabs) Tab(text: title)],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          const _SourceTab(kind: 'Anime', kindKey: 'anime'),
          const _SourceTab(kind: 'Manga', kindKey: 'manga'),
          _ExtensionTab(
            kind: 'Anime',
            kindKey: 'anime',
            controls: _animeControls,
          ),
          _ExtensionTab(
            kind: 'Manga',
            kindKey: 'manga',
            controls: _mangaControls,
          ),
          const _MigrationTab(kind: 'Anime'),
          const _MigrationTab(kind: 'Manga'),
        ],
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
    final isAnime = kindKey == 'anime';
    final sources = isAnime
        ? ref.watch(runtimeAnimeSourcesProvider)
        : ref.watch(runtimeSourcesProvider);
    final installed = ref.watch(installedExtensionsProvider);
    final kindLabel = isAnime ? 'anime' : 'manga';

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(runtimeSourcesProvider);
        ref.invalidate(runtimeAnimeSourcesProvider);
        ref.invalidate(installedExtensionsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
                  error: (_, __) => _EmptyBrowseState(
                    icon: Icons.extension_off_outlined,
                    title: 'No $kindLabel extensions installed',
                    message:
                        'Install an extension from the $kind Extensions tab. Its sources will be listed here and can be browsed immediately.',
                  ),
                  data: (packages) => _EmptyBrowseState(
                    icon: Icons.extension_off_outlined,
                    title: packages.isEmpty
                        ? 'No $kindLabel extensions installed'
                        : 'No sources could be loaded',
                    message: packages.isEmpty
                        ? 'Install an extension from the $kind Extensions tab. Its sources will be listed here and can be browsed immediately.'
                        : '${packages.length} extension package(s) detected, but none produced a loadable source. Check the extension diagnostics screen for details.',
                  ),
                );
              }
              final sorted = [...list]
                ..sort((a, b) => a.name.toLowerCase().compareTo(
                    b.name.toLowerCase()));
              final icons = {
                for (final ext in installed.valueOrNull ?? const [])
                  ext.packageName: ext.iconPng,
              };
              return Column(children: [
                for (final source in sorted)
                  Card(
                    child: ListTile(
                      leading: _sourceIcon(icons[source.packageName]),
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
                          builder: (_) => isAnime
                              ? AnimeSourceBrowserScreen(source: source)
                              : SourceBrowserScreen(source: source),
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

/// Shared search/filter state for an extensions tab. Owned by the Browse
/// screen so the AppBar actions can drive it while the tab body renders the
/// expanded search field.
class _ExtensionControls extends ChangeNotifier {
  final searchController = TextEditingController();
  String query = '';
  String? languageFilter;
  _SortMode sort = _SortMode.name;
  _StatusFilter statusFilter = _StatusFilter.all;

  bool get filtersActive =>
      statusFilter != _StatusFilter.all ||
      languageFilter != null ||
      sort != _SortMode.name;

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void setQuery(String value) =>
      update(() => query = value.trim().toLowerCase());

  void clearQuery() => update(() {
        searchController.clear();
        query = '';
      });

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }
}

String _statusFilterLabel(_StatusFilter status) => switch (status) {
      _StatusFilter.all => 'All',
      _StatusFilter.installed => 'Installed',
      _StatusFilter.notInstalled => 'Not installed',
    };

String _sortModeLabel(_SortMode sort) => switch (sort) {
      _SortMode.name => 'Name',
      _SortMode.language => 'Language',
    };

Widget _filterSheetSection(BuildContext context, String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              letterSpacing: 1,
            ),
      ),
    );

Future<void> _showExtensionFilterSheet(
  BuildContext context,
  _ExtensionControls controls,
  List<ExtensionStatus> all,
) async {
  final languages = <String>{
    for (final s in all) ...s.catalogue.languages,
  }.toList()
    ..sort();

  var status = controls.statusFilter;
  var sort = controls.sort;
  String? language = controls.languageFilter;

  final applied = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            _filterSheetSection(ctx, 'Status'),
            for (final f in _StatusFilter.values)
              ListTile(
                title: Text(_statusFilterLabel(f)),
                trailing: status == f ? const Icon(Icons.check) : null,
                onTap: () => setSheet(() => status = f),
              ),
            _filterSheetSection(ctx, 'Sort by'),
            for (final s in _SortMode.values)
              ListTile(
                title: Text(_sortModeLabel(s)),
                trailing: sort == s ? const Icon(Icons.check) : null,
                onTap: () => setSheet(() => sort = s),
              ),
            _filterSheetSection(ctx, 'Language'),
            ListTile(
              title: const Text('All languages'),
              trailing: language == null ? const Icon(Icons.check) : null,
              onTap: () => setSheet(() => language = null),
            ),
            for (final lang in languages)
              ListTile(
                title: Text(lang),
                trailing: language == lang ? const Icon(Icons.check) : null,
                onTap: () => setSheet(() => language = lang),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  if (applied == true) {
    controls.update(() {
      controls.statusFilter = status;
      controls.sort = sort;
      controls.languageFilter = language;
    });
  }
}

class _ExtensionTab extends ConsumerStatefulWidget {
  const _ExtensionTab({
    required this.kind,
    required this.kindKey,
    required this.controls,
  });
  final String kind;
  final String kindKey;
  final _ExtensionControls controls;

  @override
  ConsumerState<_ExtensionTab> createState() => _ExtensionTabState();
}

class _ExtensionTabState extends ConsumerState<_ExtensionTab> {
  @override
  void initState() {
    super.initState();
    widget.controls.addListener(_onControlsChanged);
  }

  @override
  void dispose() {
    widget.controls.removeListener(_onControlsChanged);
    super.dispose();
  }

  void _onControlsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    ref.invalidate(extensionCatalogueProvider(widget.kindKey));
    ref.invalidate(installedExtensionsProvider);
    await ref.read(extensionCatalogueProvider(widget.kindKey).future);
  }

  List<ExtensionStatus> _applyFilters(List<ExtensionStatus> all) {
    final controls = widget.controls;
    final query = controls.query.toLowerCase();
    final filtered = all.where((status) {
      final ext = status.catalogue;
      if (controls.statusFilter == _StatusFilter.installed &&
          !status.isInstalled) {
        return false;
      }
      if (controls.statusFilter == _StatusFilter.notInstalled &&
          status.isInstalled) {
        return false;
      }
      if (controls.languageFilter != null &&
          !ext.languages.contains(controls.languageFilter)) {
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
      if (controls.sort == _SortMode.language) {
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
    final asyncStatus = ref.watch(extensionStatusProvider(widget.kindKey));
    final repos = ref.watch(extensionRepositoriesProvider(widget.kindKey));
    final controls = widget.controls;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controls.searchController,
                decoration: InputDecoration(
                  hintText: 'Search extensions',
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: controls.searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: controls.clearQuery,
                        ),
                ),
                onChanged: controls.setQuery,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Filters',
              onPressed: () => _showExtensionFilterSheet(
                context,
                controls,
                asyncStatus.valueOrNull ?? const [],
              ),
              icon: Badge(
                isLabelVisible: controls.filtersActive,
                child: const Icon(Icons.tune),
              ),
            ),
          ],
        ),
      ),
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

Widget? _sourceIcon(Uint8List? iconPng) {
  if (iconPng == null || iconPng.isEmpty) return null;
  return ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: Image.memory(iconPng, width: 40, height: 40, fit: BoxFit.cover),
  );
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
      const _EmptyBrowseState(
        icon: null,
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
  final IconData? icon;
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
                if (icon != null) ...[
                  Icon(icon,
                      size: 42, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                ],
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
