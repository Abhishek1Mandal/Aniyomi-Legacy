import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Reader presentation layer. Chapter page URLs are supplied by a source adapter;
/// this module deliberately does not fabricate manga pages when no source is connected.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    required this.title,
    this.chapterTitle = 'Chapter 1',
    this.pageUrls = const [],
    super.key,
  });

  final String title;
  final String chapterTitle;
  final List<String> pageUrls;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final PageController _pageController = PageController();
  int _page = 0;
  bool _controlsVisible = true;
  bool _vertical = true;
  bool _rightToLeft = false;
  bool _fitWidth = true;
  double _brightness = 1;
  List<String> _localPagePaths = const [];

  Future<void> _pickLocalPages() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: false,
    );
    if (result == null || !mounted) return;
    final paths = result.files.map((file) => file.path).whereType<String>().toList();
    if (paths.isEmpty) return;
    setState(() {
      _localPagePaths = paths;
      _page = 0;
      _controlsVisible = true;
    });
    if (_pageController.hasClients) _pageController.jumpToPage(0);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    final pageCount = _localPagePaths.isNotEmpty
        ? _localPagePaths.length
        : widget.pageUrls.length;
    if (pageCount == 0) return;
    final target = index.clamp(0, pageCount - 1).toInt();
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _showReaderSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reader settings', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vertical reading'),
                  subtitle: const Text('Scroll continuously through pages'),
                  value: _vertical,
                  onChanged: (value) {
                    setState(() => _vertical = value);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Read right to left'),
                  value: _rightToLeft,
                  onChanged: (value) {
                    setState(() => _rightToLeft = value);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fit page to width'),
                  value: _fitWidth,
                  onChanged: (value) {
                    setState(() => _fitWidth = value);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 8),
                Text('Screen brightness', style: Theme.of(context).textTheme.titleSmall),
                Row(children: [
                  const Icon(Icons.brightness_low),
                  Expanded(
                    child: Slider(
                      value: _brightness,
                      min: 0.35,
                      max: 1,
                      onChanged: (value) {
                        setState(() => _brightness = value);
                        setSheetState(() {});
                      },
                    ),
                  ),
                  const Icon(Icons.brightness_high),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLocal = _localPagePaths.isNotEmpty;
    final pages = isLocal ? _localPagePaths : widget.pageUrls;
    final isEmpty = pages.isEmpty;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => setState(() => _controlsVisible = !_controlsVisible),
              child: isEmpty
                  ? _ReaderEmptyState(title: widget.title, onPickPages: _pickLocalPages)
                  : PageView.builder(
                      controller: _pageController,
                      scrollDirection: _vertical ? Axis.vertical : Axis.horizontal,
                      reverse: !_vertical && _rightToLeft,
                      itemCount: pages.length,
                      onPageChanged: (value) => setState(() => _page = value),
                      itemBuilder: (context, index) => Center(
                        child: isLocal
                            ? Image.file(
                                File(pages[index]),
                                fit: _fitWidth ? BoxFit.fitWidth : BoxFit.contain,
                                width: _fitWidth ? double.infinity : null,
                                errorBuilder: (_, __, ___) => const _PageLoadError(),
                              )
                            : Image.network(
                                pages[index],
                                fit: _fitWidth ? BoxFit.fitWidth : BoxFit.contain,
                                width: _fitWidth ? double.infinity : null,
                                errorBuilder: (_, __, ___) => const _PageLoadError(),
                                loadingBuilder: (context, child, progress) =>
                                    progress == null
                                        ? child
                                        : const Center(
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                            ),
                                          ),
                              ),
                      ),
                    ),
            ),
          ),
          if (_brightness < 1)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 1 - _brightness),
                ),
              ),
            ),
          if (_controlsVisible) ...[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.78),
                  child: SizedBox(
                    height: 58,
                    child: Row(children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                        color: Colors.white,
                        icon: const Icon(Icons.arrow_back),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600)),
                            Text(widget.chapterTitle,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Open local chapter pages',
                        onPressed: _pickLocalPages,
                        color: Colors.white,
                        icon: const Icon(Icons.folder_open_outlined),
                      ),
                      IconButton(
                        tooltip: 'Reader settings',
                        onPressed: _showReaderSettings,
                        color: Colors.white,
                        icon: const Icon(Icons.tune),
                      ),
                      PopupMenuButton<String>(
                        iconColor: Colors.white,
                        onSelected: (value) {
                          if (value == 'settings') _showReaderSettings();
                          if (value == 'toggle') {
                            setState(() => _controlsVisible = false);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'settings', child: Text('Reader settings')),
                          PopupMenuItem(
                              value: 'toggle', child: Text('Hide controls')),
                        ],
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            if (!isEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.82),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: Row(children: [
                        IconButton(
                          tooltip: 'Previous page',
                          color: Colors.white,
                          onPressed: _page == 0 ? null : () => _goToPage(_page - 1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Column(children: [
                            Slider(
                              value: _page.toDouble(),
                              min: 0,
                              max: (pages.length - 1).clamp(0, 100000).toDouble(),
                              onChanged: pages.length <= 1
                                  ? null
                                  : (value) => _goToPage(value.round()),
                            ),
                            Text(
                              'Page ${_page + 1} of ${pages.length}',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12),
                            ),
                          ]),
                        ),
                        IconButton(
                          tooltip: 'Next page',
                          color: Colors.white,
                          onPressed: _page >= pages.length - 1
                              ? null
                              : () => _goToPage(_page + 1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ReaderEmptyState extends StatelessWidget {
  const _ReaderEmptyState({
    required this.title,
    required this.onPickPages,
  });
  final String title;
  final VoidCallback onPickPages;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.menu_book_outlined,
                  color: Colors.white70, size: 64),
              const SizedBox(height: 18),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              const Text(
                'No chapter pages are connected yet. You can open image pages stored on this device, or connect a manga source when source integration is added.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, height: 1.45),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onPickPages,
                icon: const Icon(Icons.folder_open),
                label: const Text('Open local chapter pages'),
              ),
            ],
          ),
        ),
      );
}

class _PageLoadError extends StatelessWidget {
  const _PageLoadError();

  @override
  Widget build(BuildContext context) => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, color: Colors.white70, size: 48),
            SizedBox(height: 10),
            Text('Unable to load page', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
}
