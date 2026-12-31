import 'package:flutter/material.dart';
import '../../localization/aniyomi_strings.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AniyomiStrings.of(context)!;
    return CustomScrollView(slivers: [
      SliverAppBar.large(title: Text(s.appTitle), actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search_rounded))]),
      SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.homeTagline, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        _HeroCard(title: s.discover, subtitle: s.connectSource),
        const SizedBox(height: 26),
        Text(s.quickAccess, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Row(children: [Expanded(child: _QuickCard(icon: Icons.menu_book_rounded, title: s.manga, subtitle: s.exploreSources)), const SizedBox(width: 12), Expanded(child: _QuickCard(icon: Icons.live_tv_rounded, title: s.anime, subtitle: s.browseCatalogue))]),
        const SizedBox(height: 26),
        Text(s.recentlyUpdated, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        _EmptyState(message: s.updatesEmpty),
      ])))
    ]);
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.title, required this.subtitle});
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Container(width: double.infinity, padding: const EdgeInsets.all(22), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF49318B), Color(0xFF24204B)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.auto_awesome_rounded, size: 30, color: Colors.white), const SizedBox(height: 18), Text(title, style: const TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w800, color: Colors.white)), const SizedBox(height: 8), Text(subtitle, style: const TextStyle(color: Colors.white70))]));
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({required this.icon, required this.title, required this.subtitle});
  final IconData icon; final String title; final String subtitle;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 16), Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), Text(subtitle, style: Theme.of(context).textTheme.bodySmall)])));
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message}); final String message;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(20), child: Row(children: [const Icon(Icons.inbox_outlined, size: 30), const SizedBox(width: 14), Expanded(child: Text(message))])));
}
