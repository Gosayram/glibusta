import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/data/place_keeper.dart';

ReaderChapter _chapter(int index, List<String> texts) => ReaderChapter(
  index: index,
  title: '',
  blocks: [for (final (i, text) in texts.indexed) ReaderBlock(index: i, text: text)],
);

void main() {
  test('places follow their text when the book is parsed anew', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db
        .into(db.readingProgress)
        .insert(
          ReadingProgressCompanion.insert(
            bookId: 'b',
            chapterIndex: const Value(0),
            paragraphIndex: const Value(2),
          ),
        );
    for (final (id, paragraph) in [('kept', 0), ('lost', 1)]) {
      await db
          .into(db.bookmarks)
          .insert(
            BookmarksCompanion.insert(
              id: id,
              bookId: 'b',
              chapterIndex: 0,
              paragraphIndex: paragraph,
            ),
          );
    }
    await db
        .into(db.quotes)
        .insert(
          QuotesCompanion.insert(
            id: 'q',
            bookId: 'b',
            chapterIndex: 0,
            paragraphIndex: 3,
            selectedText: 'Конец',
          ),
        );
    await db
        .into(db.textHighlights)
        .insert(
          TextHighlightsCompanion.insert(
            id: 'h',
            bookId: 'b',
            chapterId: '0',
            chapterIndex: 0,
            blockIndex: 3,
            startOffset: 0,
            endOffset: 5,
            selectedText: 'Конец',
          ),
        );
    final keeper = PlaceKeeper(db);

    final places = await keeper.collect(
      'b',
      (_) async => _chapter(0, ['Начало', 'Опечатка', 'Он\u00ADо', 'Конец']),
    );
    await keeper.restore(
      places,
      NormalizedBook(
        id: 'b',
        title: '',
        authors: const [],
        chapters: [
          _chapter(0, ['Начало']),
          _chapter(1, ['Новое', 'Оно', 'Конец']),
          _chapter(2, ['Оно']),
        ],
      ),
    );

    final progress = await db.select(db.readingProgress).getSingle();
    expect((progress.chapterIndex, progress.paragraphIndex), (1, 1));
    final marks = {for (final m in await db.select(db.bookmarks).get()) m.id: m.paragraphIndex};
    expect(marks, {'kept': 0, 'lost': 1});
    final quote = await db.select(db.quotes).getSingle();
    expect((quote.chapterIndex, quote.paragraphIndex), (1, 2));
    final highlight = await db.select(db.textHighlights).getSingle();
    expect((highlight.chapterId, highlight.chapterIndex, highlight.blockIndex), ('1', 1, 2));
  });

  test('the words of a page start at a whole word and are cut at one', () {
    expect(placeExcerpt('Он\u00ADо  было\nтак', 0), 'Оно было так');
    expect(placeExcerpt('Один два три', 0.5), 'два три');
    expect(placeExcerpt(' ', 0), isNull);
    final long = placeExcerpt('слово ' * 50, 0)!;
    expect(long.length, lessThanOrEqualTo(121));
    expect(long, endsWith('слово…'));
  });
}
