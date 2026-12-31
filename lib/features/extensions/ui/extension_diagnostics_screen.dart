import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/legacy_extension_bridge.dart';
import '../providers/extension_providers.dart';
import '../models/extension_models.dart';

/// Diagnostics view for the extension pipeline: repository connectivity,
/// catalogue parsing, installed package detection and runtime status.
class ExtensionDiagnosticsScreen extends ConsumerStatefulWidget {
  const ExtensionDiagnosticsScreen({super.key});

  @override
  ConsumerState<ExtensionDiagnosticsScreen> createState() =>
      _ExtensionDiagnosticsScreenState();
}

class _ExtensionDiagnosticsScreenState
    extends ConsumerState<ExtensionDiagnosticsScreen> {
  final _bridge = LegacyExtensionBridge();
  String _runtime = 'Not checked';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _checkRuntime();
  }

  Future<void> _checkRuntime() async {
    setState(() => _busy = true);
    final status = await _bridge.getRuntimeStatus();
    if (mounted) {
      setState(() {
        _runtime = status;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final animeRepos = ref.watch(extensionRepositoriesProvider('anime'));
    final mangaRepos = ref.watch(extensionRepositoriesProvider('manga'));
    final syncState = ref.watch(repositorySyncStateProvider);
    final installed = ref.watch(installedExtensionsProvider);
    final catalogueAnime = ref.watch(extensionCatalogueProvider('anime'));
    final catalogueManga = ref.watch(extensionCatalogueProvider('manga'));

    return Scaffold(
      appBar: AppBar(title: const Text('Extension diagnostics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section(
            context,
            'Runtime',
            [
              ListTile(
                dense: true,
                leading: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.memory_outlined),
                title: const Text('Native bridge status'),
                subtitle: Text(_runtime),
                trailing: IconButton(
                  tooltip: 'Re-check',
                  icon: const Icon(Icons.refresh),
                  onPressed: _busy ? null : _checkRuntime,
                ),
              ),
            ],
          ),
          _section(
            context,
            'Repositories',
            [
              _repoRow('Anime repositories', animeRepos, syncState),
              _repoRow('Manga repositories', mangaRepos, syncState),
            ],
          ),
          _section(
            context,
            'Catalogue',
            [
              _catalogueRow('Anime catalogue', catalogueAnime),
              _catalogueRow('Manga catalogue', catalogueManga),
            ],
          ),
          _section(
            context,
            'Installed packages',
            [
              installed.when(
                data: (packages) => packages.isEmpty
                    ? const ListTile(
                        dense: true,
                        leading: Icon(Icons.extension_off_outlined),
                        title: Text('No extension packages detected'),
                        subtitle: Text(
                          'Install an extension APK to see it here.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final pkg in packages)
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.extension_outlined,
                              ),
                              title: Text(pkg.label),
                              subtitle: Text(
                                '${pkg.packageName} • ${pkg.versionName} '
                                '(code ${pkg.versionCode})',
                              ),
                            ),
                        ],
                      ),
                loading: () => const ListTile(
                  dense: true,
                  leading: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  title: Text('Scanning installed packages…'),
                ),
                error: (e, _) => ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.error_outline,
                    color: theme.colorScheme.error,
                  ),
                  title: const Text('Package scan failed'),
                  subtitle: Text('$e'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _repoRow(
    String title,
    List<ExtensionRepository> repos,
    Map<String, Map<String, Object?>> syncState,
  ) {
    if (repos.isEmpty) {
      return ListTile(
        dense: true,
        leading: const Icon(Icons.dns_outlined),
        title: Text(title),
        subtitle: const Text('No repositories configured'),
      );
    }
    return ExpansionTile(
      dense: true,
      leading: const Icon(Icons.dns_outlined),
      title: Text('$title (${repos.length})'),
      children: [
        for (final repo in repos)
          Builder(builder: (context) {
            final sync = syncState[repo.url];
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 32),
              title:
                  Text(repo.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [
                  repo.url,
                  if (sync?['lastSync'] != null) 'synced ${sync!['lastSync']}',
                  if (sync?['lastError'] != null)
                    'error: ${sync!['lastError']}',
                ].join('\n'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }),
      ],
    );
  }

  Widget _catalogueRow(String title, AsyncValue<CatalogueBundle> value) {
    return value.when(
      data: (bundle) => ListTile(
        dense: true,
        leading: const Icon(Icons.list_alt_outlined),
        title: Text('$title: ${bundle.extensions.length} extensions'),
        subtitle: bundle.errors.isEmpty
            ? Text('Synced ${bundle.syncedAt.toLocal()}')
            : Text('${bundle.errors.length} repository error(s)'),
      ),
      loading: () => ListTile(
        dense: true,
        leading: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('$title: loading…'),
      ),
      error: (e, _) => ListTile(
        dense: true,
        leading: const Icon(Icons.cloud_off_outlined),
        title: Text('$title: failed'),
        subtitle: Text('$e', maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(
              title.toUpperCase(),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    letterSpacing: 1,
                  ),
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}
