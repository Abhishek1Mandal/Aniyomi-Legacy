import 'package:flutter/material.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) => const _FeaturePage(title: 'Library', icon: Icons.collections_bookmark_rounded, description: 'Your manga and anime collection will live here. The data model and migration layer are part of the next implementation stage.');
}

class _FeaturePage extends StatelessWidget {
  const _FeaturePage({required this.title, required this.icon, required this.description});
  final String title, description; final IconData icon;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 52, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 18), Text(title, style: Theme.of(context).textTheme.headlineMedium), const SizedBox(height: 8), Text(description, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60))])));
}
