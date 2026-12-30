import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';

class DestinationScreen extends StatelessWidget {
  const DestinationScreen({required this.title, super.key});
  final String title;
  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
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
