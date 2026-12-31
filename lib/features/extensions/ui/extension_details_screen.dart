import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/extension_models.dart';
import '../providers/extension_providers.dart';

/// Details view for a catalogue extension, mirroring Mihon's extension
/// info screen: identity, repository, version comparison, sources and the
/// install/update/uninstall actions.
class ExtensionDetailsScreen extends ConsumerStatefulWidget {
  const ExtensionDetailsScreen({
    required this.status,
    super.key,
  });

  final ExtensionStatus status;

  @override
  ConsumerState<ExtensionDetailsScreen> createState() =>
      _ExtensionDetailsScreenState();
}

class _ExtensionDetailsScreenState
    extends ConsumerState<ExtensionDetailsScreen> {
  bool _busy = false;
  String? _message;

  CatalogueExtension get ext => widget.status.catalogue;
  InstalledExtension? get installed => widget.status.installed;

  Future<void> _install() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final installer = ExtensionInstaller(
      bridge: ref.read(extensionBridgeProvider),
    );
    final outcome = await installer.install(
      ext,
      installed: installed,
      onProgress: (progress) {
        if (mounted) {
          setState(() => _message = progress.message);
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = outcome.message ?? outcome.status;
    });
    if (outcome.needsUserConfirmation) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Confirm the installation in the Android package installer.',
          ),
        ),
      );
    } else if (!outcome.succeeded && outcome.status != 'pending') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(outcome.message ?? 'Install failed')),
      );
    }
    // Refresh installed state regardless — the user may have completed or
    // cancelled the system installer while we were awaiting.
    ref.invalidate(installedExtensionsProvider);
  }

  Future<void> _uninstall() async {
    final package = installed?.packageName;
    if (package == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Uninstall extension?'),
        content: Text(
          'This removes ${ext.name} ($package) from the device. '
          'Manga already in your library is not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Uninstall'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(extensionBridgeProvider).uninstallExtension(package);
      if (mounted) {
        setState(() => _message = 'Uninstall requested.');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Confirm uninstall in Android.')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _message = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
      ref.invalidate(installedExtensionsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final languages = ext.languages.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(ext.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailsIcon(ext: ext, installed: installed),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ext.name, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      languages.join(', '),
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (ext.nsfw)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'NSFW',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                _row('Package', ext.packageName, selectable: true),
                _row('Repository', ext.repositoryName),
                _row('Repository URL', ext.repositoryUrl, selectable: true),
                _row('Latest version',
                    '${ext.versionName} (code ${ext.versionCode})'),
                _row(
                  'Installed version',
                  installed == null
                      ? 'Not installed'
                      : '${installed!.versionName} (code ${installed!.versionCode})',
                ),
                _row(
                  'Status',
                  installed == null
                      ? 'Not installed'
                      : widget.status.hasUpdate
                          ? 'Update available'
                          : 'Installed',
                ),
                if (ext.extensionLib != null)
                  _row('Extension lib', ext.extensionLib!),
                if (ext.badgeLabel != null) _row('Repo badge', ext.badgeLabel!),
                if (ext.signingKey != null)
                  _row('Repo signing key', ext.signingKey!, selectable: true),
                if (installed?.extensionClass != null)
                  _row('Factory class', installed!.extensionClass!),
                if (installed?.signingFingerprint != null)
                  _row('Signing certificate', installed!.signingFingerprint!,
                      selectable: true),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Sources', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (ext.sources.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('No source metadata in index'),
                subtitle: Text(
                  'This repository index does not list sources for this '
                  'extension. Sources are registered after the extension '
                  'runtime loads the package.',
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final source in ext.sources)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.travel_explore_outlined),
                      title: Text(source.name),
                      subtitle: Text(
                        [
                          if (source.language.isNotEmpty) source.language,
                          if (source.homeUrl != null) source.homeUrl!,
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (_busy) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
          ],
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _message!,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: installed == null
                ? FilledButton.icon(
                    onPressed: _busy ? null : _install,
                    icon: const Icon(Icons.install_mobile_outlined),
                    label: Text(
                      widget.status.hasUpdate ? 'Update' : 'Install',
                    ),
                  )
                : OutlinedButton.icon(
                    onPressed: _busy ? null : _uninstall,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Uninstall'),
                  ),
          ),
          const SizedBox(height: 12),
          Text(
            'Installing downloads the real APK from the repository, verifies '
            'its package identity and signature, then opens the Android '
            'package installer. Sources become usable once the extension '
            'runtime is available.',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool selectable = false}) {
    return ListTile(
      dense: true,
      title: Text(label, style: const TextStyle(fontSize: 13)),
      subtitle: selectable
          ? SelectableText(value, style: const TextStyle(fontSize: 13))
          : Text(value,
              style: const TextStyle(fontSize: 13),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
    );
  }
}

class _DetailsIcon extends StatelessWidget {
  const _DetailsIcon({required this.ext, this.installed});
  final CatalogueExtension ext;
  final InstalledExtension? installed;

  @override
  Widget build(BuildContext context) {
    final iconBytes = installed?.iconPng;
    if (iconBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child:
            Image.memory(iconBytes, width: 72, height: 72, fit: BoxFit.cover),
      );
    }
    final url = ext.iconUrl;
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          url,
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(context),
        ),
      );
    }
    return _fallback(context);
  }

  Widget _fallback(BuildContext context) => CircleAvatar(
        radius: 36,
        child: Icon(
          Icons.extension_outlined,
          color: Theme.of(context).colorScheme.primary,
          size: 32,
        ),
      );
}
