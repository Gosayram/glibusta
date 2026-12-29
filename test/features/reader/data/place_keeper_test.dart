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
  });
}
