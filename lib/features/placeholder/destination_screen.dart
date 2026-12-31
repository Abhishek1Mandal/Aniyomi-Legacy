import 'package:flutter/material.dart';
import '../../localization/aniyomi_strings.dart';

class DestinationScreen extends StatelessWidget {
  const DestinationScreen({required this.title, super.key});
  final String title;
  @override
  Widget build(BuildContext context) {
    final s = AniyomiStrings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.inbox_outlined, size: 52, color: Theme.of(context).colorScheme.secondary),
        const SizedBox(height: 12),
        Text(s.noItems),
      ])),
    );
  }
}
