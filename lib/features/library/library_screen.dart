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
  bool _gridMode = true;
  late final LibraryDatabase _db;

  String get _kindLabel => widget.kind == 'anime' ? 'Anime' : 'Manga';

  String get _currentTitle {
    if (_page == 0) return 'Default';
    if (_page - 1 < _categories.length) return _categories[_page - 1].name;
    return _kindLabel;
  }

  @override
  void initState() {
    super.initState();
    _db = ref.read(libraryDatabaseProvider);
    _db.addListener(_loadCategories);
    _loadCategories();
  }

  @override
  void dispose() {
    _db.removeListener(_loadCategories);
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

  final Map<String, int> _filterStates = {
    'downloaded': 0, 'unread': 0, 'started': 0, 'bookmarked': 0, 'completed': 0,
  };
  String _sortMode = 'date_added';
  bool _sortDescending = false;
  String _displayMode = 'compact_grid';
  int _columnCount = 0;
  static const Map<String, bool> _defaultBadges = {
    'download': true, 'unread': true, 'continue': true, 'count': true,
  };
  final Map<String, bool> _displayBadges = Map.of(_defaultBadges);

  Future<void> _showFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          void update(VoidCallback fn) {
            fn();
            setState(() {});
            setSheetState(() {});
          }

          return FractionallySizedBox(
            heightFactor: 0.76,
            child: Material(
              color: Theme.of(sheetContext).colorScheme.surface,
              child: DefaultTabController(
                length: 3,
                child: Column(
                  children: [
                    const TabBar(tabs: [
                      Tab(text: 'Filter'),
                      Tab(text: 'Sort'),
                      Tab(text: 'Display')
                    ]),
                    const Divider(height: 1),
                    Expanded(child: TabBarView(children: [
                      _buildFilterTab(update),
                      _buildSortTab(update),
                      _buildDisplayTab(update),
                    ])),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterTab(void Function(VoidCallback) update) {
    final options = <(String, String)>[
      ('downloaded', 'Downloaded'),
      ('unread', widget.kind == 'manga' ? 'Unread' : 'Unseen'),
      ('started', 'Started'),
      ('bookmarked', 'Bookmarked'),
      ('completed', 'Completed'),
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final option in options)
          InkWell(
            onTap: () => update(() {
              _filterStates[option.$1] =
                  ((_filterStates[option.$1] ?? 0) + 1) % 3;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              child: Row(
                children: [
                  Icon(
                    switch (_filterStates[option.$1] ?? 0) {
                      1 => Icons.check_box_rounded,
                      2 => Icons.cancel,
                      _ => Icons.check_box_outline_blank_rounded,
                    },
                    color: (_filterStates[option.$1] ?? 0) == 0
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 20),
                  Expanded(child: Text(option.$2, style: Theme.of(context).textTheme.bodyMedium)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSortTab(void Function(VoidCallback) update) {
    final options = widget.kind == 'manga'
        ? const [
            ('title', 'Alphabetically'), ('total', 'Total chapters'),
            ('last_read', 'Last read'), ('last_update', 'Last manga update'),
            ('unread', 'Unread count'), ('latest', 'Latest chapter'),
            ('fetch_date', 'Chapter fetch date'), ('date_added', 'Date added'),
            ('random', 'Random'),
          ]
        : const [
            ('title', 'Alphabetically'), ('total', 'Total episodes'),
            ('last_read', 'Last seen'), ('last_update', 'Last anime update'),
            ('unread', 'Unseen count'), ('latest', 'Latest episode'),
            ('fetch_date', 'Episode fetch date'), ('date_added', 'Date added'),
            ('airing', 'Airing time'), ('random', 'Random'),
          ];
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final option in options)
          ListTile(
            title: Text(option.$2),
            selected: _sortMode == option.$1,
            trailing: _sortMode == option.$1
                ? Icon(option.$1 == 'random' ? Icons.refresh
                    : (_sortDescending ? Icons.arrow_downward : Icons.arrow_upward),
                    color: Theme.of(context).colorScheme.primary)
                : null,
            onTap: () => update(() {
              if (_sortMode == option.$1 && option.$1 != 'random') {
                _sortDescending = !_sortDescending;
              } else {
                _sortMode = option.$1;
                _sortDescending = false;
              }
            }),
          ),
      ],
    );
  }

  Widget _buildDisplayTab(void Function(VoidCallback) update) {
    const modes = [
      ('compact_grid', 'Compact grid', Icons.grid_view),
      ('comfortable_grid', 'Comfortable grid', Icons.grid_4x4),
      ('cover_only_grid', 'Cover-only grid', Icons.image_outlined),
      ('list', 'List', Icons.view_list),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Text('Display mode', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final mode in modes)
            ChoiceChip(
              avatar: Icon(mode.$3, size: 18),
              label: Text(mode.$2),
              selected: _displayMode == mode.$1,
              onSelected: (_) => update(() {
                _displayMode = mode.$1;
                _gridMode = mode.$1 != 'list';
              }),
            ),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: Text(_displayMode == 'list' ? 'Rows' : 'Columns')),
          Text(_columnCount == 0 ? 'Auto' : '$_columnCount'),
        ]),
        Slider(
          value: _columnCount.toDouble(), min: 0, max: 10, divisions: 10,
          label: _columnCount == 0 ? 'Auto' : '$_columnCount',
          onChanged: (value) => update(() => _columnCount = value.round()),
        ),
        const SizedBox(height: 12),
        Text('Badges', style: Theme.of(context).textTheme.titleSmall),
        for (final item in const [
          ('download', 'Download badge'), ('unread', 'Unread badge'),
          ('continue', 'Show continue reading button'),
          ('count', 'Show chapter count'),
        ])
          CheckboxListTile(
            contentPadding: EdgeInsets.zero, title: Text(item.$2),
            value: _displayBadges[item.$1] ?? false,
            onChanged: (value) => update(() => _displayBadges[item.$1] = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
          ),
      ],
    );
  }

  String _statusLabel(String status) {
    final isAnime = widget.kind == 'anime';
    return switch (status) {
      'active' => isAnime ? 'Watching' : 'Reading',
      'plan_to_read' => 'Plan to read',
      'plan_to_watch' => 'Plan to watch',
      'completed' => 'Completed',
      'on_hold' => 'On hold',
      'dropped' => 'Dropped',
      'repeating' => isAnime ? 'Rewatching' : 'Rereading',
      _ => status,
    };
  }

  bool _filterMatches(LibraryEntry entry, String key) => switch (key) {
        'downloaded' => entry.isDownloaded,
        'unread' => entry.unreadCount > 0,
        'started' => entry.progress > 0 || entry.status == 'active',
        'bookmarked' => entry.isBookmarked,
        'completed' =>
          entry.status == 'completed' ||
              (entry.totalItems > 0 && entry.progress >= entry.totalItems),
        _ => true,
      };

  bool _entryVisible(LibraryEntry entry) {
    final query = _query.trim().toLowerCase();
    if (query.isNotEmpty && !entry.title.toLowerCase().contains(query)) {
      return false;
    }
    for (final filter in _filterStates.entries) {
      final state = filter.value;
      if (state == 0) continue;
      final matches = _filterMatches(entry, filter.key);
      if (state == 1 ? !matches : matches) return false;
    }
    return true;
  }

  int _compareEntries(LibraryEntry a, LibraryEntry b) {
    if (_sortMode == 'title') {
      final result = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      return _sortDescending ? -result : result;
    }
    int keyOf(LibraryEntry e) => switch (_sortMode) {
          'total' => e.totalItems,
          'last_read' => e.lastReadAt ?? 0,
          'last_update' ||
          'latest' ||
          'fetch_date' ||
          'airing' =>
            e.lastUpdateAt ?? 0,
          'unread' => e.unreadCount,
          _ => e.createdAt,
        };
    var result = keyOf(a).compareTo(keyOf(b));
    if (result == 0) result = b.createdAt.compareTo(a.createdAt);
    return _sortDescending ? -result : result;
  }

  String _entrySubtitle(LibraryEntry item) {
    final parts = <String>[_statusLabel(item.status)];
    if (item.totalItems > 0) parts.add('${item.progress}/${item.totalItems}');
    if (item.unreadCount > 0) parts.add('${item.unreadCount} unread');
    if (item.isDownloaded) parts.add('Downloaded');
    if (item.isBookmarked) parts.add('Bookmarked');
    return parts.join(' • ');
  }

  Widget _badgeChip(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
          child: IconTheme(
            data: const IconThemeData(color: Colors.white, size: 14),
            child: child,
          ),
        ),
      );

  Widget _coverBadges(LibraryEntry item) {
    final badges = <Widget>[
      if (_displayBadges['download'] == true && item.isDownloaded)
        _badgeChip(const Icon(Icons.download_done)),
      if (_displayBadges['unread'] == true && item.unreadCount > 0)
        _badgeChip(Text('${item.unreadCount}')),
      if (_displayBadges['count'] == true && item.totalItems > 0)
        _badgeChip(Text('${item.progress}/${item.totalItems}')),
    ];
    if (badges.isEmpty) return const SizedBox.shrink();
    return Positioned(
      top: 6,
      right: 6,
      child: Wrap(spacing: 4, runSpacing: 4, children: badges),
    );
  }

  Widget _continueBadge(LibraryEntry item) {
    if (_displayBadges['continue'] != true ||
        item.progress <= 0 ||
        widget.kind != 'manga') {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: 6,
      right: 6,
      bottom: 6,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Material(
          color: Colors.black.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () =>
                context.push('/reader/${item.id}', extra: item.title),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.play_arrow, size: 16, color: Colors.white),
                Text('Continue',
                    style: TextStyle(color: Colors.white, fontSize: 12)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _coverArt() => ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.menu_book_outlined, size: 42)),
      );

  Widget _editorStepper(String label, int value, int min, int? max,
      ValueChanged<int> onChanged) {
    return Row(children: [
      Expanded(child: Text(label)),
      IconButton(
        tooltip: 'Decrease $label',
        icon: const Icon(Icons.remove_circle_outline),
        onPressed: value > min ? () => onChanged(value - 1) : null,
      ),
      SizedBox(
        width: 34,
        child: Text('$value', textAlign: TextAlign.center),
      ),
      IconButton(
        tooltip: 'Increase $label',
        icon: const Icon(Icons.add_circle_outline),
        onPressed: max != null && value >= max ? null : () => onChanged(value + 1),
      ),
    ]);
  }

  Future<void> _showEntryEditor(LibraryEntry item) async {
    final isAnime = widget.kind == 'anime';
    final itemWord = isAnime ? 'episode' : 'chapter';
    final statuses = isAnime
        ? const [
            ('active', 'Watching'),
            ('plan_to_watch', 'Plan to watch'),
            ('completed', 'Completed'),
            ('on_hold', 'On hold'),
            ('dropped', 'Dropped'),
            ('repeating', 'Rewatching'),
          ]
        : const [
            ('active', 'Reading'),
            ('plan_to_read', 'Plan to read'),
            ('completed', 'Completed'),
            ('on_hold', 'On hold'),
            ('dropped', 'Dropped'),
            ('repeating', 'Rereading'),
          ];
    var status = item.status;
    var progress = item.progress;
    var total = item.totalItems;
    var downloaded = item.isDownloaded;
    var bookmarked = item.isBookmarked;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(sheetContext).textTheme.titleMedium),
                  const SizedBox(height: 16),
                  Text('Status',
                      style: Theme.of(sheetContext).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final option in statuses)
                      ChoiceChip(
                        label: Text(option.$2),
                        selected: status == option.$1,
                        onSelected: (_) => setSheet(() => status = option.$1),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Text('Progress',
                      style: Theme.of(sheetContext).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  _editorStepper('$itemWord read', progress, 0,
                      total > 0 ? total : null,
                      (v) => setSheet(() => progress = v)),
                  _editorStepper('Total $itemWord s', total, 0, null,
                      (v) => setSheet(() {
                            total = v;
                            if (progress > total && total > 0) {
                              progress = total;
                            }
                          })),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Downloaded'),
                    value: downloaded,
                    onChanged: (v) => setSheet(() => downloaded = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bookmarked'),
                    value: bookmarked,
                    onChanged: (v) => setSheet(() => bookmarked = v),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      final now =
                          DateTime.now().millisecondsSinceEpoch;
                      final progressChanged = progress != item.progress;
                      final totalChanged = total != item.totalItems;
                      await ref
                          .read(libraryDatabaseProvider)
                          .updateEntry(LibraryEntry(
                            id: item.id,
                            title: item.title,
                            kind: item.kind,
                            categoryId: item.categoryId,
                            status: status,
                            createdAt: item.createdAt,
                            isDownloaded: downloaded,
                            isBookmarked: bookmarked,
                            progress: progress,
                            totalItems: total,
                            lastReadAt: progressChanged && progress > 0
                                ? now
                                : item.lastReadAt,
                            lastUpdateAt:
                                totalChanged ? now : item.lastUpdateAt,
                          ));
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                      if (mounted) setState(() {});
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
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
    final controlsModified = _filterStates.values.any((v) => v != 0) ||
        _sortMode != 'date_added' ||
        _sortDescending ||
        _displayMode != 'compact_grid' ||
        _columnCount != 0 ||
        _displayBadges.entries
            .any((e) => e.value != (_defaultBadges[e.key] ?? false));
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
              color: controlsModified
                  ? Theme.of(context).colorScheme.primary
                  : null,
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
        final visible = entries.where(_entryVisible).toList();
        if (_sortMode == 'random') {
          visible.shuffle(Random());
        } else {
          visible.sort(_compareEntries);
        }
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
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _columnCount == 0
                  ? (_displayMode == 'comfortable_grid' ? 2 : 3)
                  : _columnCount,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: switch (_displayMode) {
                'comfortable_grid' => 0.8,
                'cover_only_grid' => 0.72,
                _ => 0.68,
              },
            ),
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final item = visible[index];
              final coverOnly = _displayMode == 'cover_only_grid';
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.kind == 'manga'
                      ? () => context.push('/reader/${item.id}', extra: item.title)
                      : null,
                  onLongPress: () => _showEntryEditor(item),
                  child: coverOnly
                      ? Stack(children: [
                          Positioned.fill(child: _coverArt()),
                          _coverBadges(item),
                          _continueBadge(item),
                        ])
                      : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Stack(children: [
                          Positioned.fill(child: _coverArt()),
                          _coverBadges(item),
                          _continueBadge(item),
                        ]),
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
              onLongPress: () => _showEntryEditor(item),
              leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
              title: Text(item.title),
              subtitle: Text(_entrySubtitle(item)),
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
