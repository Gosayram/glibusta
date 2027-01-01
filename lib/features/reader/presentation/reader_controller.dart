import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart' show DownloadStatusDb;
import '../../../core/errors/failures.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/theme/app_duration.dart';
import '../../../core/utils/debouncer.dart';
import '../../../core/utils/monotonic_id.dart';
import '../../highlights/data/highlight_repository.dart';
import '../../highlights/presentation/highlight_providers.dart';
import '../../reading_stats/data/reading_stats_providers.dart' as rsp;
import '../data/auto_theme_service.dart';
import '../data/book_open_service.dart';
import '../data/book_search_service.dart';
import '../data/parsers/normalized_book.dart';
import '../data/per_book_settings_service.dart';
import '../data/place_keeper.dart';
import '../data/reader_typography_persistence.dart';
import '../domain/reader.dart';
import 'reader_content.dart'
    show
        disposeChapterImagesCache,
        disposeRenderItemsCache,
        evictChapterImages,
        evictChapterRenderItems;
import 'reader_content_helper.dart';
import 'reader_corner_tap.dart';
import 'reader_link_history.dart';
import 'reader_progress_helper.dart';
import 'reader_providers.dart';
import 'reader_two_finger_chapter_gesture.dart';

enum HighlightSelectionMode { idle, startSet }

enum ReaderErrorKind {
  bookMissing('Книга не найдена', Icons.search_off),
  unsupportedFormat('Формат не поддерживается', Icons.block),
  parserTimeout('Превышено время ожидания', Icons.hourglass_empty),
  cacheCorrupted('Повреждённый кеш', Icons.broken_image_outlined),
  invalidEncoding('Ошибка кодировки', Icons.text_fields),
  corruptFile('Файл повреждён', Icons.broken_image_outlined),
  missingContent('Отсутствует содержимое', Icons.article_outlined),
  emptyBook('Пустая книга', Icons.menu_book_outlined),
  unknown('Ошибка открытия книги', Icons.error_outline);

  const ReaderErrorKind(this.defaultTitle, this.icon);
  final String defaultTitle;
  final IconData icon;
}

@immutable
class ReaderState {
  final NormalizedBookMetadata? metadata;
  final Map<int, ReaderChapter> loadedChapters;
  final ReaderLoadingStage? loadingStage;
  final String? errorMessage;
  final ReaderErrorKind? errorKind;
  final String? errorFilePath;
  final String? errorFormat;
  final int? errorFileSize;
  final ReaderPosition currentPosition;
  final bool uiVisible;
  final bool isBottomSheetOpen;
  final double scrollProgress;
  final int estimatedMinutesLeft;
  final int estimatedChapterMinutesLeft;
  final bool isSearchOpen;
  final String? highlightedQuery;
  final int searchMatchCount;
  final int searchMatchIndex;
  final bool isDynamicallyLoading;
  final List<double> checkpoints;
  final int wpm;
  final HighlightSelectionMode highlightMode;
  final int? multiHighlightStartChapter;
  final int? multiHighlightStartParagraph;
  final String? multiHighlightStartText;

  // ignore: prefer_const_constructors_in_immutables
  ReaderState({
    this.metadata,
    Map<int, ReaderChapter> loadedChapters = const {},
    this.loadingStage = ReaderLoadingStage.openingFile,
    this.errorMessage,
    this.errorKind,
    this.errorFilePath,
    this.errorFormat,
    this.errorFileSize,
    ReaderPosition? currentPosition,
    this.uiVisible = true,
    this.isBottomSheetOpen = false,
    this.scrollProgress = 0.0,
    this.estimatedMinutesLeft = 0,
    this.estimatedChapterMinutesLeft = 0,
    this.isSearchOpen = false,
    this.highlightedQuery,
    this.searchMatchCount = 0,
    this.searchMatchIndex = 0,
    this.isDynamicallyLoading = false,
    List<double> checkpoints = const [],
    this.wpm = 200,
    this.highlightMode = HighlightSelectionMode.idle,
    this.multiHighlightStartChapter,
    this.multiHighlightStartParagraph,
    this.multiHighlightStartText,
  }) : loadedChapters = loadedChapters is UnmodifiableMapView
           ? loadedChapters
           : Map.unmodifiable(loadedChapters),
       checkpoints = checkpoints is UnmodifiableListView
           ? checkpoints
           : List.unmodifiable(checkpoints),
       currentPosition = currentPosition ?? ReaderPosition.initial;

  bool get isLoading => loadingStage != null;

  String? get loadingMessage => loadingStage?.message;

  int get chapterCount => metadata?.chapterCount ?? 0;

  ReaderChapter? chapterAt(int index) => loadedChapters[index];

  String chapterTitle(int index) {
    final titles = metadata?.chapterTitles;
    if (titles != null && index >= 0 && index < titles.length) {
      return titles[index];
    }
    return '';
  }

  ReaderState copyWith({
    NormalizedBookMetadata? metadata,
    bool clearMetadata = false,
    Map<int, ReaderChapter>? loadedChapters,
    ReaderLoadingStage? loadingStage,
    bool clearLoadingStage = false,
    String? errorMessage,
    ReaderErrorKind? errorKind,
    bool clearError = false,
    String? errorFilePath,
    String? errorFormat,
    int? errorFileSize,
    ReaderPosition? currentPosition,
    bool? uiVisible,
    bool? isBottomSheetOpen,
    double? scrollProgress,
    int? estimatedMinutesLeft,
    int? estimatedChapterMinutesLeft,
    bool? isSearchOpen,
    String? highlightedQuery,
    bool clearHighlight = false,
    int? searchMatchCount,
    int? searchMatchIndex,
    bool clearSearchMatches = false,
    bool clearLoadingMessage = false,
    bool? isDynamicallyLoading,
    List<double>? checkpoints,
    int? wpm,
    HighlightSelectionMode? highlightMode,
    int? multiHighlightStartChapter,
    bool clearMultiHighlightStart = false,
    int? multiHighlightStartParagraph,
    String? multiHighlightStartText,
  }) {
    return ReaderState(
      metadata: clearMetadata ? null : (metadata ?? this.metadata),
      loadedChapters: loadedChapters ?? this.loadedChapters,
      loadingStage: clearLoadingStage ? null : (loadingStage ?? this.loadingStage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      errorKind: clearError ? null : (errorKind ?? this.errorKind),
      errorFilePath: clearError ? null : (errorFilePath ?? this.errorFilePath),
      errorFormat: clearError ? null : (errorFormat ?? this.errorFormat),
      errorFileSize: clearError ? null : (errorFileSize ?? this.errorFileSize),
      currentPosition: currentPosition ?? this.currentPosition,
      uiVisible: uiVisible ?? this.uiVisible,
      isBottomSheetOpen: isBottomSheetOpen ?? this.isBottomSheetOpen,
      scrollProgress: scrollProgress ?? this.scrollProgress,
      estimatedMinutesLeft: estimatedMinutesLeft ?? this.estimatedMinutesLeft,
      estimatedChapterMinutesLeft: estimatedChapterMinutesLeft ?? this.estimatedChapterMinutesLeft,
      isSearchOpen: isSearchOpen ?? this.isSearchOpen,
      highlightedQuery: clearHighlight ? null : (highlightedQuery ?? this.highlightedQuery),
      searchMatchCount: clearSearchMatches ? 0 : (searchMatchCount ?? this.searchMatchCount),
      searchMatchIndex: clearSearchMatches ? 0 : (searchMatchIndex ?? this.searchMatchIndex),
      isDynamicallyLoading: isDynamicallyLoading ?? this.isDynamicallyLoading,
      checkpoints: checkpoints ?? this.checkpoints,
      wpm: wpm ?? this.wpm,
      highlightMode: highlightMode ?? this.highlightMode,
      multiHighlightStartChapter: clearMultiHighlightStart
          ? null
          : (multiHighlightStartChapter ?? this.multiHighlightStartChapter),
      multiHighlightStartParagraph: clearMultiHighlightStart
          ? null
          : (multiHighlightStartParagraph ?? this.multiHighlightStartParagraph),
      multiHighlightStartText: clearMultiHighlightStart
          ? null
          : (multiHighlightStartText ?? this.multiHighlightStartText),
    );
  }
}

final class ReaderController {
  ReaderController(this._bookId, this._ref)
    : _autoThemeService = _ref.read(autoThemeServiceProvider),
      _logger = _ref.read(appLoggerProvider),
      _db = _ref.read(databaseProvider),
      _sessionStart = _ref.read(rsp.currentSessionStartProvider.notifier) {
    final initial = _ref.read(readerSettingsProvider);
    _mode = initial.mode;
    _eink = initial.eink;
    _hideBarsOnFastScroll = initial.hideBarsOnFastScroll;
    _settingsSub = _ref.listen(readerSettingsProvider, (_, next) {
      _mode = next.mode;
      _eink = next.eink;
      _hideBarsOnFastScroll = next.hideBarsOnFastScroll;
    });
  }

  final String _bookId;
  final Ref _ref;

  final AutoThemeService _autoThemeService;
  final AppLogger _logger;
  // Kept as fields: dispose() still saves progress when _ref cannot be read.
  final AppDatabase _db;
  final rsp.SessionStartNotifier _sessionStart;
  Future<int>? _dbSession;
  ProviderSubscription<ReaderSettings>? _settingsSub;
  ReaderMode _mode = ReaderMode.paginated;
  bool _eink = false;
  bool _hideBarsOnFastScroll = false;
  final _progressDebouncer = Debouncer(delay: AppDuration.readerProgressSave);
  final _chapterLoadDebouncer = Debouncer(delay: const Duration(milliseconds: 200));
  final _sessionStopwatch = Stopwatch();

  /// Time of this opening that is already in the database.
  int _savedSeconds = 0;
  double _sessionWordsRead = 0;
  int _estimatedTotalWords = 0;
  final Map<int, int> _chapterWordCounts = {};
  bool _paused = false;
  Timer? _hideTimer;
  Timer? _minuteTimer;
  Timer? _pageFlushTimer;
  Timer? _autoScrollTimer;
  ScrollController? _scrollController;
  ReaderState _state = ReaderState();
  final _stateController = StreamController<ReaderState>.broadcast();
  final _pageTurns = StreamController<int>.broadcast();
  final autoScrollEnabled = ValueNotifier<bool>(false);
  final autoScrollSpeed = ValueNotifier<double>(50.0);
  bool _disposed = false;
  bool _loaded = false;
  List<BookSearchResult> _searchMatches = const [];
  int _searchMatchIndex = 0;
  int _loadGeneration = 0;
  int _chapterLoadGeneration = 0;
  String _cacheMode = 'unknown';
  bool _isLoadingNextChapter = false;
  double _lastScrollOffset = 0;
  final _linkHistory = ReaderLinkHistory();
  int _accumulatedPages = 0;

  late ReaderContentHelper _content;
  ReaderProgressHelper? _progress;

  ReaderState get state => _state;
  Stream<ReaderState> get stateStream => _stateController.stream;

  /// Page turns (+1 or -1) for the paged layouts: only they know their pages.
  Stream<int> get pageTurns => _pageTurns.stream;

  void dispose() {
    unawaited(Future.microtask(_sessionStart.endSession));
    _loadGeneration++;
    _settingsSub?.close();
    _linkHistory.clear();
    _progressDebouncer.dispose();
    _chapterLoadDebouncer.dispose();
    _hideTimer?.cancel();
    _minuteTimer?.cancel();
    _pageFlushTimer?.cancel();
    _autoScrollTimer?.cancel();
    autoScrollEnabled.dispose();
    autoScrollSpeed.dispose();
    _scrollController?.removeListener(_onScroll);
    _scrollController?.dispose();
    _scrollController = null;
    saveProgress();
    _flushSessionTime();
    _flushPages();
    _disposed = true;
    savePosition();
    disposeChapterImagesCache();
    disposeRenderItemsCache();
    unawaited(WakelockPlus.disable());
    unawaited(_stateController.close());
    unawaited(_pageTurns.close());
  }

  void _beginDbSession() {
    if (_dbSession != null) return;
    _dbSession = _db.bookDao.startSession(_bookId)..ignore();
  }

  void _endDbSession() {
    final session = _dbSession;
    _dbSession = null;
    if (session == null) return;
    unawaited(
      session
          .then(_db.bookDao.endSession)
          .then(
            (_) {},
            onError: (Object e) => _logger.warning('endSession failed: $e', name: 'Reader'),
          ),
    );
  }

  void _flushSessionTime() {
    _endDbSession();
    _sessionStopwatch.stop();
    _saveReadingTime();
    if (_measuredWpm case final wpm?) {
      unawaited(
        _db.readingTimeDao
            .addWpm(_bookId, DateTime.now(), wpm.toDouble())
            .then(
              (_) {},
              onError: (Object e) => _logger.warning('addWpm failed: $e', name: 'Reader'),
            ),
      );
    }
  }

  /// The reading speed of this opening; null until enough was read.
  int? get _measuredWpm {
    final seconds = _savedSeconds + _sessionStopwatch.elapsed.inSeconds;
    if (seconds <= 60 || _sessionWordsRead < 100) return null;
    return (_sessionWordsRead / seconds * 60).round().clamp(50, 800);
  }

  /// Counts the words between the last place and [progress]. Jumps change the
  /// place by themselves, so only reading gets here.
  void _countReadWords(double progress) {
    final part = progress - _state.scrollProgress;
    if (part > 0) _sessionWordsRead += part * _estimatedTotalWords;
  }

  void _updateWpm() {
    final wpm = _measuredWpm;
    if (wpm == null || wpm == _state.wpm) return;
    _updateState(
      _state.copyWith(
        wpm: wpm,
        estimatedMinutesLeft: _estimateMinutesLeft(_state.scrollProgress, wpm: wpm),
        estimatedChapterMinutesLeft: _estimateChapterMinutesLeft(wpm: wpm),
      ),
    );
  }

  /// Written every minute: the time goes to the day it was read on, and the end of
  /// the app without a word loses no more than that.
  void _saveReadingTime() {
    final seconds = _sessionStopwatch.elapsed.inSeconds;
    if (seconds <= 0 || _disposed) return;
    _sessionStopwatch.reset();
    _savedSeconds += seconds;
    unawaited(
      _db.readingTimeDao
          .addReadingTime(_bookId, DateTime.now(), seconds)
          .then(
            (_) {},
            onError: (Object e) => _logger.warning('addReadingTime failed: $e', name: 'Reader'),
          ),
    );
  }

  void _flushPages() {
    if (_accumulatedPages <= 0 || _disposed) return;
    final pages = _accumulatedPages;
    _accumulatedPages = 0;
    unawaited(
      _db.readingTimeDao
          .addPagesRead(_bookId, DateTime.now(), pages)
          .then(
            (_) {},
            onError: (Object e) => _logger.warning('addPagesRead failed: $e', name: 'Reader'),
          ),
    );
  }

  void pauseSession() {
    if (_disposed) return;
    if (_paused) return;
    // Also while the book is loading: its time must not start in the background.
    _paused = true;
    if (!_loaded) return;
    stopAutoScroll();
    _sessionStopwatch.stop();
    _saveReadingTime();
    _endDbSession();
  }

  void resumeSession() {
    if (_disposed) return;
    if (!_paused) return;
    _paused = false;
    if (!_loaded) return;
    _sessionStopwatch.start();
    _beginDbSession();
  }

  void _updateState(ReaderState newState) {
    if (_disposed) return;
    // The system may end the app without a word: the place must be on the disk.
    // The timer is not started anew: quick page turns would put it off for ever.
    if (_loaded &&
        newState.currentPosition != _state.currentPosition &&
        !_progressDebouncer.isActive) {
      _progressDebouncer.call(saveProgress);
    }
    _state = newState;
    if (!_stateController.isClosed) _stateController.add(newState);
  }

  // ── Load ──────────────────────────────────────────────

  Future<void> loadBook() async {
    unawaited(
      Future.microtask(_sessionStart.startSession),
    );
    final loadGeneration = ++_loadGeneration;
    _chapterLoadGeneration++;
    _loaded = false;
    _sessionWordsRead = 0;
    _estimatedTotalWords = 0;
    _cacheMode = 'unknown';
    _lastScrollOffset = 0;
    _hideTimer?.cancel();
    _minuteTimer?.cancel();
    _minuteTimer = null;
    _scrollController?.removeListener(_onScroll);
    _scrollController?.dispose();
    _scrollController = null;
    _updateState(
      _state.copyWith(
        clearMetadata: true,
        loadedChapters: const {},
        loadingStage: ReaderLoadingStage.openingFile,
        clearError: true,
        currentPosition: ReaderPosition.initial,
        scrollProgress: 0,
        estimatedMinutesLeft: 0,
        estimatedChapterMinutesLeft: 0,
        clearHighlight: true,
        isDynamicallyLoading: false,
        checkpoints: const [],
        wpm: 200,
      ),
    );

    final service = _ref.read(bookOpenServiceProvider);
    final db = _db;
    _content = ReaderContentHelper(service, _bookId, _logger);
    _progress = ReaderProgressHelper(db, _bookId, _logger);

    try {
      _updateState(_state.copyWith(loadingStage: ReaderLoadingStage.readingMetadata));
      final meta = await _content.loadMetadata(onCacheMode: (mode) => _cacheMode = mode);
      if (!_isActiveLoad(loadGeneration)) return;

      // Apply per-book settings if available
      await _applyPerBookSettings(deviceClass: _layoutDeviceClass);

      // MD-11.4: auto dark theme for manga/comics
      if (!_isActiveLoad(loadGeneration)) return;
      final settings = _ref.read(readerSettingsProvider);
      if (!settings.eink) {
        _autoMangaTheme(meta);
      }

      // MD-11.3: auto font by genre
      unawaited(_autoGenreFont(_bookId));

      _updateState(_state.copyWith(loadingStage: ReaderLoadingStage.loadingChapters));
      final savedPosition = await _progress!.loadSavedPosition(meta.chapterCount);
      if (!_isActiveLoad(loadGeneration)) return;

      _updateState(
        _state.copyWith(
          metadata: meta,
          currentPosition: savedPosition.clamp(chapterCount: meta.chapterCount),
          clearHighlight: true,
        ),
      );

      if (meta.chapterCount == 0) {
        if (!_isActiveLoad(loadGeneration)) return;
        _updateState(
          _state.copyWith(
            clearLoadingStage: true,
            errorKind: ReaderErrorKind.emptyBook,
            errorMessage: BookOpenError.emptyBook.userMessage,
          ),
        );
        return;
      }

      _scrollController?.removeListener(_onScroll);
      _scrollController?.dispose();
      _scrollController = ScrollController()..addListener(_onScroll);

      await _ensureChaptersLoaded(savedPosition.chapterIndex);
      if (!_isActiveLoad(loadGeneration)) return;
      _loaded = true;
      if (!_paused) {
        _sessionStopwatch.start();
        _beginDbSession();
      }
      _updateState(_state.copyWith(clearLoadingStage: true, clearError: true));

      if (settings.restoreLastPosition && savedPosition.progressPercent > 0) {
        _restoreSavedPosition(savedPosition);
      }

      final loadedWords = _content.computeTotalWords(_state.loadedChapters);
      final loadedCount = _state.loadedChapters.length;
      final totalCount = _state.chapterCount;
      _estimatedTotalWords = loadedCount > 0 && totalCount > loadedCount
          ? (loadedWords / loadedCount * totalCount).round()
          : loadedWords;
      _rebuildChapterWordCounts();
      _updateState(
        _state.copyWith(
          estimatedMinutesLeft: _estimateMinutesLeft(
            _progressForPosition(_state.currentPosition),
          ),
          estimatedChapterMinutesLeft: _estimateChapterMinutesLeft(),
        ),
      );

      if (!settings.eink) _checkAutoTheme();
      _minuteTimer = Timer.periodic(AppDuration.autoThemeCheck, (_) {
        _saveReadingTime();
        _updateWpm();
        if (!settings.eink) _checkAutoTheme();
      });
      if (settings.mode == ReaderMode.focus) {
        hideUi();
      } else {
        _startHideTimer();
      }
      _applyWakeLock();
    } on TimeoutException {
      if (!_isActiveLoad(loadGeneration)) return;
      _updateState(
        _state.copyWith(
          clearLoadingStage: true,
          errorKind: ReaderErrorKind.parserTimeout,
          errorMessage:
              'Открытие книги заняло слишком много времени.\n'
              'Возможно, файл повреждён или слишком большой.\n'
              'Попробуйте повторить.',
        ),
      );
    } on Object catch (e) {
      if (!_isActiveLoad(loadGeneration)) return;
      await _handleLoadError(e, loadGeneration: loadGeneration);
    }
  }

  bool _isActiveLoad(int loadGeneration) {
    return !_disposed && loadGeneration == _loadGeneration;
  }

  ReaderMode get effectiveMode => _mode;

  static ReaderErrorKind _classifyError(Object error) => switch (error) {
    BookMissingFailure() => ReaderErrorKind.bookMissing,
    UnsupportedFormatFailure() => ReaderErrorKind.unsupportedFormat,
    ParserTimeoutFailure() => ReaderErrorKind.parserTimeout,
    CacheCorruptedFailure() => ReaderErrorKind.cacheCorrupted,
    InvalidEncodingFailure() => ReaderErrorKind.invalidEncoding,
    CorruptFileFailure() => ReaderErrorKind.corruptFile,
    MissingContentFailure() => ReaderErrorKind.missingContent,
    TimeoutException() => ReaderErrorKind.parserTimeout,
    _ => ReaderErrorKind.unknown,
  };

  static String _userFriendlyMessage(Object error, ReaderErrorKind kind) {
    return switch (error) {
      CorruptFileFailure() => BookOpenError.corruptFile.userMessage,
      MissingContentFailure() => BookOpenError.missingContent.userMessage,
      _ => error.toString(),
    };
  }

  Future<void> _handleLoadError(Object e, {required int loadGeneration}) async {
    final errorKind = _classifyError(e);
    String? filePath;
    String? format;
    int? fileSize;
    try {
      final db = _db;
      final rows = await (db.select(db.downloads)..where((d) => d.bookId.equals(_bookId))).get();
      for (final row in rows) {
        if (row.status == DownloadStatusDb.completed) {
          filePath = row.targetPath;
          format = row.format;
          if (filePath != null && filePath.isNotEmpty) {
            final file = File(filePath);
            if (await file.exists()) {
              fileSize = await file.length();
            }
          }
          break;
        }
      }
    } on Object catch (e) {
      _logger.warning(
        'Download lookup failed during error recovery: $e',
        name: 'Reader',
        error: e,
      );
    }
    if (!_isActiveLoad(loadGeneration)) return;
    _updateState(
      _state.copyWith(
        clearLoadingStage: true,
        errorKind: errorKind,
        errorMessage: _userFriendlyMessage(e, errorKind),
        errorFilePath: filePath,
        errorFormat: format,
        errorFileSize: fileSize,
      ),
    );
  }

  // ── Chapter windowing ─────────────────────────────────

  /// Called when the paginated reader swipes to a new page.
  /// Triggers chapter loading for the page's chapter + eviction of distant ones.
  void handlePageChanged(int chapterIndex) {
    if (_disposed || _state.chapterCount == 0) return;
    final clamped = chapterIndex.clamp(0, _state.chapterCount - 1);
    final chapterChanged = clamped != _state.currentPosition.chapterIndex;

    _accumulatedPages++;
    _pageFlushTimer?.cancel();
    _pageFlushTimer = Timer(const Duration(seconds: 30), _flushPages);

    if (chapterChanged) {
      final progress = _chapterProgress(clamped);
      _countReadWords(progress);
      _updateState(
        _state.copyWith(
          currentPosition: _state.currentPosition.copyWith(
            chapterIndex: clamped,
            progressPercent: progress,
          ),
          scrollProgress: progress,
          estimatedMinutesLeft: _estimateMinutesLeft(progress),
        ),
      );
    }
    _chapterLoadDebouncer.call(() {
      if (_disposed) return;
      unawaited(_ensureChaptersLoaded(clamped));
      _evictDistantChapters(clamped);
    });
  }

  /// Records the block shown by the focus and paged layouts so reopening and
  /// switching layouts preserve the paragraph the reader was on.
  void handleFocusPositionChanged(int chapterIndex, int paragraphIndex, {double part = 0}) {
    if (_disposed || _state.chapterCount == 0) return;
    final clampedChapter = chapterIndex.clamp(0, _state.chapterCount - 1);
    final clampedParagraph = paragraphIndex < 0 ? 0 : paragraphIndex;
    if (clampedChapter == _state.currentPosition.chapterIndex &&
        clampedParagraph == _state.currentPosition.paragraphIndex &&
        part * 100 == _state.currentPosition.localOffset) {
      return;
    }
    final progress = _progressAt(clampedChapter, clampedParagraph + part);
    _countReadWords(progress);
    final position = _state.currentPosition.copyWith(
      chapterIndex: clampedChapter,
      paragraphIndex: clampedParagraph,
      localOffset: part * 100,
      progressPercent: progress,
    );
    _updateState(
      _state.copyWith(
        currentPosition: position,
        scrollProgress: progress,
        estimatedMinutesLeft: _estimateMinutesLeft(progress),
        estimatedChapterMinutesLeft: _estimateChapterMinutesLeft(position: position),
      ),
    );
    _chapterLoadDebouncer.call(() {
      if (_disposed) return;
      unawaited(_ensureChaptersLoaded(clampedChapter));
      _evictDistantChapters(clampedChapter);
    });
    // Without waiting for a pause in scrolling.
    if (effectiveMode == ReaderMode.continuous) unawaited(_loadNextChapter());
  }

  Future<void> _ensureChaptersLoaded(int centerIndex) async {
    final generation = ++_chapterLoadGeneration;
    if (_loaded && !_state.isLoading) {
      _updateState(_state.copyWith(isDynamicallyLoading: true));
    }
    try {
      final updated = await _content.ensureChaptersLoaded(
        centerIndex,
        _state.loadedChapters,
        chapterCount: _state.chapterCount,
      );
      // Discard stale results if a newer chapter load superseded this one.
      if (_disposed || generation != _chapterLoadGeneration) return;
      // Chapter loading captures the current window before awaiting I/O.  Evict
      // again after that work completes so the captured, now-distant chapters
      // cannot be reintroduced after the eager eviction in [handlePageChanged].
      // ponytail: use same continuous-mode eviction policy as the caller —
      // the default narrow window would re-evict chapters that continuous
      // mode intends to keep, causing reload thrash on back-scroll.
      final isContinuous = effectiveMode == ReaderMode.continuous;
      final windowed = ReaderContentHelper.evictDistantChapters(
        centerIndex,
        updated,
        keepAllBefore: isContinuous,
      );
      if (!identical(windowed, _state.loadedChapters)) {
        final evictedKeys = _state.loadedChapters.keys.where((k) => !windowed.containsKey(k));
        evictChapterImages(evictedKeys);
        evictChapterRenderItems(evictedKeys);
        _updateState(_state.copyWith(loadedChapters: windowed, isDynamicallyLoading: false));
        _rebuildChapterWordCounts();
        _updateState(
          _state.copyWith(estimatedChapterMinutesLeft: _estimateChapterMinutesLeft()),
        );
      } else {
        _updateState(_state.copyWith(isDynamicallyLoading: false));
      }
    } on Object catch (error, stackTrace) {
      if (_disposed || generation != _chapterLoadGeneration) return;
      if (!_loaded) rethrow;
      _logger.warning(
        'Failed to load chapter window around $centerIndex',
        name: 'Reader',
        error: error,
        st: stackTrace,
      );
      _updateState(_state.copyWith(isDynamicallyLoading: false));
    }
  }

  void _evictDistantChapters(int centerIndex) {
    final isContinuous = effectiveMode == ReaderMode.continuous;
    final updated = ReaderContentHelper.evictDistantChapters(
      centerIndex,
      _state.loadedChapters,
      keepFrom: isContinuous ? 0 : null,
      keepAllBefore: isContinuous,
    );
    if (updated.length != _state.loadedChapters.length) {
      final evictedKeys = _state.loadedChapters.keys.where((k) => !updated.containsKey(k));
      evictChapterImages(evictedKeys);
      evictChapterRenderItems(evictedKeys);
      _updateState(_state.copyWith(loadedChapters: updated));
    }
  }

  Future<void> _loadNextChapter() async {
    if (_disposed || _isLoadingNextChapter || _state.chapterCount == 0) return;
    final loaded = _state.loadedChapters;
    if (loaded.isEmpty) return;
    final lastLoadedIndex = loaded.keys.reduce((a, b) => a > b ? a : b);
    final nextIndex = lastLoadedIndex + 1;
    if (nextIndex >= _state.chapterCount) return;
    if (lastLoadedIndex > _state.currentPosition.chapterIndex + 1) return;
    if (loaded.containsKey(nextIndex)) return;

    final generation = _loadGeneration;
    _isLoadingNextChapter = true;
    try {
      final service = _ref.read(bookOpenServiceProvider);
      final chapter = await service.loadChapter(_bookId, nextIndex);
      if (_disposed || generation != _loadGeneration || chapter == null) return;
      final merged = Map<int, ReaderChapter>.from(_state.loadedChapters);
      merged[nextIndex] = chapter;
      _updateState(_state.copyWith(loadedChapters: merged));
    } on Object catch (e) {
      if (_disposed) return;
      _logger.warning(
        'Seamless scroll: failed to load chapter $nextIndex',
        name: 'Reader',
        error: e,
      );
    } finally {
      _isLoadingNextChapter = false;
    }
  }

  // ── Scroll / progress ─────────────────────────────────

  ScrollController get scrollController {
    if (_disposed) return _scrollController ?? ScrollController();
    _scrollController ??= ScrollController()..addListener(_onScroll);
    return _scrollController!;
  }

  void startAutoScroll() {
    if (_disposed) return;
    if (_mode != ReaderMode.continuous) return;
    if (_scrollController == null || !_scrollController!.hasClients) return;
    autoScrollEnabled.value = true;
    _autoScrollTimer?.cancel();
    var lastTick = DateTime.now();
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      try {
        if (_disposed || _scrollController == null || !_scrollController!.hasClients) {
          stopAutoScroll();
          return;
        }
        final now = DateTime.now();
        final dt = now.difference(lastTick).inMicroseconds / 1000000.0;
        lastTick = now;
        final clampedDt = dt < 0.1 ? dt : 0.1; // ponytail: cap at 100ms to survive GC pauses
        final current = _scrollController!.offset;
        final max = _scrollController!.position.maxScrollExtent;
        if (current >= max) {
          stopAutoScroll();
          return;
        }
        unawaited(_scrollController!.position.moveTo(current + autoScrollSpeed.value * clampedDt));
      } on Object {
        stopAutoScroll();
      }
    });
  }

  void stopAutoScroll() {
    if (_disposed) return;
    autoScrollEnabled.value = false;
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
  }

  void updateAutoScrollSpeed(double speed) {
    autoScrollSpeed.value = speed.clamp(10.0, 300.0);
  }

  void scrollToTop() {
    if (_disposed) return;
    stopAutoScroll();
    jumpToProgress(0);
  }

  String get sessionTimeLabel {
    final elapsed = _savedSeconds + _sessionStopwatch.elapsed.inSeconds;
    if (elapsed < 60) return '$elapsed с';
    final hours = elapsed ~/ 3600;
    final minutes = (elapsed % 3600) ~/ 60;
    if (hours > 0) return '$hours ч $minutes мин';
    return '$minutes мин';
  }

  void _onScroll() {
    if (_scrollController == null || !_scrollController!.hasClients) return;
    if (_hideBarsOnFastScroll && !_eink && _state.uiVisible) {
      final currentOffset = _scrollController!.offset;
      final delta = (currentOffset - _lastScrollOffset).abs();
      _lastScrollOffset = currentOffset;
      if (delta > 30) {
        _updateState(_state.copyWith(uiVisible: false));
      }
    }
  }

  ReaderPosition _positionFromProgress(double progress) {
    final total = _state.chapterCount;
    if (total == 0) {
      return ReaderPosition(
        bookId: _bookId,
        chapterIndex: 0,
        paragraphIndex: 0,
        updatedAt: DateTime.now(),
      );
    }
    final estimate = ReaderContentHelper.estimatePositionFromProgress(
      progress: progress,
      chapterCount: total,
      loadedChapters: _state.loadedChapters,
      chapterBlocks: _state.metadata?.chapterBlocks ?? const [],
    );
    return ReaderPosition(
      bookId: _bookId,
      chapterIndex: estimate.chapterIndex,
      paragraphIndex: estimate.paragraphIndex,
      progressPercent: progress,
      contentHash: _state.currentPosition.contentHash,
      updatedAt: DateTime.now(),
    );
  }

  double _chapterProgress(int chapterIndex) {
    if (_state.chapterCount <= 1) return _state.scrollProgress;
    return _progressAt(chapterIndex, 0);
  }

  /// Where each chapter begins in the book, for the marks of the progress slider.
  List<double> get chapterStarts {
    final count = _state.chapterCount;
    final blocks = _state.metadata?.chapterBlocks ?? const <int>[];
    final total = blocks.sum;
    if (total == 0 || blocks.length != count) {
      return [for (var i = 0; i < count; i++) i / count];
    }
    final starts = <double>[];
    var before = 0;
    for (final chapter in blocks) {
      starts.add(before / total);
      before += chapter;
    }
    return starts;
  }

  /// Like [_chapterProgress], but also counts the way through the chapter.
  double _progressAt(int chapterIndex, num paragraphIndex) {
    final counts = _state.metadata?.chapterBlocks ?? const <int>[];
    final blocks =
        _state.loadedChapters[chapterIndex]?.blocks.length ??
        counts.elementAtOrNull(chapterIndex) ??
        0;
    final withinChapter = blocks > 1 ? (paragraphIndex / (blocks - 1)).clamp(0.0, 1.0) : 0.0;
    final total = counts.sum;
    // A cache of an older version does not know the length of the chapters.
    if (total == 0 || counts.length != _state.chapterCount) {
      return ((chapterIndex + withinChapter) / _state.chapterCount).clamp(0.0, 1.0);
    }
    final before = counts.take(chapterIndex).sum;
    return ((before + withinChapter * counts[chapterIndex]) / total).clamp(0.0, 1.0);
  }

  /// The last page starts with a paragraph that is not the last one, so the
  /// layout has to say that the book is finished.
  void handleEndReached() {
    if (_disposed || _state.scrollProgress >= 1) return;
    _countReadWords(1);
    _updateState(
      _state.copyWith(
        currentPosition: _state.currentPosition.copyWith(progressPercent: 1),
        scrollProgress: 1,
        estimatedMinutesLeft: 0,
      ),
    );
  }

  double _progressForPosition(ReaderPosition position) {
    if (position.progressPercent > 0) return position.progressPercent.clamp(0.0, 1.0);
    return _chapterProgress(position.chapterIndex);
  }

  int _estimateMinutesLeft(double progress, {int? wpm}) {
    if (_estimatedTotalWords <= 0) return 0;
    final remainingWords = (_estimatedTotalWords * (1 - progress.clamp(0.0, 1.0))).ceil();
    if (remainingWords == 0) return 0;
    return (remainingWords / (wpm ?? _state.wpm)).ceil();
  }

  int _estimateChapterMinutesLeft({int? wpm, ReaderPosition? position}) {
    final effectiveWpm = wpm ?? _state.wpm;
    if (effectiveWpm <= 0 || _state.chapterCount == 0) return 0;
    final place = position ?? _state.currentPosition;
    final ch = place.chapterIndex;
    final totalBlocks = _state.loadedChapters[ch]?.blocks.length ?? 0;
    final para = place.paragraphIndex.clamp(
      0,
      totalBlocks > 0 ? totalBlocks - 1 : 0,
    );
    final chapterWords = _chapterWordCounts[ch] ?? 0;
    final intraProgress = totalBlocks > 0 ? para / totalBlocks : 0.0;
    final remainingWords = (chapterWords * (1.0 - intraProgress)).ceil();
    if (remainingWords <= 0) return 0;
    return (remainingWords / effectiveWpm).ceil();
  }

  static final _wordPattern = RegExp(r'\S+');

  void _rebuildChapterWordCounts() {
    _chapterWordCounts.clear();
    for (final entry in _state.loadedChapters.entries) {
      var words = 0;
      for (final block in entry.value.blocks) {
        words += _wordPattern.allMatches(block.text).length;
      }
      _chapterWordCounts[entry.key] = words;
    }
  }

  /// The book was finished before: opening it again must not finish it at once.
  bool reopenedAtEnd = false;

  void _restoreSavedPosition(ReaderPosition position) {
    reopenedAtEnd = position.progressPercent >= 0.99;
    // The saved number may come from an older way of counting: the place is what counts.
    final progress = reopenedAtEnd
        ? position.progressPercent
        : _progressAt(
            position.chapterIndex,
            position.paragraphIndex + position.localOffset / 100,
          );
    _updateState(
      _state.copyWith(
        currentPosition: position.copyWith(progressPercent: progress),
        scrollProgress: progress,
      ),
    );
  }

  void saveProgress() {
    if (!_loaded) return;
    final loadedCount = _state.loadedChapters.length;
    final loadedBlocks = _state.loadedChapters.values.fold<int>(
      0,
      (sum, ch) => sum + ch.blocks.length,
    );
    // ponytail: estimate total from average of loaded chapters
    final known = _state.metadata?.chapterBlocks.sum ?? 0;
    final totalBlocks = known > 0
        ? known
        : loadedCount > 0
        ? (loadedBlocks / loadedCount * _state.chapterCount).round()
        : loadedBlocks;
    _progress?.saveProgress(_state.currentPosition, totalBlocks);
  }

  void savePosition() {
    if (_state.currentPosition == ReaderPosition.initial) return;
    _progress?.savePosition(_state.currentPosition);
  }

  void saveCheckpoint() {
    final p = _state.scrollProgress;
    final existing = _state.checkpoints;
    // Deduplicate: remove checkpoint within 2% of current position
    final filtered = existing.where((c) => (c - p).abs() > 0.02).toList()
      ..add(p)
      ..sort();
    _updateState(_state.copyWith(checkpoints: filtered));
  }

  void navigateToCheckpoint(double progress) {
    jumpToProgress(progress);
    // Remove the checkpoint after navigating to it (single-use)
    final filtered = _state.checkpoints.where((c) => (c - progress).abs() > 0.02).toList();
    _updateState(_state.copyWith(checkpoints: filtered));
  }

  bool get hasCheckpointAhead {
    final p = _state.scrollProgress;
    return _state.checkpoints.any((c) => c > p + 0.02);
  }

  bool get hasCheckpointBehind {
    final p = _state.scrollProgress;
    return _state.checkpoints.any((c) => c < p - 0.02);
  }

  void navigateToNearestCheckpoint({required bool forward}) {
    final p = _state.scrollProgress;
    final sorted = List<double>.from(_state.checkpoints)..sort();
    if (forward) {
      final next = sorted.where((c) => c > p + 0.02).firstOrNull;
      if (next != null) navigateToCheckpoint(next);
    } else {
      final prev = sorted.where((c) => c < p - 0.02).lastOrNull;
      if (prev != null) navigateToCheckpoint(prev);
    }
  }

  // ── Navigation ────────────────────────────────────────

  /// Moves to the adjacent chapter without treating a reflow chapter as a page.
  ///
  /// This is deliberately independent from [scrollToNext] and
  /// [scrollToPrevious], whose continuous-mode behavior is viewport scrolling.
  void navigateToAdjacentChapter({required TwoFingerChapterDirection direction}) {
    if (_disposed || _state.chapterCount == 0) return;

    final current = _state.currentPosition.chapterIndex;
    final delta = switch (direction) {
      TwoFingerChapterDirection.previous => -1,
      TwoFingerChapterDirection.next => 1,
    };
    final target = (current + delta).clamp(0, _state.chapterCount - 1);
    if (target == current) return;

    final progress = _chapterProgress(target);
    _updateState(
      _state.copyWith(
        currentPosition: _state.currentPosition.copyWith(
          chapterIndex: target,
          paragraphIndex: 0,
          localOffset: 0,
          progressPercent: progress,
        ),
        scrollProgress: progress,
        estimatedMinutesLeft: _estimateMinutesLeft(progress),
        estimatedChapterMinutesLeft: _estimateChapterMinutesLeft(
          position: _state.currentPosition.copyWith(chapterIndex: target, paragraphIndex: 0),
        ),
      ),
    );
    unawaited(_ensureChaptersLoaded(target));
    _evictDistantChapters(target);
  }

  void scrollToNext() {
    if (_disposed || _state.chapterCount == 0) return;
    final mode = effectiveMode;
    if (mode == ReaderMode.paginated || _state.metadata!.isFixedLayout) {
      _pageTurns.add(1);
      return;
    }
    if (mode == ReaderMode.focus) {
      _advanceFocusParagraph(direction: 1);
      return;
    }
    if (mode == ReaderMode.rsvp) return; // RSVP handles its own play/pause
    if (_scrollController == null || !_scrollController!.hasClients) return;
    final maxScroll = _scrollController!.position.maxScrollExtent;
    final currentScroll = _scrollController!.offset;
    final viewportHeight = _scrollController!.position.viewportDimension;
    final nextOffset = currentScroll + viewportHeight * 0.8;
    if (currentScroll >= maxScroll && _state.loadedChapters.containsKey(_state.chapterCount - 1)) {
      handleEndReached();
      return;
    }
    // The offsets above the paragraph that was opened are negative.
    _scrollController!.animateTo(
      nextOffset.clamp(_scrollController!.position.minScrollExtent, maxScroll),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _advanceFocusParagraph({required int direction}) {
    final ch = _state.currentPosition.chapterIndex;
    final para = _state.currentPosition.paragraphIndex;
    var newCh = ch;
    var newPara = para + direction;

    // Check bounds within current chapter
    final chapter = _state.loadedChapters[ch];
    if (chapter != null) {
      if (newPara < 0 && ch > 0) {
        // Go to previous chapter's last paragraph
        newCh = ch - 1;
        final prev = _state.loadedChapters[newCh];
        newPara = prev != null ? prev.blocks.length - 1 : 0;
        if (newPara < 0) newPara = 0;
      } else if (newPara >= (chapter.blocks.length)) {
        // Go to next chapter's first paragraph
        if (ch + 1 < _state.chapterCount) {
          newCh = ch + 1;
          newPara = 0;
        } else {
          newPara = chapter.blocks.length - 1;
          if (newPara < 0) newPara = 0;
        }
      }
    } else {
      newPara = newPara.clamp(0, 0);
    }

    handleFocusPositionChanged(newCh, newPara);
  }

  void scrollToPrevious() {
    if (_disposed || _state.chapterCount == 0) return;
    final mode = effectiveMode;
    if (mode == ReaderMode.paginated || _state.metadata!.isFixedLayout) {
      _pageTurns.add(-1);
      return;
    }
    if (mode == ReaderMode.focus) {
      _advanceFocusParagraph(direction: -1);
      return;
    }
    if (mode == ReaderMode.rsvp) return; // RSVP handles its own navigation
    if (_scrollController == null || !_scrollController!.hasClients) return;
    final currentScroll = _scrollController!.offset;
    final viewportHeight = _scrollController!.position.viewportDimension;
    final prevOffset = currentScroll - viewportHeight * 0.8;
    _scrollController!.animateTo(
      math.max(prevOffset, _scrollController!.position.minScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void jumpToPosition(ReaderPosition position) {
    final total = _state.chapterCount;
    if (total == 0) return;
    final target = position.clamp(chapterCount: total);
    // Bookmarks and search results do not know how far in the book they are.
    final progress = target.progressPercent >= 1
        ? 1.0
        : _progressAt(target.chapterIndex, target.paragraphIndex + target.localOffset / 100);
    final clamped = target.copyWith(progressPercent: progress);
    _updateState(
      _state.copyWith(
        currentPosition: clamped,
        scrollProgress: progress,
        estimatedMinutesLeft: _estimateMinutesLeft(progress),
        estimatedChapterMinutesLeft: _estimateChapterMinutesLeft(position: clamped),
      ),
    );
    unawaited(_ensureChaptersLoaded(clamped.chapterIndex));
    _evictDistantChapters(clamped.chapterIndex);
  }

  /// Applies a navigation target once the book metadata and its initial
  /// chapter window are ready. This keeps navigation from a persisted
  /// bookmark independent of the book's ordinary last-read position.
  Future<void> jumpToPositionWhenReady(ReaderPosition position) async {
    try {
      if (_state.isLoading) {
        await stateStream.firstWhere((state) => !state.isLoading);
      }
    } on Object {
      return;
    }
    if (_disposed || _state.errorMessage != null || _state.chapterCount == 0) return;
    final left = _state.currentPosition;
    if (left.chapterIndex != position.chapterIndex ||
        left.paragraphIndex != position.paragraphIndex) {
      pushLinkPosition(); // «Назад» leads to where the book was left.
    }
    jumpToPosition(position);
  }

  bool get hasLinkBack => _linkHistory.canGoBack;
  bool get hasLinkForward => _linkHistory.canGoForward;

  void pushLinkPosition() {
    _linkHistory.pushOrigin(_state.currentPosition);
  }

  bool popLinkPosition() {
    final position = _linkHistory.goBack(_state.currentPosition);
    if (position == null) return false;
    jumpToPosition(position);
    return true;
  }

  bool forwardLinkPosition() {
    final position = _linkHistory.goForward(_state.currentPosition);
    if (position == null) return false;
    jumpToPosition(position);
    return true;
  }

  void jumpToProgress(double progress) {
    final bounded = progress.clamp(0.0, 1.0);
    final position = _positionFromProgress(bounded);
    _updateState(
      _state.copyWith(currentPosition: position, scrollProgress: bounded),
    );
    unawaited(_ensureChaptersLoaded(position.chapterIndex));
    _evictDistantChapters(position.chapterIndex);
  }

  // ── Gestures ──────────────────────────────────────────

  void handleTap(TapUpDetails details, Size size) {
    final settings = _ref.read(readerSettingsProvider);
    final cornerAction = cornerTapActionAt(
      settings: settings,
      // The size is the one of the screen; the text column may be narrower.
      position: details.globalPosition,
      size: size,
    );
    if (cornerAction != null && cornerAction != CornerTapAction.inherit) {
      switch (cornerAction) {
        case CornerTapAction.previousPage:
          scrollToPrevious();
        case CornerTapAction.nextPage:
          scrollToNext();
        case CornerTapAction.toggleUi:
          toggleUi();
        case CornerTapAction.addBookmark:
          addBookmark();
        case CornerTapAction.disabled:
        case CornerTapAction.inherit:
          break;
      }
      return;
    }

    // The text that scrolls is moved by the finger: a tap would lose the line.
    if (!settings.tapTurnsPages || effectiveMode == ReaderMode.continuous) {
      toggleUi();
      return;
    }

    final width = size.width;
    final x = details.globalPosition.dx;
    final zoneWidth = (width * settings.tapZoneWidth).clamp(
      48.0,
      double.infinity,
    ); // MD-24.3: 48dp min

    final leftAction = isRtl ? scrollToNext : scrollToPrevious;
    final rightAction = isRtl ? scrollToPrevious : scrollToNext;

    if (x < zoneWidth) {
      leftAction();
    } else if (x > width - zoneWidth) {
      rightAction();
    } else {
      toggleUi();
    }
  }

  /// LW-7.2: RTL swap — in manga RTL, left=next, right=prev
  bool get isRtl => switch (_ref.read(readerSettingsProvider).textDirection) {
    ReaderTextDirection.rtl => true,
    ReaderTextDirection.auto => _state.metadata?.metadata?['textDirection'] == 'rtl',
    _ => false,
  };

  void handleDoubleTap() {
    final settings = _ref.read(readerSettingsProvider);
    switch (settings.doubleTapAction) {
      case DoubleTapAction.toggleUI:
        toggleUi();
        break;
      case DoubleTapAction.addBookmark:
        addBookmark();
        break;
      case DoubleTapAction.searchInBook:
        toggleSearch();
        break;
      case DoubleTapAction.disabled:
        break;
    }
  }

  void handleLongPress() {
    final settings = _ref.read(readerSettingsProvider);
    switch (settings.longPressAction) {
      case LongPressAction.selectText:
        break;
      case LongPressAction.addBookmark:
        addBookmark();
        break;
      case LongPressAction.openMenu:
        toggleUi();
        break;
      case LongPressAction.disabled:
        break;
    }
  }

  void handleCornerLongPress(CornerLongPressAction action) {
    switch (action) {
      case CornerLongPressAction.previousPage:
        scrollToPrevious();
      case CornerLongPressAction.nextPage:
        scrollToNext();
      case CornerLongPressAction.toggleUi:
        toggleUi();
      case CornerLongPressAction.addBookmark:
        addBookmark();
      case CornerLongPressAction.disabled:
      case CornerLongPressAction.inherit:
        break;
    }
  }

  // ── UI state ──────────────────────────────────────────

  void toggleUi() {
    _updateState(_state.copyWith(uiVisible: !_state.uiVisible));
    if (_state.uiVisible) _startHideTimer();
  }

  /// Removes reader chrome until the reader explicitly requests it again.
  ///
  /// Focus mode uses this both when a book opens and when the user switches
  /// into the mode, so its reading surface starts without persistent controls.
  void hideUi() {
    _hideTimer?.cancel();
    if (_state.uiVisible) {
      _updateState(_state.copyWith(uiVisible: false));
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    if (_disposed || _autoHideSuspended) return;
    final delay = _ref.read(readerSettingsProvider).autoHideDelay;
    if (delay <= 0) return;
    _hideTimer = Timer(Duration(seconds: delay), () {
      if (!_state.isBottomSheetOpen) {
        _updateState(_state.copyWith(uiVisible: false));
      }
    });
  }

  /// A finger on the panels keeps them: they count the time from the last touch.
  void holdUi() => _hideTimer?.cancel();

  void releaseUi() {
    if (_state.uiVisible && !_state.isBottomSheetOpen) _startHideTimer();
  }

  void onBottomSheetOpen() {
    _updateState(_state.copyWith(isBottomSheetOpen: true));
    _hideTimer?.cancel();
  }

  void onBottomSheetClose() {
    _updateState(_state.copyWith(isBottomSheetOpen: false));
    _startHideTimer();
  }

  /// Keeps reader chrome visible while a system accessibility service is
  /// navigating it. The caller resumes the ordinary timeout when that service
  /// no longer requests accessible navigation.
  void setAutoHideSuspended(bool suspended) {
    if (_autoHideSuspended == suspended) return;
    _autoHideSuspended = suspended;
    if (suspended) {
      _hideTimer?.cancel();
    } else if (_state.uiVisible && !_state.isBottomSheetOpen) {
      _startHideTimer();
    }
  }

  bool _autoHideSuspended = false;

  void toggleSearch() {
    final shouldOpen = !_state.isSearchOpen;
    _updateState(_state.copyWith(isSearchOpen: shouldOpen, clearHighlight: shouldOpen));
  }

  void closeSearch() {
    _updateState(
      _state.copyWith(isSearchOpen: false, clearHighlight: true, clearSearchMatches: true),
    );
    _searchMatches = const [];
    _searchMatchIndex = 0;
  }

  void highlightSearchQuery(String query) {
    final trimmed = query.trim();
    _updateState(
      _state.copyWith(
        highlightedQuery: trimmed.isEmpty ? null : trimmed,
        clearHighlight: trimmed.isEmpty,
      ),
    );
  }

  void setSearchMatches(List<BookSearchResult> matches, int currentIndex) {
    _searchMatches = List.unmodifiable(matches);
    if (matches.isEmpty) {
      _searchMatchIndex = 0;
      _updateState(
        _state.copyWith(searchMatchCount: 0, searchMatchIndex: 0),
      );
      return;
    }
    _searchMatchIndex = currentIndex.clamp(0, matches.length - 1);
    _updateState(
      _state.copyWith(
        searchMatchCount: matches.length,
        searchMatchIndex: _searchMatchIndex,
      ),
    );
  }

  void nextSearchMatch() {
    if (_searchMatches.isEmpty) return;
    _searchMatchIndex = (_searchMatchIndex + 1) % _searchMatches.length;
    _jumpToSearchMatch();
  }

  void prevSearchMatch() {
    if (_searchMatches.isEmpty) return;
    _searchMatchIndex = (_searchMatchIndex - 1 + _searchMatches.length) % _searchMatches.length;
    _jumpToSearchMatch();
  }

  void clearSearchHighlight() {
    _searchMatches = const [];
    _searchMatchIndex = 0;
    _updateState(_state.copyWith(clearHighlight: true, clearSearchMatches: true));
  }

  void _jumpToSearchMatch() {
    if (_searchMatches.isEmpty || _searchMatchIndex >= _searchMatches.length) return;
    final match = _searchMatches[_searchMatchIndex];
    _updateState(_state.copyWith(searchMatchIndex: _searchMatchIndex));
    jumpToPosition(
      ReaderPosition(
        bookId: _bookId,
        chapterIndex: match.chapterIndex,
        paragraphIndex: match.paragraphIndex,
        localOffset: match.part * 100,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ── Theme / system ────────────────────────────────────

  /// Applies the per-book profile for the reader layout currently available
  /// to the window. A later request wins, so a resize while the profile is
  /// loading cannot restore a stale compact/expanded preference.
  Future<void> applyPerBookSettingsForLayout(ReaderLayoutDeviceClass deviceClass) async {
    _layoutDeviceClass = deviceClass;
    await _applyPerBookSettings(deviceClass: deviceClass);
    final meta = _state.metadata;
    if (_disposed || !_loaded || meta == null || _layoutDeviceClass != deviceClass) return;
    // What was chosen for this book on opening is not in its saved settings.
    if (!_ref.read(readerSettingsProvider).eink) {
      _autoMangaTheme(meta);
      _checkAutoTheme();
    }
    await _autoGenreFont(_bookId);
  }

  /// Shows the common settings again after the own ones of the book are removed.
  Future<void> reloadSettings() async {
    if (_layoutDeviceClass case final deviceClass?) {
      await applyPerBookSettingsForLayout(deviceClass);
    }
  }

  ReaderLayoutDeviceClass? _layoutDeviceClass;
  int _perBookSettingsRequestVersion = 0;

  Future<void> _applyPerBookSettings({ReaderLayoutDeviceClass? deviceClass}) async {
    final requestVersion = ++_perBookSettingsRequestVersion;
    try {
      final service = _ref.read(perBookSettingsServiceProvider);
      var effective = await service.getEffectiveSettings(_bookId, deviceClass: deviceClass);
      if (requestVersion != _perBookSettingsRequestVersion) return;

      // Apply per-book typography overrides on top of DB-based per-book settings
      final typo = await ReaderTypographyPersistence.load(_bookId);
      if (_disposed || requestVersion != _perBookSettingsRequestVersion) return;
      if (!typo.isEmpty) {
        effective = effective.copyWith(
          fontSize: typo.fontSize ?? effective.fontSize,
          lineHeight: typo.lineHeight ?? effective.lineHeight,
          margin: typo.marginHorizontal ?? effective.margin,
          font: typo.fontFamily != null
              ? ReaderFont.values.firstWhere(
                  (f) => f.name == typo.fontFamily,
                  orElse: () => effective.font,
                )
              : effective.font,
          theme: typo.darkMode != null
              ? (typo.darkMode! ? ReaderTheme.dark : ReaderTheme.light)
              : effective.theme,
        );
      }

      _ref.read(readerSettingsProvider.notifier).applyProfile(effective, bookId: _bookId);
    } on Object catch (e) {
      _logger.warning('Failed to apply per-book settings: $e', name: 'Reader', error: e);
    }
  }

  // MD-11.4: auto dark theme for manga — check title/description for keywords
  static final _mangaPattern = RegExp(
    r'manga|манга|комикс|comic|manga\b',
    caseSensitive: false,
  );

  void _autoMangaTheme(NormalizedBookMetadata meta) {
    final settings = _ref.read(readerSettingsProvider);
    if (settings.autoThemeMode != AutoThemeMode.off) return;
    if (settings.theme.isDark || settings.theme.isHighContrast) return;
    final combined = '${meta.title} ${meta.description ?? ''}';
    if (_mangaPattern.hasMatch(combined)) {
      // Only for this book.
      _ref
          .read(readerSettingsProvider.notifier)
          .applyProfile(settings.copyWith(theme: ReaderTheme.dark, activeColorPresetId: ''));
    }
  }

  // MD-11.3: auto font by genre — technical/non-fiction → Inter, fiction → Literata
  static final _technicalGenrePattern = RegExp(
    r'техничес|программирован|наук|учебн|справоч|计算机|компьютер|информатик|математик',
    caseSensitive: false,
  );

  Future<void> _autoGenreFont(String bookId) async {
    if (_disposed) return;
    final settings = _ref.read(readerSettingsProvider);
    if (settings.font != ReaderFont.literata) return; // user chose something else
    try {
      final db = _db;
      final book = await db.bookDao.getBookById(bookId);
      if (book == null) return;
      final allGenres = await db.genreDao.getAllGenres();
      final genreMap = {for (final g in allGenres) g.id: g.name};
      final names = book.genreIds.map((id) => genreMap[id] ?? id).join(' ');
      if (_technicalGenrePattern.hasMatch(names)) {
        if (_disposed) return;
        final current = _ref.read(readerSettingsProvider);
        // Only for this book.
        _ref
            .read(readerSettingsProvider.notifier)
            .applyProfile(current.copyWith(font: ReaderFont.inter));
      }
    } on Object catch (e) {
      _logger.warning('Auto genre font failed: $e', name: 'Reader', error: e);
    }
  }

  void _applyWakeLock() {
    final keepAwake = _ref.read(readerSettingsProvider).keepScreenAwake;
    if (keepAwake) {
      unawaited(WakelockPlus.enable());
    } else {
      unawaited(WakelockPlus.disable());
    }
  }

  void _checkAutoTheme() {
    if (_disposed) return;
    final settings = _ref.read(readerSettingsProvider);
    if (settings.autoThemeMode == AutoThemeMode.off) return;
    final resolved = _autoThemeService.resolveTheme(
      settings.autoThemeMode,
      settings.theme,
      customDayHour: settings.customDayHour,
      customNightHour: settings.customNightHour,
      nightTheme: settings.nightTheme,
    );
    final autoWarmth = _autoThemeService.resolveWarmth(
      settings.autoThemeMode,
      resolved,
    );
    final isThemeNew = resolved != settings.theme;
    if (!isThemeNew && (autoWarmth - settings.warmth).abs() <= 0.01) return;
    // The time of day chose it, so it does not replace the saved choice.
    _ref
        .read(readerSettingsProvider.notifier)
        .applyProfile(
          settings.copyWith(
            theme: resolved,
            activeColorPresetId: isThemeNew ? '' : settings.activeColorPresetId,
            warmth: autoWarmth,
          ),
        );
  }

  // ── Actions ───────────────────────────────────────────

  /// Tells a page bookmark, whose text is the start of the page, from a mark on
  /// text the reader selected.
  static const _pageBookmark = 'page';

  /// Whether [bookmark] marks the place on screen. Marks on selected text are
  /// quotes, not page bookmarks.
  bool isBookmarkHere(Bookmark bookmark) =>
      (bookmark.selectedText == null || bookmark.highlightStyle == _pageBookmark) &&
      bookmark.chapterIndex == _state.currentPosition.chapterIndex &&
      bookmark.paragraphIndex == _state.currentPosition.paragraphIndex;

  Future<List<Bookmark>> _bookmarksHere() async {
    final all = await (_db.select(_db.bookmarks)..where((b) => b.bookId.equals(_bookId))).get();
    return all.where(isBookmarkHere).toList();
  }

  Future<void> toggleBookmark() async {
    try {
      final here = await _bookmarksHere();
      if (here.isEmpty) return addBookmark();
      final ids = here.map((b) => b.id);
      await (_db.delete(_db.bookmarks)..where((b) => b.id.isIn(ids))).go();
    } on Object catch (e) {
      _logger.warning('toggleBookmark failed: $e', name: 'Reader');
    }
  }

  void addBookmark() {
    if (_disposed) return;
    final total = _state.chapterCount;
    if (total == 0) return;
    final position = _state.currentPosition.copyWith(bookId: _bookId, updatedAt: DateTime.now());
    final database = _db;
    final id = newMonotonicId();
    final block = _state
        .chapterAt(position.chapterIndex)
        ?.blocks
        .elementAtOrNull(position.paragraphIndex);
    final excerpt = placeExcerpt(block?.text ?? '', position.localOffset / 100);
    unawaited(
      database
          .into(database.bookmarks)
          .insertOnConflictUpdate(
            Bookmark(
              id: id,
              bookId: _bookId,
              chapterIndex: position.chapterIndex,
              paragraphIndex: position.paragraphIndex,
              localOffset: position.localOffset / 100.0,
              selectedText: excerpt,
              highlightStyle: excerpt == null ? null : _pageBookmark,
              createdAt: position.updatedAt,
            ),
          )
          .then(
            (_) {},
            onError: (Object e) => _logger.warning('addBookmark failed: $e', name: 'Reader'),
          ),
    );
  }

  BookSearchService? createSearchService() {
    final meta = _state.metadata;
    if (meta == null) return null;
    final book = _content.buildBookForSearch(meta, _state.loadedChapters);
    final cache = _ref.read(bookOpenServiceProvider).cache;
    return BookSearchService(book, (search) => cache.withChapters(_bookId, search));
  }

  Future<void> deleteBookFile() async {
    final filePath = _state.errorFilePath;
    if (filePath == null || filePath.isEmpty) return;
    if (!_isAppOwnedPath(filePath)) {
      _logger.warning(
        'Refusing to delete non-app path: $filePath',
        name: 'Reader',
      );
      return;
    }
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      if (_loaded) {
        await _progress?.deleteDownload();
        await _progress?.deleteProgress();
      }
    } on Object catch (e) {
      _logger.warning('Error during file deletion: $e', name: 'Reader', error: e);
    }
    _updateState(_state.copyWith(errorMessage: 'Файл удалён'));
  }

  static bool _isAppOwnedPath(String path) {
    return path.contains('glibusta');
  }

  /// Reads the book again in [encoding]; null finds the encoding by itself.
  Future<void> chooseEncoding(String? encoding) async {
    saveProgress();
    await _db.bookDao.chooseEncoding(_bookId, encoding);
    await clearCacheAndReload();
  }

  Future<void> clearCacheAndReload() async {
    final service = _ref.read(bookOpenServiceProvider);
    await service.invalidateBookCache(_bookId);
    await loadBook();
  }

  String buildDiagnostics() {
    final buffer = StringBuffer();
    buffer.writeln('=== Diagnostics ===');
    buffer.writeln('Book ID: $_bookId');
    buffer.writeln('Error: ${_state.errorMessage ?? "none"}');
    buffer.writeln('Error kind: ${_state.errorKind?.name ?? "none"}');
    buffer.writeln('File: ${_state.errorFilePath ?? "unknown"}');
    buffer.writeln('Format: ${_state.errorFormat ?? "unknown"}');
    buffer.writeln(
      'Size: ${_state.errorFileSize != null ? "${(_state.errorFileSize! / 1024).toStringAsFixed(1)} KB" : "unknown"}',
    );
    buffer.writeln('Chapters: ${_state.chapterCount}');
    buffer.writeln('Loaded chapters: ${_state.loadedChapters.length}');
    buffer.writeln('Missing chapters: ${_missingChapterCount()}');
    buffer.writeln('Cache mode: $_cacheMode');
    buffer.writeln(
      'Current position: ch${_state.currentPosition.chapterIndex}, p${_state.currentPosition.paragraphIndex}',
    );
    buffer.writeln('Scroll progress: ${(_state.scrollProgress * 100).toStringAsFixed(1)}%');
    buffer.writeln('Loading stage: ${_state.loadingStage?.name ?? "ready"}');
    buffer.writeln('Dynamic loading: ${_state.isDynamicallyLoading}');
    buffer.writeln('Estimated minutes left: ${_state.estimatedMinutesLeft}');
    buffer.writeln('Estimated chapter minutes left: ${_state.estimatedChapterMinutesLeft}');
    buffer.writeln('Platform: ${Platform.operatingSystem}');
    buffer.writeln('Time: ${DateTime.now().toIso8601String()}');
    return buffer.toString();
  }

  int _missingChapterCount() {
    if (_state.chapterCount == 0) return 0;
    var missing = 0;
    for (var i = 0; i < _state.chapterCount; i++) {
      if (!_state.loadedChapters.containsKey(i)) missing++;
    }
    return missing;
  }

  void copyDiagnostics() {
    final diagnostics = buildDiagnostics();
    unawaited(Clipboard.setData(ClipboardData(text: diagnostics)));
  }

  // CRT-10.7: search highlights
  Future<void> searchHighlights(BuildContext context) async {
    if (!_loaded || _disposed) return;
    final query = await showDialog<String>(
      context: context,
      builder: (ctx) => _HighlightSearchDialog(bookId: _bookId),
    );
    if (query == null || query.trim().isEmpty || _disposed || !context.mounted) return;
    final repo = _ref.read(highlightRepositoryProvider);
    final results = await repo.searchHighlights(_bookId, query.trim());
    if (_disposed || !context.mounted) return;
    if (results.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Выделений не найдено'), duration: Duration(seconds: 1)),
      );
      return;
    }
    // Jump to first result
    final first = results.first;
    jumpToPosition(
      ReaderPosition(
        bookId: _bookId,
        chapterIndex: first.chapterIndex,
        paragraphIndex: first.blockIndex,
        progressPercent: progressAtChapter(first.chapterIndex, _state.chapterCount),
        updatedAt: DateTime.now(),
      ),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Найдено ${results.length} выделений'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  /// Tells equal words of the first paragraph apart.
  int _multiHighlightNear = 0;

  void setMultiHighlightStart(
    int chapterIndex,
    int paragraphIndex,
    String selectedText, {
    int near = 0,
  }) {
    _multiHighlightNear = near;
    _updateState(
      _state.copyWith(
        highlightMode: HighlightSelectionMode.startSet,
        multiHighlightStartChapter: chapterIndex,
        multiHighlightStartParagraph: paragraphIndex,
        multiHighlightStartText: selectedText,
      ),
    );
  }

  void cancelMultiHighlight() {
    _updateState(
      _state.copyWith(
        highlightMode: HighlightSelectionMode.idle,
        clearMultiHighlightStart: true,
      ),
    );
  }

  Future<void> finishMultiHighlight({
    required String bookId,
    required int endChapterIndex,
    required int endParagraphIndex,
    required String endSelectedText,
    int endNear = 0,
  }) async {
    final startChapter = _state.multiHighlightStartChapter;
    final startParagraph = _state.multiHighlightStartParagraph;
    final startText = _state.multiHighlightStartText;
    if (startChapter == null || startParagraph == null || startText == null) return;
    final combinedText = '$startText\n\n$endSelectedText';
    final repo = _ref.read(highlightRepositoryProvider);
    try {
      final blocks = _state.loadedChapters[startChapter]?.blocks ?? const [];
      final ends = [
        ...ReaderContentHelper.locateSelection(
          blocks,
          startParagraph,
          startText,
          near: _multiHighlightNear,
        ),
        if (endChapterIndex == startChapter)
          ...ReaderContentHelper.locateSelection(
            blocks,
            endParagraphIndex,
            endSelectedText,
            near: endNear,
          ),
      ]..sort((a, b) => a.block != b.block ? a.block - b.block : a.start - b.start);
      if (ends.length > 1) {
        final (first, last) = (ends.first, ends.last);
        for (var i = first.block; i <= last.block; i++) {
          final text = blocks[i].text;
          final start = i == first.block ? first.start : 0;
          final end = i == last.block ? last.start + last.text.length : text.length;
          if (start >= end) continue;
          await repo.saveHighlight(
            bookId: bookId,
            chapterId: startChapter.toString(),
            chapterIndex: startChapter,
            blockIndex: i,
            startOffset: start,
            endOffset: end,
            selectedText: text.substring(start, end),
            color: 'yellow',
          );
        }
        return cancelMultiHighlight();
      }
      await repo.saveHighlight(
        bookId: bookId,
        chapterId: startChapter.toString(),
        chapterIndex: startChapter,
        blockIndex: startParagraph,
        startOffset: 0,
        endOffset: combinedText.length,
        selectedText: combinedText,
        color: 'yellow',
      );
    } on HighlightValidationException {
      return;
    }
    cancelMultiHighlight();
  }
}

final readerControllerProvider = Provider.autoDispose.family<ReaderController, String>((
  ref,
  bookId,
) {
  final controller = ReaderController(bookId, ref);
  unawaited(controller.loadBook());
  ref.onDispose(controller.dispose);
  return controller;
});

class _HighlightSearchDialog extends StatefulWidget {
  const _HighlightSearchDialog({required this.bookId});
  final String bookId;

  @override
  State<_HighlightSearchDialog> createState() => _HighlightSearchDialogState();
}

class _HighlightSearchDialogState extends State<_HighlightSearchDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Поиск выделений'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: 'Введите текст...',
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Найти'),
        ),
      ],
    );
  }
}
