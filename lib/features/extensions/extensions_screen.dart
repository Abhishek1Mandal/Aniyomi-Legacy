import 'package:flutter/material.dart';

import '../../core/platform/legacy_extension_bridge.dart';

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key});
  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  final _bridge = LegacyExtensionBridge();
  String _status = 'Original extension runtime has not been connected yet.';
  bool _busy = false;

  Future<void> _inspect() async {
    setState(() { _busy = true; _status = 'Checking native compatibility bridge…'; });
    final result = await _bridge.getRuntimeStatus();
    if (!mounted) return;
    setState(() { _busy = false; _status = result; });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Extensions')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Text('Original Aniyomi extensions', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('The selected compatibility strategy is to reuse the original Android extension ABI. APK discovery, signature validation, class loading and source invocation must be ported into the native Android host.', style: TextStyle(color: Colors.white60, height: 1.5)),
      const SizedBox(height: 20),
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Row(children: [Icon(Icons.memory_rounded), SizedBox(width: 10), Text('Native runtime status', style: TextStyle(fontWeight: FontWeight.bold))]), const SizedBox(height: 12), Text(_status), const SizedBox(height: 12), FilledButton.tonal(onPressed: _busy ? null : _inspect, child: Text(_busy ? 'Checking…' : 'Check compatibility bridge'))]))),
      const SizedBox(height: 14),
      const _Step(number: '01', title: 'Add repository', detail: 'Register the original Aniyomi-compatible extension repository URL.'),
      const _Step(number: '02', title: 'Install extension APK', detail: 'Download and validate package metadata, version and signing fingerprint.'),
      const _Step(number: '03', title: 'Load source', detail: 'Load the extension with a child-first class loader and resolve its factory.'),
      const _Step(number: '04', title: 'Call source methods', detail: 'Expose browse, search, details, chapter, page and stream operations to Flutter.'),
    ]),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.detail});
  final String number, title, detail;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: const EdgeInsets.symmetric(vertical: 5), leading: CircleAvatar(child: Text(number, style: const TextStyle(fontSize: 12))), title: Text(title), subtitle: Text(detail));
}
