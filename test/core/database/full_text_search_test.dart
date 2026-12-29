import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/full_text_search.dart';

void main() {
  late AppDatabase database;
  late FullTextSearchService search;

  Future<void> addBook(String id) =>
      database.bookDao.insertBook(SavedBooksCompanion.insert(id: id, title: 'Книга $id'));

  Future<void> index(String id, List<String> paragraphs, {int chapter = 0}) => search.indexBook(
    bookId: id,
    chapters: [
      BookChapterContent(chapterIndex: chapter, title: 'Глава', content: paragraphs.join('\n')),
    ],
  );

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    search = FullTextSearchService(database);
  });

  tearDown(() => database.close());

  test('treats FTS syntax characters in a user query as literal text', () async {
    await addBook('1');
    await index('1', ['C++ guide for readers']);

    expect(await search.search('C++'), hasLength(1));
    for (final query in ['"', '* -', 'AND', 'guide OR', 'NEAR(', 'content:guide']) {
      await expectLater(search.search(query), completes);
    }
  });

  test('finds other endings of a word and points to its paragraph', () async {
    await addBook('1');
    await index('1', [
      'Начало.',
      '',
      for (var i = 0; i < 40; i++) 'Абзац номер $i без нужного слова.',
      'Над лесом взошёл свет волчьей луны.',
      'Конец.',
    ], chapter: 3);

    final result = (await search.search('ВОЛЧ лун')).single;
    expect((result.bookTitle, result.chapterIndex), ('Книга 1', 3));
    expect(
      result.snippet,
      contains('${FullTextSearchService.matchStart}волчьей${FullTextSearchService.matchEnd}'),
    );
    expect(await search.paragraphOf(result), 42);
    expect(await search.search('волчьей солнце'), isEmpty);
    for (final query in ['взошел', 'взошёл']) {
      expect(await search.search(query), hasLength(1));
    }
  });

  test('knows which books are missing and hides deleted ones', () async {
    for (final id in ['1', '2', '3']) {
      await addBook(id);
    }
    await index('1', ['слово']);
    await search.indexBook(bookId: '2', chapters: const []);
    expect(await search.booksWithoutIndex(), ['3']);

    await search.removeBook('1');
    expect(await search.booksWithoutIndex(), unorderedEquals(['1', '3']));

    await index('1', ['слово']);
    await database.bookDao.softDeleteBook('1');
    expect(await search.search('слово'), isEmpty);
  });

  test('replaces the table of an older version', () async {
    await database.customStatement(
      'CREATE VIRTUAL TABLE books_fts USING fts5(bookId, chapterIndex UNINDEXED, title, content)',
    );
    await database.customStatement(
      "INSERT INTO books_fts VALUES ('1', 0, '', 'слово')",
    );
    await addBook('1');
    expect(await search.booksWithoutIndex(), ['1']);
  });
}
