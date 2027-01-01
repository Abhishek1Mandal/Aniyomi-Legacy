import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/platform/legacy_extension_bridge.dart';
import '../models/runtime_models.dart';
import '../providers/extension_providers.dart';

/// Browses a real anime [RuntimeSource] executed by the native Aniyomi
/// `animesource` runtime (extensions-lib 14/16/17).
///
/// Popular / Latest / Search tabs are backed by `getPopularAnime`,
/// `getLatestUpdates` and `getSearchAnime` (with the source's own
/// `AnimeFilterList`), then anime details, episodes, hosters and video
/// playback.
class AnimeSourceBrowserScreen extends StatelessWidget {
  const AnimeSourceBrowserScreen({required this.source, super.key});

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
            _AnimeListingTab(source: source, mode: _ListingMode.popular),
            if (source.supportsLatest)
              _AnimeListingTab(source: source, mode: _ListingMode.latest),
            _AnimeSearchTab(source: source),
          ],
        ),
      ),
    );
  }
}

enum _ListingMode { popular, latest }

// ---------------------------------------------------------------------------
// Shared paged anime grid
// ---------------------------------------------------------------------------

class _AnimeGrid extends StatefulWidget {
  const _AnimeGrid({
    required this.animes,
    required this.hasNextPage,
    required this.loading,
    required this.error,
    required this.onLoadMore,
    required this.onAnimeTap,
    required this.onRetry,
    required this.sourceId,
  });

  final List<RuntimeAnime> animes;
  final bool hasNextPage;
  final bool loading;
  final String? error;
  final VoidCallback onLoadMore;
  final void Function(RuntimeAnime) onAnimeTap;
  final VoidCallback onRetry;
  final int sourceId;

  @override
  State<_AnimeGrid> createState() => _AnimeGridState();
}

class _AnimeGridState extends State<_AnimeGrid> {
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
    final animes = widget.animes;
    final hasNextPage = widget.hasNextPage;
    final loading = widget.loading;
    final error = widget.error;
    if (error != null && animes.isEmpty) {
      return _AnimeErrorState(message: error, onRetry: widget.onRetry);
    }
    if (animes.isEmpty && loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (animes.isEmpty) {
      return const _AnimeEmptyState(
        icon: Icons.search_off_outlined,
        title: 'No anime found',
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
      itemCount: animes.length + (hasNextPage || loading ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= animes.length) {
          return const Center(child: CircularProgressIndicator());
        }
        final anime = animes[index];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => widget.onAnimeTap(anime),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _AnimeThumbnail(
                    anime: anime,
                    sourceId: widget.sourceId,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Text(
                    anime.title,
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

/// Anime thumbnails frequently require source headers/cookies, so prefer
/// the native `animeThumbnail` op (extension's own OkHttp stack) and fall
/// back to a plain [CachedNetworkImage] request.
class _AnimeThumbnail extends StatefulWidget {
  const _AnimeThumbnail({required this.anime, required this.sourceId});
  final RuntimeAnime anime;
  final int sourceId;

  @override
  State<_AnimeThumbnail> createState() => _AnimeThumbnailState();
}

class _AnimeThumbnailState extends State<_AnimeThumbnail> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.anime.key.isEmpty) {
      setState(() => _failed = true);
      return;
    }
    try {
      final result = await LegacyExtensionBridge()
          .animeThumbnail(widget.sourceId, widget.anime.key);
      final bytes = result['bytes'];
      if (!mounted) return;
      setState(() {
        if (bytes is Uint8List) {
          _bytes = bytes;
        } else if (bytes is List<int>) {
          _bytes = Uint8List.fromList(bytes);
        } else {
          _failed = true;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _thumbFallback(context));
    }
    if (!_failed) return _thumbFallback(context);
    final url = widget.anime.thumbnailUrl;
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
            Icons.movie_outlined,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
}

class _AnimeErrorState extends StatelessWidget {
  const _AnimeErrorState({required this.message, required this.onRetry});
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

class _AnimeEmptyState extends StatelessWidget {
  const _AnimeEmptyState({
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

class _AnimeListingTab extends ConsumerStatefulWidget {
  const _AnimeListingTab({required this.source, required this.mode});
  final RuntimeSource source;
  final _ListingMode mode;

  @override
  ConsumerState<_AnimeListingTab> createState() => _AnimeListingTabState();
}

class _AnimeListingTabState extends ConsumerState<_AnimeListingTab> {
  final _bridge = LegacyExtensionBridge();
  final List<RuntimeAnime> _animes = [];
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
        _animes.clear();
        _page = 1;
      }
    });
    try {
      final result = widget.mode == _ListingMode.popular
          ? await _bridge.popularAnime(widget.source.id, _page)
          : await _bridge.latestAnime(widget.source.id, _page);
      final page = AnimePage.fromResult(result);
      if (!mounted) return;
      setState(() {
        _animes.addAll(page.animes);
        _hasNextPage = page.hasNextPage;
        _loading = false;
      });
      if (page.hasNextPage && page.animes.isNotEmpty) {
        _page++;
      } else {
        _hasNextPage = false;
      }
    } catch (e, st) {
      AppLogger.error('[AnimeBrowser] ${widget.mode.name} failed',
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
    return _AnimeGrid(
      sourceId: widget.source.id,
      animes: _animes,
      hasNextPage: _hasNextPage,
      loading: _loading,
      error: _error,
      onLoadMore: () => _load(),
      onRetry: () => _load(reset: true),
      onAnimeTap: (anime) => _openDetails(context, anime),
    );
  }

  void _openDetails(BuildContext context, RuntimeAnime anime) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailsScreen(
          source: widget.source,
          animeKey: anime.key,
          title: anime.title,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Search tab (query + anime filters)
// ---------------------------------------------------------------------------

class _AnimeSearchTab extends ConsumerStatefulWidget {
  const _AnimeSearchTab({required this.source});
  final RuntimeSource source;

  @override
  ConsumerState<_AnimeSearchTab> createState() => _AnimeSearchTabState();
}

class _AnimeSearchTabState extends ConsumerState<_AnimeSearchTab> {
  final _bridge = LegacyExtensionBridge();
  final _searchController = TextEditingController();
  final List<RuntimeAnime> _animes = [];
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
      final result = await _bridge.animeSourceFilters(widget.source.id);
      if (!mounted) return;
      setState(() {
        _filterList = SourceFilterList.fromResult(result);
        _loadingFilters = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingFilters = false);
      AppLogger.warning('[AnimeBrowser] filter list failed: $e');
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
        _animes.clear();
        _page = 1;
      }
    });
    try {
      final result = await _bridge.searchAnime(
        widget.source.id,
        _page,
        _searchController.text.trim(),
        filterKey: _filterList?.key,
        selections: _selectionPayload(),
      );
      final page = AnimePage.fromResult(result);
      if (!mounted) return;
      setState(() {
        _animes.addAll(page.animes);
        _hasNextPage = page.hasNextPage;
        _loading = false;
      });
      if (page.hasNextPage && page.animes.isNotEmpty) {
        _page++;
      } else {
        _hasNextPage = false;
      }
    } catch (e, st) {
      AppLogger.error('[AnimeBrowser] search failed', error: e, stackTrace: st);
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
      builder: (_) => _AnimeFilterSheet(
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
              ? const _AnimeEmptyState(
                  icon: Icons.search,
                  title: 'Search this source',
                  message:
                      'Type a query and press search. Leave it empty to browse the source\'s full listing.',
                )
              : _AnimeGrid(
                  sourceId: widget.source.id,
                  animes: _animes,
                  hasNextPage: _hasNextPage,
                  loading: _loading,
                  error: _error,
                  onLoadMore: () => _search(reset: false),
                  onRetry: () => _search(),
                  onAnimeTap: (anime) => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AnimeDetailsScreen(
                        source: widget.source,
                        animeKey: anime.key,
                        title: anime.title,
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

class _AnimeFilterSheet extends StatefulWidget {
  const _AnimeFilterSheet({required this.filters, required this.initial});
  final List<SourceFilter> filters;
  final Map<int, Object?> initial;

  @override
  State<_AnimeFilterSheet> createState() => _AnimeFilterSheetState();
}

class _AnimeFilterSheetState extends State<_AnimeFilterSheet> {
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
                      for (final filter in editable) _filterTile(filter),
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
        final clamped =
            current.clamp(0, filter.values.length - 1).toInt();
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
                      _values[filter.ref] =
                          {'index': index, 'ascending': ascending};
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
                    _values[filter.ref] =
                        {'index': index, 'ascending': ascending};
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
// Anime details + episodes
// ---------------------------------------------------------------------------

class AnimeDetailsScreen extends ConsumerStatefulWidget {
  const AnimeDetailsScreen({
    required this.source,
    required this.animeKey,
    required this.title,
    super.key,
  });

  final RuntimeSource source;
  final String animeKey;
  final String title;

  @override
  ConsumerState<AnimeDetailsScreen> createState() =>
      _AnimeDetailsScreenState();
}

class _AnimeDetailsScreenState extends ConsumerState<AnimeDetailsScreen> {
  late Future<Map<String, Object?>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, Object?>> _load() => ref
      .read(extensionBridgeProvider)
      .animeDetails(widget.source.id, widget.animeKey);

  void _retry() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:
            Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: FutureBuilder<Map<String, Object?>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _AnimeErrorState(
              message: '${snapshot.error}',
              onRetry: _retry,
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          final anime = RuntimeAnime.fromMap(data);
          final episodes = _parseEpisodes(data['episodes']);
          final description = data['description']?.toString() ?? '';
          final genre = data['genre']?.toString() ?? '';
          final artist = data['artist']?.toString() ?? '';
          final author = data['author']?.toString() ?? '';
          final season = (data['seasonNumber'] as num?)?.toDouble();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AnimeDetailsThumb(
                    source: widget.source,
                    animeKey: widget.animeKey,
                  ),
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
                        if (season != null && season >= 0)
                          Text('Season: ${season.toStringAsFixed(0)}',
                              style: Theme.of(context).textTheme.bodySmall),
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
                Text(description,
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
              const SizedBox(height: 20),
              Text(
                'Episodes (${episodes.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (episodes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No episodes found for this anime.'),
                )
              else
                for (final episode in episodes)
                  Card(
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        episode.fillermark
                            ? Icons.skip_next_outlined
                            : Icons.play_circle_outline,
                      ),
                      title: Text(
                        episode.name.isEmpty
                            ? 'Episode ${episode.episodeNumber.toStringAsFixed(0)}'
                            : episode.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: episode.scanlator == null
                          ? null
                          : Text(episode.scanlator!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AnimeEpisodeScreen(
                            source: widget.source,
                            episodeKey: episode.key,
                            episodeName: episode.name.isEmpty
                                ? 'Episode'
                                : episode.name,
                            animeTitle: anime.title,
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

  List<RuntimeEpisode> _parseEpisodes(Object? raw) {
    final episodes = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => RuntimeEpisode.fromMap(Map<String, Object?>.from(e)))
            .toList()
        : <RuntimeEpisode>[];
    episodes.sort((a, b) {
      final byNumber = b.episodeNumber.compareTo(a.episodeNumber);
      if (byNumber != 0 &&
          a.episodeNumber >= 0 &&
          b.episodeNumber >= 0) {
        return byNumber;
      }
      return b.dateUpload.compareTo(a.dateUpload);
    });
    return episodes;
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

class _AnimeDetailsThumb extends ConsumerWidget {
  const _AnimeDetailsThumb({
    required this.source,
    required this.animeKey,
  });
  final RuntimeSource source;
  final String animeKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<Map<String, Object?>>(
      future: ref
          .read(extensionBridgeProvider)
          .animeThumbnail(source.id, animeKey),
      builder: (context, snapshot) {
        final bytes = snapshot.data?['bytes'];
        final hasBytes = bytes is Uint8List || bytes is List<int>;
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 110,
            height: 150,
            child: hasBytes
                ? Image.memory(
                    bytes is Uint8List
                        ? bytes
                        : Uint8List.fromList(bytes as List<int>),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _fallback(context),
                  )
                : _fallback(context),
          ),
        );
      },
    );
  }

  Widget _fallback(BuildContext context) => Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.movie_outlined, size: 40),
      );
}

// ---------------------------------------------------------------------------
// Episode -> hoster -> video playback
// ---------------------------------------------------------------------------

class AnimeEpisodeScreen extends ConsumerStatefulWidget {
  const AnimeEpisodeScreen({
    required this.source,
    required this.episodeKey,
    required this.episodeName,
    required this.animeTitle,
    super.key,
  });

  final RuntimeSource source;
  final String episodeKey;
  final String episodeName;
  final String animeTitle;

  @override
  ConsumerState<AnimeEpisodeScreen> createState() =>
      _AnimeEpisodeScreenState();
}

class _AnimeEpisodeScreenState extends ConsumerState<AnimeEpisodeScreen> {
  final _bridge = LegacyExtensionBridge();
  List<RuntimeHoster> _hosters = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// The native runtime normalizes both flows: lib 16+ sources return real
  /// hosters, while lib 14 sources get their `getVideoList(episode)`
  /// result wrapped in a synthetic hoster.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result =
          await _bridge.animeHosterList(widget.source.id, widget.episodeKey);
      final rows = result['hosters'];
      if (!mounted) return;
      setState(() {
        _hosters = rows is List
            ? rows
                .whereType<Map>()
                .map((h) =>
                    RuntimeHoster.fromMap(Map<String, Object?>.from(h)))
                .toList()
            : const [];
        _loading = false;
      });
    } catch (e, st) {
      AppLogger.error('[AnimeBrowser] hoster list failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  void _openPlayer(List<RuntimeVideo> videos) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeVideoScreen(
          videos: videos,
          title: '${widget.animeTitle} • ${widget.episodeName}',
        ),
      ),
    );
  }

  Future<void> _openHoster(RuntimeHoster hoster) async {
    setState(() => _loading = true);
    try {
      final result = await _bridge.animeVideoList(
          widget.source.id, hoster.key);
      final rows = result['videos'];
      final videos = rows is List
          ? rows
              .whereType<Map>()
              .map((v) =>
                  RuntimeVideo.fromMap(Map<String, Object?>.from(v)))
              .toList()
          : <RuntimeVideo>[];
      if (!mounted) return;
      if (videos.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'This hoster returned no playable videos.';
        });
        return;
      }
      _openPlayer(videos);
    } catch (e, st) {
      AppLogger.error('[AnimeBrowser] video list failed',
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.episodeName,
            maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _AnimeErrorState(message: _error!, onRetry: _load)
              : _hosters.isEmpty
                  ? const _AnimeEmptyState(
                      icon: Icons.link_off_outlined,
                      title: 'No hosters',
                      message: 'This episode has no video hosters.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _hosters.length,
                      itemBuilder: (context, index) {
                        final hoster = _hosters[index];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.dns_outlined),
                            title: Text(hoster.hosterName),
                            subtitle: hoster.hosterUrl.isEmpty
                                ? null
                                : Text(
                                    hoster.hosterUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            trailing: const Icon(Icons.play_arrow),
                            onTap: () => _openHoster(hoster),
                          ),
                        );
                      },
                    ),
    );
  }
}

// ---------------------------------------------------------------------------
// Video player (video_player / ExoPlayer)
// ---------------------------------------------------------------------------

class AnimeVideoScreen extends StatefulWidget {
  const AnimeVideoScreen({
    required this.videos,
    required this.title,
    super.key,
  });

  final List<RuntimeVideo> videos;
  final String title;

  @override
  State<AnimeVideoScreen> createState() => _AnimeVideoScreenState();
}

class _AnimeVideoScreenState extends State<AnimeVideoScreen> {
  VideoPlayerController? _controller;
  int _index = 0;
  bool _loading = true;
  String? _error;

  List<RuntimeVideo> get _sorted => [...widget.videos]
    ..sort((a, b) {
      // Preferred first, then higher resolution.
      if (a.preferred != b.preferred) return a.preferred ? -1 : 1;
      return (b.resolution ?? 0).compareTo(a.resolution ?? 0);
    });

  @override
  void initState() {
    super.initState();
    _play(0);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _play(int index) async {
    final videos = _sorted;
    if (index < 0 || index >= videos.length) return;
    final video = videos[index];
    if (video.url.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'This video has no playable URL.';
      });
      return;
    }
    await _controller?.dispose();
    _controller = null;
    setState(() {
      _index = index;
      _loading = true;
      _error = null;
    });
    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(video.url),
        httpHeaders: video.headers
            .map((k, v) => MapEntry(k, '$v')),
      );
      await controller.initialize();
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _loading = false;
      });
    } catch (e) {
      AppLogger.error('[AnimeBrowser] playback failed', error: e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final videos = _sorted;
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (videos.length > 1)
            PopupMenuButton<int>(
              icon: const Icon(Icons.equalizer, color: Colors.white),
              onSelected: _play,
              itemBuilder: (context) => [
                for (var i = 0; i < videos.length; i++)
                  PopupMenuItem(
                    value: i,
                    child: Text(
                      _videoLabel(videos[i]),
                      style: TextStyle(
                        fontWeight:
                            i == _index ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator()
                    : _error != null
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: Colors.white70)),
                                const SizedBox(height: 12),
                                FilledButton.tonal(
                                  onPressed: () => _play(_index),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        : controller == null
                            ? const SizedBox.shrink()
                            : AspectRatio(
                                aspectRatio: controller.value.aspectRatio,
                                child: VideoPlayer(controller),
                              ),
              ),
            ),
            if (controller != null && controller.value.isInitialized)
              VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(playedColor: Colors.red),
              ),
            if (controller != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                      color: Colors.white,
                    ),
                    onPressed: () => setState(() {
                      controller.value.isPlaying
                          ? controller.pause()
                          : controller.play();
                    }),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _videoLabel(RuntimeVideo video) {
    final parts = <String>[
      if (video.resolution != null) '${video.resolution}p',
      if (video.title.isNotEmpty) video.title,
      if (video.preferred) 'preferred',
    ];
    return parts.isEmpty ? 'Video' : parts.join(' • ');
  }
}
