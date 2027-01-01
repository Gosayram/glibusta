import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/logging/app_logger.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import 'go_to_page_dialog.dart';

/// Returns whether [link] can be resolved within the opened document.
///
/// PDF URI actions are deliberately not forwarded to a platform launcher: a
/// local book must not be able to trigger a browser, intent, or other external
/// application. Only bounded in-document destinations are actionable.
@visibleForTesting
bool isSafePdfLink(PdfLink link, int pageCount) {
  final destination = link.dest;
  return link.url == null &&
      destination != null &&
      destination.pageNumber >= 1 &&
      destination.pageNumber <= pageCount;
}

/// Whether the PDF backend can extract any text from the opened document.
///
/// Image-only scans still render normally, but must not imply that search or
/// assistive-text features are available. Whitespace-only extraction is also
/// treated as unavailable because it cannot be searched or announced usefully.
@visibleForTesting
enum PdfTextAvailability {
  available,
  unavailable;

  static PdfTextAvailability fromPageTexts(Iterable<String> pageTexts) {
    return pageTexts.any((text) => text.trim().isNotEmpty)
        ? PdfTextAvailability.available
        : PdfTextAvailability.unavailable;
  }
}

/// The small opening sample keeps scan detection from extracting every page of
/// a large PDF before the reader becomes interactive.
@visibleForTesting
const pdfTextAvailabilitySamplePageLimit = 10;

/// Checks only the opening pages supplied by [pageTextLoaders].
///
/// Keeping this separate from the PDF backend makes the bounded-work contract
/// directly regression-testable without a large PDF fixture.
@visibleForTesting
Future<PdfTextAvailability> detectPdfTextAvailability(
  Iterable<Future<String> Function()> pageTextLoaders,
) async {
  for (final loadText in pageTextLoaders.take(pdfTextAvailabilitySamplePageLimit)) {
    try {
      if ((await loadText()).trim().isNotEmpty) {
        return PdfTextAvailability.available;
      }
    } on Object {
      // Skip malformed page, continue checking others
    }
  }
  return PdfTextAvailability.unavailable;
}

/// Whether `pdfrx` should expose text-selection actions for [availability].
///
/// An image-only PDF has no useful selectable text. Keeping the interaction
/// disabled matches the unavailable-search state and the accessibility notice.
@visibleForTesting
bool isPdfTextSelectionEnabled(PdfTextAvailability? availability) {
  return availability != PdfTextAvailability.unavailable;
}

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    required this.filePath,
    this.initialPage = 1,
    this.onPageShown,
    @visibleForTesting this.testViewer,
    @visibleForTesting this.testTextAvailabilityLoader,
    super.key,
  });

  final String filePath;
  final int initialPage;
  final void Function(int page, int pageCount)? onPageShown;

  /// Replaces the native PDFium-backed viewer in widget tests.
  ///
  /// Production callers leave this null and use [PdfViewer.file].
  final Widget? testViewer;

  /// Reports text availability without opening a native PDF document in tests.
  final Future<PdfTextAvailability> Function()? testTextAvailabilityLoader;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  late final PdfViewerController _controller;
  PdfTextSearcher? _searcher;
  final _searchController = TextEditingController();
  bool _showSearch = false;
  bool _noticeClosed = false;
  int? _currentPage;
  int? _totalPages;
  PdfTextAvailability? _textAvailability;

  @override
  void initState() {
    super.initState();
    _controller = PdfViewerController();
    final textAvailabilityLoader = widget.testTextAvailabilityLoader;
    if (textAvailabilityLoader != null) {
      unawaited(_loadTestTextAvailability(textAvailabilityLoader));
    }
  }

  @override
  void dispose() {
    _searcher?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = File(widget.filePath);
    if (!file.existsSync()) {
      return const Scaffold(
        appBar: AdaptiveAppBar(title: Text('PDF')),
        body: Center(child: Text('Файл не найден')),
      );
    }

    final PdfTextSearcher? searcher;
    if (widget.testViewer != null) {
      searcher = null;
    } else {
      searcher = _searcher ??= PdfTextSearcher(_controller);
    }
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_showSearch,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: AdaptiveAppBar(
          title: Text(_appBarTitle),
          actions: [
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: _textAvailability == PdfTextAvailability.unavailable
                  ? 'В книге нет текста для поиска'
                  : 'Поиск по книге',
              onPressed: _textAvailability == PdfTextAvailability.unavailable
                  ? null
                  : () => _showSearch ? _closeSearch() : setState(() => _showSearch = true),
            ),
            PopupMenuButton<String>(
              onSelected: _handleMenuAction,
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'fit_width', child: Text('По ширине')),
                const PopupMenuItem(value: 'fit_page', child: Text('Вся страница')),
                const PopupMenuItem(value: 'first', child: Text('Первая страница')),
                const PopupMenuItem(value: 'last', child: Text('Последняя страница')),
                if (_currentPage != null && _totalPages != null)
                  const PopupMenuItem(
                    value: 'go_to',
                    child: Text('Перейти к странице…'),
                  ),
              ],
            ),
          ],
        ),
        // Above the page and not over it: the first match is often in the first lines.
        body: Column(
          children: [
            if (_showSearch)
              _SearchOverlay(
                searcher: searcher!,
                searchController: _searchController,
                onClose: _closeSearch,
              ),
            Expanded(
              child: Stack(
                children: [
                  widget.testViewer ??
                      PdfViewer.file(
                        widget.filePath,
                        controller: _controller,
                        initialPageNumber: widget.initialPage,
                        params: PdfViewerParams(
                          backgroundColor: colorScheme.surface,
                          layoutStrategy: const SequentialPagesLayout(margin: 4, spacing: 4),
                          textSelectionParams: PdfTextSelectionParams(
                            enabled: isPdfTextSelectionEnabled(_textAvailability),
                          ),
                          sizeDelegateProvider: const PdfViewerSizeDelegateProviderLegacy(
                            maxScale: 8.0,
                            minScale: 0.1,
                            useAlternativeFitScaleAsMinScale: true,
                            onePassRenderingScaleThreshold: 200 / 72,
                          ),
                          scrollPhysics: const FixedOverscrollPhysics(maxOverscroll: 120),
                          onPageChanged: (pageNumber) {
                            if (!mounted) return;
                            setState(() => _currentPage = pageNumber);
                            if (pageNumber != null) {
                              widget.onPageShown?.call(pageNumber, _controller.pageCount);
                            }
                          },
                          onDocumentChanged: (document) {
                            if (document != null && mounted) {
                              setState(() => _totalPages = document.pages.length);
                            }
                          },
                          onDocumentLoadFinished: (documentRef, loadSucceeded) {
                            if (!loadSucceeded || !mounted) return;
                            final doc = documentRef.resolveListenable().document;
                            if (doc != null && mounted) {
                              setState(() {
                                _totalPages = doc.pages.length;
                                // The viewer tells only of a change of the page.
                                _currentPage ??= widget.initialPage.clamp(1, doc.pages.length);
                              });
                              widget.onPageShown?.call(_currentPage!, doc.pages.length);
                              unawaited(_detectTextAvailability(doc));
                            }
                          },
                          pagePaintCallbacks: [
                            searcher!.pageTextMatchPaintCallback,
                          ],
                          viewerOverlayBuilder: (context, size, handleLinkTap) {
                            return [
                              Positioned(
                                right: 8,
                                top: size.height * 0.1,
                                bottom: size.height * 0.1,
                                child: PdfViewerScrollThumb(
                                  controller: _controller,
                                  thumbBuilder: _buildThumb,
                                ),
                              ),
                              Positioned(
                                bottom: 8,
                                left: size.width * 0.1,
                                right: size.width * 0.1,
                                child: PdfViewerScrollThumb(
                                  controller: _controller,
                                  orientation: ScrollbarOrientation.bottom,
                                  thumbBuilder: _buildThumb,
                                ),
                              ),
                            ];
                          },
                          pageOverlaysBuilder: (context, pageRect, page) {
                            return [
                              Positioned(
                                bottom: 4,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${page.pageNumber}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ),
                            ];
                          },
                          loadingBannerBuilder: (context, bytesDownloaded, totalBytes) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    value: totalBytes != null ? bytesDownloaded / totalBytes : null,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    totalBytes != null
                                        ? '${(bytesDownloaded / 1024).toStringAsFixed(0)} KB / ${(totalBytes / 1024).toStringAsFixed(0)} KB'
                                        : 'Загрузка...',
                                  ),
                                ],
                              ),
                            );
                          },
                          errorBannerBuilder: (context, error, stackTrace, documentRef) {
                            AppLogger().warning('PDF: $error', name: 'Reader', error: error);
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.error_outline, size: 48, color: colorScheme.error),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Не удалось открыть книгу: файл повреждён или это не PDF',
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            );
                          },
                          linkHandlerParams: PdfLinkHandlerParams(
                            onLinkTap: (link) {
                              final destination = link.dest;
                              if (isSafePdfLink(link, _controller.pageCount) &&
                                  destination != null) {
                                unawaited(_controller.goToDest(destination));
                              }
                            },
                          ),
                          getPageRenderingScale: (context, page, controller, estimatedScale) {
                            final w = page.width * estimatedScale;
                            final h = page.height * estimatedScale;
                            if (w > 4096 || h > 4096) {
                              return (200 / 72.0).clamp(
                                estimatedScale * 0.5,
                                estimatedScale,
                              );
                            }
                            return estimatedScale;
                          },
                          buildContextMenu: (context, params) {
                            if (!params.isTextSelectionEnabled) return null;
                            return PopupMenuButton<String>(
                              onSelected: (value) {
                                params.dismissContextMenu();
                                if (value == 'copy') {
                                  unawaited(
                                    params.textSelectionDelegate.copyTextSelection(),
                                  );
                                } else if (value == 'clear') {
                                  unawaited(
                                    params.textSelectionDelegate.clearTextSelection(),
                                  );
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: 'copy',
                                  child: Text('Копировать'),
                                ),
                                const PopupMenuItem(
                                  value: 'clear',
                                  child: Text('Снять выделение'),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  if (_textAvailability == PdfTextAvailability.unavailable && !_noticeClosed)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 16 + MediaQuery.paddingOf(context).bottom,
                      child: Semantics(
                        liveRegion: true,
                        child: _NoExtractablePdfTextNotice(
                          onClose: () => setState(() => _noticeClosed = true),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _closeSearch() {
    _searcher?.resetTextSearch();
    _searchController.clear();
    setState(() => _showSearch = false);
  }

  /// The one of the package is white in every theme, with a number in the text colour.
  Widget _buildThumb(BuildContext context, Size size, int? page, PdfViewerController _) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(8),
      elevation: 2,
      child: Center(
        child: Text('${page ?? ''}', style: TextStyle(color: colorScheme.onSecondaryContainer)),
      ),
    );
  }

  Future<void> _detectTextAvailability(PdfDocument document) async {
    try {
      final availability = await detectPdfTextAvailability(
        document.pages.map(
          (page) =>
              () async => (await page.loadStructuredText()).fullText,
        ),
      );
      if (!mounted) return;
      setState(() {
        _textAvailability = availability;
        if (availability == PdfTextAvailability.available) return;
        _showSearch = false;
      });
    } on Object {
      // Keep the viewer usable when a malformed page cannot expose text. It is
      // more accurate to leave availability unknown than to label it a scan.
    }
  }

  Future<void> _loadTestTextAvailability(
    Future<PdfTextAvailability> Function() loadTextAvailability,
  ) async {
    try {
      final availability = await loadTextAvailability();
      if (!mounted) return;
      setState(() {
        _textAvailability = availability;
        if (availability == PdfTextAvailability.unavailable) {
          _showSearch = false;
        }
      });
    } on Object {
      // A test loader has the same best-effort semantics as native extraction.
    }
  }

  String get _appBarTitle {
    if (_currentPage != null && _totalPages != null) {
      return 'Стр. $_currentPage / $_totalPages';
    }
    return 'PDF';
  }

  Future<void> _handleMenuAction(String action) async {
    if (!_controller.isReady) return;
    switch (action) {
      case 'fit_width':
        final zoom = _controller.viewSize.width / _controller.documentSize.width;
        await _controller.setZoom(_controller.visibleRect.center, zoom);
        break;
      case 'fit_page':
        final altScale = _controller.alternativeFitScale;
        if (altScale != null) {
          await _controller.goTo(
            _controller.calcMatrixFor(
              _controller.visibleRect.center,
              zoom: altScale,
            ),
          );
        }
        break;
      case 'first':
        await _controller.goToPage(pageNumber: 1);
        break;
      case 'last':
        await _controller.goToPage(pageNumber: _controller.pageCount);
        break;
      case 'go_to':
        final page = await showGoToPageDialog(
          context,
          currentPage: _currentPage ?? 1,
          pageCount: _controller.pageCount,
        );
        if (page != null && mounted) {
          await _controller.goToPage(pageNumber: page);
        }
        break;
    }
  }
}

class _NoExtractablePdfTextNotice extends StatelessWidget {
  const _NoExtractablePdfTextNotice({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            const Expanded(
              child: Text('Это скан: искать и копировать текст нельзя'),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Закрыть',
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchOverlay extends StatefulWidget {
  final PdfTextSearcher searcher;
  final TextEditingController searchController;
  final VoidCallback onClose;

  const _SearchOverlay({
    required this.searcher,
    required this.searchController,
    required this.onClose,
  });

  @override
  State<_SearchOverlay> createState() => _SearchOverlayState();
}

class _SearchOverlayState extends State<_SearchOverlay> {
  final _focus = FocusNode();

  void _listener() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.searcher.addListener(_listener);
    // Not autofocus: a touched page keeps the focus.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    widget.searcher.removeListener(_listener);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matches = widget.searcher.matches;
    final currentIndex = widget.searcher.currentIndex;
    final count = matches.length;

    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      elevation: 4,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.searchController,
                  focusNode: _focus,
                  decoration: InputDecoration(
                    hintText: 'Найти',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: widget.searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 20),
                            tooltip: 'Очистить',
                            onPressed: () {
                              widget.searchController.clear();
                              widget.searcher.resetTextSearch();
                              setState(() {});
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  // Waits for a pause in typing: every search reads the whole book.
                  onChanged: (value) {
                    widget.searcher.startTextSearch(value);
                    setState(() {});
                  },
                  onSubmitted: (value) {
                    widget.searcher.startTextSearch(
                      value,
                      searchImmediately: true,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              if (count > 0)
                Text(
                  '${currentIndex != null ? currentIndex + 1 : 0}/$count',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                )
              else if (widget.searcher.pattern != null && !widget.searcher.isSearching)
                const Text('Нет', semanticsLabel: 'Не найдено'),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_up, size: 22),
                onPressed: count > 0 ? () => widget.searcher.goToPrevMatch() : null,
                tooltip: 'Предыдущее',
              ),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_down, size: 22),
                onPressed: count > 0 ? () => widget.searcher.goToNextMatch() : null,
                tooltip: 'Следующее',
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 22),
                onPressed: widget.onClose,
                tooltip: 'Закрыть',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
