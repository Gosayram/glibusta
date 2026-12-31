import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/highlights/data/highlight_repository.dart';

void main() {
  test('a highlight follows its text when the book is split another way', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = HighlightRepository(db);
    Future<void> save(int block, int start, String text) => repo.saveHighlight(
      bookId: 'book',
      chapterId: '0',
      chapterIndex: 0,
      blockIndex: block,
      startOffset: start,
      endOffset: start + text.length,
      selectedText: text,
      color: 'yellow',
    );
    await save(0, 0, 'Первый');
    await save(1, 3, 'мысль');
    await save(2, 0, 'пропало');

    await repo.reanchorHighlights(
      bookId: 'book',
      chapterBlockTexts: {
        0: ['Первый абзац', '', 'Это мысль'],
      },
    );

    final saved = {for (final h in await repo.getHighlightsForBook('book')) h.selectedText: h};
    expect((saved['Первый']!.blockIndex, saved['Первый']!.startOffset), (0, 0));
    expect((saved['мысль']!.blockIndex, saved['мысль']!.startOffset), (2, 4));
    // Kept: the reader still sees the text in the list.
    expect(saved['пропало']!.isOrphaned, isTrue);

    // Found again: the mark is painted again.
    await repo.reanchorHighlights(
      bookId: 'book',
      chapterBlockTexts: {
        0: ['Первый абзац', '', 'пропало'],
      },
    );
    final again = {for (final h in await repo.getHighlightsForBook('book')) h.selectedText: h};
    expect(again['пропало']!.isOrphaned, isFalse);
  });

  test('a repeated word keeps its own place in the paragraph', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = HighlightRepository(db);
    await repo.saveHighlight(
      bookId: 'book',
      chapterId: '0',
      chapterIndex: 0,
      blockIndex: 0,
      startOffset: 9,
      endOffset: 12,
      selectedText: 'дом',
      color: 'yellow',
    );

    await repo.reanchorHighlights(
      bookId: 'book',
      chapterBlockTexts: {
        0: ['дом и  ещё дом'],
      },
    );

    expect((await repo.getHighlightsForBook('book')).single.startOffset, 11);
  });
}
