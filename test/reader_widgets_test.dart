import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/app/router.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/daos/per_book_settings_dao.dart';
import 'package:glibusta/core/fonts/font_download_service.dart';
import 'package:glibusta/core/logging/app_logger.dart';
import 'package:glibusta/core/platform/app_file_storage.dart';
import 'package:glibusta/features/library/domain/book_file_repository.dart';
import 'package:glibusta/features/reader/data/book_open_service.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/data/per_book_settings_service.dart';
import 'package:glibusta/features/reader/data/reader_colors.dart';
import 'package:glibusta/features/reader/data/reader_settings_persistence.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_chrome.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:glibusta/features/reader/presentation/reader_controller.dart';
import 'package:glibusta/features/reader/presentation/reader_custom_css_editor.dart';
import 'package:glibusta/features/reader/presentation/reader_entry_screen.dart';
import 'package:glibusta/features/reader/presentation/reader_providers.dart';
import 'package:glibusta/features/reader/presentation/reader_quick_settings.dart';
import 'package:glibusta/features/reader/presentation/reader_screen.dart';
import 'package:glibusta/features/reader/presentation/reader_selection_toolbar.dart';
import 'package:glibusta/features/settings/presentation/font_download_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBookOpenService extends BookOpenService {
  _FakeBookOpenService(AppDatabase database, {ReaderChapter? chapter})
    : _chapterOverride = chapter,
      super(
        AppFileStorageImpl(),
        BookFileRepositoryImpl(database),
        logger: AppLogger(),
      );

  static const _chapter = ReaderChapter(
    index: 0,
    title: 'Глава 1',
    blocks: [
      ReaderBlock(index: 0, text: 'Текст книги успешно загружен.'),
    ],
  );

  static const _defaultChapter = _chapter;

  final ReaderChapter? _chapterOverride;

  @override
  Future<NormalizedBookMetadata?> getCachedMetadata(String bookId) async {
    return const NormalizedBookMetadata(
      id: 'book-1',
      title: 'Тестовая книга',
      authors: ['Автор'],
      chapterCount: 1,
      chapterTitles: ['Глава 1'],
    );
  }

  @override
  Future<ReaderChapter?> loadChapter(String bookId, int index) async {
    return index == 0 ? _chapterOverride ?? _chapter : null;
  }
}

class _TwoChapterBookOpenService extends _FakeBookOpenService {
  _TwoChapterBookOpenService(super.database);

  static const _secondChapter = ReaderChapter(
    index: 1,
    title: 'Глава 2',
    blocks: [ReaderBlock(index: 0, text: 'Текст второй главы.')],
  );

  @override
  Future<NormalizedBookMetadata?> getCachedMetadata(String bookId) async {
    return const NormalizedBookMetadata(
      id: 'book-1',
      title: 'Тестовая книга',
      authors: ['Автор'],
      chapterCount: 2,
      chapterTitles: ['Глава 1', 'Глава 2'],
    );
  }

  @override
  Future<ReaderChapter?> loadChapter(String bookId, int index) async {
    return switch (index) {
      0 => _FakeBookOpenService._defaultChapter,
      1 => _secondChapter,
      _ => null,
    };
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrapInApp(Widget child, {ReaderSettings? initialSettings}) {
    return ProviderScope(
      overrides: [
        if (initialSettings != null)
          readerSettingsProvider.overrideWith(
            () => _TestReaderSettingsNotifier(initialSettings),
          ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: child,
        ),
      ),
    );
  }

  Future<void> openSettingsPage(WidgetTester tester, String pageLabel) async {
    await tester.tap(find.text(pageLabel));
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsGroup(WidgetTester tester, String title) async {
    final scrollable = find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(find.text(title), 200, scrollable: scrollable.first);
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  Future<void> scrollSettingsUntilVisible(WidgetTester tester, Finder target) async {
    final scrollable = find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(target, 200, scrollable: scrollable.first);
  }

  group('ReaderQuickSettingsSheet', () {
    testWidgets('custom CSS editor explains its safe subset and resets rules', (tester) async {
      final semantics = tester.ensureSemantics();
      var currentCss = 'p { line-height: 1.7; }';
      await tester.pumpWidget(
        wrapInApp(
          StatefulBuilder(
            builder: (context, setState) => ReaderCustomCssEditor(
              css: currentCss,
              onChanged: (css) => setState(() => currentCss = css),
            ),
          ),
        ),
      );

      expect(find.textContaining('Применяются только свойства p'), findsOneWidget);
      expect(find.text('Пользовательский CSS применяется к текущей книге.'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Пользовательский CSS применяется к текущей книге.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).decoration?.labelText,
        'Правила CSS для абзацев',
      );
      expect(find.byTooltip('Сбросить пользовательский CSS'), findsOneWidget);

      await tester.tap(find.byTooltip('Сбросить пользовательский CSS'));
      await tester.pump();

      expect(currentCss, isEmpty);
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, isEmpty);
      expect(find.text('Пользовательский CSS отключён.'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('renders display page sections', (tester) async {
      await tester.pumpWidget(
        wrapInApp(const ReaderQuickSettingsSheet()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Размер шрифта'), findsOneWidget);
      expect(find.text('Цвет страницы'), findsOneWidget);
      await openSettingsPage(tester, 'Текст');
      expect(find.text('Готовые наборы'), findsOneWidget);
      expect(find.text('Шрифт'), findsOneWidget);
    });

    testWidgets('exposes a typography reset action and the font-size value to semantics', (
      tester,
    ) async {
      await tester.pumpWidget(wrapInApp(const ReaderQuickSettingsSheet()));
      await tester.pumpAndSettle();

      final fontSizeSlider = tester.widget<Slider>(find.byType(Slider).first);
      expect(
        fontSizeSlider.semanticFormatterCallback?.call(18),
        'Размер шрифта 18 пунктов, от 10 до 72 пунктов',
      );
      await openSettingsPage(tester, 'Текст');
      expect(find.byTooltip('Сбросить настройки типографики'), findsOneWidget);
    });

    testWidgets('renders all 7 theme swatches', (tester) async {
      await tester.pumpWidget(
        wrapInApp(const ReaderQuickSettingsSheet()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aa'), findsAtLeastNWidgets(ReaderTheme.values.length));
      await openSettingsGroup(tester, 'Цвет панелей');
      expect(find.text('Aa'), findsAtLeastNWidgets(ReaderTheme.values.length));
    });

    testWidgets('renders all 2 font chips', (tester) async {
      await tester.pumpWidget(
        wrapInApp(const ReaderQuickSettingsSheet()),
      );
      await tester.pumpAndSettle();

      await openSettingsPage(tester, 'Текст');
      expect(find.text('Literata'), findsOneWidget);
      expect(find.text('Inter'), findsOneWidget);
    });

    testWidgets('renders mode choice chips', (tester) async {
      await tester.pumpWidget(
        wrapInApp(const ReaderQuickSettingsSheet()),
      );
      await tester.pumpAndSettle();

      await openSettingsPage(tester, 'Режим');

      expect(find.text('Прокрутка'), findsOneWidget);
      expect(find.text('Страницы'), findsOneWidget);
      expect(find.text('Фокус'), findsOneWidget);
      expect(find.text('По словам'), findsOneWidget);
    });

    testWidgets('a downloaded font stands among the fonts of the reader', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            fontListProvider.overrideWith(
              (_) => [
                for (final font in FontDownloadService.availableFonts)
                  font.copyWith(isDownloaded: font.id == 'lora'),
              ],
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: ReaderQuickSettingsSheet())),
        ),
      );
      await tester.pumpAndSettle();
      await openSettingsPage(tester, 'Текст');

      expect(find.widgetWithText(ChoiceChip, 'Lora'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'PT Serif'), findsNothing);
    });

    testWidgets('resetting corner taps updates every configured selector', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(
            topLeftCornerTapAction: CornerTapAction.previousPage,
            topRightCornerTapAction: CornerTapAction.nextPage,
            bottomLeftCornerTapAction: CornerTapAction.addBookmark,
            bottomRightCornerTapAction: CornerTapAction.toggleUi,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await openSettingsPage(tester, 'Жесты');
      await openSettingsGroup(tester, 'Углы экрана');
      await tester.ensureVisible(find.text('Тапы по углам'));

      final topLeft = find.byKey(const ValueKey('corner-tap-topLeft'));
      expect(
        tester.widget<DropdownButtonFormField<CornerTapAction>>(topLeft).initialValue,
        CornerTapAction.previousPage,
      );

      await tester.ensureVisible(find.widgetWithText(TextButton, 'Сбросить').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Сбросить').first);
      await tester.pump();

      for (final corner in ReaderCorner.values) {
        final selector = find.byKey(ValueKey('corner-tap-${corner.name}'));
        expect(
          tester.widget<DropdownButtonFormField<CornerTapAction>>(selector).initialValue,
          CornerTapAction.inherit,
        );
      }
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Сбросить').first).onPressed,
        isNull,
      );
    });

    testWidgets('resetting corner long presses updates every configured selector', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(
            topLeftCornerLongPressAction: CornerLongPressAction.previousPage,
            topRightCornerLongPressAction: CornerLongPressAction.nextPage,
            bottomLeftCornerLongPressAction: CornerLongPressAction.addBookmark,
            bottomRightCornerLongPressAction: CornerLongPressAction.toggleUi,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await openSettingsPage(tester, 'Жесты');
      await openSettingsGroup(tester, 'Углы экрана');
      await tester.ensureVisible(find.text('Долгое нажатие по углам'));

      final topLeft = find.byKey(const ValueKey('corner-long-press-topLeft'));
      expect(
        tester.widget<DropdownButtonFormField<CornerLongPressAction>>(topLeft).initialValue,
        CornerLongPressAction.previousPage,
      );

      await tester.ensureVisible(find.byKey(const ValueKey('reset-corner-long-press-actions')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reset-corner-long-press-actions')));
      await tester.pump();

      for (final corner in ReaderCorner.values) {
        final selector = find.byKey(ValueKey('corner-long-press-${corner.name}'));
        expect(
          tester.widget<DropdownButtonFormField<CornerLongPressAction>>(selector).initialValue,
          CornerLongPressAction.inherit,
        );
      }
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('reset-corner-long-press-actions')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('default font size shows 16', (tester) async {
      await tester.pumpWidget(
        wrapInApp(const ReaderQuickSettingsSheet()),
      );
      await tester.pumpAndSettle();

      await scrollSettingsUntilVisible(tester, find.text('Размер шрифта'));

      expect(find.text('16'), findsOneWidget);
    });

    testWidgets('font size minus button enabled at default 18', (tester) async {
      await tester.pumpWidget(
        wrapInApp(const ReaderQuickSettingsSheet()),
      );
      await tester.pumpAndSettle();

      await scrollSettingsUntilVisible(tester, find.text('Размер шрифта'));

      final minusButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.remove).first,
      );
      expect(minusButton.onPressed, isNotNull);
    });

    testWidgets('font size minus disabled at minimum 12', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(fontSize: 10),
        ),
      );
      await tester.pumpAndSettle();

      await scrollSettingsUntilVisible(tester, find.text('Размер шрифта'));

      final minusButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.remove).first,
      );
      expect(minusButton.onPressed, isNull);
    });

    testWidgets('font size plus disabled at maximum 32', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(fontSize: maxReaderFontSize),
        ),
      );
      await tester.pumpAndSettle();

      await scrollSettingsUntilVisible(tester, find.text('Размер шрифта'));

      final plusButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.add).first,
      );
      expect(plusButton.onPressed, isNull);
    });

    testWidgets('auto-theme custom shows hour dropdowns', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(autoThemeMode: AutoThemeMode.custom),
        ),
      );
      await tester.pumpAndSettle();

      await openSettingsGroup(tester, 'Смена темы по времени');

      expect(find.text('День с: '), findsOneWidget);
      expect(find.text('Ночь с: '), findsOneWidget);
      expect(find.byType(DropdownButton<int>), findsNWidgets(2));
    });

    testWidgets('auto-theme off hides hour dropdowns', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
        ),
      );
      await tester.pumpAndSettle();

      await openSettingsGroup(tester, 'Смена темы по времени');

      expect(find.byType(DropdownButton<int>), findsNothing);
    });

    for (final (page, title) in [
      ('Вид', 'Свои цвета и фон'),
      ('Текст', 'Кодировка и стили книги'),
    ]) {
      testWidgets('the group "$title" opens again after it was scrolled away', (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(wrapInApp(const ReaderQuickSettingsSheet()));
        await tester.pumpAndSettle();
        await openSettingsPage(tester, page);
        await openSettingsGroup(tester, title);
        await openSettingsPage(tester, 'Жесты');
        await openSettingsPage(tester, page);

        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorWidget), findsNothing);
      });
    }

    testWidgets('margins keep their size when the unit is changed', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(margin: 24),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderQuickSettingsSheet)),
      );
      final notifier = container.read(readerSettingsProvider.notifier)..updateMarginAsPercent(true);
      expect(container.read(readerSettingsProvider).margin, 6);
      notifier.updateMarginAsPercent(false);
      expect(container.read(readerSettingsProvider).margin, 24);
    });

    testWidgets('the font can be made larger up to the limit of the slider', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderQuickSettingsSheet(),
          initialSettings: const ReaderSettings(fontSize: 40),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Увеличить шрифт'));
      await tester.pumpAndSettle();
      expect(find.text('41'), findsOneWidget);
    });

    testWidgets('saves the two-page setting in the expanded profile for this book', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view
        ..physicalSize = const Size(1200, 800)
        ..devicePixelRatio = 1;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Scaffold(body: ReaderQuickSettingsSheet(bookId: 'book-1')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await openSettingsPage(tester, 'Режим');
      // The whole row turns the setting on, not the switch alone.
      await tester.tap(find.text('Две колонки'));
      await tester.pumpAndSettle();

      final service = PerBookSettingsService(PerBookSettingsDao(db));
      final expanded = await service.getEffectiveSettings(
        'book-1',
        deviceClass: ReaderLayoutDeviceClass.expanded,
      );
      final compact = await service.getEffectiveSettings(
        'book-1',
        deviceClass: ReaderLayoutDeviceClass.compact,
      );

      expect(expanded.twoPageEnabled, isTrue);
      expect(compact.twoPageEnabled, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  });

  group('ReaderTopBar', () {
    testWidgets('displays book title', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderTopBar(
            settings: ReaderSettings(),
            bookTitle: 'Test Book Title',
            onBack: SizedBox.new,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test Book Title'), findsOneWidget);
    });

    testWidgets('displays back arrow', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderTopBar(
            settings: ReaderSettings(),
            bookTitle: 'Book',
            onBack: SizedBox.new,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    });

    testWidgets('keeps book metadata available to screen readers on compact widths', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        wrapInApp(
          const MediaQuery(
            data: MediaQueryData(size: Size(390, 800)),
            child: ReaderTopBar(
              settings: ReaderSettings(),
              bookTitle: 'Компактная книга',
              bookAuthor: 'Автор',
              onBack: SizedBox.new,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Компактная книга'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Книга: Компактная книга. Автор: Автор'),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('ReaderBottomBar', () {
    testWidgets('opens contents and appearance', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        wrapInApp(
          ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 1,
            scrollProgress: 0,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onToc: () => opened.add('toc'),
            onAppearance: () => opened.add('appearance'),
          ),
        ),
      );

      await tester.tap(find.text('Содержание'));
      await tester.tap(find.text('Оформление'));
      expect(opened, ['toc', 'appearance']);
    });

    testWidgets('displays chapter info', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.chapter),
            currentChapterIndex: 2,
            totalChapters: 10,
            scrollProgress: 0.3,
            estimatedMinutesLeft: 120,
            chapterTitle: 'Глава 3',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Глава 3'), findsOneWidget);
      expect(find.text('Глава 3 из 10'), findsOneWidget);
    });

    testWidgets('displays percentage and time', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderBottomBar(
            settings: ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 5,
            scrollProgress: 0.5,
            estimatedMinutesLeft: 100,
            chapterTitle: 'Пролог',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('formats hours and minutes correctly', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.time),
            currentChapterIndex: 0,
            totalChapters: 5,
            scrollProgress: 0.0,
            estimatedMinutesLeft: 150,
            chapterTitle: '',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Глава 1 из 5'), findsOneWidget);
      expect(find.text('~2 ч 30 мин'), findsOneWidget);
    });

    testWidgets('shows only minutes when less than hour', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.time),
            currentChapterIndex: 0,
            totalChapters: 5,
            scrollProgress: 0.9,
            estimatedMinutesLeft: 10,
            chapterTitle: '',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('~10 мин'), findsOneWidget);
    });
  });

  group('ReaderProgressBar', () {
    testWidgets('renders LinearProgressIndicator', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderProgressBar(
            scrollProgress: 0.5,
            theme: ReaderTheme.dark,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('progress value is passed correctly', (tester) async {
      await tester.pumpWidget(
        wrapInApp(
          const ReaderProgressBar(
            scrollProgress: 0.75,
            theme: ReaderTheme.sepia,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, 0.75);
    });

    testWidgets('exposes a single bounded reading-progress value to screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        wrapInApp(
          const ReaderProgressBar(
            scrollProgress: 1.2,
            theme: ReaderTheme.sepia,
          ),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Прогресс чтения')),
        matchesSemantics(label: 'Прогресс чтения', value: '100%'),
      );
      semantics.dispose();
    });
  });

  group('ReaderScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('rebuilds when controller finishes loading', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(
                const ReaderSettings(
                  separateMargins: true,
                  marginTop: 12,
                  marginBottom: 28,
                  marginLeft: 16,
                  marginRight: 36,
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: ReaderScreen(bookId: 'book-1'),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(ReaderContentBody), findsOneWidget);

      // Dispose the ProviderScope before closing the in-memory database so
      // Drift can cancel its query stream inside the test clock.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('settings removed from a book give way to the common ones at once', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PerBookSettingsService(
        PerBookSettingsDao(db),
      ).saveBookSetting(bookId: 'book-1', key: 'fontSize', value: 30.0);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(ReaderScreen)));
      expect(container.read(readerSettingsProvider).fontSize, 30);

      tester.widget<ReaderBottomBar>(find.byType(ReaderBottomBar)).onAppearance!();
      await tester.pumpAndSettle();
      await openSettingsPage(tester, 'Текст');
      await openSettingsGroup(tester, 'Только для этой книги');
      final reset = find.text('Сбросить').first;
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      await tester.tap(reset);
      await tester.pumpAndSettle();

      expect(
        container.read(readerSettingsProvider).fontSize,
        const ReaderSettings().fontSize,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('the search keeps the typed query when the layers above it change', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();
      tester.widget<ReaderTopBar>(find.byType(ReaderTopBar)).onSearch!();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'текст');

      // A screen reader adds page buttons.
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pump();

      expect(find.widgetWithText(TextField, 'текст'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('a book opens in a window between a phone and a tablet', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(616, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ReaderTopBar), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    for (final (theme, expected) in [
      (ReaderTheme.dark, Brightness.dark),
      (ReaderTheme.sepia, Brightness.light),
      (ReaderTheme.system, Brightness.light),
    ]) {
      testWidgets('panels over a ${theme.name} page are ${expected.name}', (tester) async {
        late BuildContext inside;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              readerSettingsProvider.overrideWith(
                () => _TestReaderSettingsNotifier(ReaderSettings(theme: theme)),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData.light(),
              darkTheme: ThemeData.dark(),
              themeMode: ThemeMode.light,
              home: ReaderPanelTheme(
                child: Builder(
                  builder: (context) {
                    inside = context;
                    return const SizedBox();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(Theme.of(inside).brightness, expected);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }

    testWidgets('a tap on the margin of a wide screen turns the page', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.reset);
      final chapter = ReaderChapter(
        index: 0,
        title: 'Глава 1',
        blocks: [
          for (var i = 0; i < 60; i++) ReaderBlock(index: i, text: 'Абзац $i. ${'слово ' * 40}'),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db, chapter: chapter)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(ReaderScreen)));
      // The screen reads the stored settings when it opens.
      container.read(readerSettingsProvider.notifier).updateTapTurnsPages(true);
      final controller = container.read(readerControllerProvider('book-1'));
      expect(tester.getRect(find.byType(ReaderContentBody)).right, lessThan(1190));
      expect(controller.state.currentPosition.paragraphIndex, 0);

      await tester.tapAt(const Offset(1190, 400));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      final next = controller.state.currentPosition.paragraphIndex;
      expect(next, greaterThan(0));

      await tester.tapAt(const Offset(10, 400));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(controller.state.currentPosition.paragraphIndex, 0);

      // Over the text the page and the margin must not both take the tap.
      await tester.tapAt(const Offset(1000, 400));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(controller.state.currentPosition.paragraphIndex, next);

      // A swipe that begins on the margin turns the page too.
      await tester.flingFrom(const Offset(20, 400), const Offset(200, 0), 1000);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(controller.state.currentPosition.paragraphIndex, 0);
      await tester.flingFrom(const Offset(1170, 400), const Offset(-200, 0), 1000);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(controller.state.currentPosition.paragraphIndex, next);

      // From the very edge it opens the contents and leaves the page.
      final place = controller.state.currentPosition.paragraphIndex;
      await tester.flingFrom(const Offset(1190, 400), const Offset(-200, 0), 1000);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('Закладки'), findsOneWidget);
      expect(controller.state.currentPosition.paragraphIndex, place);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('a found word is marked though it has soft hyphens', (tester) async {
      const chapter = ReaderChapter(
        index: 0,
        title: 'Глава 1',
        blocks: [ReaderBlock(index: 0, text: 'Свет вол\u00ADчьей лу\u00ADны погас')],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db, chapter: chapter)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(
        tester.element(find.byType(ReaderScreen)),
      ).read(readerControllerProvider('book-1')).highlightSearchQuery('Волчьей луны');
      await tester.pumpAndSettle();

      final marked = <String>[];
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        text.text.visitChildren((span) {
          if (span is TextSpan && span.style?.backgroundColor != null) marked.add(span.text ?? '');
          return true;
        });
      }
      expect(marked.map(spokenText), ['волчьей луны']);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('a finished book can be opened again', (tester) async {
      await db.bookDao.upsertReadingProgress(
        ReadingProgressCompanion.insert(
          bookId: 'book-1',
          currentPosition: const Value(0),
          chapterIndex: const Value(0),
          paragraphIndex: const Value(0),
          progressPercent: const Value(1),
          totalPages: const Value(1),
          lastRead: Value(DateTime(2026)),
        ),
      );
      final router = GoRouter(
        initialLocation: '/reader',
        routes: [
          GoRoute(path: '/library', builder: (_, _) => const Text('library')),
          GoRoute(
            path: '/reader',
            builder: (_, _) => const ReaderScreen(bookId: 'book-1'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('library'), findsNothing);
      expect(find.byType(ReaderContentBody), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('leaves a long press to text selection when configured', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();

      final contentGesture = tester.widget<GestureDetector>(
        find.byWidgetPredicate(
          (widget) => widget is GestureDetector && widget.child is RepaintBoundary,
        ),
      );
      final selectionArea = tester.widget<SelectionArea>(find.byType(SelectionArea));

      expect(contentGesture.onLongPress, isNull);
      expect(selectionArea.onSelectionChanged, isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('focus mode does not leave navigation chrome on the reading surface', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings(mode: ReaderMode.focus)),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();

      // Opening a book applies its saved settings, so the mode is set after that.
      ProviderScope.containerOf(
        tester.element(find.byType(ReaderScreen)),
      ).read(readerSettingsProvider.notifier).updateMode(ReaderMode.focus);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Предыдущая страница'), findsNothing);
      expect(find.byTooltip('Следующая страница'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('the open menu of modes keeps the panel on the screen', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.byType(ReaderBottomBar),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      expect(opacity(), 1);

      await tester.tap(find.text('Страницы'));
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('Фокус'), findsOneWidget);
      expect(opacity(), 1);

      await tester.tap(find.text('Страницы').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(opacity(), 0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('Back restores the position before an in-chapter footnote link', (tester) async {
      const chapter = ReaderChapter(
        index: 0,
        title: 'Глава 1',
        blocks: [
          ReaderBlock(
            index: 0,
            text: 'Перейти к примечанию',
            richSpans: [RichSpan(text: 'Перейти к примечанию', href: '#note-1')],
          ),
          ReaderBlock(
            index: 1,
            text: 'Текст примечания.',
            type: BlockType.footnote,
            noteId: 'note-1',
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(
              _FakeBookOpenService(db, chapter: chapter),
            ),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();

      final controller = ProviderScope.containerOf(
        tester.element(find.byType(ReaderScreen)),
      ).read(readerControllerProvider('book-1'));
      expect(controller.state.currentPosition.paragraphIndex, 0);

      // ReaderContentBody receives this callback from the tappable rich span.
      // Calling it here isolates navigation history from text-layout hit testing.
      tester.widget<ReaderContentBody>(find.byType(ReaderContentBody)).onLinkTap!('#note-1');
      await tester.pumpAndSettle();

      expect(controller.hasLinkBack, isTrue);
      expect(controller.state.currentPosition.paragraphIndex, 1);

      expect(controller.popLinkPosition(), isTrue);
      await tester.pumpAndSettle();

      expect(controller.hasLinkBack, isFalse);
      expect(controller.state.currentPosition.paragraphIndex, 0);

      // A bookmark of the very place the book was left at: back has to close the book.
      final here = controller.state.currentPosition;
      await controller.jumpToPositionWhenReady(here);
      expect(controller.hasLinkBack, isFalse);
      await controller.jumpToPositionWhenReady(here.copyWith(paragraphIndex: 1));
      expect(controller.hasLinkBack, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    for (final mode in [ReaderMode.paginated, ReaderMode.continuous]) {
      testWidgets('a long press selects a word, $mode', (tester) async {
        const chapter = ReaderChapter(
          index: 0,
          title: 'Глава 1',
          blocks: [ReaderBlock(index: 0, text: 'Поднялся на палубу корабля и огляделся.')],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db, chapter: chapter)),
              readerSettingsProvider.overrideWith(
                () => _TestReaderSettingsNotifier(ReaderSettings(mode: mode)),
              ),
            ],
            child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSelectionToolbar), findsNothing);
        final text = tester.getTopLeft(find.textContaining('Поднялся'));
        await tester.longPressAt(text + const Offset(60, 12));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSelectionToolbar), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }

    for (final mode in [ReaderMode.paginated, ReaderMode.continuous]) {
      testWidgets('the handle of a selection takes more words, $mode', (tester) async {
        const chapter = ReaderChapter(
          index: 0,
          title: 'Глава 1',
          blocks: [
            ReaderBlock(index: 0, text: 'Поднялся на палубу корабля и огляделся.'),
            ReaderBlock(index: 1, text: 'Вокруг было только море и небо.'),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db, chapter: chapter)),
              readerSettingsProvider.overrideWith(
                () => _TestReaderSettingsNotifier(ReaderSettings(mode: mode)),
              ),
            ],
            child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
          ),
        );
        await tester.pumpAndSettle();
        String selected() =>
            tester.widget<ReaderSelectionToolbar>(find.byType(ReaderSelectionToolbar)).selectedText;
        final text = tester.getTopLeft(find.textContaining('Поднялся'));
        await tester.longPressAt(text + const Offset(60, 12));
        await tester.pumpAndSettle();
        final word = selected();

        final handles = find.descendant(
          of: find.byType(CompositedTransformFollower),
          matching: find.byType(CustomPaint),
        );
        expect(handles, findsNWidgets(2));
        final drag = await tester.startGesture(tester.getCenter(handles.last));
        for (var i = 0; i < 10; i++) {
          await drag.moveBy(const Offset(20, 0));
          await tester.pump(const Duration(milliseconds: 20));
        }
        await drag.up();
        await tester.pumpAndSettle();

        expect(selected().length, greaterThan(word.length + 5));
        tester.element(find.byType(ReaderScreen)).markNeedsBuild();
        await tester.pumpAndSettle();
        expect(handles, findsNWidgets(2));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }

    testWidgets('a word is explained over the page', (tester) async {
      const chapter = ReaderChapter(
        index: 0,
        title: 'Глава 1',
        blocks: [
          ReaderBlock(
            index: 0,
            text: 'Поднялся на ют корабля',
            richSpans: [
              RichSpan(text: 'Поднялся на '),
              RichSpan(text: 'ют', href: '#yut'),
              RichSpan(text: ' корабля'),
            ],
          ),
          ReaderBlock(index: 1, text: 'Ют', type: BlockType.footnote, noteId: 'yut'),
          ReaderBlock(index: 2, text: 'Кормовая часть палубы.'),
          ReaderBlock(index: 3, text: 'Ял', type: BlockType.footnote, noteId: 'yal'),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            bookOpenServiceProvider.overrideWithValue(_FakeBookOpenService(db, chapter: chapter)),
            readerSettingsProvider.overrideWith(
              () => _TestReaderSettingsNotifier(const ReaderSettings()),
            ),
          ],
          child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
        ),
      );
      await tester.pumpAndSettle();
      final controller = ProviderScope.containerOf(
        tester.element(find.byType(ReaderScreen)),
      ).read(readerControllerProvider('book-1'));
      final content = tester.widget<ReaderContentBody>(find.byType(ReaderContentBody));
      content.onLinkTap!('#yut');
      await tester.pumpAndSettle();
      expect(controller.hasLinkBack, isFalse);

      await tester.tap(find.text('Открыть в книге'));
      await tester.pumpAndSettle();
      expect(controller.hasLinkBack, isTrue);
      expect(controller.state.currentPosition.paragraphIndex, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets(
      'ignores small macOS precise scroll deltas in paginated mode',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              bookOpenServiceProvider.overrideWithValue(_TwoChapterBookOpenService(db)),
              readerSettingsProvider.overrideWith(
                () => _TestReaderSettingsNotifier(const ReaderSettings()),
              ),
            ],
            child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
          ),
        );
        await tester.pumpAndSettle();

        final content = find.byType(ReaderContentBody);
        final pointer = TestPointer(1, ui.PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(tester.getCenter(content)));
        for (var i = 0; i < 6; i++) {
          await tester.sendEventToBinding(pointer.scroll(const Offset(0, 10)));
        }
        await tester.pumpAndSettle();

        expect(tester.widget<ReaderContentBody>(content).initialPage, 0);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
      variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.macOS}),
    );

    for (final hyphenation in [true, false]) {
      testWidgets(
        'keeps a soft-hyphenated first-word selection and paragraph anchor, hyphenation $hyphenation',
        (tester) async {
          tester.view.physicalSize = const ui.Size(1600, 1200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const firstWord = 'пре\u00adвращение';
          await ReaderSettingsPersistence.save(ReaderSettings(hyphenation: hyphenation));
          final shownWord = hyphenation ? firstWord : 'пре\u2060вращение';
          const paragraph = '$firstWord начинается с мягкого переноса.';
          const chapter = ReaderChapter(
            index: 0,
            title: 'Глава 1',
            blocks: [ReaderBlock(index: 0, text: paragraph)],
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                databaseProvider.overrideWithValue(db),
                bookOpenServiceProvider.overrideWithValue(
                  _FakeBookOpenService(db, chapter: chapter),
                ),
                readerSettingsProvider.overrideWith(
                  () => _TestReaderSettingsNotifier(ReaderSettings(hyphenation: hyphenation)),
                ),
              ],
              child: const MaterialApp(home: ReaderScreen(bookId: 'book-1')),
            ),
          );
          await tester.pumpAndSettle();

          final renderParagraph = tester.renderObject<RenderParagraph>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is RichText &&
                  widget.text.toPlainText(includeSemanticsLabels: false).contains(shownWord),
            ),
          );
          final caretOffset = renderParagraph.getOffsetForCaret(
            const TextPosition(offset: 2),
            const ui.Rect.fromLTWH(0, 0, 2, 20),
          );
          final gesture = await tester.startGesture(renderParagraph.localToGlobal(caretOffset));
          addTearDown(gesture.removePointer);
          await tester.pump(const Duration(milliseconds: 500));
          await gesture.up();
          await tester.pumpAndSettle();

          expect(renderParagraph.selections, hasLength(1));
          final toolbar = tester.widget<ReaderSelectionToolbar>(
            find.byType(ReaderSelectionToolbar),
          );
          expect(toolbar.selectedText, firstWord);
          expect(toolbar.chapterIndex, 0);
          expect(toolbar.paragraphIndex, 0);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
        variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.android}),
      );
    }
  });

  testWidgets('RSVP skip controls work when the loaded chapter has no text', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'book-1',
            title: 'Тестовая книга',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Глава 1'],
          ),
          loadedChapters: const {
            0: ReaderChapter(index: 0, title: 'Глава 1', blocks: []),
          },
          settings: const ReaderSettings(mode: ReaderMode.rsvp),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    await tester.tap(find.widgetWithIcon(IconButton, Icons.skip_next));

    expect(tester.takeException(), isNull);
    expect(find.text('300 сл/мин  ·  0/0'), findsOneWidget);
  });

  testWidgets('honours the system reduce-motion preference for paginated turns', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: wrapInApp(
          ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'book-1',
              title: 'Тестовая книга',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Глава 1'],
            ),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: 'Глава 1',
                blocks: [ReaderBlock(index: 0, text: 'Текст книги.')],
              ),
            },
            settings: const ReaderSettings(pageTurnAnimation: PageTurnAnimation.fade),
            scrollController: scrollController,
            onTap: _ignoreTap,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(AnimatedSwitcher), findsNothing);
  });

  testWidgets('repaginates when the system text scale changes', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final chapter = ReaderChapter(
      index: 0,
      title: 'Глава 1',
      blocks: List<ReaderBlock>.generate(
        24,
        (index) => ReaderBlock(
          index: index,
          text: 'Длинный абзац для проверки системного масштаба текста. ' * 3,
        ),
      ),
    );

    Widget buildAtScale(double scale) => MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'book-1',
            title: 'Тестовая книга',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Глава 1'],
          ),
          loadedChapters: {0: chapter},
          settings: const ReaderSettings(),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    await tester.pumpWidget(buildAtScale(1));
    await tester.pump();
    final normalPageCount =
        (tester.widget<PageView>(find.byType(PageView)).childrenDelegate.estimatedChildCount ?? 0);

    await tester.pumpWidget(buildAtScale(2));
    await tester.pump();
    final enlargedPageCount =
        (tester.widget<PageView>(find.byType(PageView)).childrenDelegate.estimatedChildCount ?? 0);

    expect(enlargedPageCount, greaterThan(normalPageCount));
  });

  testWidgets('shows a controlled placeholder for an unsupported comic image codec', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'comic',
            title: 'Comic',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Pages'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Pages',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: '',
                  type: BlockType.image,
                  imageUrl: 'data:image/jxl;base64,/wo=',
                ),
              ],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    await tester.pump();

    expect(find.byIcon(Icons.broken_image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a controlled placeholder for a malformed WebP data URI', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'broken-comic',
            title: 'Broken comic',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Pages'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Pages',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: '',
                  type: BlockType.image,
                  imageUrl: 'data:image/webp;base64,abc!',
                ),
              ],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.broken_image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('provides a controlled placeholder when a cached SVG was removed', (tester) async {
    const missingSvgPath = '/tmp/glibusta-missing-cover.svg';

    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'broken-svg',
            title: 'Broken SVG',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Pages'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Pages',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: '',
                  type: BlockType.image,
                  imageUrl: missingSvgPath,
                ),
              ],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    final finder = find.byType(SvgPicture);
    final svg = tester.widget<SvgPicture>(finder);
    final fallback = svg.errorBuilder!(
      tester.element(finder),
      StateError('missing'),
      StackTrace.current,
    );
    expect((fallback as Icon).icon, Icons.broken_image);
  });

  testWidgets('keeps fixed-layout page count stable while chapters load lazily', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'fixed-layout',
            title: 'Fixed layout',
            authors: [],
            chapterCount: 3,
            chapterTitles: ['1', '2', '3'],
            metadata: {'isFixedLayout': true},
          ),
          loadedChapters: const {
            0: ReaderChapter(index: 0, title: '1', blocks: []),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    final pageView = tester.widget<PageView>(find.byType(PageView));
    final delegate = pageView.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.estimatedChildCount, 3);
  });

  testWidgets('opens a paginated chapter at the saved paragraph', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final blocks = List<ReaderBlock>.generate(
      4,
      (index) => ReaderBlock(
        index: index,
        text: 'Paragraph $index\n${List<String>.filled(60, 'long reader line').join('\n')}',
      ),
    );

    await tester.pumpWidget(
      wrapInApp(
        SizedBox(
          width: 320,
          height: 400,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'semantic-page-restore',
              title: 'Semantic page restore',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Chapter'],
            ),
            loadedChapters: {
              0: ReaderChapter(index: 0, title: 'Chapter', blocks: blocks),
            },
            settings: const ReaderSettings(),
            scrollController: scrollController,
            initialParagraph: 2,
            onTap: _ignoreTap,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The first line of the paragraph, not a later page of it.
    final top = tester.getRect(find.textContaining('Paragraph 2')).top;
    final page = tester.getRect(find.byType(PageView));
    expect(top, inInclusiveRange(page.top, page.bottom));
  });

  testWidgets('turning pages shows every line of a paragraph taller than the screen', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final turns = StreamController<int>();
    addTearDown(turns.close);
    final text = List.generate(60, (i) => 'line $i').join('\n');

    await tester.pumpWidget(
      wrapInApp(
        SizedBox(
          width: 320,
          height: 400,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'tall',
              title: 'Tall',
              authors: [],
              chapterCount: 1,
              chapterTitles: [''],
            ),
            loadedChapters: {
              0: ReaderChapter(
                index: 0,
                title: '',
                blocks: [
                  const ReaderBlock(index: 0, text: 'Before'),
                  ReaderBlock(index: 1, text: text),
                  const ReaderBlock(index: 2, text: 'After'),
                ],
              ),
            },
            settings: const ReaderSettings(),
            scrollController: scrollController,
            pageTurns: turns.stream,
            onTap: _ignoreTap,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pages = tester
        .widget<PageView>(find.byType(PageView))
        .childrenDelegate
        .estimatedChildCount!;
    var shown = 0.0;
    var fullHeight = 0.0;
    for (var i = 0; i < pages; i++) {
      final paragraph = find.textContaining('line 30', findRichText: true);
      if (paragraph.evaluate().isNotEmpty) {
        final page = tester.getRect(find.byType(PageView));
        final clip = tester.getRect(
          find.ancestor(of: paragraph, matching: find.byType(ClipRect)).first,
        );
        final rect = tester.getRect(paragraph);
        fullHeight = rect.height;
        shown += rect.intersect(clip).intersect(page).height;
      }
      turns.add(1);
      await tester.pumpAndSettle();
    }
    expect(pages, greaterThan(2));
    expect(shown, closeTo(fullHeight, 2));
    expect(find.textContaining('After'), findsOneWidget);
  });

  testWidgets('fills pages by cutting paragraphs and shows every line once', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final turns = StreamController<int>.broadcast();
    addTearDown(turns.close);
    final places = <(int, double)>[];
    Widget reader({double fontSize = 18, int paragraph = 0, double part = 0}) => wrapInApp(
      SizedBox(
        width: 320,
        height: 400,
        child: ReaderContentBody(
          key: ValueKey((paragraph, part)),
          metadata: const NormalizedBookMetadata(
            id: 'filled',
            title: 'Filled',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Chapter'],
          ),
          loadedChapters: {
            0: ReaderChapter(
              index: 0,
              title: 'Chapter',
              blocks: [
                for (var i = 0; i < 12; i++)
                  if (i == 5)
                    const ReaderBlock(index: 5, text: 'Heading', type: BlockType.heading)
                  else
                    ReaderBlock(
                      index: i,
                      text: List.generate(9, (line) => 'paragraph $i, line $line').join('\n'),
                    ),
              ],
            ),
          },
          settings: ReaderSettings(fontSize: fontSize),
          scrollController: scrollController,
          initialParagraph: paragraph,
          initialPart: part,
          pageTurns: turns.stream,
          onFocusPositionChanged: (_, paragraph, {double part = 0}) =>
              places.add((paragraph, part)),
          onTap: _ignoreTap,
        ),
      ),
    );
    await tester.pumpWidget(reader());
    await tester.pumpAndSettle();

    final pages = tester
        .widget<PageView>(find.byType(PageView))
        .childrenDelegate
        .estimatedChildCount!;
    final shown = <int, double>{};
    final full = <int, double>{};
    for (var page = 0; page < pages; page++) {
      final view = tester.getRect(find.byType(PageView));
      var bottom = view.top;
      for (var i = 0; i < 12; i++) {
        final text = find.textContaining(i == 5 ? 'Heading' : 'paragraph $i,', findRichText: true);
        if (text.evaluate().isEmpty) continue;
        final clips = find.ancestor(of: text, matching: find.byType(ClipRect));
        final rect = tester.getRect(text);
        full[i] = rect.height;
        var visible = rect.intersect(view);
        if (clips.evaluate().isNotEmpty) visible = visible.intersect(tester.getRect(clips.first));
        if (visible.height <= 0) continue;
        shown[i] = (shown[i] ?? 0) + visible.height;
        bottom = math.max(bottom, visible.bottom);
      }
      // Up to two lines are left free for the rules about lonely lines, and more
      // when a heading goes to the next page with its text.
      final beforeHeading = shown.containsKey(4) && !shown.containsKey(5);
      final free = beforeHeading ? 165 : 110;
      if (page < pages - 1) expect(view.bottom - bottom, lessThan(free), reason: 'page $page');
      turns.add(1);
      await tester.pumpAndSettle();
    }
    expect(shown.keys, hasLength(12));
    for (final i in shown.keys) {
      expect(shown[i], closeTo(full[i]!, 2), reason: 'block $i');
    }

    // A page that starts in the middle of a paragraph opens again as it was.
    final middle = places.firstWhere((place) => place.$2 > 0);
    await tester.pumpWidget(reader(paragraph: middle.$1, part: middle.$2));
    await tester.pumpAndSettle();
    final top = tester.getRect(
      find.textContaining('paragraph ${middle.$1},', findRichText: true),
    );
    expect(top.top, lessThan(tester.getRect(find.byType(PageView)).top));
  });

  testWidgets('opens a fixed-layout EPUB at its restored spine page', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'fixed-layout-restore',
            title: 'Fixed layout',
            authors: [],
            chapterCount: 3,
            chapterTitles: ['1', '2', '3'],
            metadata: {'isFixedLayout': true},
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: '1',
              blocks: [ReaderBlock(index: 0, text: 'page 1')],
            ),
            1: ReaderChapter(
              index: 1,
              title: '2',
              blocks: [ReaderBlock(index: 0, text: 'page 2')],
            ),
            2: ReaderChapter(
              index: 2,
              title: '3',
              blocks: [ReaderBlock(index: 0, text: 'page 3')],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          initialPage: 2,
          onTap: _ignoreTap,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('page 3'), findsOneWidget);
    expect(find.text('page 1'), findsNothing);
  });

  testWidgets('renders transparent WebP comic pages without dropping alpha', (tester) async {
    const transparentWebp = 'UklGRh4AAABXRUJQVlA4TBEAAAAvAUAAEA8Q8x/zH4wRiOh/CAA=';
    const transparentWebpUri =
        'data:image/webp;base64,UklGRh4AAABXRUJQVlA4TBEAAAAvAUAAEA8Q8x/zH4wRiOh/CAA=';
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'transparent-comic',
            title: 'Transparent comic',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Pages'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Pages',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: '',
                  type: BlockType.image,
                  imageUrl: transparentWebpUri,
                ),
              ],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as MemoryImage;
    expect(provider.bytes, base64Decode(transparentWebp));
    // Image decoding is real async work, which never completes in fake time.
    final rgba = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(provider.bytes);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData();
      codec.dispose();
      frame.image.dispose();
      return data;
    });

    expect(rgba, isNotNull);
    expect(rgba!.getUint8(3), 0, reason: 'top-left pixel must remain transparent');
    expect(rgba.getUint8(15), 255, reason: 'bottom-right pixel must remain opaque');
    expect(find.byIcon(Icons.broken_image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses EPUB RTL metadata for direction-aware list layout', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'rtl-book',
            title: 'كتاب',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['فصل'],
            metadata: {'textDirection': 'rtl'},
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'فصل',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: '',
                  type: BlockType.list,
                  listItems: [ReaderBlock(index: 0, text: 'عنصر')],
                ),
              ],
            ),
          },
          settings: const ReaderSettings(),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Directionality && widget.textDirection == TextDirection.rtl,
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Padding &&
            widget.padding is EdgeInsetsDirectional &&
            (widget.padding as EdgeInsetsDirectional).start == 24,
      ),
      findsWidgets,
    );
  });

  testWidgets('renders EPUB rich-span hard breaks as a newline', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'epub-hard-break',
            title: 'EPUB hard break',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Chapter'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Chapter',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: 'First\nsecond line.',
                  richSpans: [
                    RichSpan(text: 'First', href: '#note'),
                    RichSpan(text: '', lineBreak: true),
                    RichSpan(text: 'second', href: '#note'),
                    RichSpan(text: ' line.'),
                  ],
                ),
              ],
            ),
          },
          settings: const ReaderSettings(),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.textSpan?.toPlainText().endsWith('First\nsecond line.') == true,
      ),
    );
    expect(text.textSpan!.toPlainText(), endsWith('First\nsecond line.'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark reader themes ignore hardcoded EPUB text colors', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'dark-epub',
            title: 'Dark EPUB',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Chapter'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Chapter',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: 'Hardcoded',
                  richSpans: [RichSpan(text: 'Hardcoded', color: '#808080')],
                ),
              ],
            ),
          },
          settings: const ReaderSettings(theme: ReaderTheme.dark),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    expect(find.byType(ReaderContentBody), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark reader theme keeps quote and cite blocks readable without a light surface', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'dark-quote-epub',
            title: 'Dark quote EPUB',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Chapter'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Chapter',
              blocks: [
                ReaderBlock(index: 0, text: 'Quoted EPUB content', type: BlockType.quote),
                ReaderBlock(index: 1, text: 'Cited callout content', type: BlockType.cite),
              ],
            ),
          },
          settings: const ReaderSettings(theme: ReaderTheme.dark),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );

    final colors = ReaderColors.forTheme(ReaderTheme.dark);
    final quote = tester.widget<Text>(find.text('Quoted EPUB content'));
    final cite = tester.widget<Text>(find.text('Cited callout content'));
    for (final text in [quote, cite]) {
      expect(text.style?.color, colors.text);
      expect(text.style?.fontStyle, FontStyle.italic);
      final foreground = text.style!.color!;
      final lighter = foreground.computeLuminance() > colors.scaffold.computeLuminance()
          ? foreground
          : colors.scaffold;
      final darker = identical(lighter, foreground) ? colors.scaffold : foreground;
      expect(
        (lighter.computeLuminance() + 0.05) / (darker.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }

    for (final text in ['Quoted EPUB content', 'Cited callout content']) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(text), matching: find.byType(Container)).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, isNull, reason: 'semantic reader blocks keep the reader surface');
      expect(decoration.border, isA<BorderDirectional>());
    }
  });

  testWidgets('reapplies EPUB span colors when the reader theme changes', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    Widget buildReader(ReaderTheme theme) {
      return wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'theme-switch-epub',
            title: 'Theme switch EPUB',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Chapter'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Chapter',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: 'Colorful',
                  richSpans: [RichSpan(text: 'Colorful', color: '#ff0000')],
                ),
              ],
            ),
          },
          settings: ReaderSettings(theme: theme),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      );
    }

    Text coloredText() => tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.textSpan?.toPlainText().endsWith('Colorful') == true,
      ),
    );

    await tester.pumpWidget(buildReader(ReaderTheme.dark));
    await tester.pumpAndSettle();
    final darkSpan = (coloredText().textSpan! as TextSpan).children!.last as TextSpan;
    expect(darkSpan.style!.color, const Color(0xFFE6E1E5));

    await tester.pumpWidget(buildReader(ReaderTheme.light));
    await tester.pumpAndSettle();
    final lightSpan = (coloredText().textSpan! as TextSpan).children!.last as TextSpan;
    expect(lightSpan.style!.color, const Color(0xFFFF0000));
  });

  testWidgets('renders UTF-8 umlauts from reader blocks without replacement characters', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    const paragraph = 'F\u00fcr Gr\u00f6\u00dfe und M\u00f6glichkeit: \u00e4\u00f6\u00fc\u00df.';

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'utf8-umlauts',
            title: 'UTF-8 umlauts',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Chapter'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Chapter',
              blocks: [ReaderBlock(index: 0, text: paragraph)],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final renderedParagraph = tester.widget<RichText>(
      find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText().contains(paragraph),
      ),
    );
    expect(renderedParagraph.text.toPlainText(), contains(paragraph));
    expect(renderedParagraph.text.toPlainText(), isNot(contains('\u{fffd}')));
  });

  testWidgets('focus mode uses the dark system link color', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MediaQuery(
          data: const MediaQueryData(platformBrightness: Brightness.dark),
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: ReaderContentBody(
                metadata: const NormalizedBookMetadata(
                  id: 'system-dark-focus',
                  title: 'System dark focus',
                  authors: [],
                  chapterCount: 1,
                  chapterTitles: ['Chapter'],
                ),
                loadedChapters: const {
                  0: ReaderChapter(
                    index: 0,
                    title: 'Chapter',
                    blocks: [
                      ReaderBlock(
                        index: 0,
                        text: 'Link',
                        richSpans: [
                          RichSpan(text: 'The '),
                          RichSpan(text: 'Link', href: '#target'),
                        ],
                      ),
                    ],
                  ),
                },
                settings: const ReaderSettings(mode: ReaderMode.focus),
                scrollController: scrollController,
                onTap: _ignoreTap,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final text = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.textSpan?.toPlainText().endsWith('Link') == true,
      ),
    );
    final textSpan = text.textSpan! as TextSpan;
    final linkSpan = textSpan.children!.last as TextSpan;
    expect(linkSpan.style!.decorationColor, const Color(0xFF64B5F6).withValues(alpha: 0.6));
  });

  for (final mode in [ReaderMode.focus, ReaderMode.rsvp]) {
    testWidgets('${mode.name} mode keeps its place while chapters load around it', (tester) async {
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      ReaderChapter chapter(int index) => ReaderChapter(
        index: index,
        title: '',
        blocks: [
          for (var i = 0; i < 4; i++) ReaderBlock(index: i, text: 'c${index}p$i next$i'),
        ],
      );
      var place = (1, 2);
      var taps = 0;
      Future<void> show(Map<int, ReaderChapter> chapters) => tester.pumpWidget(
        wrapInApp(
          SizedBox(
            width: 320,
            height: 400,
            child: ReaderContentBody(
              metadata: const NormalizedBookMetadata(
                id: 'place',
                title: 'Place',
                authors: [],
                chapterCount: 3,
                chapterTitles: ['', '', ''],
              ),
              loadedChapters: chapters,
              settings: ReaderSettings(mode: mode),
              scrollController: scrollController,
              initialPage: place.$1,
              initialParagraph: place.$2,
              onTap: (_) => taps++,
              onFocusPositionChanged: (chapter, paragraph, {part = 0}) =>
                  place = (chapter, paragraph),
            ),
          ),
        ),
      );

      // The chapter with the place comes later than its neighbour.
      await show({0: chapter(0)});
      expect(find.textContaining('c0'), findsNothing);
      await show({1: chapter(1)});
      expect(find.textContaining('c1p2'), findsOneWidget);
      await show({0: chapter(0), 1: chapter(1), 2: chapter(2)});
      expect(find.textContaining('c1p2'), findsOneWidget);

      if (mode == ReaderMode.focus) {
        await tester.fling(find.byType(PageView), const Offset(0, -300), 1000);
      } else {
        await tester.tap(find.byIcon(Icons.play_arrow));
        await tester.pump(const Duration(milliseconds: 201));
        expect(find.text('next2'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byIcon(Icons.pause));
      }
      await tester.pumpAndSettle();
      expect(place, (1, 3));
      await show({1: chapter(1), 2: chapter(2)});
      expect(find.textContaining('c1p3'), findsOneWidget);

      final tapsBefore = taps;
      await tester.tapAt(tester.getTopLeft(find.byType(ReaderContentBody)) + const Offset(160, 60));
      await tester.pump(const Duration(milliseconds: 400));
      expect(taps, tapsBefore + 1, reason: 'the panel must stay within reach');

      place = (2, 1);
      await show({1: chapter(1), 2: chapter(2)});
      await tester.pumpAndSettle();
      expect(find.textContaining('c2p1'), findsOneWidget);
    });
  }

  testWidgets('focus mode restores and reports its paragraph position', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final reportedPositions = <(int, int)>[];

    await tester.pumpWidget(
      wrapInApp(
        SizedBox(
          width: 320,
          height: 400,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'focus-position',
              title: 'Focus position',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Chapter'],
            ),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: 'Chapter',
                blocks: [
                  ReaderBlock(index: 0, text: 'First paragraph'),
                  ReaderBlock(index: 1, text: 'Second paragraph'),
                ],
              ),
            },
            settings: const ReaderSettings(mode: ReaderMode.focus),
            scrollController: scrollController,
            initialParagraph: 1,
            onTap: _ignoreTap,
            onFocusPositionChanged: (chapter, paragraph, {part = 0}) {
              reportedPositions.add((chapter, paragraph));
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Second paragraph'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(reportedPositions, contains((0, 0)));
  });

  testWidgets('keeps a wide EPUB table horizontally reachable', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    const lastCell = 'rightmost-column';

    await tester.pumpWidget(
      wrapInApp(
        SizedBox(
          width: 320,
          height: 240,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'wide-table',
              title: 'Wide table',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Chapter'],
            ),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: '',
                blocks: [
                  ReaderBlock(
                    index: 0,
                    text: '',
                    type: BlockType.table,
                    tableRows: [
                      ['first-column', 'middle-column', lastCell],
                      [
                        'unbreakable-content-that-makes-the-table-wider-than-the-reader',
                        'more-unbreakable-content-that-preserves-the-natural-column-width',
                        'final-unbreakable-content-that-needs-horizontal-scrolling',
                      ],
                    ],
                  ),
                ],
              ),
            },
            settings: const ReaderSettings(mode: ReaderMode.continuous),
            scrollController: scrollController,
            onTap: _ignoreTap,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final tableScroller = find.byWidgetPredicate(
      (widget) => widget is SingleChildScrollView && widget.scrollDirection == Axis.horizontal,
    );
    expect(tableScroller, findsOneWidget);
    expect(tester.getRect(find.text('rightmost\u2011column')).left, greaterThan(320));

    final tableScrollable = tester.state<ScrollableState>(
      find.descendant(of: tableScroller, matching: find.byType(Scrollable)),
    );
    expect(tableScrollable.position.maxScrollExtent, greaterThan(0));
    tableScrollable.position.jumpTo(tableScrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();

    expect(tester.getRect(find.text('rightmost\u2011column')).left, lessThan(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders FB2-style table and illustration blocks without a narrow-layout crash', (
    tester,
  ) async {
    const illustration =
        'data:image/webp;base64,'
        'UklGRh4AAABXRUJQVlA4TBEAAAAvAUAAEA8Q8x/zH4wRiOh/CAA=';
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        SizedBox(
          width: 320,
          height: 480,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'fb2-table-image',
              title: 'FB2 table and image',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Chapter'],
            ),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: '',
                blocks: [
                  ReaderBlock(
                    index: 0,
                    text: '',
                    type: BlockType.table,
                    tableRows: [
                      ['Header'],
                      [
                        'unbreakable-table-cell-content-for-a-narrow-reader',
                        'Second cell',
                      ],
                    ],
                  ),
                  ReaderBlock(
                    index: 1,
                    text: '',
                    type: BlockType.image,
                    imageUrl: illustration,
                    imageAlt: 'Illustration',
                  ),
                ],
              ),
            },
            settings: const ReaderSettings(mode: ReaderMode.continuous),
            scrollController: scrollController,
            onTap: _ignoreTap,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is SingleChildScrollView && widget.scrollDirection == Axis.horizontal,
      ),
      findsOneWidget,
    );
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('exposes chapter and rich block headings without duplicate semantics', (
    tester,
  ) async {
    final scrollController = ScrollController();
    final semantics = tester.ensureSemantics();
    String? openedLink;
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      wrapInApp(
        ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'semantic-headings',
            title: 'Semantic headings',
            authors: [],
            chapterCount: 1,
            chapterTitles: ['Глава доступности'],
          ),
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: 'Глава доступности',
              blocks: [
                ReaderBlock(
                  index: 0,
                  text: 'Раздел доступности',
                  type: BlockType.heading,
                ),
                ReaderBlock(
                  index: 1,
                  text: 'Ссылка в заголовке',
                  type: BlockType.heading,
                  richSpans: [RichSpan(text: 'Ссылка в заголовке', href: '#note')],
                ),
              ],
            ),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: scrollController,
          onTap: _ignoreTap,
          onLinkTap: (href) => openedLink = href,
        ),
      ),
    );
    await tester.pump();

    final chapterHeading = find.bySemanticsLabel('Глава доступности');
    final blockHeading = find.bySemanticsLabel('Раздел доступности');
    expect(chapterHeading, findsOneWidget);
    expect(blockHeading, findsOneWidget);
    expect(
      tester.getSemantics(chapterHeading),
      matchesSemantics(label: 'Глава доступности', isHeader: true),
    );
    expect(
      tester.getSemantics(blockHeading),
      matchesSemantics(label: 'Раздел доступности', isHeader: true),
    );

    // The middle of the line may be empty: a font loaded by another test is narrower.
    await tester.tapOnText(find.textRange.ofSubstring('Ссылка в заголовке'));
    expect(openedLink, '#note');
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('opens an illustration in an accessible full-screen viewer', (tester) async {
    const illustration =
        'data:image/webp;base64,'
        'UklGRh4AAABXRUJQVlA4TBEAAAAvAUAAEA8Q8x/zH4wRiOh/CAA=';
    final scrollController = ScrollController();
    final semantics = tester.ensureSemantics();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorKey: rootNavigatorKey,
          home: Scaffold(
            body: ReaderContentBody(
              metadata: const NormalizedBookMetadata(
                id: 'accessible-image',
                title: 'Accessible image',
                authors: [],
                chapterCount: 1,
                chapterTitles: ['Chapter'],
              ),
              loadedChapters: const {
                0: ReaderChapter(
                  index: 0,
                  title: '',
                  blocks: [
                    ReaderBlock(
                      index: 0,
                      text: '',
                      type: BlockType.image,
                      imageUrl: illustration,
                      imageAlt: 'Иллюстрация',
                    ),
                  ],
                ),
              },
              settings: const ReaderSettings(mode: ReaderMode.continuous),
              scrollController: scrollController,
              onTap: _ignoreTap,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final openImage = find.bySemanticsLabel(
      'Открыть Иллюстрация в полноэкранном режиме',
    );
    expect(openImage, findsOneWidget);

    tester.semantics.tap(
      find.semantics.byLabel('Открыть Иллюстрация в полноэкранном режиме'),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Полноэкранный просмотр изображения'), findsOneWidget);
    // A small picture grows to the screen.
    expect(
      tester.getSize(
        find.descendant(of: find.byType(InteractiveViewer).last, matching: find.byType(Image)),
      ),
      tester.view.physicalSize / tester.view.devicePixelRatio,
    );
    final close = find.bySemanticsLabel('Закрыть полноэкранный просмотр изображения');
    expect(close, findsOneWidget);

    tester.semantics.tap(
      find.semantics.byLabel('Закрыть полноэкранный просмотр изображения'),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Полноэкранный просмотр изображения'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('opens explicit image actions after a long press', (tester) async {
    const illustration =
        'data:image/webp;base64,'
        'UklGRh4AAABXRUJQVlA4TBEAAAAvAUAAEA8Q8x/zH4wRiOh/CAA=';
    final scrollController = ScrollController();
    final semantics = tester.ensureSemantics();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorKey: rootNavigatorKey,
          home: Scaffold(
            body: ReaderContentBody(
              metadata: const NormalizedBookMetadata(
                id: 'long-press-image',
                title: 'Long press image',
                authors: [],
                chapterCount: 1,
                chapterTitles: ['Chapter'],
              ),
              loadedChapters: const {
                0: ReaderChapter(
                  index: 0,
                  title: '',
                  blocks: [
                    ReaderBlock(
                      index: 0,
                      text: '',
                      type: BlockType.image,
                      imageUrl: illustration,
                      imageAlt: 'Иллюстрация',
                    ),
                  ],
                ),
              },
              settings: const ReaderSettings(mode: ReaderMode.continuous),
              scrollController: scrollController,
              onTap: _ignoreTap,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    tester.semantics.longPress(
      find.semantics.byLabel('Открыть Иллюстрация в полноэкранном режиме'),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Действия с изображением'), findsOneWidget);
    expect(find.text('Поделиться изображением'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  for (final (mode, hasOwn) in [
    (ReaderMode.continuous, false),
    (ReaderMode.continuous, true),
    (ReaderMode.paginated, true),
  ]) {
    testWidgets('a cover is shown once in $mode, own picture: $hasOwn', (tester) async {
      const cover =
          'data:image/webp;base64,'
          'UklGRh4AAABXRUJQVlA4TBEAAAAvAUAAEA8Q8x/zH4wRiOh/CAA=';
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      await tester.pumpWidget(
        wrapInApp(
          ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'with-cover',
              title: 'With cover',
              authors: [],
              chapterCount: 1,
              chapterTitles: [''],
              coverUrl: cover,
            ),
            loadedChapters: {
              0: ReaderChapter(
                index: 0,
                title: '',
                blocks: [
                  if (hasOwn)
                    const ReaderBlock(
                      index: 0,
                      text: '',
                      type: BlockType.image,
                      imageUrl: cover,
                    ),
                  const ReaderBlock(index: 1, text: 'Первый абзац'),
                ],
              ),
            },
            settings: ReaderSettings(mode: mode),
            scrollController: scrollController,
            onTap: _ignoreTap,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Image, skipOffstage: false), findsOneWidget);
    });
  }

  testWidgets('a long chapter opens at the saved paragraph after it is measured', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final positions = <(int, int)>[];
    var ends = 0;
    Widget reader(ReaderSettings settings) => wrapInApp(
      SizedBox(
        width: 320,
        height: 480,
        child: ReaderContentBody(
          metadata: const NormalizedBookMetadata(
            id: 'long-chapter',
            title: 'Long chapter',
            authors: [],
            chapterCount: 2,
            chapterTitles: ['One', 'Two'],
          ),
          loadedChapters: {
            1: ReaderChapter(
              index: 1,
              title: '',
              blocks: [
                for (var i = 0; i < 900; i++)
                  ReaderBlock(index: i, text: 'Paragraph number $i. ${'word ' * 14}'),
              ],
            ),
            0: const ReaderChapter(
              index: 0,
              title: '',
              blocks: [ReaderBlock(index: 0, text: 'The start')],
            ),
          },
          settings: settings,
          scrollController: scrollController,
          onTap: _ignoreTap,
          initialPage: 1,
          initialParagraph: 700,
          onEndReached: () => ends++,
          onFocusPositionChanged: (chapter, paragraph, {part = 0}) =>
              positions.add((chapter, paragraph)),
        ),
      ),
    );
    int pageCount() =>
        tester.widget<PageView>(find.byType(PageView)).childrenDelegate.estimatedChildCount!;
    final saved = find.textContaining('Paragraph number 700.');

    await tester.pumpWidget(reader(const ReaderSettings(fontSize: 10)));
    // The saved place is shown at once, without waiting for the whole chapter.
    await tester.pump(Duration.zero);
    expect(saved, findsOneWidget);
    await tester.pumpWidget(reader(const ReaderSettings(fontSize: 10).copyWith()));
    await tester.pumpAndSettle();
    expect(saved, findsOneWidget);
    final pages = pageCount();
    expect(pages, greaterThan(50));

    // The same for a new font size.
    await tester.pumpWidget(reader(const ReaderSettings(fontSize: 24)));
    expect(saved, findsOneWidget);
    expect(pageCount(), 2);
    await tester.pump(Duration.zero);
    // No other page is shown in between.
    expect(saved, findsOneWidget);
    await tester.pumpAndSettle();
    expect(pageCount(), greaterThan(pages));
    expect(saved, findsOneWidget);

    expect(positions.where((p) => p.$1 != 1 || (p.$2 - 700).abs() > 10), isEmpty);
    // A waiting chapter is not the end of the book: that would mark it as read and close it.
    expect(ends, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps an oversized paginated block vertically reachable', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final longBlock = List<String>.filled(80, 'A very tall reader block.').join('\n');

    await tester.pumpWidget(
      wrapInApp(
        SizedBox(
          width: 320,
          height: 180,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'oversized-block',
              title: 'Oversized block',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Chapter'],
            ),
            loadedChapters: {
              0: ReaderChapter(
                index: 0,
                title: '',
                blocks: [ReaderBlock(index: 0, text: longBlock)],
              ),
            },
            settings: const ReaderSettings(),
            scrollController: scrollController,
            onTap: _ignoreTap,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final pages = find.byType(PageView);
    final count = tester.widget<PageView>(pages).childrenDelegate.estimatedChildCount!;
    expect(count, greaterThan(1));
    expect(
      tester.getRect(find.textContaining('A very tall')).bottom,
      greaterThan(tester.getRect(pages).bottom),
    );

    for (var i = 1; i < count; i++) {
      await tester.fling(pages, const Offset(-250, 0), 1500);
      await tester.pumpAndSettle();
    }

    // The end of the block is on the last page.
    expect(
      tester.getRect(find.textContaining('A very tall')).bottom,
      lessThanOrEqualTo(tester.getRect(pages).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps a Russian preposition and following word on one narrow reader line', (
    tester,
  ) async {
    const phrase = 'В\u00a0доме';
    const text = 'x $phrase y';
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    Widget buildReader(double width) {
      return wrapInApp(
        SizedBox(
          width: width,
          height: 180,
          child: ReaderContentBody(
            metadata: const NormalizedBookMetadata(
              id: 'nbsp-reader',
              title: 'NBSP reader',
              authors: [],
              chapterCount: 1,
              chapterTitles: ['Chapter'],
            ),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: '',
                blocks: [ReaderBlock(index: 0, text: text)],
              ),
            },
            settings: const ReaderSettings(
              mode: ReaderMode.continuous,
              margin: 0,
              fontSize: 20,
            ),
            scrollController: scrollController,
            onTap: _ignoreTap,
          ),
        ),
      );
    }

    Finder paragraphFinder() => find.byWidgetPredicate(
      (widget) => widget is RichText && widget.text.toPlainText().contains(phrase),
    );

    await tester.pumpWidget(buildReader(300));
    await tester.pumpAndSettle();

    final wideParagraph = tester.renderObject<RenderParagraph>(paragraphFinder());
    final renderedText = wideParagraph.text.toPlainText();
    final phraseStart = renderedText.indexOf(phrase);
    expect(phraseStart, greaterThanOrEqualTo(0));
    final phraseBox = wideParagraph
        .getBoxesForSelection(
          TextSelection(baseOffset: phraseStart, extentOffset: phraseStart + phrase.length),
        )
        .single;

    // There is enough room for the phrase itself, but not for the leading
    // "x ". A regular space would leave "В" on the first line; NBSP must
    // move both words together to the next line.
    await tester.pumpWidget(buildReader(phraseBox.right - phraseBox.left + 1));
    await tester.pumpAndSettle();

    final narrowParagraph = tester.renderObject<RenderParagraph>(paragraphFinder());
    final prepositionBox = narrowParagraph
        .getBoxesForSelection(
          TextSelection(baseOffset: phraseStart, extentOffset: phraseStart + 1),
        )
        .single;
    final nounStart = phraseStart + 'В\u00a0'.length;
    final nounBox = narrowParagraph
        .getBoxesForSelection(TextSelection(baseOffset: nounStart, extentOffset: nounStart + 4))
        .single;

    expect(prepositionBox.top, nounBox.top);
    expect(tester.takeException(), isNull);
  });
}

void _ignoreTap(TapUpDetails _) {}

class _TestReaderSettingsNotifier extends ReaderSettingsNotifier {
  _TestReaderSettingsNotifier(this._initial);
  final ReaderSettings _initial;

  @override
  ReaderSettings build() => _initial;
}
