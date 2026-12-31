import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/platform/legacy_extension_bridge.dart';
import '../models/runtime_models.dart';
import '../providers/extension_providers.dart';

/// Browses a real extension [Source] executed by the native Kotlin runtime.
///
/// Shows Popular / Latest / Search tabs backed by `getPopularManga`,
/// `getLatestUpdates` and `getSearchManga` (with the source's own filter
/// list), then manga details and chapter pages.
class SourceBrowserScreen extends StatelessWidget {
  const SourceBrowserScreen({required this.source, super.key});

  final RuntimeSource source;

  @override
  Widget build(BuildContext context) {
    final tabCount = source.supportsLatest ? 3 : 2;
    return DefaultTabController(
      length: tabCount,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(source.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                [
                  source.lang.toUpperCase(),
                  if (source.extensionLabel.isNotEmpty) source.extensionLabel,
                ].join(' • '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          bottom: TabBar(
            tabs: [
              const Tab(text: 'Popular'),
              if (source.supportsLatest) const Tab(text: 'Latest'),
              const Tab(text: 'Search'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _MangaListingTab(source: source, mode: _ListingMode.popular),
            if (source.supportsLatest)
              _MangaListingTab(source: source, mode: _ListingMode.latest),
            _SearchTab(source: source),
          ],
        ),
      ),
    );
  }
}

enum _ListingMode { popular, latest }

// ---------------------------------------------------------------------------
// Shared paged manga grid
// ---------------------------------------------------------------------------

class _MangaGrid extends StatefulWidget {
  const _MangaGrid({
    required this.mangas,
    required this.hasNextPage,
    required this.loading,
    required this.error,
    required this.onLoadMore,
    required this.onMangaTap,
    required this.onRetry,
  });

  final List<RuntimeManga> mangas;
  final bool hasNextPage;
  final bool loading;
  final String? error;
  final VoidCallback onLoadMore;
  final void Function(RuntimeManga) onMangaTap;
  final VoidCallback onRetry;

  @override
  State<_MangaGrid> createState() => _MangaGridState();
}

class _MangaGridState extends State<_MangaGrid> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels > position.maxScrollExtent - 600 &&
        widget.hasNextPage &&
        !widget.loading) {
      widget.onLoadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mangas = widget.mangas;
    final hasNextPage = widget.hasNextPage;
    final loading = widget.loading;
    final error = widget.error;
    if (error != null && mangas.isEmpty) {
      return _ErrorState(message: error, onRetry: widget.onRetry);
    }
    if (mangas.isEmpty && loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (mangas.isEmpty) {
      return const _EmptyState(
        icon: Icons.search_off_outlined,
        title: 'No manga found',
        message: 'This source returned an empty catalogue page.',
      );
    }
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 170,
        childAspectRatio: 0.58,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: mangas.length + (hasNextPage || loading ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= mangas.length) {
          return const Center(child: CircularProgressIndicator());
        }
        final manga = mangas[index];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => widget.onMangaTap(manga),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _MangaThumbnail(manga: manga)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Text(
                    manga.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MangaThumbnail extends StatelessWidget {
  const _MangaThumbnail({required this.manga});
  final RuntimeManga manga;

  @override
  Widget build(BuildContext context) {
    final url = manga.thumbnailUrl;
    if (url == null || url.isEmpty) return _thumbFallback(context);
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      errorWidget: (_, __, ___) => _thumbFallback(context),
      placeholder: (_, __) => _thumbFallback(context),
    );
  }

  Widget _thumbFallback(BuildContext context) => Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(
          child: Icon(
            Icons.menu_book_outlined,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Popular / Latest tabs
// ---------------------------------------------------------------------------

class _MangaListingTab extends ConsumerStatefulWidget {
  const _MangaListingTab({required this.source, required this.mode});
  final RuntimeSource source;
  final _ListingMode mode;

  @override
  ConsumerState<_MangaListingTab> createState() => _MangaListingTabState();
}

class _MangaListingTabState extends ConsumerState<_MangaListingTab> {
  final _bridge = LegacyExtensionBridge();
  final List<RuntimeManga> _mangas = [];
  int _page = 1;
  bool _hasNextPage = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _mangas.clear();
        _page = 1;
      }
    });
    try {
      final result = widget.mode == _ListingMode.popular
          ? await _bridge.popularManga(widget.source.id, _page)
          : await _bridge.latestManga(widget.source.id, _page);
      final page = MangaPage.fromResult(result);
      if (!mounted) return;
      setState(() {
        _mangas.addAll(page.mangas);
        _hasNextPage = page.hasNextPage;
        _loading = false;
      });
      if (page.hasNextPage && page.mangas.isNotEmpty) {
        _page++;
      } else {
        _hasNextPage = false;
      }
    } catch (e, st) {
      AppLogger.error('[SourceBrowser] ${widget.mode.name} failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _MangaGrid(
      mangas: _mangas,
      hasNextPage: _hasNextPage,
      loading: _loading,
      error: _error,
      onLoadMore: () => _load(),
      onRetry: () => _load(reset: true),
      onMangaTap: (manga) => _openDetails(context, manga),
    );
  }

  void _openDetails(BuildContext context, RuntimeManga manga) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MangaDetailsScreen(
          source: widget.source,
          mangaKey: manga.key,
          title: manga.title,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Search tab (query + source filters)
// ---------------------------------------------------------------------------

class _SearchTab extends ConsumerStatefulWidget {
  const _SearchTab({required this.source});
  final RuntimeSource source;

  @override
  ConsumerState<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<_SearchTab> {
  final _bridge = LegacyExtensionBridge();
  final _searchController = TextEditingController();
  final List<RuntimeManga> _mangas = [];
  SourceFilterList? _filterList;
  final Map<int, Object?> _selections = {};
  int _page = 1;
  bool _hasNextPage = false;
  bool _loading = false;
  bool _loadingFilters = false;
  String? _error;
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    _loadFilters();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFilters() async {
    if (_loadingFilters) return;
    setState(() => _loadingFilters = true);
    try {
      final result = await _bridge.sourceFilters(widget.source.id);
      if (!mounted) return;
      setState(() {
        _filterList = SourceFilterList.fromResult(result);
        _loadingFilters = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingFilters = false);
      // Filters are optional — log and continue without them.
      AppLogger.warning('[SourceBrowser] filter list failed: $e');
    }
  }

  List<Map<String, Object?>> _selectionPayload() {
    return [
      for (final entry in _selections.entries)
        {'ref': entry.key, 'value': _encodeSelection(entry.value)},
    ];
  }

  Object? _encodeSelection(Object? value) {
    if (value is Map) {
      return {
        'index': (value['index'] as num?)?.toInt() ?? 0,
        'ascending': value['ascending'] == true,
      };
    }
    return value;
  }

  Future<void> _search({bool reset = true}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _searched = true;
      if (reset) {
        _mangas.clear();
        _page = 1;
      }
    });
    try {
      final result = await _bridge.searchManga(
        widget.source.id,
        _page,
        _searchController.text.trim(),
        filterKey: _filterList?.key,
        selections: _selectionPayload(),
      );
      final page = MangaPage.fromResult(result);
      if (!mounted) return;
      setState(() {
        _mangas.addAll(page.mangas);
        _hasNextPage = page.hasNextPage;
        _loading = false;
      });
      if (page.hasNextPage && page.mangas.isNotEmpty) {
        _page++;
      } else {
        _hasNextPage = false;
      }
    } catch (e, st) {
      AppLogger.error('[SourceBrowser] search failed', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _openFilters() async {
    final list = _filterList;
    if (list == null) return;
    final result = await showModalBottomSheet<Map<int, Object?>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(
        filters: list.filters,
        initial: Map.of(_selections),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _selections
      ..clear()
      ..addAll(result));
    _search();
  }

  @override
  Widget build(BuildContext context) {
    final hasFilters = _filterList?.filters.any((f) => f.editable) ?? false;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search ${widget.source.name}',
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _search(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Filters',
                onPressed: hasFilters || _loadingFilters ? _openFilters : null,
                icon: _loadingFilters
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Badge(
                        isLabelVisible: _selections.isNotEmpty,
                        child: const Icon(Icons.tune),
                      ),
              ),
            ],
          ),
        ),
        Expanded(
          child: !_searched
              ? const _EmptyState(
                  icon: Icons.search,
                  title: 'Search this source',
                  message:
                      'Type a query and press search. Leave it empty to browse the source\'s full listing.',
                )
              : _MangaGrid(
                  mangas: _mangas,
                  hasNextPage: _hasNextPage,
                  loading: _loading,
                  error: _error,
                  onLoadMore: () => _search(reset: false),
                  onRetry: () => _search(),
                  onMangaTap: (manga) => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MangaDetailsScreen(
                        source: widget.source,
                        mangaKey: manga.key,
                        title: manga.title,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Filter sheet
// ---------------------------------------------------------------------------

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.filters, required this.initial});
  final List<SourceFilter> filters;
  final Map<int, Object?> initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Map<int, Object?> _values = Map.of(widget.initial);

  @override
  Widget build(BuildContext context) {
    final editable = widget.filters.where((f) => f.editable).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text('Filters',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, <int, Object?>{}),
                  child: const Text('Reset'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _values),
                  child: const Text('Apply'),
                ),
              ],
            ),
          ),
          Expanded(
            child: editable.isEmpty
                ? const Center(child: Text('This source has no filters.'))
                : ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      for (final filter in editable)
                        _filterTile(filter),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterTile(SourceFilter filter) {
    switch (filter.type) {
      case 'text':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextFormField(
            initialValue:
                (_values[filter.ref] ?? filter.state ?? '').toString(),
            decoration: InputDecoration(
              labelText: filter.name,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) =>
                _values[filter.ref] = v.isEmpty ? null : v,
          ),
        );
      case 'checkbox':
        final current = _values[filter.ref] as bool? ??
            (filter.state as bool? ?? false);
        return CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(filter.name),
          value: current,
          onChanged: (v) =>
              setState(() => _values[filter.ref] = v ?? false),
        );
      case 'tristate':
        final current = (_values[filter.ref] as num?)?.toInt() ??
            (filter.state as num?)?.toInt() ??
            0;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(filter.name)),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Any')),
                ButtonSegment(value: 1, label: Text('Include')),
                ButtonSegment(value: 2, label: Text('Exclude')),
              ],
              selected: {current},
              onSelectionChanged: (s) =>
                  setState(() => _values[filter.ref] = s.first),
            ),
          ]),
        );
      case 'select':
        final current = (_values[filter.ref] as num?)?.toInt() ??
            (filter.state as num?)?.toInt() ??
            0;
        final clamped = current.clamp(0, filter.values.length - 1).toInt();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DropdownButtonFormField<int>(
            initialValue: clamped,
            decoration: InputDecoration(
              labelText: filter.name,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            items: [
              for (var i = 0; i < filter.values.length; i++)
                DropdownMenuItem(value: i, child: Text(filter.values[i])),
            ],
            onChanged: (v) =>
                setState(() => _values[filter.ref] = v ?? clamped),
          ),
        );
      case 'sort':
        final state = (_values[filter.ref] as Map?) ??
            (filter.state is Map
                ? Map<String, Object?>.from(filter.state! as Map)
                : null);
        var index = (state?['index'] as num?)?.toInt() ?? 0;
        var ascending = state?['ascending'] as bool? ?? true;
        index = index.clamp(0, filter.values.length - 1).toInt();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(filter.name),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: index,
                    isDense: true,
                    items: [
                      for (var i = 0; i < filter.values.length; i++)
                        DropdownMenuItem(
                            value: i, child: Text(filter.values[i])),
                    ],
                    onChanged: (v) => setState(() {
                      index = v ?? index;
                      _values[filter.ref] = {'index': index, 'ascending': ascending};
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: ascending ? 'Ascending' : 'Descending',
                  icon: Icon(
                    ascending
                        ? Icons.arrow_upward
                        : Icons.arrow_downward,
                  ),
                  onPressed: () => setState(() {
                    ascending = !ascending;
                    _values[filter.ref] = {'index': index, 'ascending': ascending};
                  }),
                ),
              ]),
            ],
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

// ---------------------------------------------------------------------------
// Manga details + chapters
// ---------------------------------------------------------------------------

class MangaDetailsScreen extends ConsumerStatefulWidget {
  const MangaDetailsScreen({
    required this.source,
    required this.mangaKey,
    required this.title,
    super.key,
  });

  final RuntimeSource source;
  final String mangaKey;
  final String title;

  @override
  ConsumerState<MangaDetailsScreen> createState() => _MangaDetailsScreenState();
}

class _MangaDetailsScreenState extends ConsumerState<MangaDetailsScreen> {
  late Future<Map<String, Object?>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, Object?>> _load() => ref
      .read(extensionBridgeProvider)
      .mangaDetails(widget.source.id, widget.mangaKey);

  void _retry() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<Map<String, Object?>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _ErrorState(
              message: '${snapshot.error}',
              onRetry: _retry,
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          final chapters = _parseChapters(data['chapters']);
          final description = data['description']?.toString() ?? '';
          final genre = data['genre']?.toString() ?? '';
          final artist = data['artist']?.toString() ?? '';
          final author = data['author']?.toString() ?? '';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailsThumb(data: data),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data['title']?.toString() ?? widget.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (artist.isNotEmpty)
                          Text('Artist: $artist',
                              style: Theme.of(context).textTheme.bodySmall),
                        if (author.isNotEmpty)
                          Text('Author: $author',
                              style: Theme.of(context).textTheme.bodySmall),
                        Text(
                          'Status: ${_statusLabel((data['status'] as num?)?.toInt() ?? 0)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (genre.isNotEmpty)
                          Text('Genre: $genre',
                              style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(description, style: Theme.of(context).textTheme.bodyMedium),
              ],
              const SizedBox(height: 20),
              Text(
                'Chapters (${chapters.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (chapters.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No chapters found for this manga.'),
                )
              else
                for (final chapter in chapters)
                  Card(
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.bookmark_border),
                      title: Text(
                        chapter.name.isEmpty ? 'Chapter' : chapter.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: chapter.scanlator == null
                          ? null
                          : Text(chapter.scanlator!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SourceReaderScreen(
                            source: widget.source,
                            chapterKey: chapter.key,
                            mangaTitle:
                                data['title']?.toString() ?? widget.title,
                            chapterName: chapter.name.isEmpty
                                ? 'Chapter'
                                : chapter.name,
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  List<RuntimeChapter> _parseChapters(Object? raw) {
    final chapters = raw is List
        ? raw
            .whereType<Map>()
            .map((c) => RuntimeChapter.fromMap(Map<String, Object?>.from(c)))
            .toList()
        : <RuntimeChapter>[];
    // Newest first: by chapter number, then upload date.
    chapters.sort((a, b) {
      final byNumber = b.chapterNumber.compareTo(a.chapterNumber);
      if (byNumber != 0 && a.chapterNumber >= 0 && b.chapterNumber >= 0) {
        return byNumber;
      }
      return b.dateUpload.compareTo(a.dateUpload);
    });
    return chapters;
  }

  String _statusLabel(int status) => switch (status) {
        1 => 'Ongoing',
        2 => 'Completed',
        3 => 'Licensed',
        4 => 'Publishing finished',
        5 => 'Paused',
        6 => 'Cancelled',
        _ => 'Unknown',
      };
}

class _DetailsThumb extends StatelessWidget {
  const _DetailsThumb({required this.data});
  final Map<String, Object?> data;

  @override
  Widget build(BuildContext context) {
    final url = data['thumbnailUrl']?.toString();
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 110,
        height: 150,
        child: url == null || url.isEmpty
            ? Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.menu_book_outlined, size: 40),
              )
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.menu_book_outlined, size: 40),
                ),
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chapter reader — pages downloaded through the extension's HTTP stack
// ---------------------------------------------------------------------------

class SourceReaderScreen extends ConsumerStatefulWidget {
  const SourceReaderScreen({
    required this.source,
    required this.chapterKey,
    required this.mangaTitle,
    required this.chapterName,
    super.key,
  });

  final RuntimeSource source;
  final String chapterKey;
  final String mangaTitle;
  final String chapterName;

  @override
  ConsumerState<SourceReaderScreen> createState() => _SourceReaderScreenState();
}

class _SourceReaderScreenState extends ConsumerState<SourceReaderScreen> {
  final _bridge = LegacyExtensionBridge();
  final PageController _controller = PageController();
  final Map<String, Future<Uint8List?>> _imageCache = {};
  List<RuntimePage> _pages = const [];
  int _page = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPages();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadPages() async {
    try {
      final result = await _bridge.pageList(widget.source.id, widget.chapterKey);
      final rows = result['pages'];
      final pages = rows is List
          ? rows
              .whereType<Map>()
              .map((p) => RuntimePage.fromMap(Map<String, Object?>.from(p)))
              .toList()
          : <RuntimePage>[];
      pages.sort((a, b) => a.index.compareTo(b.index));
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<Uint8List?> _pageBytes(RuntimePage page) {
    return _imageCache.putIfAbsent(
      page.key,
      () async {
        try {
          final result = await _bridge.pageImage(widget.source.id, page.key);
          final bytes = result['bytes'];
          if (bytes is Uint8List) return bytes;
          if (bytes is List<int>) return Uint8List.fromList(bytes);
          return null;
        } catch (e) {
          AppLogger.warning('[SourceReader] page ${page.index} failed: $e');
          return null;
        }
      },
    );
  }

  void _goTo(int index) {
    if (index < 0 || index >= _pages.length) return;
    _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.mangaTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15)),
            Text(
              '${widget.chapterName}  •  Page ${_page + 1}/${_pages.length}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70)),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _error = null;
                            });
                            _loadPages();
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _pages.isEmpty
                  ? const Center(
                      child: Text('No pages in this chapter.',
                          style: TextStyle(color: Colors.white70)),
                    )
                  : PageView.builder(
                      controller: _controller,
                      itemCount: _pages.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, index) =>
                          _ReaderPage(page: _pages[index], loader: _pageBytes),
                    ),
      bottomNavigationBar: _pages.isEmpty
          ? null
          : Material(
              color: Colors.black87,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: Colors.white),
                        onPressed: _page == 0 ? null : () => _goTo(_page - 1),
                      ),
                      Expanded(
                        child: Slider(
                          value: _page.toDouble(),
                          min: 0,
                          max: (_pages.length - 1).clamp(0, 100000).toDouble(),
                          onChanged: _pages.length <= 1
                              ? null
                              : (v) => _goTo(v.round()),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: Colors.white),
                        onPressed: _page >= _pages.length - 1
                            ? null
                            : () => _goTo(_page + 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _ReaderPage extends StatelessWidget {
  const _ReaderPage({required this.page, required this.loader});
  final RuntimePage page;
  final Future<Uint8List?> Function(RuntimePage) loader;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: loader(page),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null) {
          return InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: Image.memory(
                snapshot.data!,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const _PageError(),
              ),
            ),
          );
        }
        if (snapshot.hasError || (snapshot.hasData && snapshot.data == null)) {
          return const _PageError();
        }
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      },
    );
  }
}

class _PageError extends StatelessWidget {
  const _PageError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Colors.white70, size: 48),
          SizedBox(height: 10),
          Text('Unable to load page',
              style: TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}
