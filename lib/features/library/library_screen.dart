import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(s.manga)),
      body: Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.collections_bookmark_rounded, size: 52, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 18),
        Text(s.manga, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(s.libraryEmpty, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
      ]))),
    );
  }
}
