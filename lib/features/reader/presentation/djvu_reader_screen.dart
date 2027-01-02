import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/logging/app_logger.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/reader_shortcuts.dart';
import '../../../src/rust/api/api/api.dart' as rust_api;
import 'djvu_zoom.dart';
import 'go_to_page_dialog.dart';

/// Loads the number of pages in a DjVu document.
typedef DjvuPageCountLoader = Future<int> Function(String path);

/// Renders one DjVu page to a bounded PNG thumbnail.
typedef DjvuThumbnailLoader =
    Future<Uint8List> Function({
      required String path,
      required int pageIndex,
      required int maxWidth,
    });

class DjvuReaderScreen extends StatefulWidget {
  const DjvuReaderScreen({
    super.key,
    required this.filePath,
    this.initialPage = 1,
    this.onPageShown,
    this.pageCountLoader = _defaultPageCountLoader,
    this.thumbnailLoader = _defaultThumbnailLoader,
  });

  final String filePath;
  final int initialPage;
  final void Function(int page, int pageCount)? onPageShown;
  final DjvuPageCountLoader pageCountLoader;
  final DjvuThumbnailLoader thumbnailLoader;

  @override
  State<DjvuReaderScreen> createState() => _DjvuReaderScreenState();
}

class _DjvuReaderScreenState extends State<DjvuReaderScreen> {
  static const _pageWidth = 1080;

  int _totalPages = 0;
  late int _currentPage = widget.initialPage;
  Uint8List? _currentImage;
  bool _loading = true;
  String? _error;
  int _documentRequest = 0;
  int _pageRequest = 0;
  final TransformationController _zoomController = TransformationController();
  double _reportedZoom = DjvuZoom.min;
  bool _pinched = false;
  final _viewerKey = GlobalKey();

  /// The page whose picture is already loaded in detail, for reading it enlarged.
  int? _sharpPage;

  @override
  void dispose() {
    _zoomController.removeListener(_onZoomChanged);
    _zoomController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _zoomController.addListener(_onZoomChanged);
    unawaited(_loadDocument());
  }

  @override
  void didUpdateWidget(covariant DjvuReaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath == widget.filePath) return;

    _documentRequest++;
    _pageRequest++;
    _resetZoom();
    setState(() {
      _totalPages = 0;
      _currentPage = 1;
      _currentImage = null;
      _loading = true;
      _error = null;
    });
    unawaited(_loadDocument());
  }

  Future<void> _loadDocument() async {
    final documentRequest = ++_documentRequest;
    final file = File(widget.filePath);
    if (!file.existsSync()) {
      if (!mounted || documentRequest != _documentRequest) return;
      setState(() {
        _error = 'Файл не найден';
        _loading = false;
      });
      return;
    }
    try {
      final count = await widget.pageCountLoader(widget.filePath);
      if (!mounted || documentRequest != _documentRequest) return;
      if (count <= 0) {
        setState(() {
          _error = 'В документе нет страниц';
          _loading = false;
        });
        return;
      }
      setState(() {
        _totalPages = count;
        _currentPage = _currentPage.clamp(1, count);
      });
      await _renderPage(_currentPage, documentRequest);
    } on Object catch (e) {
      AppLogger().warning('DjVu: $e', name: 'Reader', error: e);
      if (!mounted || documentRequest != _documentRequest) return;
      setState(() {
        _error = 'Не удалось открыть книгу: файл повреждён или это не DjVu';
        _loading = false;
      });
    }
  }

  Future<void> _renderPage(int pageNum, [int? documentRequest]) async {
    final expectedDocumentRequest = documentRequest ?? _documentRequest;
    final pageRequest = ++_pageRequest;
    _sharpPage = null;
    setState(() => _loading = true);
    try {
      final png = await widget.thumbnailLoader(
        path: widget.filePath,
        pageIndex: pageNum - 1,
        maxWidth: _pageWidth,
      );
      if (!mounted || expectedDocumentRequest != _documentRequest || pageRequest != _pageRequest) {
        return;
      }
      setState(() {
        _currentImage = png;
        _loading = false;
        _error = null;
      });
      widget.onPageShown?.call(pageNum, _totalPages);
      if (_zoom > DjvuZoom.min) unawaited(_sharpen());
    } on Object catch (e) {
      AppLogger().warning('DjVu: $e', name: 'Reader', error: e);
      if (!mounted || expectedDocumentRequest != _documentRequest || pageRequest != _pageRequest) {
        return;
      }
      setState(() {
        _error = 'Не удалось открыть книгу: файл повреждён или это не DjVu';
        _loading = false;
      });
    }
  }

  /// Replaces the picture of an enlarged page with a detailed one.
  Future<void> _sharpen() async {
    final page = _currentPage;
    if (_sharpPage == page || _loading || _error != null) return;
    _sharpPage = page;
    final pageRequest = _pageRequest;
    try {
      final png = await widget.thumbnailLoader(
        path: widget.filePath,
        pageIndex: page - 1,
        maxWidth: _pageWidth * 2,
      );
      if (mounted && pageRequest == _pageRequest) setState(() => _currentImage = png);
    } on Object catch (e) {
      // The picture that is on the screen stays.
      AppLogger().warning('DjVu: $e', name: 'Reader', error: e);
    }
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages) return;
    _resetZoom();
    setState(() {
      _currentPage = page;
      _error = null;
    });
    unawaited(_renderPage(page));
  }

  Future<void> _askPage() async {
    final page = await showGoToPageDialog(
      context,
      currentPage: _currentPage,
      pageCount: _totalPages,
    );
    if (page != null && mounted) _goToPage(page);
  }

  /// A swipe turns the page; on an enlarged one it only moves the picture.
  void _onSwipeEnd(ScaleEndDetails details) {
    final speed = details.velocity.pixelsPerSecond;
    if (_pinched || _zoom > DjvuZoom.min || speed.dx.abs() < 300) return;
    if (speed.dx.abs() < speed.dy.abs()) return;
    _goToPage(speed.dx < 0 ? _currentPage + 1 : _currentPage - 1);
  }

  double get _zoom => _zoomController.value.getMaxScaleOnAxis();

  void _onZoomChanged() {
    final zoom = _zoom;
    if ((zoom - _reportedZoom).abs() < 0.001) return;
    _reportedZoom = zoom;
    if (mounted) setState(() {});
    if (zoom > DjvuZoom.min) unawaited(_sharpen());
  }

  void _setZoom(double zoom) {
    final boundedZoom = zoom.clamp(DjvuZoom.min, DjvuZoom.max);
    final size = _viewerKey.currentContext?.size;
    if (size == null || boundedZoom == DjvuZoom.min) {
      _zoomController.value = Matrix4.diagonal3Values(boundedZoom, boundedZoom, 1);
      return;
    }
    // The middle of what is on the screen stays in the middle.
    final middle = size.center(Offset.zero);
    final shift = middle - _zoomController.toScene(middle) * boundedZoom;
    _zoomController.value = Matrix4.translationValues(
      shift.dx.clamp(size.width * (1 - boundedZoom), 0),
      shift.dy.clamp(size.height * (1 - boundedZoom), 0),
      0,
    )..scaleByDouble(boundedZoom, boundedZoom, 1, 1);
  }

  void _resetZoom() => _setZoom(DjvuZoom.reset());

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AdaptiveAppBar(
        title: Text(_totalPages > 0 ? 'Стр. $_currentPage / $_totalPages' : 'DjVu'),
        actions: [
          IconButton(
            icon: const Icon(Icons.zoom_out),
            tooltip: 'Уменьшить масштаб',
            onPressed: _zoom > DjvuZoom.min ? () => _setZoom(DjvuZoom.zoomOut(_zoom)) : null,
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            tooltip: 'Увеличить масштаб',
            onPressed: _zoom < DjvuZoom.max ? () => _setZoom(DjvuZoom.zoomIn(_zoom)) : null,
          ),
          IconButton(
            icon: const Icon(Icons.fit_screen),
            tooltip: 'Сбросить масштаб',
            onPressed: _zoom > DjvuZoom.min ? _resetZoom : null,
          ),
        ],
      ),
      body: ReaderShortcuts(
        onNextPage: () => _goToPage(_currentPage + 1),
        onPreviousPage: () => _goToPage(_currentPage - 1),
        onIncreaseFontSize: () => _setZoom(DjvuZoom.zoomIn(_zoom)),
        onDecreaseFontSize: () => _setZoom(DjvuZoom.zoomOut(_zoom)),
        onScrollToTop: () => _goToPage(1),
        onClosePanel: () => Navigator.maybePop(context),
        child: _buildBody(context, colorScheme),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ColorScheme colorScheme) {
    if (_error != null && _totalPages <= 1) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: colorScheme.error),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    if (_loading && _currentImage == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Expanded(
          child: Semantics(
            image: true,
            label: _totalPages > 0
                ? 'Страница $_currentPage из $_totalPages. Масштаб ${(100 * _zoom).round()}%.'
                : 'Страница DjVu.',
            child: InteractiveViewer(
              key: _viewerKey,
              transformationController: _zoomController,
              minScale: DjvuZoom.min,
              maxScale: DjvuZoom.max,
              onInteractionStart: (_) => _pinched = false,
              onInteractionUpdate: (details) => _pinched |= details.pointerCount > 1,
              onInteractionEnd: _onSwipeEnd,
              child: _error != null
                  ? Center(
                      child: Text('Страница $_currentPage повреждена', textAlign: TextAlign.center),
                    )
                  : _currentImage != null
                  ? Image.memory(
                      _currentImage!,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text('Ошибка рендеринга страницы'),
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()),
            ),
          ),
        ),
        if (_totalPages > 1)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    tooltip: 'Предыдущая страница',
                    onPressed: _currentPage > 1 ? () => _goToPage(_currentPage - 1) : null,
                  ),
                  Tooltip(
                    message: 'Перейти к странице',
                    child: TextButton(
                      onPressed: _askPage,
                      child: Text('$_currentPage / $_totalPages'),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    tooltip: 'Следующая страница',
                    onPressed: _currentPage < _totalPages
                        ? () => _goToPage(_currentPage + 1)
                        : null,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Future<int> _defaultPageCountLoader(String path) async {
  return rust_api.djvuPageCount(path: path);
}

Future<Uint8List> _defaultThumbnailLoader({
  required String path,
  required int pageIndex,
  required int maxWidth,
}) async {
  return rust_api.renderDjvuThumbnail(
    path: path,
    pageIndex: BigInt.from(pageIndex),
    maxWidth: BigInt.from(maxWidth),
  );
}
