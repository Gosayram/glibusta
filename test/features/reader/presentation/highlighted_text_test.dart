import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/reader/presentation/highlighted_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('indents only the first line', (tester) async {
    final highlight = TextHighlight(
      id: 'h',
      bookId: 'b',
      chapterId: 'c',
      chapterIndex: 0,
      blockIndex: 0,
      startOffset: 6,
      endOffset: 10,
      selectedText: 'word',
      color: 'pink',
      decoration: 'none',
      isOrphaned: false,
      createdAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 200,
            child: HighlightedText(
              text: 'Every word of this long paragraph is in place',
              style: const TextStyle(fontSize: 20),
              textAlign: TextAlign.start,
              highlights: [highlight],
              firstLineIndent: 30,
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(find.byType(RichText));
    double left(int offset) => paragraph
        .getBoxesForSelection(TextSelection(baseOffset: offset, extentOffset: offset + 1))
        .single
        .left;
    expect(left(1), 30);
    final secondLine = paragraph.getPositionForOffset(const Offset(0, 30)).offset;
    expect(left(secondLine), 0);
  });

  testWidgets('lays out a Persian selection using RTL geometry', (tester) async {
    final highlight = TextHighlight(
      id: 'highlight-1',
      bookId: 'book-1',
      chapterId: 'chapter-1',
      chapterIndex: 0,
      blockIndex: 0,
      startOffset: 0,
      endOffset: 5,
      selectedText: 'فارسی',
      color: 'yellow',
      decoration: 'none',
      isOrphaned: false,
      createdAt: DateTime.utc(2026),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HighlightedText(
            text: 'فارسی',
            style: const TextStyle(color: Colors.black, fontSize: 24),
            textAlign: TextAlign.start,
            highlights: [highlight],
          ),
        ),
      ),
    );

    expect(find.text('فارسی'), findsOneWidget);
    final painter = TextPainter(
      text: const TextSpan(text: 'فارسی', style: TextStyle(fontSize: 24)),
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: 240);
    addTearDown(painter.dispose);

    final rects = highlightRectsForSelection(painter, highlight.startOffset, highlight.endOffset);
    expect(rects, hasLength(1));
    final expected = painter
        .getBoxesForSelection(
          TextSelection(baseOffset: highlight.startOffset, extentOffset: highlight.endOffset),
        )
        .single
        .toRect();
    expect(rects.single.left, expected.left - 2);
    expect(rects.single.top, expected.top + 2);
  });

  testWidgets('keeps a wrapped Persian highlight on its visual line', (tester) async {
    const text = 'یک دو سه چهار پنج شش هفت هشت نه ده';
    final start = text.indexOf('نه');
    final highlight = TextHighlight(
      id: 'highlight-wrapped',
      bookId: 'book-1',
      chapterId: 'chapter-1',
      chapterIndex: 0,
      blockIndex: 0,
      startOffset: start,
      endOffset: start + 'نه'.length,
      selectedText: 'نه',
      color: 'yellow',
      decoration: 'none',
      isOrphaned: false,
      createdAt: DateTime.utc(2026),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 100,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: HighlightedText(
              text: text,
              style: const TextStyle(color: Colors.black, fontSize: 24),
              textAlign: TextAlign.start,
              highlights: [highlight],
            ),
          ),
        ),
      ),
    );

    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle(fontSize: 24)),
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: 100);
    addTearDown(painter.dispose);

    final rects = highlightRectsForSelection(painter, highlight.startOffset, highlight.endOffset);
    expect(rects, hasLength(1));
    expect(rects.single.top, greaterThan(30));
  });
}
