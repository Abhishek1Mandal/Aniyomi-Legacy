import 'dart:math';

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
  String _statusFilter = 'all';
  String _sortOrder = 'recent';
  bool _gridMode = false;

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

  Future<void> _showFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DefaultTabController(
        length: 3,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.62,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_kindLabel} library',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'Filter'),
                    Tab(text: 'Sort'),
                    Tab(text: 'Display'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          for (final option in const [
                            ('all', 'All'),
                            ('reading', 'Reading / Watching'),
                            ('planned', 'Plan to read / watch'),
                            ('completed', 'Completed'),
                            ('on_hold', 'On hold'),
                          ])
                            RadioListTile<String>(
                              value: option.$1,
                              groupValue: _statusFilter,
                              title: Text(option.$2),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _statusFilter = value);
                                  Navigator.pop(sheetContext);
                                }
                              },
                            ),
                        ],
                      ),
                      ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          for (final option in const [
                            ('recent', 'Date added'),
                            ('title', 'Alphabetical'),
                            ('title_desc', 'Alphabetical (descending)'),
                          ])
                            RadioListTile<String>(
                              value: option.$1,
                              groupValue: _sortOrder,
                              title: Text(option.$2),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _sortOrder = value);
                                  Navigator.pop(sheetContext);
                                }
                              },
                            ),
                        ],
                      ),
                      ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          RadioListTile<bool>(
                            value: false,
                            groupValue: _gridMode,
                            title: const Text('List'),
                            secondary: const Icon(Icons.view_list),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _gridMode = value);
                                Navigator.pop(sheetContext);
                              }
                            },
                          ),
                          RadioListTile<bool>(
                            value: true,
                            groupValue: _gridMode,
                            title: const Text('Compact grid'),
                            secondary: const Icon(Icons.grid_view),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _gridMode = value);
                                Navigator.pop(sheetContext);
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleMenu(String value) async {
    switch (value) {
      case 'update_library':
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Library update will be available when source sync is connected.')),
        );
        break;
      case 'update_category':
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Category refresh will be available when source sync is connected.')),
        );
        break;
      case 'random':
        final entries = await ref.read(libraryDatabaseProvider).entries(widget.kind);
        if (!mounted) return;
        if (entries.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Your library is empty.')),
          );
          return;
        }
        final item = entries[Random().nextInt(entries.length)];
        if (widget.kind == 'manga') {
          context.push('/reader/${item.id}', extra: item.title);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Random anime: ${item.title}')),
          );
        }
        break;
    }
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
            onPressed: _showFilters,
            icon: Icon(
              Icons.filter_list,
              color: _statusFilter == 'all'
                  ? null
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'More options',
            onSelected: _handleMenu,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'update_library',
                child: Row(children: [
                  Icon(Icons.refresh, size: 20),
                  SizedBox(width: 12),
                  Text('Update library'),
                ]),
              ),
              const PopupMenuItem(
                value: 'update_category',
                child: Row(children: [
                  Icon(Icons.refresh_outlined, size: 20),
                  SizedBox(width: 12),
                  Text('Update category'),
                ]),
              ),
              PopupMenuItem(
                value: 'random',
                child: Row(children: [
                  const Icon(Icons.shuffle, size: 20),
                  const SizedBox(width: 12),
                  Text('Open random ${widget.kind}'),
                ]),
              ),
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
        var visible = entries.where((entry) {
          final matchesQuery = query.isEmpty ||
              entry.title.toLowerCase().contains(query);
          final status = entry.status.toLowerCase().replaceAll(' ', '_');
          final matchesStatus = _statusFilter == 'all' ||
              status == _statusFilter ||
              (_statusFilter == 'reading' && status == 'active');
          return matchesQuery && matchesStatus;
        }).toList();
        visible.sort((a, b) {
          switch (_sortOrder) {
            case 'title':
              return a.title.toLowerCase().compareTo(b.title.toLowerCase());
            case 'title_desc':
              return b.title.toLowerCase().compareTo(a.title.toLowerCase());
            default:
              return b.createdAt.compareTo(a.createdAt);
          }
        });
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
        if (_gridMode) {
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.68,
            ),
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final item = visible[index];
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.kind == 'manga'
                      ? () => context.push('/reader/${item.id}', extra: item.title)
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ColoredBox(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          child: const Center(
                            child: Icon(Icons.menu_book_outlined, size: 42),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(item.title,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        }
        return ListView.builder(
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final item = visible[index];
            return ListTile(
              onTap: widget.kind == 'manga'
                  ? () => context.push('/reader/${item.id}', extra: item.title)
                  : null,
              leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
              title: Text(item.title),
              subtitle: Text(item.status),
              trailing: IconButton(
                tooltip: 'Remove from library',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Remove entry?'),
                      content: Text('Remove "${item.title}" from this local library?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) await db.deleteEntry(item.id);
                  if (mounted) setState(() {});
                },
              ),
            );
          },
        );
      },
    );
  }
}
