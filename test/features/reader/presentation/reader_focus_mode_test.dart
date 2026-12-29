import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/highlighted_text.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(width: 400, height: 800, child: child),
    ),
  );
}

const _metadata = NormalizedBookMetadata(
  id: 'test',
  title: 'Test',
  authors: [],
  chapterCount: 1,
  chapterTitles: ['Chapter One'],
);

final _loadedChapters = <int, ReaderChapter>{
  0: const ReaderChapter(
    index: 0,
    title: 'Chapter One',
    blocks: [
      ReaderBlock(index: 0, text: 'First paragraph'),
      ReaderBlock(index: 1, text: 'Second paragraph'),
    ],
  ),
};

const _readerSettings = ReaderSettings(mode: ReaderMode.focus);

void main() {
  final long = ReaderBlock(index: 0, text: List.filled(400, 'слово').join(' '));

  testWidgets('a paragraph taller than the screen is left by a swipe at its end', (tester) async {
    var shown = 0;
    await tester.pumpWidget(
      _wrap(
        ReaderContentBody(
          metadata: _metadata,
          loadedChapters: {
            0: ReaderChapter(
              index: 0,
              title: '',
              blocks: [
                long,
                const ReaderBlock(index: 1, text: 'После длинного'),
              ],
            ),
          },
          settings: _readerSettings,
          scrollController: ScrollController(),
          onTap: (_) {},
          onFocusPositionChanged: (_, paragraph, {part = 0}) => shown = paragraph,
        ),
      ),
    );
    for (var i = 0; i < 12 && shown == 0; i++) {
      await tester.drag(find.byType(PageView), const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(shown, 1);
    expect(find.textContaining('После'), findsOneWidget);
  });

  testWidgets('the place inside a long paragraph stays with another font', (tester) async {
    var readPart = 0.0;
    Future<void> show(double fontSize, Key key) => tester.pumpWidget(
      _wrap(
        ReaderContentBody(
          key: key,
          metadata: _metadata,
          loadedChapters: {
            0: ReaderChapter(index: 0, title: '', blocks: [long]),
          },
          settings: ReaderSettings(fontSize: fontSize),
          scrollController: ScrollController(),
          initialPart: readPart,
          onTap: (_) {},
          onFocusPositionChanged: (_, _, {double part = 0}) => readPart = part,
        ),
      ),
    );
    int page() => tester.widget<PageView>(find.byType(PageView)).controller!.page!.round();

    await show(24, const ValueKey(1));
    await tester.pumpAndSettle();
    final pages = tester
        .widget<PageView>(find.byType(PageView))
        .childrenDelegate
        .estimatedChildCount!;
    expect(pages, greaterThan(3));
    tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(pages ~/ 2);
    await tester.pumpAndSettle();
    expect(readPart, closeTo(0.5, 0.2));

    // Opened again with larger letters: the middle is on a later page now.
    await show(40, const ValueKey(2));
    await tester.pumpAndSettle();
    final more = tester
        .widget<PageView>(find.byType(PageView))
        .childrenDelegate
        .estimatedChildCount!;
    expect(more, greaterThan(pages));
    expect(page() / more, closeTo(readPart, 0.15));
  });

  testWidgets('a mark is drawn in a quote too', (tester) async {
    await tester.pumpWidget(
      _wrap(
        ReaderContentBody(
          metadata: _metadata,
          loadedChapters: const {
            0: ReaderChapter(
              index: 0,
              title: '',
              blocks: [ReaderBlock(index: 0, type: BlockType.quote, text: 'Чужие слова')],
            ),
          },
          chapterHighlights: {
            0: [
              TextHighlight(
                id: 'h',
                bookId: 'test',
                chapterId: '0',
                chapterIndex: 0,
                blockIndex: 0,
                startOffset: 0,
                endOffset: 5,
                selectedText: 'Чужие',
                color: 'yellow',
                decoration: 'background',
                isOrphaned: false,
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
            ],
          },
          settings: _readerSettings,
          scrollController: ScrollController(),
          onTap: (_) {},
        ),
      ),
    );
    expect(find.byType(HighlightedText), findsOneWidget);
  });

  group('_FocusModeBody PageController lifecycle', () {
    testWidgets('creates PageController once and reuses across rebuilds', (
      WidgetTester tester,
    ) async {
      final notifier = ValueNotifier(0);
      await tester.pumpWidget(
        _wrap(
          ValueListenableBuilder(
            valueListenable: notifier,
            builder: (context, _, child) => ReaderContentBody(
              metadata: _metadata,
              loadedChapters: _loadedChapters,
              settings: _readerSettings,
              scrollController: ScrollController(),
              onTap: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pageView = tester.widget<PageView>(find.byType(PageView));
      final controller1 = pageView.controller;

      notifier.value++;
      await tester.pumpAndSettle();

      final pageView2 = tester.widget<PageView>(find.byType(PageView));
      final controller2 = pageView2.controller;

      expect(controller1, same(controller2));
    });

    testWidgets('disposes PageController when widget is removed', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _metadata,
            loadedChapters: _loadedChapters,
            settings: _readerSettings,
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pageView = tester.widget<PageView>(find.byType(PageView));
      final controller = pageView.controller!;

      await tester.pumpWidget(_wrap(const SizedBox()));
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(controller.hasClients, isFalse);
    });
  });
}
