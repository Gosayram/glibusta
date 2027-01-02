import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/highlighted_text.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:material_ui/material_ui.dart';

NormalizedBookMetadata _meta({int chapterCount = 1, bool isFixed = false}) =>
    NormalizedBookMetadata(
      id: 'test',
      title: 'Book',
      authors: const [],
      chapterCount: chapterCount,
      chapterTitles: List.filled(chapterCount, ''),
      metadata: {'isFixedLayout': isFixed},
    );

ReaderChapter _chapter(List<ReaderBlock> blocks) =>
    ReaderChapter(index: 0, title: '', blocks: blocks);

TextHighlight _mark(int start, int end) => TextHighlight(
  id: '$start',
  bookId: 'b',
  chapterId: 'c',
  chapterIndex: 0,
  blockIndex: 0,
  startOffset: start,
  endOffset: end,
  selectedText: '',
  color: 'pink',
  decoration: 'none',
  isOrphaned: false,
  createdAt: DateTime.utc(2026),
);

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('scroll mode keeps the place inside a long paragraph', (tester) async {
    final chapter = _chapter([
      ReaderBlock(text: 'word ' * 3000, index: 0),
      const ReaderBlock(text: 'The end', index: 1),
    ]);
    (int, double)? place;
    Widget body(ScrollController controller, double part) => _app(
      ReaderContentBody(
        key: ValueKey(part),
        metadata: _meta(),
        loadedChapters: {0: chapter},
        settings: const ReaderSettings(mode: ReaderMode.continuous),
        scrollController: controller,
        initialPart: part,
        onTap: (_) {},
        onFocusPositionChanged: (_, paragraph, {part = 0}) => place = (paragraph, part),
      ),
    );

    final first = ScrollController();
    await tester.pumpWidget(body(first, 0));
    await tester.pump();
    first.jumpTo(5000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(place!.$1, 0);
    expect(place!.$2, greaterThan(0));

    final second = ScrollController();
    await tester.pumpWidget(body(second, place!.$2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(second.offset, closeTo(first.initialScrollOffset + 5000, 30));
  });

  testWidgets('the place inside a paragraph waits for its chapter', (tester) async {
    final first = _chapter([const ReaderBlock(text: 'First', index: 0)]);
    final second = _chapter([
      const ReaderBlock(text: 'Start', index: 0),
      ReaderBlock(text: 'word ' * 3000, index: 1),
    ]);
    final controller = ScrollController();
    Widget body(Map<int, ReaderChapter> chapters, {int chapter = 0, double part = 0}) => _app(
      ReaderContentBody(
        metadata: const NormalizedBookMetadata(
          id: 'two',
          title: 'Two',
          authors: [],
          chapterCount: 2,
          chapterTitles: ['', ''],
        ),
        loadedChapters: chapters,
        settings: const ReaderSettings(mode: ReaderMode.continuous),
        scrollController: controller,
        initialPage: chapter,
        initialParagraph: chapter,
        initialPart: part,
        onTap: (_) {},
      ),
    );

    await tester.pumpWidget(body({0: first}));
    await tester.pump();
    await tester.pumpWidget(body({0: first}, chapter: 1, part: 0.5));
    await tester.pump();
    await tester.pumpWidget(body({0: first, 1: second}, chapter: 1, part: 0.5));
    await tester.pump();
    await tester.pump();
    final height = tester
        .getSize(find.textContaining('word word', findRichText: true).first)
        .height;
    expect(controller.offset, closeTo(height / 2, 50));
  });

  testWidgets('a found word is on the screen and the paragraph keeps its look', (tester) async {
    // Short lines first: the share of the letters says nothing about the height.
    final before = '${'a\n' * 60}${'word ' * 400}';
    final after = ' word' * 1000;
    final chapter = _chapter([
      ReaderBlock(
        text: '$before needle$after',
        index: 0,
        richSpans: [
          RichSpan(text: before),
          const RichSpan(text: ' nee', italic: true),
          RichSpan(text: 'dle$after'),
        ],
      ),
    ]);
    final controller = ScrollController();
    await tester.pumpWidget(
      _app(
        ReaderContentBody(
          metadata: _meta(),
          loadedChapters: {0: chapter},
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: controller,
          initialPart: before.length / (before.length + after.length + 7),
          highlightQuery: 'Needle',
          onTap: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final paragraph = tester.renderObject<RenderParagraph>(
      find.textContaining('needle', findRichText: true).last,
    );
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final place = paragraph.localToGlobal(
      paragraph.getOffsetForCaret(TextPosition(offset: text.indexOf('needle')), Rect.zero),
    );
    expect(place.dy, inInclusiveRange(100, 500));
    final marked = <String, FontStyle?>{};
    void visit(InlineSpan span, TextStyle look) {
      if (span is! TextSpan) return;
      final own = look.merge(span.style);
      if (own.backgroundColor != null && span.text != null) marked[span.text!] = own.fontStyle;
      span.children?.forEach((child) => visit(child, own));
    }

    visit(paragraph.text, const TextStyle());
    expect(marked.keys, ['nee', 'dle']);
    expect(marked['nee'], FontStyle.italic);
  });

  testWidgets('marks in lists and tables are shown', (tester) async {
    const item = ReaderBlock(text: 'same', index: 0);
    final blocks = [
      const ReaderBlock(
        text: 'same\nsame',
        index: 0,
        type: BlockType.list,
        listItems: [item, item],
      ),
      const ReaderBlock(
        text: 'a | b\nc | a',
        index: 1,
        type: BlockType.table,
        tableRows: [
          ['a', 'b'],
          ['c', 'a'],
        ],
      ),
    ];
    await tester.pumpWidget(
      _app(
        ReaderContentBody(
          metadata: _meta(),
          loadedChapters: {0: _chapter(blocks)},
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: ScrollController(),
          chapterHighlights: {
            0: [_mark(5, 7), _mark(10, 11).copyWith(blockIndex: 1)],
          },
          onTap: (_) {},
        ),
      ),
    );
    await tester.pump();
    final marked = tester.widget<HighlightedText>(find.byType(HighlightedText));
    expect((marked.highlights.single.startOffset, marked.highlights.single.endOffset), (0, 2));

    final painted = <String>[];
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: find.byType(Table), matching: find.byType(RichText)),
    )) {
      text.text.visitChildren((span) {
        if (span is TextSpan && span.style?.backgroundColor != null) painted.add(span.text!);
        return true;
      });
    }
    expect(painted, ['a']);
  });

  testWidgets('a fixed layout book of one page can be finished', (tester) async {
    final turns = StreamController<int>.broadcast();
    addTearDown(turns.close);
    var isFinished = false;
    await tester.pumpWidget(
      _app(
        ReaderContentBody(
          metadata: _meta(isFixed: true),
          loadedChapters: {
            0: _chapter(const [ReaderBlock(text: 'Page', index: 0)]),
          },
          settings: const ReaderSettings(mode: ReaderMode.continuous),
          scrollController: ScrollController(),
          onTap: (_) {},
          onEndReached: () => isFinished = true,
          pageTurns: turns.stream,
        ),
      ),
    );
    turns.add(1);
    await tester.pump();
    expect(isFinished, isTrue);
  });

  testWidgets('word by word reading stops in the background', (tester) async {
    await tester.pumpWidget(
      _app(
        ReaderContentBody(
          metadata: _meta(),
          loadedChapters: {
            0: _chapter([ReaderBlock(text: 'word ' * 500, index: 0)]),
          },
          settings: const ReaderSettings(mode: ReaderMode.rsvp),
          scrollController: ScrollController(),
          onTap: (_) {},
        ),
      ),
    );
    await tester.tap(find.byTooltip('Читать'));
    await tester.pump();
    expect(find.byTooltip('Пауза'), findsOne);
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(find.byTooltip('Читать'), findsOne);
  });
}
