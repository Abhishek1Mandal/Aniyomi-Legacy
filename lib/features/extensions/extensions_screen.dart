import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import '../../core/platform/legacy_extension_bridge.dart';
import '../../localization/aniyomi_strings.dart';

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key});
  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  final _bridge = LegacyExtensionBridge();
  String _status = 'Original extension runtime has not been connected yet.';
  bool _busy = false;
  static const _installer = MethodChannel('org.aniyomilegacy/extensions.v1');

  Future<void> _installApk() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['apk'],
        withData: false,
      );
      if (result == null) return;
      final path = result.files.single.path;
      if (path == null)
        throw Exception('Selected APK file path is unavailable.');
      await _installer
          .invokeMethod<void>('installExtensionApk', {'path': path});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Android package installer opened. Confirm installation there.')),
      );
    } on PlatformException catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.message ?? 'Could not open APK installer.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Install failed: $e')));
    }
  }

  Future<void> _inspect() async {
    final s = AniyomiStrings.of(context)!;
    setState(() {
      _busy = true;
      _status = s.checkingBridge;
    });
    final result = await _bridge.getRuntimeStatus();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AniyomiStrings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(s.browse)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(s.extensionsTitle,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(s.extensionsDescription,
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 20),
        Card(
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.memory_rounded),
                        const SizedBox(width: 10),
                        Text(s.runtimeStatus,
                            style: const TextStyle(fontWeight: FontWeight.bold))
                      ]),
                      const SizedBox(height: 12),
                      Text(_status),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                          onPressed: _busy ? null : _inspect,
                          child: Text(_busy ? s.checking : s.checkBridge))
                    ]))),
        const SizedBox(height: 14),
        Card(
            child: ListTile(
          leading: const Icon(Icons.install_mobile_outlined),
          title: const Text('Install extension APK'),
          subtitle: const Text(
              'Select an extension APK and confirm installation in Android.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _installApk,
        )),
        const SizedBox(height: 14),
        _Step(
            number: '01',
            title: s.addRepository,
            detail: s.addRepositoryDetail),
        _Step(
            number: '02',
            title: s.installExtension,
            detail: s.installExtensionDetail),
        _Step(number: '03', title: s.loadSource, detail: s.loadSourceDetail),
        _Step(number: '04', title: s.callMethods, detail: s.callMethodsDetail),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(
      {required this.number, required this.title, required this.detail});
  final String number, title, detail;
  @override
  Widget build(BuildContext context) => ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 5),
      leading: CircleAvatar(
          child: Text(number, style: const TextStyle(fontSize: 12))),
      title: Text(title),
      subtitle: Text(detail));
}
