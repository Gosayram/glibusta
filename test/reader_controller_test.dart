import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/app/theme.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/logging/app_logger.dart';
import 'package:glibusta/core/platform/app_file_storage.dart';
import 'package:glibusta/core/theme/app_duration.dart';
import 'package:glibusta/features/library/domain/book_file_repository.dart';
import 'package:glibusta/features/reader/data/book_open_service.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_content_helper.dart';
import 'package:glibusta/features/reader/presentation/reader_controller.dart';
import 'package:glibusta/features/reader/presentation/reader_providers.dart';
import 'package:glibusta/features/reader/presentation/reader_two_finger_chapter_gesture.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LongBookOpenService extends BookOpenService {
  _LongBookOpenService(AppDatabase database)
    : super(
        AppFileStorageImpl(),
        BookFileRepositoryImpl(database),
        logger: AppLogger(),
      );

  static const int chapterCount = 100;

  @override
  Future<NormalizedBookMetadata?> getCachedMetadata(String bookId) async {
    return NormalizedBookMetadata(
      id: bookId,
      title: 'Long reader session',
      authors: const [],
      chapterCount: chapterCount,
      chapterTitles: List<String>.generate(chapterCount, (index) => 'Chapter $index'),
    );
  }

  @override
  Future<ReaderChapter?> loadChapter(String bookId, int index) async {
    if (index < 0 || index >= chapterCount) return null;
    return ReaderChapter(
      index: index,
      title: 'Chapter $index',
      blocks: [ReaderBlock(index: 0, text: 'Content for chapter $index')],
    );
  }
}

class _WordyBookOpenService extends _LongBookOpenService {
  _WordyBookOpenService(super.database);

  static final String _chapterText = List<String>.filled(1000, 'word').join(' ');

  @override
  Future<ReaderChapter?> loadChapter(String bookId, int index) async {
    if (index < 0 || index >= _LongBookOpenService.chapterCount) return null;
    return ReaderChapter(
      index: index,
      title: 'Chapter $index',
      blocks: [ReaderBlock(index: 0, text: _chapterText)],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
  });

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (Object? message) async => const StandardMessageCodec().encodeMessage(<Object?>[]),
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('ReaderState', () {
    test('default values are correct', () {
      final state = ReaderState();
      expect(state.metadata, isNull);
      expect(state.isLoading, isTrue);
      expect(state.loadingStage, ReaderLoadingStage.openingFile);
      expect(state.loadingMessage, 'Открытие файла...');
      expect(state.errorMessage, isNull);
      expect(state.errorFilePath, isNull);
      expect(state.errorFormat, isNull);
      expect(state.errorFileSize, isNull);
      expect(state.currentPosition, ReaderPosition.initial);
      expect(state.uiVisible, isTrue);
      expect(state.isBottomSheetOpen, isFalse);
      expect(state.scrollProgress, 0.0);
      expect(state.estimatedMinutesLeft, 0);
      expect(state.isSearchOpen, isFalse);
    });

    test('copyWith preserves unchanged fields', () {
      final state = ReaderState(
        loadingStage: null,
        errorMessage: 'error',
        errorFilePath: '/path/to/file.epub',
        errorFormat: 'epub',
        errorFileSize: 1024,
        scrollProgress: 0.5,
        estimatedMinutesLeft: 30,
      );
      final updated = state.copyWith(loadingStage: ReaderLoadingStage.readingMetadata);
      expect(updated.isLoading, isTrue);
      expect(updated.loadingStage, ReaderLoadingStage.readingMetadata);
      expect(updated.errorMessage, 'error');
      expect(updated.errorFilePath, '/path/to/file.epub');
      expect(updated.errorFormat, 'epub');
      expect(updated.errorFileSize, 1024);
      expect(updated.scrollProgress, 0.5);
      expect(updated.estimatedMinutesLeft, 30);
    });

    test('copyWith updates specified fields', () {
      final state = ReaderState();
      final updated = state.copyWith(
        clearLoadingStage: true,
        errorMessage: 'test error',
        errorFilePath: '/test.epub',
        errorFormat: 'epub',
        errorFileSize: 2048,
        isSearchOpen: true,
      );
      expect(updated.isLoading, isFalse);
      expect(updated.loadingStage, isNull);
      expect(updated.errorMessage, 'test error');
      expect(updated.errorFilePath, '/test.epub');
      expect(updated.errorFormat, 'epub');
      expect(updated.errorFileSize, 2048);
      expect(updated.isSearchOpen, isTrue);
    });

    test('copyWith with currentPosition updates position', () {
      final state = ReaderState();
      final position = ReaderPosition(
        bookId: 'book1',
        chapterIndex: 3,
        paragraphIndex: 5,
        localOffset: 2.5,
        progressPercent: 0.45,
        updatedAt: DateTime(2026),
      );
      final updated = state.copyWith(currentPosition: position);
      expect(updated.currentPosition.chapterIndex, 3);
      expect(updated.currentPosition.paragraphIndex, 5);
      expect(updated.currentPosition.progressPercent, 0.45);
    });

    test('copyWith error fields can be set', () {
      final state = ReaderState();
      final updated = state.copyWith(
        errorFilePath: '/book.epub',
        errorFormat: 'fb2',
        errorFileSize: 512000,
      );
      expect(updated.errorFilePath, '/book.epub');
      expect(updated.errorFormat, 'fb2');
      expect(updated.errorFileSize, 512000);
    });

    test('copyWith can clear stale book data for a reload', () {
      final state = ReaderState(
        metadata: const NormalizedBookMetadata(
          id: 'old-book',
          title: 'Old title',
          authors: [],
          chapterCount: 1,
          chapterTitles: ['Old chapter'],
        ),
        loadedChapters: const {
          0: ReaderChapter(index: 0, title: 'Old chapter', blocks: []),
        },
        errorMessage: 'Old error',
      );

      final reloading = state.copyWith(
        clearMetadata: true,
        loadedChapters: const {},
        clearError: true,
      );

      expect(reloading.metadata, isNull);
      expect(reloading.loadedChapters, isEmpty);
      expect(reloading.errorMessage, isNull);
    });

    test('ReaderState copyWith chain produces expected state', () {
      final state = ReaderState();
      final updated = state
          .copyWith(clearLoadingStage: true)
          .copyWith(errorMessage: 'err')
          .copyWith(isSearchOpen: true);
      expect(updated.isLoading, isFalse);
      expect(updated.errorMessage, 'err');
      expect(updated.isSearchOpen, isTrue);
    });

    test('ReaderState inequality differs', () {
      final a = ReaderState(loadingStage: null);
      final b = ReaderState(isSearchOpen: true);
      expect(a.isSearchOpen, isNot(equals(b.isSearchOpen)));
    });

    test('collection state cannot be mutated after publication', () {
      final checkpoints = <double>[0.25];
      final state = ReaderState(checkpoints: checkpoints);

      checkpoints.add(0.75);

      expect(state.checkpoints, <double>[0.25]);
      expect(state.loadedChapters.clear, throwsUnsupportedError);
      expect(() => state.checkpoints.add(0.5), throwsUnsupportedError);
    });

    test('word count ignores empty and whitespace-only blocks', () {
      final chapters = <ReaderChapter>[
        const ReaderChapter(
          index: 0,
          title: 'Chapter',
          blocks: [
            ReaderBlock(index: 0, text: '  two\twords  '),
            ReaderBlock(index: 1, text: ''),
            ReaderBlock(index: 2, text: '\n  '),
          ],
        ),
      ];

      expect(ReaderContentHelper.countWords(chapters), 2);
    });

    test('position estimate uses progress within the selected chapter', () {
      final chapters = <int, ReaderChapter>{
        0: const ReaderChapter(
          index: 0,
          title: 'Short',
          blocks: [
            ReaderBlock(index: 0, text: 'One'),
            ReaderBlock(index: 1, text: 'Two'),
          ],
        ),
        1: const ReaderChapter(
          index: 1,
          title: 'Long',
          blocks: [
            ReaderBlock(index: 0, text: '1'),
            ReaderBlock(index: 1, text: '2'),
            ReaderBlock(index: 2, text: '3'),
            ReaderBlock(index: 3, text: '4'),
            ReaderBlock(index: 4, text: '5'),
            ReaderBlock(index: 5, text: '6'),
          ],
        ),
      };

      final position = ReaderContentHelper.estimatePositionFromProgress(
        progress: 0.5,
        chapterCount: 2,
        loadedChapters: chapters,
      );

      expect(position, (chapterIndex: 1, paragraphIndex: 2));
    });

    test('search chapters fall back when cached titles are incomplete', () {
      const metadata = NormalizedBookMetadata(
        id: 'book',
        title: 'Book',
        authors: [],
        chapterCount: 2,
        chapterTitles: ['Available title'],
      );

      final chapters = ReaderContentHelper.buildSearchChapters(metadata, const {});

      expect(chapters.map((chapter) => chapter.title), ['Available title', 'Глава 2']);
    });
  });

  group('ReaderController', () {
    Future<ReaderController> createController(
      WidgetTester tester,
      String bookId, {
      BookOpenService? bookOpenService,
      ReaderSettings? settings,
      bool lowVision = false,
    }) async {
      late ReaderController ctrl;
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          if (bookOpenService != null) bookOpenServiceProvider.overrideWithValue(bookOpenService),
          if (settings != null) readerSettingsProvider.overrideWithValue(settings),
          lowVisionProvider.overrideWithValue(lowVision),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() async {
        final refProvider = Provider<ReaderController>((ref) {
          return ReaderController(bookId, ref);
        });
        ctrl = container.read(refProvider);
      });
      return ctrl;
    }

    testWidgets('toggleSearch toggles isSearchOpen', (tester) async {
      final ctrl = await createController(tester, 'book1');
      expect(ctrl.state.isSearchOpen, isFalse);
      ctrl.toggleSearch();
      expect(ctrl.state.isSearchOpen, isTrue);
      ctrl.toggleSearch();
      expect(ctrl.state.isSearchOpen, isFalse);
      ctrl.dispose();
    });

    testWidgets('closeSearch sets isSearchOpen to false', (tester) async {
      final ctrl = await createController(tester, 'book1');
      ctrl.toggleSearch();
      expect(ctrl.state.isSearchOpen, isTrue);
      ctrl.closeSearch();
      expect(ctrl.state.isSearchOpen, isFalse);
      ctrl.dispose();
    });

    testWidgets('toggleUi toggles uiVisible', (tester) async {
      final ctrl = await createController(tester, 'book1');
      expect(ctrl.state.uiVisible, isTrue);
      ctrl.toggleUi();
      expect(ctrl.state.uiVisible, isFalse);
      ctrl.toggleUi();
      expect(ctrl.state.uiVisible, isTrue);
      ctrl.dispose();
      await tester.pump(const Duration(seconds: 60));
    });

    testWidgets('chapter navigation ignores an unloaded book', (tester) async {
      final ctrl = await createController(tester, 'book1');

      expect(ctrl.scrollToNext, returnsNormally);
      expect(ctrl.scrollToPrevious, returnsNormally);
      expect(ctrl.state.currentPosition, ReaderPosition.initial);

      ctrl.dispose();
    });

    testWidgets('paginated chapter changes keep progress and remaining time in sync', (
      tester,
    ) async {
      final ctrl = await createController(
        tester,
        'wordy-book',
        bookOpenService: _WordyBookOpenService(db),
        settings: const ReaderSettings(),
      );

      await tester.runAsync(ctrl.loadBook);
      final initialMinutesLeft = ctrl.state.estimatedMinutesLeft;

      ctrl.handlePageChanged(50);

      expect(ctrl.state.currentPosition.chapterIndex, 50);
      expect(ctrl.state.currentPosition.progressPercent, closeTo(50 / 100, 0.001));
      expect(ctrl.state.scrollProgress, closeTo(50 / 100, 0.001));
      expect(ctrl.state.estimatedMinutesLeft, lessThan(initialMinutesLeft));
      ctrl.dispose();
    });

    testWidgets('adjacent-chapter navigation preserves semantic chapter boundaries', (
      tester,
    ) async {
      final ctrl = await createController(
        tester,
        'long-book',
        bookOpenService: _LongBookOpenService(db),
        settings: const ReaderSettings(),
      );

      await tester.runAsync(ctrl.loadBook);
      ctrl.handlePageChanged(50);
      ctrl.navigateToAdjacentChapter(direction: TwoFingerChapterDirection.next);

      expect(ctrl.state.currentPosition.chapterIndex, 51);
      expect(ctrl.state.currentPosition.paragraphIndex, 0);
      expect(ctrl.state.scrollProgress, closeTo(51 / 100, 0.001));

      ctrl.navigateToAdjacentChapter(direction: TwoFingerChapterDirection.previous);
      expect(ctrl.state.currentPosition.chapterIndex, 50);
      ctrl.dispose();
    });

    testWidgets('focus page changes preserve the shown paragraph', (tester) async {
      final service = _LongBookOpenService(db);
      final ctrl = await createController(tester, 'long-book', bookOpenService: service);

      await tester.runAsync(ctrl.loadBook);
      ctrl.handleFocusPositionChanged(50, 3);

      expect(ctrl.state.currentPosition.chapterIndex, 50);
      expect(ctrl.state.currentPosition.paragraphIndex, 3);
      ctrl.dispose();
    });

    test('the bookmark button changes only the bookmark of the shown place', () async {
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          bookOpenServiceProvider.overrideWithValue(_LongBookOpenService(db)),
        ],
      );
      addTearDown(container.dispose);
      final ctrl = container.read(Provider((ref) => ReaderController('long-book', ref)));
      addTearDown(ctrl.dispose);
      Future<List<int>> marks() async => [
        for (final b in await db.select(db.bookmarks).get()) b.paragraphIndex,
      ];

      await ctrl.loadBook();
      ctrl.handleFocusPositionChanged(50, 3);
      await ctrl.toggleBookmark();
      ctrl.handleFocusPositionChanged(50, 40);
      await ctrl.toggleBookmark();
      expect(await marks(), unorderedEquals([3, 40]));
      await ctrl.toggleBookmark();
      expect(await marks(), [3]);

      // A bookmark keeps the words of its page and is still a page bookmark.
      ctrl.handleFocusPositionChanged(0, 0);
      await ctrl.toggleBookmark();
      final mark = (await db.select(db.bookmarks).get()).firstWhere((b) => b.paragraphIndex == 0);
      expect(mark.selectedText, isNotEmpty);
      expect(ctrl.isBookmarkHere(mark), isTrue);
    });

    for (final (name, settings, expected) in [
      ('a tap at the edge shows the panels', const ReaderSettings(), <int>[]),
      // The text column is narrower than the window.
      (
        'a tap at the edge of a wide window turns the page when it is switched on',
        const ReaderSettings(tapTurnsPages: true),
        [1],
      ),
      (
        'a tap never moves the text that scrolls',
        const ReaderSettings(tapTurnsPages: true, mode: ReaderMode.continuous),
        <int>[],
      ),
    ]) {
      testWidgets(name, (tester) async {
        final ctrl = await createController(
          tester,
          'long-book',
          bookOpenService: _LongBookOpenService(db),
          settings: settings,
        );
        final turns = <int>[];
        ctrl.pageTurns.listen(turns.add);
        await tester.runAsync(() async {
          await ctrl.loadBook();
          final panels = ctrl.state.uiVisible;
          ctrl.handleTap(
            TapUpDetails(
              kind: PointerDeviceKind.touch,
              globalPosition: const Offset(1190, 400),
              localPosition: const Offset(810, 400),
            ),
            const Size(1200, 800),
          );
          expect(ctrl.state.uiVisible, expected.isEmpty ? !panels : panels);
          ctrl.dispose();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        expect(turns, expected);
      });
    }

    testWidgets('focus mode opens with reader chrome hidden', (tester) async {
      final ctrl = await createController(
        tester,
        'long-book',
        bookOpenService: _LongBookOpenService(db),
        settings: const ReaderSettings(mode: ReaderMode.focus),
      );

      await tester.runAsync(ctrl.loadBook);

      expect(ctrl.state.uiVisible, isFalse);
      ctrl.toggleUi();
      expect(ctrl.state.uiVisible, isTrue);
      ctrl.dispose();
    });

    testWidgets('the place is saved while reading, not only on exit', (tester) async {
      final ctrl = await createController(
        tester,
        'long-book',
        bookOpenService: _LongBookOpenService(db),
      );
      await tester.runAsync(ctrl.loadBook);
      final row = await tester.runAsync(() async {
        // Pages turned without a pause, for longer than the saving takes to start.
        final pages = Stopwatch()..start();
        for (
          var i = 0;
          pages.elapsed < AppDuration.readerProgressSave + const Duration(milliseconds: 600);
          i++
        ) {
          ctrl.handleFocusPositionChanged(1, i);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        final saved = await db.bookDao.getReadingProgress('long-book');
        // The last save on exit needs the real clock too, or the database never closes.
        ctrl.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return saved;
      });
      expect(row?.chapterIndex, 1);
    });

    testWidgets('an outdated saved percent is counted anew from the place', (tester) async {
      final ctrl = await createController(
        tester,
        'long-book',
        bookOpenService: _LongBookOpenService(db),
      );
      await tester.runAsync(() async {
        await db.bookDao.upsertReadingProgress(
          ReadingProgressCompanion.insert(
            bookId: 'long-book',
            chapterIndex: const Value(50),
            progressPercent: const Value(0.9),
            updatedAt: Value(DateTime(2026)),
          ),
        );
        await ctrl.loadBook();
      });
      expect(ctrl.state.currentPosition.chapterIndex, 50);
      expect(ctrl.state.scrollProgress, 0.5);
    });

    testWidgets('onBottomSheetOpen/close toggles isBottomSheetOpen', (tester) async {
      final ctrl = await createController(tester, 'book1');
      expect(ctrl.state.isBottomSheetOpen, isFalse);
      ctrl.onBottomSheetOpen();
      expect(ctrl.state.isBottomSheetOpen, isTrue);
      ctrl.onBottomSheetClose();
      expect(ctrl.state.isBottomSheetOpen, isFalse);
      ctrl.dispose();
      await tester.pump(const Duration(seconds: 60));
    });

    testWidgets('suspends chrome auto-hide for accessibility navigation', (tester) async {
      final ctrl = await createController(
        tester,
        'book1',
        settings: const ReaderSettings(autoHideDelay: 1),
      );

      ctrl.hideUi();
      ctrl.setAutoHideSuspended(true);
      ctrl.toggleUi();
      await tester.pump(const Duration(seconds: 2));
      expect(ctrl.state.uiVisible, isTrue);

      ctrl.setAutoHideSuspended(false);
      await tester.pump(const Duration(seconds: 2));
      expect(ctrl.state.uiVisible, isFalse);
      ctrl.dispose();
    });

    testWidgets('the panels wait for a tap in the low-vision mode', (tester) async {
      final ctrl = await createController(
        tester,
        'book1',
        settings: const ReaderSettings(autoHideDelay: 1),
        lowVision: true,
      );
      ctrl.hideUi();
      ctrl.toggleUi();
      await tester.pump(const Duration(seconds: 2));
      expect(ctrl.state.uiVisible, isTrue);
      ctrl.toggleUi();
      expect(ctrl.state.uiVisible, isFalse);
      ctrl.dispose();
    });

    testWidgets('buildDiagnostics contains book ID', (tester) async {
      final ctrl = await createController(tester, 'test-book-123');
      final diagnostics = ctrl.buildDiagnostics();
      expect(diagnostics, contains('test-book-123'));
      expect(diagnostics, contains('Diagnostics'));
      expect(diagnostics, contains('Platform:'));
      expect(diagnostics, contains('Chapters: 0'));
      ctrl.dispose();
    });

    testWidgets('deleteBookFile with no errorFilePath does nothing', (tester) async {
      final ctrl = await createController(tester, 'book1');
      await tester.runAsync(() => ctrl.deleteBookFile());
      expect(ctrl.state.errorMessage, isNull);
      ctrl.dispose();
    });

    testWidgets('dispose does not throw', (tester) async {
      final ctrl = await createController(tester, 'book1');
      expect(() => ctrl.dispose(), returnsNormally);
    });

    testWidgets('long chapter jumps keep the async chapter window bounded', (tester) async {
      final ctrl = await createController(
        tester,
        'long-book',
        bookOpenService: _LongBookOpenService(db),
      );
      await tester.runAsync(ctrl.loadBook);
      expect(ctrl.state.loadedChapters.keys, everyElement(inInclusiveRange(0, chapterWindowSize)));

      for (final chapterIndex in <int>[10, 20, 30, 40, 50, 60, 70, 80, 90]) {
        ctrl.handlePageChanged(chapterIndex);
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump();

        expect(ctrl.state.loadedChapters.length, lessThanOrEqualTo(chapterWindowSize * 2 + 1));
        expect(
          ctrl.state.loadedChapters.keys,
          everyElement(
            inInclusiveRange(
              chapterIndex - (chapterWindowSize + 1),
              chapterIndex + (chapterWindowSize + 1),
            ),
          ),
        );
      }

      ctrl.dispose();
      // Writes started both in fake and in real time must finish, or db.close()
      // waits forever.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      }
    });
  });
}
