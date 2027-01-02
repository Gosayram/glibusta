import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' show max;

import 'package:battery_plus/battery_plus.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:glibusta/core/utils/format_utils.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/platform/adaptive_context.dart';
import '../../../core/services/tts_controller.dart';
import '../../../core/theme/app_duration.dart';
import '../../../shared/widgets/adaptive_panel.dart';
import '../../../shared/widgets/reader_shortcuts.dart';
import '../../../shared/widgets/selection_area_wrapper.dart';
import '../../bookmarks/data/bookmarks_providers.dart';
import '../../highlights/presentation/highlight_providers.dart';
import '../../home/presentation/reading_stats_provider.dart';
import '../../library/data/book_delete_service.dart';
import '../data/book_open_service.dart';
import '../data/color_preset_service.dart';
import '../data/epub_anchor_resolver.dart';
import '../data/link_explanation.dart';
import '../data/parsers/normalized_book.dart';
import '../data/reader_colors.dart';
import '../data/reading_info_formatter.dart';
import '../data/reading_info_model.dart';
import '../domain/reader.dart';
import 'block_selection.dart';
import 'color_preset_provider.dart';
import 'karaoke_overlay.dart';
import 'reader_chrome.dart';
import 'reader_content.dart';
import 'reader_content_helper.dart';
import 'reader_controller.dart';
import 'reader_corner_long_press.dart';
import 'reader_error_panel.dart';
import 'reader_gesture_coordinator.dart';
import 'reader_link_back_pinch_gesture.dart';
import 'reader_page_turn_haptic.dart';
import 'reader_providers.dart';
import 'reader_quick_settings.dart';
import 'reader_search_overlay.dart';
import 'reader_selection_toolbar.dart';
import 'reader_two_finger_chapter_gesture.dart';
import 'reader_vertical_gesture.dart';
import 'reading_break_reminder.dart';
import 'reading_info_provider.dart';
import 'table_of_contents_sheet.dart';

enum _ReadingInfoPosition { header, footer }

typedef ExternalLinkOpener = Future<bool> Function(Uri uri);

Future<bool> _openExternalLink(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

/// Shows the explicit confirmation required before leaving the reader.
Future<void> showExternalLinkConfirmation(
  BuildContext context,
  Uri uri, {
  ExternalLinkOpener openExternalLink = _openExternalLink,
}) async {
  final host = uri.host.isNotEmpty ? uri.host : uri.toString();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Внешняя ссылка'),
      content: Text('Открыть ссылку?\n$host'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Отмена'),
        ),
        TextButton(
          onPressed: () async {
            Navigator.of(dialogContext).pop();
            try {
              await openExternalLink(uri);
            } on Object catch (error, stackTrace) {
              developer.log(
                'Unable to open an external reader link',
                error: error,
                stackTrace: stackTrace,
              );
            }
          },
          child: const Text('Открыть'),
        ),
      ],
    ),
  );
}

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId, this.initialPosition});

  final String bookId;
  final ReaderPosition? initialPosition;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late final ReaderController _ctrl;
  final _gestureCoordinator = ReaderGestureCoordinator();
  bool get _canInteract => _gestureCoordinator.canInteract && !_ctrl.state.isSearchOpen;
  final _twoFingerChapterGesture = ReaderTwoFingerChapterGesture();
  final _linkBackPinchGesture = ReaderLinkBackPinchGesture();
  AppLifecycleListener? _lifecycleListener;
  double _dragStartBrightness = 0.0;
  double _dragStartY = 0.0;
  bool _dragStartedInTopZone = false;
  bool _dragStartedInLeftHalf = false;
  double _dragStartWarmth = 0.0;
  String? _verticalGestureFeedback;
  Timer? _verticalGestureFeedbackTimer;
  String? _selectedText;
  final _selectionArea = GlobalKey<SelectionAreaState>();
  TextPlace? _selectionPlace;

  /// The last touch of the text: it may begin a selection.
  (PointerDownEvent, TextPlace?)? _press;
  int _batteryLevel = -1;
  bool _isFinishAnnounced = false;
  List<ColorPreset>? _cachedPresetList;
  String? _cachedActivePresetId;
  ReaderColors? _cachedCustomColors;
  Map<int, List<TextHighlight>>? _cachedHighlightsMap;
  List<TextHighlight>? _lastHighlightsSource;
  ReaderLayoutDeviceClass? _layoutDeviceClass;
  bool? _autoHideSuspendedByAccessibility;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleAppLifecycleState,
    );
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _ctrl = ref.read(readerControllerProvider(widget.bookId));
    final initialPosition = widget.initialPosition;
    if (initialPosition != null) {
      unawaited(_ctrl.jumpToPositionWhenReady(initialPosition));
    }
    unawaited(_fetchBatteryLevel());
    // FDEP-1.3: request 120Hz on Android flagships
    unawaited(FlutterDisplayMode.setHighRefreshRate().catchError((_) {}));
    // LW-11.1: init TTS headphone auto-pause listener
    unawaited(TtsController.instance.init());
    _enterImmersiveMode();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.listenManual(readerSettingsProvider, (prev, next) {
        if (prev != null) _handleLayoutChange(prev, next);
        if (prev == null || prev.orientationLock != next.orientationLock) {
          _syncOrientation(next.orientationLock);
        }
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final deviceClass = readerLayoutDeviceClassFor(
      canUseTwoPageMode: context.canUseTwoPageMode,
    );
    if (_layoutDeviceClass != deviceClass) {
      _layoutDeviceClass = deviceClass;
      unawaited(_ctrl.applyPerBookSettingsForLayout(deviceClass));
    }

    final suspendAutoHide = MediaQuery.accessibleNavigationOf(context);
    if (_autoHideSuspendedByAccessibility != suspendAutoHide) {
      _autoHideSuspendedByAccessibility = suspendAutoHide;
      _ctrl.setAutoHideSuspended(suspendAutoHide);
    }
  }

  void _syncOrientation(OrientationLock lock) {
    final orientations = switch (lock) {
      OrientationLock.none => null,
      OrientationLock.portrait => [DeviceOrientation.portraitUp],
      OrientationLock.landscape => [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
    };
    unawaited(
      SystemChrome.setPreferredOrientations(orientations ?? []),
    );
  }

  void _handleLayoutChange(ReaderSettings prev, ReaderSettings next) {
    if (prev.mode != next.mode && next.mode == ReaderMode.focus) {
      _ctrl.hideUi();
    }
  }

  void _handleVerticalDragStart(DragStartDetails details) {
    final settings = ref.read(readerSettingsProvider);
    final screenSize = MediaQuery.sizeOf(context);
    // The very edge pulls down the status bar.
    final y = details.globalPosition.dy;
    _dragStartedInTopZone =
        y > MediaQuery.viewPaddingOf(context).top + 24 && y < screenSize.height * 0.15;
    _dragStartedInLeftHalf = details.globalPosition.dx < screenSize.width / 2;
    if (!settings.verticalSwipeBrightness) return;
    _dragStartBrightness = settings.brightness;
    _dragStartWarmth = settings.warmth;
    _dragStartY = details.globalPosition.dy;
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    final settings = ref.read(readerSettingsProvider);
    if (!settings.verticalSwipeBrightness) return;
    final deltaY = details.globalPosition.dy - _dragStartY;
    if (_dragStartedInLeftHalf) {
      final newBrightness = readerBrightnessForVerticalDrag(
        startBrightness: _dragStartBrightness,
        deltaY: deltaY,
      );
      ref.read(readerSettingsProvider.notifier).updateBrightness(newBrightness);
      _showVerticalGestureFeedback('Яркость ${(newBrightness * 100).round()}%');
    } else {
      final newWarmth = readerWarmthForVerticalDrag(
        startWarmth: _dragStartWarmth,
        deltaY: deltaY,
      );
      ref.read(readerSettingsProvider.notifier).updateWarmth(newWarmth);
      _showVerticalGestureFeedback('Теплота ${(newWarmth * 100).round()}%');
    }
  }

  void _showVerticalGestureFeedback(String message) {
    _verticalGestureFeedbackTimer?.cancel();
    if (mounted) setState(() => _verticalGestureFeedback = message);
    _verticalGestureFeedbackTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _verticalGestureFeedback = null);
    });
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    if (_dragStartedInTopZone &&
        details.primaryVelocity != null &&
        details.primaryVelocity! > 700) {
      _exitReader();
    }
  }

  void _handleTwoFingerScaleStart(ScaleStartDetails details) {
    _twoFingerChapterGesture.start(details);
    _linkBackPinchGesture.start(details);
  }

  void _handleTwoFingerScaleEnd(ScaleEndDetails details) {
    _twoFingerChapterGesture.end(details);
    _linkBackPinchGesture.end(details);
  }

  void _handleTwoFingerChapterScaleUpdate(ScaleUpdateDetails details) {
    if (_linkBackPinchGesture.update(details)) {
      _pinchedFontSize = null;
      _pinchStart.clear();
      _showVerticalGestureFeedback(
        _ctrl.popLinkPosition() ? 'Назад к ссылке' : 'Нет перехода назад',
      );
      return;
    }

    final direction = _twoFingerChapterGesture.update(details);
    if (direction == null) return;

    switch (direction) {
      case TwoFingerChapterDirection.previous:
        _ctrl.navigateToAdjacentChapter(direction: TwoFingerChapterDirection.previous);
        _showVerticalGestureFeedback('Предыдущая глава');
      case TwoFingerChapterDirection.next:
        _ctrl.navigateToAdjacentChapter(direction: TwoFingerChapterDirection.next);
        _showVerticalGestureFeedback('Следующая глава');
    }
  }

  // Trackpad/mouse wheel scroll → page turn.
  //
  // On macOS, Flutter forwards Magic Mouse's precise scrolling as many small
  // PointerScrollEvents, but does not expose AppKit's
  // `hasPreciseScrollingDeltas` flag. Do not accumulate those pixel deltas:
  // only the discrete wheel-sized events should turn a paginated page.
  double _scrollAccumulator = 0;
  static const double _scrollThreshold = 50;
  static const double _macOSDiscreteScrollDelta = 40;

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final scrollDelta = event.scrollDelta.dy;
      if (defaultTargetPlatform == TargetPlatform.macOS &&
          scrollDelta.abs() < _macOSDiscreteScrollDelta) {
        return;
      }
      _scrollAccumulator += scrollDelta;
      if (_scrollAccumulator.abs() >= _scrollThreshold) {
        if (_scrollAccumulator > 0) {
          _goToNextPage();
        } else {
          _goToPreviousPage();
        }
        _scrollAccumulator = 0;
      }
    }
  }

  Widget _pageFontScale(Widget page) {
    final media = MediaQuery.of(context);
    // Always here: a wrapper that comes and goes would open the book anew.
    return MediaQuery(
      data: ref.watch(lowVisionProvider)
          ? media.copyWith(textScaler: AppTheme.lowVisionPageScaler(media.textScaler))
          : media,
      child: page,
    );
  }

  // Horizontal swipe for page turns
  double _dragStartX = 0;
  bool _isHorizontalDrag = false;

  /// The pages follow the finger by themselves; this is a swipe on the margins
  /// of a wide screen.
  void _handleMarginSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < kMinFlingVelocity) return;
    (velocity < 0) == _ctrl.isRtl ? _ctrl.scrollToPrevious() : _ctrl.scrollToNext();
  }

  void _handleHorizontalDragStart(DragStartDetails details) {
    _dragStartX = details.globalPosition.dx;
    _isHorizontalDrag = false;
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    final deltaX = details.globalPosition.dx - _dragStartX;
    if (deltaX.abs() > 20) {
      _isHorizontalDrag = true;
    }
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    // The text that scrolls goes up and down only.
    if (!_isHorizontalDrag || _ctrl.effectiveMode == ReaderMode.continuous) return;
    final settings = ref.read(readerSettingsProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;

    final deltaX = details.globalPosition.dx - _dragStartX;

    final sensitivity = switch (settings.horizontalGestureScroll) {
      HorizontalGestureScroll.half => 0.5,
      HorizontalGestureScroll.twoThirds => 0.67,
      HorizontalGestureScroll.threeQuarters => 0.75,
    };
    final threshold = screenWidth * sensitivity;
    final velocity = details.primaryVelocity ?? 0;

    if (deltaX.abs() > threshold || velocity.abs() > 500) {
      final isForward = deltaX < 0 || velocity < 0;
      final isInverted = settings.horizontalGesture == HorizontalGesture.inverse;
      if (isForward != isInverted) {
        _goToNextPage();
      } else {
        _goToPreviousPage();
      }
    }
  }

  void _goToNextPage() {
    unawaited(triggerPageTurnHaptic(enabled: ref.read(readerSettingsProvider).pageTurnHaptic));
    _ctrl.scrollToNext();
  }

  void _goToPreviousPage() {
    unawaited(triggerPageTurnHaptic(enabled: ref.read(readerSettingsProvider).pageTurnHaptic));
    _ctrl.scrollToPrevious();
  }

  // MD-19.1: pinch-to-zoom font size (like Apple Books)
  final Map<int, Offset> _activePointers = {};
  final Map<int, Offset> _pinchStart = {};
  double? _pinchedFontSize;
  String? _pendingSearchQuery;

  /// A thumb that rests on the edge while the other hand turns pages is not a pinch.
  static const _pinchSlop = 24.0;

  void _handlePointerDown(PointerDownEvent event) {
    if (!_canInteract) return;
    _activePointers[event.pointer] = event.position;
    _pinchedFontSize = null;
    _pinchStart.clear();
    if (_activePointers.length == 2) _pinchStart.addAll(_activePointers);
    _press = (event, textPlaceAt(event));
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!_canInteract) return;
    _activePointers[event.pointer] = event.position;
    if (_pinchStart.length != 2 || _activePointers.length != 2) return;
    if (_activePointers.entries.any(
      (entry) => (entry.value - _pinchStart[entry.key]!).distance < _pinchSlop,
    )) {
      return;
    }
    double distance(Iterable<Offset> points) => (points.first - points.last).distance;
    final scale = distance(_activePointers.values) / max(distance(_pinchStart.values), 1);
    // Fingers that go the same way turn chapters.
    if (_pinchedFontSize == null && (scale - 1).abs() < 0.1) return;
    final size = (ref.read(readerSettingsProvider).fontSize * scale).clamp(
      minReaderFontSize,
      maxReaderFontSize,
    );
    _pinchedFontSize = size.roundToDouble();
    _showVerticalGestureFeedback('Размер шрифта ${size.round()}');
  }

  /// The text loses its colour together with the toolbar.
  void _clearSelection() {
    setState(() => _selectedText = null);
    _selectionArea.currentState?.selectableRegion.clearSelection();
  }

  /// The pages are split once, when the fingers are up.
  void _handlePointerEnd(PointerEvent event) {
    _activePointers.remove(event.pointer);
    final size = _pinchedFontSize;
    _pinchedFontSize = null;
    _pinchStart.clear();
    if (size != null && event is PointerUpEvent) {
      ref.read(readerSettingsProvider.notifier).updateFontSize(size);
    }
    // Flutter says nothing when the same word is selected in another place.
    if (_selectedText == null) return;
    final (down, place) = _press ?? (null, null);
    if (down == null || place == null || place == _selectionPlace) return;
    if (event.timeStamp - down.timeStamp < kLongPressTimeout ||
        (event.position - down.position).distance > kTouchSlop) {
      return;
    }
    setState(() => _selectionPlace = place);
  }

  void _handleLinkTap(String href, ReaderState readerState) {
    if (href.startsWith('http://') || href.startsWith('https://')) {
      _showExternalLinkDialog(href);
      return;
    }

    // HG-21.2: image links → show in dialog
    final imageExt = ['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp', '.svg'];
    if (imageExt.any((ext) => href.toLowerCase().contains(ext))) {
      _showImageDialog(href);
      return;
    }

    final anchor = href.startsWith('#') ? href.substring(1) : href;
    if (anchor.isEmpty) return;

    // CRT-1.13: check footnotes from metadata first
    final footnotes = readerState.metadata?.metadata?['footnotes'];
    if (footnotes is Map<String, dynamic>) {
      final note = footnotes[anchor] as String?;
      if (note != null && note.isNotEmpty) {
        _showFootnotePopover(note);
        return;
      }
    }

    final target = resolveEpubAnchorTarget(
      metadata: readerState.metadata?.metadata,
      currentChapterIndex: readerState.currentPosition.chapterIndex,
      href: href,
    );
    if (target != null) {
      unawaited(_openLinkTarget(href, readerState, target));
      return;
    }

    // Fallback: search for block with matching noteId (legacy)
    final chapterIndex = readerState.currentPosition.chapterIndex;
    final chapter = readerState.loadedChapters[chapterIndex];
    if (chapter == null) return;
    final note = chapter.blocks.indexWhere((block) => block.noteId == anchor);
    if (note >= 0) {
      unawaited(
        _openLinkTarget(href, readerState, (chapterIndex: chapterIndex, paragraphIndex: note)),
      );
      return;
    }

    unawaited(HapticFeedback.selectionClick());
  }

  /// A word is explained over the page: leaving for a dictionary at the end of the book
  /// loses the line. Links of a contents page go to their place.
  Future<void> _openLinkTarget(
    String href,
    ReaderState readerState,
    ({int chapterIndex, int paragraphIndex}) target,
  ) async {
    void go() {
      _ctrl.pushLinkPosition();
      _ctrl.jumpToPosition(
        readerState.currentPosition.copyWith(
          bookId: widget.bookId,
          chapterIndex: target.chapterIndex,
          paragraphIndex: target.paragraphIndex,
          localOffset: 0,
          progressPercent: 0,
        ),
      );
    }

    final source = readerState.loadedChapters[readerState.currentPosition.chapterIndex];
    if (source == null || !isExplainingLink(source, href, target: target)) return go();
    final chapter =
        readerState.loadedChapters[target.chapterIndex] ??
        await ref
            .read(bookOpenServiceProvider)
            .loadChapter(widget.bookId, target.chapterIndex)
            .onError((_, _) => null);
    if (!mounted) return;
    final anchors = readerState.metadata?.metadata?['epubAnchors'];
    final targets = {
      if (anchors is Map)
        for (final anchor in anchors.values)
          if (anchor is Map && anchor['chapterIndex'] == target.chapterIndex)
            anchor['paragraphIndex'],
    };
    final text = chapter == null
        ? null
        : explanationAt(
            chapter,
            target.paragraphIndex,
            (i) => targets.contains(i) || chapter.blocks[i].noteId != null,
          );
    if (text == null) return go();
    _showFootnotePopover(text, onOpen: go);
  }

  void _showFootnotePopover(String text, {VoidCallback? onOpen}) {
    unawaited(HapticFeedback.selectionClick());
    final settings = ref.read(readerSettingsProvider);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: Text(
                  noteText(text),
                  style: TextStyle(fontSize: settings.fontSize, height: settings.lineHeight),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  if (onOpen != null)
                    TextButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        onOpen();
                      },
                      child: const Text('Открыть в книге'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Закрыть'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showImageDialog(String imageUrl) {
    // ponytail: simple dialog, pinch-to-zoom if needed later
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: InteractiveViewer(
          maxScale: 5,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              errorBuilder:
                  (
                    context,
                    error,
                    stackTrace,
                  ) {
                    return Container(
                      width: 200,
                      height: 200,
                      color: Colors.black26,
                      child: const Center(
                        child: Icon(Icons.broken_image, color: Colors.white54, size: 48),
                      ),
                    );
                  },
            ),
          ),
        ),
      ),
    );
  }

  void _showExternalLinkDialog(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    unawaited(showExternalLinkConfirmation(context, uri));
  }

  void _checkBookFinished(ReaderState readerState) {
    if (_isFinishAnnounced) return;
    // Gate on actually being at the final chapter: in multi-chapter continuous
    // mode scrollProgress can reach ~1.0 at the bottom of the loaded chapter
    // window while more chapters still load lazily.
    final onLastChapter =
        readerState.chapterCount <= 1 ||
        readerState.currentPosition.chapterIndex >= readerState.chapterCount - 1;
    if (!onLastChapter || readerState.scrollProgress < 0.99) {
      _ctrl.reopenedAtEnd = false;
      return;
    }
    if (_ctrl.reopenedAtEnd) return;
    _isFinishAnnounced = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_announceFinished());
    });
  }

  Future<void> _requestReview() async {
    final inAppReview = InAppReview.instance;
    try {
      if (await inAppReview.isAvailable()) {
        await inAppReview.requestReview();
      }
    } on PlatformException catch (e) {
      debugPrint('In-app review is unavailable: ${e.message ?? e.code}');
    } on Object catch (e) {
      debugPrint('In-app review request failed: $e');
    }
  }

  /// The last page has only just appeared, so nothing may cover or close it.
  Future<void> _announceFinished() async {
    final db = ref.read(databaseProvider);
    final series = await db.seriesDao.getSeriesForBook(widget.bookId);
    final books = series.isEmpty
        ? const <BookSery>[]
        : await db.seriesDao.getBooksInSeries(series.first.id);
    if (!mounted) return;
    final next = books.indexWhere((b) => b.bookId == widget.bookId) + 1;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Книга прочитана!'),
        action: next > 0 && next < books.length
            ? SnackBarAction(
                label: 'Следующая',
                onPressed: () {
                  if (!mounted) return;
                  _ctrl.saveProgress();
                  GoRouter.of(context).go('/reader/${books[next].bookId}');
                },
              )
            : null,
      ),
    );
  }

  /// Undoes the last step: closes search, returns from a link, then leaves.
  void _goBack() {
    if (_ctrl.state.isSearchOpen) {
      _ctrl.closeSearch();
      return;
    }
    if (_ctrl.popLinkPosition()) return;
    _exitReader();
  }

  void _exitReader() {
    _ctrl.saveProgress();
    // STR-6.1: request review after finishing a book
    if (_isFinishAnnounced) unawaited(_requestReview());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    TtsController.instance.stop();
    _verticalGestureFeedbackTimer?.cancel();
    _exitImmersiveMode();
    _lifecycleListener?.dispose();
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    unawaited(SystemChrome.setPreferredOrientations([]));
    super.dispose();
  }

  void _enterImmersiveMode() {
    final settings = ref.read(readerSettingsProvider);
    if (defaultTargetPlatform != TargetPlatform.android) return;
    switch (settings.fullScreenMode) {
      case FullScreenMode.immersive:
        unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
      case FullScreenMode.keepPanels:
        unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      case FullScreenMode.followSystem:
        unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
  }

  void _exitImmersiveMode() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      );
    }
  }

  void _handleAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _ctrl.pauseSession();
      _ctrl.savePosition();
    } else if (state == AppLifecycleState.resumed) {
      _ctrl.resumeSession();
    }
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    // The volume belongs to the system under a sheet or another screen.
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    // Other keys go through ReaderShortcuts; a second handler turned two pages.
    final settings = ref.read(readerSettingsProvider);
    if (settings.volumeButtonsEnabled) {
      if (event.logicalKey == LogicalKeyboardKey.audioVolumeUp) {
        _goToPreviousPage();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.audioVolumeDown) {
        _goToNextPage();
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(readerControllerProvider(widget.bookId));
    // Not in the builder below: each of its calls would subscribe once more.
    final settings = ref.watch(readerSettingsProvider);
    ref.watch(colorPresetListProvider);
    return StreamBuilder<ReaderState>(
      stream: _ctrl.stateStream,
      initialData: _ctrl.state,
      builder: (context, snapshot) {
        return _buildForState(context, snapshot.data ?? _ctrl.state, settings);
      },
    );
  }

  Widget _buildForState(BuildContext context, ReaderState readerState, ReaderSettings settings) {
    final uiTheme = settings.uiTheme;
    final effectiveSettings = settings.copyWith(
      uiTheme: uiTheme == null ? null : _resolveTheme(uiTheme),
      theme: _resolveTheme(settings.theme, preset: _resolveCustomColors(settings)),
    );
    final theme = _getThemeData(effectiveSettings);
    final themeTransition = effectiveSettings.eink
        ? Duration.zero
        : AppDuration.readerThemeTransition;

    if (readerState.isLoading) {
      return AnimatedTheme(
        data: theme,
        duration: themeTransition,
        curve: Curves.easeOutCubic,
        child: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                if (readerState.loadingMessage != null) ...[
                  const SizedBox(height: 24),
                  Text(
                    readerState.loadingMessage!,
                    style: TextStyle(
                      color: _pageColors(effectiveSettings).text,
                      fontSize: 14,
                    ),
                  ),
                  if (readerState.isDynamicallyLoading) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(minHeight: 2),
                  ],
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (readerState.errorMessage != null) {
      return ReaderErrorPanel(
        controller: _ctrl,
        readerState: readerState,
        bookId: widget.bookId,
        onDeleteFile: () => _showDeleteConfirmDialog(context),
        onDeleteFromLibrary: () async {
          final svc = ref.read(bookDeleteServiceProvider);
          await svc.removeFromLibrary(widget.bookId);
          if (!context.mounted) return;
          unawaited(SmartDialog.showToast('Удалено из библиотеки'));
          if (context.mounted) Navigator.of(context).pop();
        },
      );
    }

    if (readerState.metadata == null) {
      return AnimatedTheme(
        data: theme,
        duration: themeTransition,
        curve: Curves.easeOutCubic,
        child: const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (!readerState.isLoading && readerState.chapterCount == 0) {
      return AnimatedTheme(
        data: theme,
        duration: themeTransition,
        curve: Curves.easeOutCubic,
        child: Scaffold(
          appBar: AppBar(title: const Text('Читалка')),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.menu_book_outlined, size: 64, color: Colors.grey),
                const SizedBox(height: 16),
                Text(
                  'Книга не содержит глав',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: _pageColors(effectiveSettings).text,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Содержимое не удалось разобрать или файл повреждён.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => _exitReader(),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Назад'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    _checkBookFinished(readerState);
    return AnimatedTheme(
      data: theme,
      duration: themeTransition,
      curve: Curves.easeOutCubic,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _goBack();
        },
        child: ReaderShortcuts(
          onNextPage: () => _goToNextPage(),
          onPreviousPage: () => _goToPreviousPage(),
          onIncreaseFontSize: () {
            final newSize = (effectiveSettings.fontSize + 2.0).clamp(
              minReaderFontSize,
              maxReaderFontSize,
            );
            ref.read(readerSettingsProvider.notifier).updateFontSize(newSize);
          },
          onDecreaseFontSize: () {
            final newSize = (effectiveSettings.fontSize - 2.0).clamp(
              minReaderFontSize,
              maxReaderFontSize,
            );
            ref.read(readerSettingsProvider.notifier).updateFontSize(newSize);
          },
          onSearch: () => _ctrl.toggleSearch(),
          onBookmarks: () {
            _ctrl.saveCheckpoint();
            TableOfContentsSheet.show(
              context,
              bookId: widget.bookId,
              metadata: readerState.metadata!,
              currentChapterIndex: readerState.currentPosition.chapterIndex,
              currentChapterProgress: readerState.scrollProgress,
              onJumpToPosition: _ctrl.jumpToPosition,
              loadedChapters: readerState.loadedChapters,
            );
          },
          onLibrary: () {
            if (_ctrl.popLinkPosition()) return;
            _exitReader();
          },
          onSettings: () => _showQuickSettings(),
          onClosePanel: _goBack,
          onScrollToTop: _ctrl.scrollToTop,
          child: _buildReaderLayout(context, readerState, effectiveSettings),
        ),
      ),
    );
  }

  Widget _buildReaderContentStack(
    BuildContext context,
    ReaderState readerState,
    ReaderSettings settings, {
    required Widget content,
  }) {
    final isFocusMode = settings.mode == ReaderMode.focus;
    final gradient = _backgroundStyleGradient(settings);
    final hasHeader = _hasInfoBar(settings, _ReadingInfoPosition.header);
    // The camera cutout takes space even when the system bars are hidden.
    final insets = MediaQuery.paddingOf(context);
    final position = readerState.currentPosition;
    return ValueListenableBuilder(
      valueListenable: _selection,
      builder: (context, selectedText, _) {
        final selectionChapter = _selectionPlace?.chapter ?? position.chapterIndex;
        final selectionOffset = _selectionPlace?.offset ?? 0;
        final blocks =
            readerState.loadedChapters[selectionChapter]?.blocks ?? const <ReaderBlock>[];
        var selection = const <SelectionPart>[];
        if (selectedText case final text?) {
          if (_selectionPlace case final place?) {
            selection = ReaderContentHelper.locateSelection(
              blocks,
              place.block,
              text,
              near: place.offset,
            );
          }
          // The selection may begin above the touched paragraph.
          if (selection.isEmpty) {
            selection = ReaderContentHelper.locateSelection(blocks, position.paragraphIndex, text);
          }
        }
        return Stack(
          children: [
            if (gradient != null)
              Positioned.fill(
                child: DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
              ),
            // Keeps the text clear of the info lines above and below it.
            Padding(
              padding: isFocusMode
                  ? EdgeInsets.zero
                  : EdgeInsets.only(
                      top: hasHeader
                          ? max(32, insets.top + _infoBarHeight(context))
                          : insets.top + 8,
                      bottom:
                          insets.bottom +
                          (_hasInfoBar(settings, _ReadingInfoPosition.footer)
                              ? _infoBarHeight(context)
                              : 0),
                    ),
              child: content,
            ),
            // A swipe from the right edge opens the contents; taps go through to the page.
            if (readerState.metadata != null)
              Positioned(
                key: const ValueKey('reader-contents-edge'),
                top: 0,
                right: 0,
                bottom: 0,
                width: 20,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onHorizontalDragEnd: (details) {
                    if (_canInteract && details.localPosition.dx < -20) _showToc(readerState);
                  },
                ),
              ),
            _buildEdgeFadeOverlay(settings),
            _buildVerticalGestureFeedback(settings),
            if (_shouldShowProgressBar(settings, readerState))
              Positioned(
                top: settings.progressBarPosition == ProgressBarPosition.top ? 0 : null,
                bottom: settings.progressBarPosition == ProgressBarPosition.bottom ? 0 : null,
                left: 0,
                right: 0,
                child: ReaderProgressBar(
                  scrollProgress: readerState.scrollProgress,
                  theme: settings.effectiveUiTheme,
                ),
              ),
            if (settings.scrollbarIndicator && settings.mode == ReaderMode.continuous)
              Positioned(
                right: 2,
                top: 48,
                bottom: 60,
                width: 3,
                child: _ScrollbarIndicator(progress: readerState.scrollProgress),
              ),
            if (!isFocusMode && settings.showTopInfoBar)
              _buildReadingInfoBar(
                context,
                readerState,
                settings,
                position: _ReadingInfoPosition.header,
              ),
            if (!isFocusMode && settings.showTopInfoBar)
              _buildReadingInfoBar(
                context,
                readerState,
                settings,
                position: _ReadingInfoPosition.footer,
              ),
            if (settings.showTopToolbar)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Builder(
                  builder: (context) {
                    final dur = MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : AppDuration.fast;
                    return AnimatedSlide(
                      offset: readerState.uiVisible ? Offset.zero : const Offset(0, -1),
                      duration: dur,
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: readerState.uiVisible ? 1.0 : 0.0,
                        duration: dur,
                        child: Listener(
                          onPointerDown: (_) => _ctrl.holdUi(),
                          onPointerUp: (_) => _ctrl.releaseUi(),
                          onPointerCancel: (_) => _ctrl.releaseUi(),
                          child: ReaderTopBar(
                            settings: settings,
                            colors: _chromeColors(settings),
                            bookTitle: readerState.metadata?.title ?? '',
                            bookAuthor: readerState.metadata?.authors.join(', '),
                            coverUrl: readerState.metadata?.coverUrl,
                            isBookmarked:
                                (ref.watch(bookmarksStreamProvider(widget.bookId)).value ?? []).any(
                                  _ctrl.isBookmarkHere,
                                ),
                            hasLinkBack: _ctrl.hasLinkBack,
                            hasLinkForward: _ctrl.hasLinkForward,
                            onBack: _goBack,
                            onLinkForward: _ctrl.forwardLinkPosition,
                            onSearch: _ctrl.toggleSearch,
                            onAutoScroll: settings.mode == ReaderMode.continuous
                                ? _ctrl.startAutoScroll
                                : null,
                            onBookmark: () => _ctrl.toggleBookmark(),
                            onBookInfo: () => _showBookStats(context, readerState),
                            // Only a chapter that has timings of its speech offers the button.
                            onKaraoke: switch (readerState.loadedChapters[readerState
                                .currentPosition
                                .chapterIndex]) {
                              final chapter? when chapter.smilEntries?.isNotEmpty ?? false =>
                                () => unawaited(_startKaraoke(context, readerState, chapter)),
                              _ => null,
                            },
                            onFontIncrease: () {
                              final newSize = (settings.fontSize + 1.0).clamp(
                                minReaderFontSize,
                                maxReaderFontSize,
                              );
                              ref.read(readerSettingsProvider.notifier).updateFontSize(newSize);
                            },
                            onFontDecrease: () {
                              final newSize = (settings.fontSize - 1.0).clamp(
                                minReaderFontSize,
                                maxReaderFontSize,
                              );
                              ref.read(readerSettingsProvider.notifier).updateFontSize(newSize);
                            },
                            onCycleTheme: () {
                              const cycle = [
                                ReaderTheme.light,
                                ReaderTheme.sepia,
                                ReaderTheme.dark,
                                ReaderTheme.oled,
                                ReaderTheme.bedtime,
                                ReaderTheme.paper,
                                ReaderTheme.blackOnWhite,
                                ReaderTheme.whiteOnBlack,
                                ReaderTheme.yellowOnBlack,
                              ];
                              final idx = cycle.indexOf(ref.read(readerSettingsProvider).theme);
                              final next = cycle[(idx + 1) % cycle.length];
                              ref.read(readerSettingsProvider.notifier).updateTheme(next);
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (settings.showBottomBar || readerState.uiVisible)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Builder(
                  builder: (context) {
                    final dur = MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : AppDuration.fast;
                    return AnimatedSlide(
                      offset: readerState.uiVisible ? Offset.zero : const Offset(0, 1),
                      duration: dur,
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: readerState.uiVisible ? 1.0 : 0.0,
                        duration: dur,
                        child: Listener(
                          onPointerDown: (_) => _ctrl.holdUi(),
                          onPointerUp: (_) => _ctrl.releaseUi(),
                          onPointerCancel: (_) => _ctrl.releaseUi(),
                          child: ReaderBottomBar(
                            settings: settings,
                            colors: _chromeColors(settings),
                            currentChapterIndex: readerState.currentPosition.chapterIndex,
                            totalChapters: readerState.chapterCount,
                            scrollProgress: readerState.scrollProgress,
                            estimatedMinutesLeft: readerState.estimatedMinutesLeft,
                            estimatedChapterMinutesLeft: readerState.estimatedChapterMinutesLeft,
                            chapterTitle: readerState.chapterTitle(
                              readerState.currentPosition.chapterIndex,
                            ),
                            chapterTitleAt: readerState.chapterTitle,
                            chapterStarts: _ctrl.chapterStarts,
                            onToc: readerState.metadata != null
                                ? () {
                                    _ctrl.saveCheckpoint();
                                    _showToc(readerState);
                                  }
                                : null,
                            onAppearance: () => _showQuickSettings(),
                            onPrevPage: isFocusMode ? null : _goToPreviousPage,
                            onNextPage: isFocusMode ? null : _goToNextPage,
                            onJumpToProgress: _ctrl.jumpToProgress,
                            onMenuOpen: _ctrl.onBottomSheetOpen,
                            onMenuClose: _ctrl.onBottomSheetClose,
                            onModeChanged: (mode) {
                              _ctrl.stopAutoScroll();
                              ref.read(readerSettingsProvider.notifier).updateMode(mode);
                            },
                            checkpoints: readerState.checkpoints,
                            onCheckpointForward: _ctrl.hasCheckpointAhead
                                ? () => _ctrl.navigateToNearestCheckpoint(forward: true)
                                : null,
                            onCheckpointBack: _ctrl.hasCheckpointBehind
                                ? () => _ctrl.navigateToNearestCheckpoint(forward: false)
                                : null,
                            onPrevChapter: readerState.currentPosition.chapterIndex > 0
                                ? () => _ctrl.navigateToAdjacentChapter(
                                    direction: TwoFingerChapterDirection.previous,
                                  )
                                : null,
                            onNextChapter:
                                readerState.currentPosition.chapterIndex <
                                    readerState.chapterCount - 1
                                ? () => _ctrl.navigateToAdjacentChapter(
                                    direction: TwoFingerChapterDirection.next,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            // Over the bars too: a bright cold panel at night spoils what the filters are for.
            _buildWarmthOverlay(settings),
            _buildBrightnessOverlay(settings),
            if (settings.mode == ReaderMode.continuous)
              Positioned(
                bottom: readerState.uiVisible ? 200 : 16,
                right: 16,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _ctrl.autoScrollEnabled,
                  builder: (context, enabled, _) {
                    return ValueListenableBuilder<double>(
                      valueListenable: _ctrl.autoScrollSpeed,
                      builder: (context, speed, _) {
                        if (!enabled) return const SizedBox.shrink();
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Пауза автопрокрутки',
                                icon: const Icon(Icons.pause),
                                iconSize: 20,
                                onPressed: _ctrl.stopAutoScroll,
                              ),
                              SizedBox(
                                width: 100,
                                child: Slider(
                                  value: speed,
                                  min: 10,
                                  max: 300,
                                  onChanged: _ctrl.updateAutoScrollSpeed,
                                ),
                              ),
                              SizedBox(
                                width: 36,
                                child: Text(
                                  '${speed.round()}',
                                  style: Theme.of(context).textTheme.labelSmall,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            // Screen readers have no tap zones, so they get real page buttons.
            if (!isFocusMode &&
                !readerState.uiVisible &&
                MediaQuery.accessibleNavigationOf(context))
              Positioned(
                bottom: 40,
                left: 16,
                child: _ReaderNavButton(
                  icon: Icons.chevron_left,
                  label: 'Предыдущая страница',
                  onTap: _goToPreviousPage,
                ),
              ),
            if (!isFocusMode &&
                !readerState.uiVisible &&
                MediaQuery.accessibleNavigationOf(context))
              Positioned(
                bottom: 40,
                right: 16,
                child: _ReaderNavButton(
                  icon: Icons.chevron_right,
                  label: 'Следующая страница',
                  onTap: _goToNextPage,
                ),
              ),
            if (readerState.isSearchOpen && readerState.metadata != null)
              Positioned.fill(
                // The layers above come and go: without a key the typed query is lost.
                key: const ValueKey('reader-search'),
                child: Builder(
                  builder: (context) {
                    final searchService = _ctrl.createSearchService();
                    if (searchService == null) return const SizedBox.shrink();
                    final initialQuery = _pendingSearchQuery;
                    _pendingSearchQuery = null;
                    // A screen reader must not find the buttons of the covered page.
                    return BlockSemantics(
                      child: BookSearchOverlay(
                        searchService: searchService,
                        onJumpToResult: (position, query, matches, matchIndex) {
                          _ctrl.closeSearch();
                          _ctrl.highlightSearchQuery(query);
                          _ctrl.setSearchMatches(matches, matchIndex);
                          _ctrl.jumpToPosition(
                            position.copyWith(bookId: widget.bookId),
                          );
                        },
                        onDismiss: _ctrl.closeSearch,
                        theme: settings.theme,
                        currentChapterIndex: _ctrl.state.currentPosition.chapterIndex,
                        initialQuery: initialQuery,
                      ),
                    );
                  },
                );
              },
            ),
          ),
        // Screen readers have no tap zones, so they get real page buttons.
        if (!isFocusMode && !readerState.uiVisible && MediaQuery.accessibleNavigationOf(context))
          Positioned(
            bottom: 40,
            left: 16,
            child: _ReaderNavButton(
              icon: Icons.chevron_left,
              label: 'Предыдущая страница',
              onTap: _goToPreviousPage,
            ),
          ),
        if (!isFocusMode && !readerState.uiVisible && MediaQuery.accessibleNavigationOf(context))
          Positioned(
            bottom: 40,
            right: 16,
            child: _ReaderNavButton(
              icon: Icons.chevron_right,
              label: 'Следующая страница',
              onTap: _goToNextPage,
            ),
          ),
        if (readerState.isSearchOpen && readerState.metadata != null)
          Positioned.fill(
            // The layers above come and go: without a key the typed query is lost.
            key: const ValueKey('reader-search'),
            child: Builder(
              builder: (context) {
                final searchService = _ctrl.createSearchService();
                if (searchService == null) return const SizedBox.shrink();
                final initialQuery = _pendingSearchQuery;
                _pendingSearchQuery = null;
                // A screen reader must not find the buttons of the covered page.
                return BlockSemantics(
                  child: BookSearchOverlay(
                    searchService: searchService,
                    onJumpToResult: (position, query, matches, matchIndex) {
                      _ctrl.closeSearch();
                      _ctrl.highlightSearchQuery(query);
                      _ctrl.setSearchMatches(matches, matchIndex);
                      _ctrl.jumpToPosition(
                        position.copyWith(bookId: widget.bookId),
                      );
                    },
                    onDismiss: _ctrl.closeSearch,
                    theme: settings.theme,
                    currentChapterIndex: _ctrl.state.currentPosition.chapterIndex,
                    initialQuery: initialQuery,
                  ),
                );
              },
            ),
          ),
        if (readerState.highlightedQuery != null &&
            !readerState.isSearchOpen &&
            readerState.searchMatchCount > 0)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 16,
            right: 16,
            child: _SearchFindBar(
              query: readerState.highlightedQuery!,
              matchIndex: readerState.searchMatchIndex,
              matchCount: readerState.searchMatchCount,
              onPrev: () => _ctrl.prevSearchMatch(),
              onNext: () => _ctrl.nextSearchMatch(),
              onClose: () => _ctrl.clearSearchHighlight(),
            ),
          ),
        if (_selectedText == null)
          Positioned(
            bottom: MediaQuery.paddingOf(context).bottom + 80,
            right: 12,
            child: const ReaderSpeechBar(),
          ),
        if (_selectedText != null)
          Positioned(
            // Like the search: the colour sheet answers to this very toolbar.
            key: const ValueKey('reader-selection'),
            bottom: MediaQuery.paddingOf(context).bottom + 80,
            left: 12,
            right: 12,
            child: ReaderSelectionToolbar(
              bookId: widget.bookId,
              chapterIndex: selectionChapter,
              paragraphIndex:
                  selection.firstOrNull?.block ?? readerState.currentPosition.paragraphIndex,
              parts: selection,
              selectedText: _selectedText!,
              onDismiss: _clearSelection,
              onSearchInBook: (query) {
                _pendingSearchQuery = query;
                _clearSelection();
                _ctrl.toggleSearch();
              },
              highlightMode: readerState.highlightMode,
              onSetHighlightStart: () {
                _ctrl.setMultiHighlightStart(
                  selectionChapter,
                  selection.firstOrNull?.block ?? readerState.currentPosition.paragraphIndex,
                  _selectedText ?? '',
                  near: selectionOffset,
                );
                _clearSelection();
              },
              onFinishHighlight: () {
                unawaited(
                  _ctrl.finishMultiHighlight(
                    bookId: widget.bookId,
                    endChapterIndex: selectionChapter,
                    endParagraphIndex:
                        selection.firstOrNull?.block ?? readerState.currentPosition.paragraphIndex,
                    endSelectedText: _selectedText ?? '',
                    endNear: selectionOffset,
                  ),
                );
                _clearSelection();
              },
              onCancelHighlight: () {
                _ctrl.cancelMultiHighlight();
                _clearSelection();
              },
            ),
          ),
        if (readerState.highlightMode == HighlightSelectionMode.startSet && _selectedText == null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 24,
            right: 24,
            child: Material(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Начало выделения установлено. Выделите текст в конечной точке.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        _ctrl.cancelMultiHighlight();
                        setState(() {});
                      },
                      tooltip: 'Отменить выделение',
                      icon: const Icon(Icons.close, size: 18),
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildGestureWrappedContent(
    BuildContext context,
    ReaderState readerState,
    ReaderSettings settings, {
    required double horizontalPadding,
  }) {
    void handleTap(TapUpDetails details) {
      if (!_canInteract) return;
      if (_selectedText != null) {
        _clearSelection();
        return;
      }
      _ctrl.handleTap(details, MediaQuery.sizeOf(context));
    }

    if (readerState.metadata == null) return const SizedBox.shrink();
    return SelectionAreaWrapper(
      areaKey: _selectionArea,
      onSelectionChanged: (selectedContent) {
        // Back to the text of the book, see ReaderChapter.withoutHyphenation.
        final selectedText = selectedContent?.plainText
            .replaceAll('\u2060', '\u00AD')
            .replaceAll('\u2011', '-');
        if (!mounted) return;
        if (selectedText == _selectedText) return;
        // A sheet opened from the toolbar takes the focus and Flutter drops the
        // selection, but the sheet still needs the text.
        if (!(ModalRoute.of(this.context)?.isCurrent ?? true)) return;
        setState(() {
          // The handles are above the text; they move a selection that is there.
          if (_selectedText == null || _activePointers.isNotEmpty) _selectionPlace = _press?.$2;
          _selectedText = selectedText?.isNotEmpty == true ? selectedText : null;
        });
      },
      // ReaderSelectionToolbar at the bottom has the actions; a menu here would cover the text.
      contextMenuBuilder: (_, _) => const SizedBox.shrink(),
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        onPointerDown: _handlePointerDown,
        onPointerMove: _handlePointerMove,
        onPointerUp: _handlePointerEnd,
        // The system took the touch over, e.g. for its back gesture.
        onPointerCancel: _handlePointerEnd,
        child: GestureDetector(
          onVerticalDragStart: _canInteract && settings.verticalSwipeBrightness
              ? _handleVerticalDragStart
              : null,
          onVerticalDragUpdate: _canInteract && settings.verticalSwipeBrightness
              ? _handleVerticalDragUpdate
              : null,
          onVerticalDragEnd: _canInteract && settings.verticalSwipeBrightness
              ? _handleVerticalDragEnd
              : null,
          onDoubleTap: _canInteract && settings.doubleTapAction != DoubleTapAction.disabled
              ? _ctrl.handleDoubleTap
              : null,
          onScaleStart: _canInteract && settings.twoFingerChapterNavigation && _selectedText == null
              ? _handleTwoFingerScaleStart
              : null,
          onScaleUpdate:
              _canInteract && settings.twoFingerChapterNavigation && _selectedText == null
              ? _handleTwoFingerChapterScaleUpdate
              : null,
          onScaleEnd: _canInteract && settings.twoFingerChapterNavigation && _selectedText == null
              ? _handleTwoFingerScaleEnd
              : null,
          onHorizontalDragStart: _canInteract && settings.horizontalGesture != HorizontalGesture.off
              ? _handleHorizontalDragStart
              : null,
          onHorizontalDragUpdate:
              _canInteract && settings.horizontalGesture != HorizontalGesture.off
              ? _handleHorizontalDragUpdate
              : null,
          onHorizontalDragEnd: _canInteract && settings.horizontalGesture != HorizontalGesture.off
              ? _handleHorizontalDragEnd
              : _canInteract && _ctrl.effectiveMode == ReaderMode.paginated
              ? _handleMarginSwipe
              : null,
          onLongPress:
              _canInteract &&
                  settings.longPressAction != LongPressAction.disabled &&
                  settings.longPressAction != LongPressAction.selectText
              ? _ctrl.handleLongPress
              : null,
          // The page takes its own taps; these are for the margins of a wide screen.
          onTapUp: handleTap,
          behavior: HitTestBehavior.translucent,
          child: RepaintBoundary(
            child: ReaderCornerLongPressOverlay(
              settings: settings,
              onAction: _canInteract ? _ctrl.handleCornerLongPress : (_) {},
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                child: _pageFontScale(
                  ReaderContentBody(
                    metadata: readerState.metadata!,
                    loadedChapters: readerState.loadedChapters,
                    settings: settings,
                    scrollController: _ctrl.scrollController,
                    onTap: handleTap,
                    initialPage: readerState.currentPosition.chapterIndex,
                    initialParagraph: readerState.currentPosition.paragraphIndex,
                    initialPart: readerState.currentPosition.localOffset / 100,
                    highlightQuery: readerState.highlightedQuery,
                    chapterHighlights: _buildChapterHighlights(),
                    customColors: _resolveCustomColors(settings),
                    onLinkTap: (href) => _handleLinkTap(href, readerState),
                    onPageChanged: (chapterIndex) => _ctrl.handlePageChanged(chapterIndex),
                    onFocusPositionChanged: _ctrl.handleFocusPositionChanged,
                    onEndReached: _ctrl.handleEndReached,
                    pageTurns: _ctrl.pageTurns,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReaderLayout(
    BuildContext context,
    ReaderState readerState,
    ReaderSettings settings,
  ) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isLandscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    final double horizontalPadding;
    if (screenWidth >= 840) {
      // Desktop: readerWidth with clamping
      final maxContentWidth = (screenWidth - 32.0).clamp(600.0, screenWidth);
      final effectiveWidth = settings.readerWidth.clamp(600.0, maxContentWidth);
      horizontalPadding = ((screenWidth - effectiveWidth) / 2).clamp(0.0, double.infinity);
    } else if (screenWidth >= 600) {
      // Tablet
      final maxContentWidth = screenWidth > 640 ? 720.0 : 600.0;
      final effectiveWidth = settings.readerWidth.clamp(600.0, maxContentWidth);
      horizontalPadding = ((screenWidth - effectiveWidth) / 2).clamp(16.0, 48.0);
    } else {
      // Phone
      final maxContentWidth = isLandscape ? 720.0 : double.infinity;
      horizontalPadding = isLandscape
          ? ((screenWidth - maxContentWidth) / 2).clamp(16.0, 48.0)
          : 0.0;
    }

    final breakReminder = ref.watch(readingBreakReminderControllerProvider);
    return ReadingBreakReminder(
      controller: breakReminder,
      onReminderDue: () => _showReadingBreakReminder(context, breakReminder),
      child: Scaffold(
        backgroundColor: _pageColors(settings).scaffold,
        // The keyboard covers the page: pages split anew for it would jump.
        resizeToAvoidBottomInset: false,
        body: _buildReaderContentStack(
          context,
          readerState,
          settings,
          // Only the page takes its colour: dialogs opened from it lie on the app's surface.
          content: DefaultTextStyle.merge(
            style: TextStyle(color: _pageColors(settings).text),
            child: _buildGestureWrappedContent(
              context,
              readerState,
              settings,
              horizontalPadding: horizontalPadding,
            ),
          ),
        ),
      ),
    );
  }

  void _showReadingBreakReminder(
    BuildContext context,
    ReadingBreakReminderController controller,
  ) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final reminder = messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Expanded(
              child: Text('Время дать глазам отдохнуть. Посмотрите вдаль 20 секунд.'),
            ),
            TextButton(
              onPressed: controller.dismiss,
              child: const Text('Готово'),
            ),
          ],
        ),
        persist: false,
        action: SnackBarAction(
          label: 'Через 5 мин',
          onPressed: controller.snooze,
        ),
      ),
    );
    // Not answered: the next one comes at its usual time.
    unawaited(
      reminder.closed.then((_) {
        if (mounted) controller.dismiss();
      }),
    );
  }

  ThemeData _getThemeData(ReaderSettings settings) {
    final base = Theme.of(context);
    final pageColors = _pageColors(settings);
    return base.copyWith(
      scaffoldBackgroundColor: pageColors.scaffold,
    );
  }

  Gradient? _backgroundStyleGradient(ReaderSettings settings) {
    return switch (settings.backgroundStyle) {
      BackgroundStyle.solid => null,
      BackgroundStyle.paper => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x0AF5F0E6), Color(0x12F0EBE0)],
      ),
      BackgroundStyle.parchment => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x15D4BC94), Color(0x1AE8D5B7)],
      ),
      BackgroundStyle.darkPaper => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x082A2725), Color(0x0C1E1C1A)],
      ),
      BackgroundStyle.warmSepia => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x12E0D0A8), Color(0x18F0E0C0)],
      ),
    };
  }

  List<InfoSlotMode> _infoSlots(_ReadingInfoPosition position) {
    final config = ref.watch(readingInfoProvider);
    return position == _ReadingInfoPosition.header
        ? [config.headerLeft, config.headerCenter, config.headerRight]
        : [config.footerLeft, config.footerCenter, config.footerRight];
  }

  bool _hasInfoBar(ReaderSettings settings, _ReadingInfoPosition position) =>
      settings.showTopInfoBar && _infoSlots(position).any((s) => s != InfoSlotMode.none);

  double _infoBarHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(ref.watch(readingInfoProvider).fontSize) * 1.5 + 8;

  Widget _buildReadingInfoBar(
    BuildContext context,
    ReaderState readerState,
    ReaderSettings settings, {
    required _ReadingInfoPosition position,
  }) {
    final infoConfig = ref.watch(readingInfoProvider);
    final colors = _pageColors(settings);
    final stats = ref
        .watch(readingStatsProvider)
        .maybeWhen(
          data: (s) => s,
          orElse: () => null,
        );
    final slots = _infoSlots(position);

    if (slots.every((s) => s == InfoSlotMode.none)) return const SizedBox.shrink();

    Widget buildSlot(InfoSlotMode mode) {
      if (mode == InfoSlotMode.none) return const SizedBox.shrink();
      final text = switch (mode) {
        InfoSlotMode.chapterTitle => readerState.chapterTitle(
          readerState.currentPosition.chapterIndex,
        ),
        InfoSlotMode.chapterProgress => '${(readerState.scrollProgress * 100).round()}%',
        InfoSlotMode.bookProgress =>
          'Гл. ${readerState.currentPosition.chapterIndex + 1} из ${readerState.chapterCount}',
        InfoSlotMode.time => _formatTime(),
        InfoSlotMode.battery => _formatBattery(),
        InfoSlotMode.batteryAndTime => '${_formatBattery()} ${_formatTime()}',
        InfoSlotMode.remainingChapter => formatReadingTimeEstimate(
          readerState.estimatedChapterMinutesLeft,
        ),
        InfoSlotMode.remainingBook => formatReadingTimeEstimate(readerState.estimatedMinutesLeft),
        InfoSlotMode.none => '',
        InfoSlotMode.wpm => '${readerState.wpm} сл/мин',
        InfoSlotMode.sessionTime => _ctrl.sessionTimeLabel,
        InfoSlotMode.streak =>
          (stats?.currentStreak ?? 0) > 0
              ? '${stats!.currentStreak} ${pluralRu(stats.currentStreak, 'день', 'дня', 'дней')}'
              : '',
        InfoSlotMode.todayTime =>
          (stats?.todayMinutes ?? 0) > 0 ? '${stats!.todayMinutes} мин' : '',
      };
      return Text(
        text,
        style: TextStyle(
          fontSize: infoConfig.fontSize,
          color: colors.text.withValues(alpha: 0.85),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    // CRT-22.2: semi-transparent background prevents text from showing through info bars
    final bar = Container(
      height: _infoBarHeight(context),
      padding: EdgeInsets.symmetric(horizontal: infoConfig.margin),
      decoration: BoxDecoration(
        color: colors.scaffold,
      ),
      // The sides take the room they need, the middle gets what is left.
      child: NavigationToolbar(
        leading: Center(widthFactor: 1, child: buildSlot(slots[0])),
        middle: buildSlot(slots[1]),
        trailing: buildSlot(slots[2]),
        middleSpacing: 8,
      ),
    );

    if (position == _ReadingInfoPosition.header) {
      return Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          bottom: false,
          child: GestureDetector(
            // MD-15.2: tap the line → open TOC
            onTap: readerState.metadata == null ? null : () => _showToc(readerState),
            child: bar,
          ),
        ),
      );
    }
    return Positioned(bottom: 0, left: 0, right: 0, child: SafeArea(top: false, child: bar));
  }

  String _formatTime() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _fetchBatteryLevel() async {
    try {
      final level = await Battery().batteryLevel;
      if (mounted) setState(() => _batteryLevel = level);
    } on Object catch (_) {}
  }

  String _formatBattery() {
    if (_batteryLevel < 0) return '';
    return '$_batteryLevel%';
  }

  void _showToc(ReaderState readerState) {
    TableOfContentsSheet.show(
      context,
      bookId: widget.bookId,
      metadata: readerState.metadata!,
      currentChapterIndex: readerState.currentPosition.chapterIndex,
      currentChapterProgress: readerState.scrollProgress,
      onJumpToPosition: _ctrl.jumpToPosition,
      loadedChapters: readerState.loadedChapters,
    );
  }

  void _showQuickSettings() {
    _ctrl.saveCheckpoint();
    _ctrl.onBottomSheetOpen();
    _gestureCoordinator.onBottomSheetOpened();
    final settings = ref.read(readerSettingsProvider);
    final isEink = settings.eink;
    unawaited(
      showAdaptivePanel<void>(
        context: context,
        backgroundColor: isEink ? Colors.white : null,
        barrierColor: isEink ? Colors.black54 : null,
        child: ReaderQuickSettingsSheet(bookId: widget.bookId),
      ).then((_) {
        _ctrl.onBottomSheetClose();
        _gestureCoordinator.onBottomSheetClosed();
      }),
    );
  }

  /// LW-6.1: Open karaoke overlay with SMIL entries for current chapter.
  Future<void> _startKaraoke(
    BuildContext context,
    ReaderState readerState,
    ReaderChapter chapter,
  ) async {
    final entries = chapter.smilEntries!;
    final audioPaths = entries.map((entry) => entry.audioSrc).toSet();
    if (audioPaths.length != 1 || audioPaths.single.isEmpty) {
      _showKaraokeUnavailable(context);
      return;
    }
    final blocks = chapter.blocks.map((b) => b.text).toList();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => KaraokeOverlay(
        entries: entries,
        chapterBlocks: blocks,
        audioPath: audioPaths.single,
      ),
    );
  }

  void _showKaraokeUnavailable(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Синхронизация с аудио'),
        content: const Text(
          'Для синхронизации нужна одна доступная аудиодорожка для текущей главы.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _showBookStats(BuildContext context, ReaderState readerState) async {
    final meta = readerState.metadata;
    if (meta == null) return;
    final theme = Theme.of(context);

    final db = ref.read(databaseProvider);
    final progress = await db.bookDao.getReadingProgress(widget.bookId);
    final stats = await db.readingTimeDao.getBookStats();
    final read = stats.where((book) => book.bookId == widget.bookId).firstOrNull;
    if (!context.mounted) return;
    final minutes = read?.totalTime.inMinutes ?? 0;
    final hours = minutes ~/ 60;
    final timeStr = hours > 0 ? '$hours ч ${minutes % 60} мин' : '$minutes мин';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Row(
          children: [
            Icon(Icons.info_outline, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            const Text('О книге'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _statRow(theme, 'Главы', '${meta.chapterCount}'),
            _statRow(theme, 'Абзацев', '${meta.chapterBlocks.sum}'),
            if (progress != null && progress.progressPercent > 0) ...[
              const Divider(height: 24),
              _statRow(theme, 'Прогресс', '${(progress.progressPercent * 100).round()}%'),
              _statRow(theme, 'Прочитано', timeStr),
            ],
            if (meta.description case final description? when description.isNotEmpty) ...[
              const Divider(height: 24),
              Text(description, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  Widget _statRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmDialog(BuildContext context) {
    final rootContext = context;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить файл?'),
        content: const Text(
          'Файл книги будет удалён с устройства. '
          'Это действие нельзя отменить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () async {
              _ctrl.saveProgress();
              Navigator.of(dialogContext).pop();
              await _ctrl.deleteBookFile();
              if (rootContext.mounted) {
                unawaited(SmartDialog.showToast('Файл удалён'));
              }
              if (rootContext.mounted && Navigator.of(rootContext).canPop()) {
                Navigator.of(rootContext).pop();
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
  }

  bool _shouldShowProgressBar(ReaderSettings settings, ReaderState readerState) {
    if (settings.progressBarPosition == ProgressBarPosition.hidden) return false;
    if (!readerState.uiVisible) return false;
    return readerState.scrollProgress > 0;
  }

  Widget _buildWarmthOverlay(ReaderSettings settings) {
    if (settings.warmth <= 0) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        // Takes the blue out of the page: laid over it, the colour would light up a dark one.
        child: DecoratedBox(
          key: const ValueKey('reader-warmth'),
          decoration: BoxDecoration(
            color: Color.lerp(Colors.white, const Color(0xFFFF8C00), settings.warmth * 0.25),
            backgroundBlendMode: BlendMode.multiply,
          ),
        ),
      ),
    );
  }

  Widget _buildBrightnessOverlay(ReaderSettings settings) {
    if (settings.brightness >= 1.0) return const SizedBox.shrink();
    final dimAlpha = (1.0 - settings.brightness) * 0.5;
    return Positioned.fill(
      child: IgnorePointer(
        child: Container(
          color: Color.fromRGBO(0, 0, 0, dimAlpha),
        ),
      ),
    );
  }

  Widget _buildVerticalGestureFeedback(ReaderSettings settings) {
    final feedback = _verticalGestureFeedback;
    if (feedback == null) return const SizedBox.shrink();
    final colors = _chromeColors(settings);
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 56,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: Center(
          child: Semantics(
            label: feedback,
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.scaffold.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(
                  feedback,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ponytail: subtle fade gradient on top/bottom edges for immersion
  Widget _buildEdgeFadeOverlay(ReaderSettings settings) {
    final scaffoldColor = _pageColors(settings).scaffold;
    return Positioned.fill(
      child: IgnorePointer(
        child: Column(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scaffoldColor.withValues(alpha: 0.6),
                      scaffoldColor.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.08],
                  ),
                ),
              ),
            ),
            const Spacer(),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scaffoldColor.withValues(alpha: 0.0),
                      scaffoldColor.withValues(alpha: 0.6),
                    ],
                    stops: const [0.92, 1.0],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Map<int, List<TextHighlight>> _buildChapterHighlights() {
    final highlights = ref.watch(bookHighlightsProvider(widget.bookId)).value;
    if (identical(highlights, _lastHighlightsSource) && _cachedHighlightsMap != null) {
      return _cachedHighlightsMap!;
    }
    final result = <int, List<TextHighlight>>{};
    if (highlights != null) {
      for (final h in highlights) {
        // Its text is not found: the old numbers point at other words.
        if (h.isOrphaned) continue;
        result.putIfAbsent(h.chapterIndex, () => []).add(h);
      }
    }
    _lastHighlightsSource = highlights;
    _cachedHighlightsMap = result;
    return result;
  }

  /// The theme to draw with: "system" follows the app, and a colour preset counts
  /// as light or dark by its background.
  ReaderTheme _resolveTheme(ReaderTheme theme, {ReaderColors? preset}) {
    if (preset == null && theme != ReaderTheme.system) return theme;
    final brightness = preset == null
        ? Theme.of(context).brightness
        : ThemeData.estimateBrightnessForColor(preset.scaffold);
    final dark = brightness == Brightness.dark;
    if (ref.watch(lowVisionProvider)) {
      return dark ? ReaderTheme.whiteOnBlack : ReaderTheme.blackOnWhite;
    }
    return dark ? ReaderTheme.dark : ReaderTheme.light;
  }

  ReaderColors _pageColors(ReaderSettings settings) =>
      _resolveCustomColors(settings) ?? ReaderColors.forTheme(settings.theme);

  ReaderColors _chromeColors(ReaderSettings settings) {
    final uiTheme = settings.uiTheme;
    return uiTheme == null ? _pageColors(settings) : ReaderColors.forTheme(uiTheme);
  }

  ReaderColors? _resolveCustomColors(ReaderSettings settings) {
    final presetsAsync = ref.read(colorPresetListProvider);
    final presets = presetsAsync.value;
    if (presets == null) return null;
    if (identical(presets, _cachedPresetList) &&
        settings.activeColorPresetId == _cachedActivePresetId) {
      return _cachedCustomColors;
    }
    _cachedPresetList = presets;
    _cachedActivePresetId = settings.activeColorPresetId;
    try {
      final preset = presets.firstWhere((p) => p.id == settings.activeColorPresetId);
      _cachedCustomColors = ReaderColors.fromPreset(
        preset.backgroundColor,
        preset.fontColor,
        linkColor: preset.linkColor,
        highlightColor: preset.highlightColor,
      );
    } on Object catch (_) {
      _cachedCustomColors = null;
    }
    return _cachedCustomColors;
  }
}

class _ScrollbarIndicator extends StatelessWidget {
  const _ScrollbarIndicator({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final trackH = constraints.maxHeight;
        final thumbH = (trackH * 0.15).clamp(20.0, trackH);
        final thumbTop = (trackH - thumbH) * progress.clamp(0.0, 1.0);
        return Stack(
          children: [
            Positioned(
              top: thumbTop,
              right: 0,
              child: Container(
                width: 3,
                height: thumbH,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ReaderNavButton extends StatelessWidget {
  const _ReaderNavButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          child: Icon(
            icon,
            color: theme.colorScheme.onSurface,
            size: 28,
            semanticLabel: label,
          ),
        ),
      ),
    );
  }
}

class _SearchFindBar extends StatelessWidget {
  const _SearchFindBar({
    required this.query,
    required this.matchIndex,
    required this.matchCount,
    required this.onPrev,
    required this.onNext,
    required this.onClose,
  });

  final String query;
  final int matchIndex;
  final int matchCount;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            const Icon(Icons.search, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                query,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Text(
              '${matchIndex + 1} / $matchCount',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_up, size: 20),
              onPressed: onPrev,
              tooltip: 'Предыдущее',
            ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_down, size: 20),
              onPressed: onNext,
              tooltip: 'Следующее',
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: onClose,
              tooltip: 'Закрыть',
            ),
          ],
        ),
      ),
    );
  }
}
