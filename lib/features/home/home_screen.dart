import 'package:flutter/material.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => CustomScrollView(slivers: [
        SliverAppBar.large(title: const Text('Aniyomi Legacy'), actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search_rounded))]),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Your anime & manga space', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white70)),
          const SizedBox(height: 20),
          const _HeroCard(),
          const SizedBox(height: 26),
          Text('Quick access', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          const Row(children: [Expanded(child: _QuickCard(icon: Icons.menu_book_rounded, title: 'Manga', subtitle: 'Explore sources')), SizedBox(width: 12), Expanded(child: _QuickCard(icon: Icons.live_tv_rounded, title: 'Anime', subtitle: 'Browse catalogue'))]),
          const SizedBox(height: 26),
          Text('Recently updated', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          const _EmptyState(message: 'Your updates will appear here after you add sources and library entries.'),
        ])))
      ]);
}

class _HeroCard extends StatelessWidget {
  const _HeroCard();
  @override
  Widget build(BuildContext context) => Container(width: double.infinity, padding: const EdgeInsets.all(22), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF49318B), Color(0xFF24204B)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(24)), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.auto_awesome_rounded, size: 30), SizedBox(height: 18), Text('Discover something\nworth watching.', style: TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w800)), SizedBox(height: 8), Text('Connect an extension source to get started.', style: TextStyle(color: Colors.white70))]));
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({required this.icon, required this.title, required this.subtitle});
  final IconData icon; final String title; final String subtitle;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 16), Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white60))])));
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message}); final String message;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(20), child: Row(children: [const Icon(Icons.inbox_outlined, color: Colors.white54, size: 30), const SizedBox(width: 14), Expanded(child: Text(message, style: const TextStyle(color: Colors.white60)))])));
}
