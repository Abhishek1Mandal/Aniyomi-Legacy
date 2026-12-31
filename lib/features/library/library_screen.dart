import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../settings/settings_store.dart';
import 'library_database.dart';
import 'library_providers.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({required this.kind, super.key});
  final String kind;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final PageController _pageController = PageController();
  final TextEditingController _searchController = TextEditingController();
  List<LibraryCategory> _categories = const [];
  bool _categoriesLoaded = false;
  bool _searching = false;
  String _query = '';
  int _page = 0;
  bool _initialPageSet = false;

  String get _kindLabel => widget.kind == 'anime' ? 'Anime' : 'Manga';

  String get _currentTitle {
    if (_page == 0) return 'Default';
    if (_page - 1 < _categories.length) return _categories[_page - 1].name;
    return _kindLabel;
  }

  @override
  void initState() {
    super.initState();
    final db = ref.read(libraryDatabaseProvider);
    db.addListener(_loadCategories);
    _loadCategories();
  }

  @override
  void dispose() {
    ref.read(libraryDatabaseProvider).removeListener(_loadCategories);
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final db = ref.read(libraryDatabaseProvider);
    final categories = await db.categories(widget.kind, includeHidden: false);
    if (!mounted) return;
    setState(() {
      _categories = categories;
      _categoriesLoaded = true;
      final maxPage = categories.length;
      if (_page > maxPage) _page = maxPage;
    });
    if (!_initialPageSet && categories.isNotEmpty) {
      _initialPageSet = true;
      final target = _defaultPageIndex(categories);
      if (target != 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _pageController.jumpToPage(target);
        });
      }
    }
  }

  int _defaultPageIndex(List<LibraryCategory> categories) {
    final settings = ref.read(settingsStoreProvider);
    final key =
        widget.kind == 'anime' ? 'default_anime_category' : 'default_category';
    final preferred = settings[key] as int?;
    for (var i = 0; i < categories.length; i++) {
      if (categories[i].id == preferred) return i + 1;
    }
    return categories.isEmpty ? 0 : 1;
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(libraryDatabaseProvider);
    return Scaffold(
      appBar: AppBar(
        leading: _searching
            ? IconButton(
                tooltip: 'Close search',
                onPressed: () => setState(() {
                  _searching = false;
                  _query = '';
                  _searchController.clear();
                }),
                icon: const Icon(Icons.arrow_back),
              )
            : null,
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search...',
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              )
            : Text(_categoriesLoaded ? _currentTitle : _kindLabel,
                overflow: TextOverflow.ellipsis),
        actions: [
          if (_searching && _query.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              onPressed: () => setState(() {
                _query = '';
                _searchController.clear();
              }),
              icon: const Icon(Icons.close),
            ),
          if (!_searching)
            IconButton(
                tooltip: 'Search',
                onPressed: () => setState(() => _searching = true),
                icon: const Icon(Icons.search)),
          IconButton(
              tooltip: 'Filter',
              onPressed: () {},
              icon: const Icon(Icons.filter_list)),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'More options',
            onSelected: (action) {
              if (action == 'settings') context.push('/settings/library');
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'settings', child: Text('Library settings')),
            ],
          ),
        ],
      ),
      body: !_categoriesLoaded
          ? const Center(child: CircularProgressIndicator())
          : PageView.builder(
              controller: _pageController,
              itemCount: _categories.length + 1,
              onPageChanged: (index) => setState(() => _page = index),
              itemBuilder: (context, index) {
                final categoryId = index == 0 || index - 1 >= _categories.length
                    ? null
                    : _categories[index - 1].id;
                return _buildEntries(db, categoryId);
              },
            ),
    );
  }

  Widget _buildEntries(LibraryDatabase db, int? categoryId) {
    return FutureBuilder<List<LibraryEntry>>(
      key: ValueKey('entries-${widget.kind}-$categoryId'),
      future: db.entries(widget.kind, categoryId: categoryId),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
              child: Text('Could not load library: ${snapshot.error}'));
        final entries = snapshot.data ?? const <LibraryEntry>[];
        final query = _query.trim().toLowerCase();
        final visible = query.isEmpty
            ? entries
            : entries.where((e) => e.title.toLowerCase().contains(query)).toList();
        if (visible.isEmpty) {
          return Center(
              child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.collections_bookmark_outlined,
                        size: 54,
                        color: Theme.of(context).colorScheme.secondary),
                    const SizedBox(height: 14),
                    Text('Your ${widget.kind} library is empty',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    const Text(
                        'Add titles from compatible sources after the source and catalogue engine is connected.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                        onPressed: () => context.push('/settings/library'),
                        icon: const Icon(Icons.category_outlined),
                        label: const Text('Manage categories')),
                  ])));
        }
        return ListView.builder(
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final item = visible[index];
            return ListTile(
              leading:
                  const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
              title: Text(item.title),
              subtitle: Text(item.status),
              trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                              title: const Text('Remove entry?'),
                              content: Text(
                                  'Remove "${item.title}" from this local library?'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel')),
                                FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Remove'))
                              ],
                            ));
                    if (confirmed == true) await db.deleteEntry(item.id);
                    if (mounted) setState(() {});
                  }),
            );
          },
        );
      },
    );
  }
}
