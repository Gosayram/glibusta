import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/highlights/presentation/highlight_providers.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/table_of_contents_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('positions the current chapter in view without jumping to it', (tester) async {
    const currentChapter = 24;
    var jumpCount = 0;
    final chapterTitles = List<String>.generate(
      40,
      (index) => 'Chapter ${index + 1}',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => TableOfContentsSheet.show(
                  context,
                  bookId: 'library-id',
                  metadata: NormalizedBookMetadata(
                    id: 'book-1',
                    title: 'Book',
                    authors: const [],
                    chapterCount: chapterTitles.length,
                    chapterTitles: chapterTitles,
                  ),
                  currentChapterIndex: currentChapter,
                  onJumpToPosition: (_) => jumpCount++,
                ),
                child: const Text('Open contents'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open contents'));
    await tester.pumpAndSettle();

    final currentTitle = 'Chapter ${currentChapter + 1}';
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).last,
    );
    expect(scrollable.position.pixels, greaterThan(900));
    expect(find.text(currentTitle), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(currentTitle)).dy,
      greaterThan(0),
    );
    expect(jumpCount, 0);
  });

  testWidgets('exposes a collapsible TOC group as an accessible control', (tester) async {
    final semantics = tester.ensureSemantics();
    const title = '1 Раздел';
    const childTitle = '1.1 Подраздел';

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => TableOfContentsSheet.show(
                  context,
                  bookId: 'library-id',
                  metadata: const NormalizedBookMetadata(
                    id: 'book-1',
                    title: 'Book',
                    authors: [],
                    chapterCount: 4,
                    chapterTitles: [title, childTitle, '1.2 Ещё подраздел', '2 Второй раздел'],
                  ),
                  currentChapterIndex: 0,
                  onJumpToPosition: (_) {},
                ),
                child: const Text('Open contents'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open contents'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('toc-group-toggle-0'));
    expect(toggle, findsOneWidget);
    expect(
      tester.getSemantics(toggle),
      matchesSemantics(
        label: 'Свернуть раздел $title',
        isButton: true,
        hasTapAction: true,
        hasExpandedState: true,
        isExpanded: true,
      ),
    );

    tester.semantics.tap(find.semantics.byLabel('Свернуть раздел $title'));
    await tester.pump();

    expect(find.text(childTitle), findsNothing);
    expect(
      tester.getSemantics(toggle),
      matchesSemantics(
        label: 'Развернуть раздел $title',
        isButton: true,
        hasTapAction: true,
        hasExpandedState: true,
      ),
    );

    semantics.dispose();
  });

  testWidgets('lists the highlights and opens the place of one', (tester) async {
    ReaderPosition? opened;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookHighlightsProvider('library-id').overrideWith(
            (ref) => Stream.value([
              TextHighlight(
                id: 'h',
                bookId: 'library-id',
                chapterId: '2',
                chapterIndex: 2,
                blockIndex: 7,
                startOffset: 0,
                endOffset: 5,
                selectedText: 'важ\u00ADная мысль',
                color: 'yellow',
                decoration: 'none',
                isOrphaned: false,
                createdAt: DateTime(2026),
              ),
            ]),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => TableOfContentsSheet.show(
                  context,
                  bookId: 'library-id',
                  metadata: const NormalizedBookMetadata(
                    id: 'book-1',
                    title: 'Book',
                    authors: [],
                    chapterCount: 4,
                    chapterTitles: ['1', '2', '3', '4'],
                  ),
                  currentChapterIndex: 0,
                  onJumpToPosition: (position) => opened = position,
                ),
                child: const Text('Open contents'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open contents'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Выделения'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выделения'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Удалить выделение'), findsOneWidget);
    await tester.tap(find.text('важная мысль'));
    await tester.pumpAndSettle();
    expect((opened?.chapterIndex, opened?.paragraphIndex), (2, 7));
  });
}
