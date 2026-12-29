import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_logger.dart';
import 'app_database.dart';

final fullTextSearchProvider = Provider<FullTextSearchService>((ref) {
  final db = ref.watch(databaseProvider);
  return FullTextSearchService(db);
});

/// Search in the text of all books with SQLite FTS5.
///
/// Nothing is indexed in the background: the search screen adds the books that
/// are missing, so a reader who never searches pays nothing.
class FullTextSearchService {
  FullTextSearchService(this._db);

  final AppDatabase _db;
  final _logger = AppLogger();
  Future<void>? _table;

  static const _createTable =
      'CREATE VIRTUAL TABLE books_fts USING fts5 ( '
      'bookId UNINDEXED, chapterIndex UNINDEXED, title UNINDEXED, content, '
      "tokenize='unicode61 remove_diacritics 2')";

  // Marks in a snippet; they cannot occur in a book.
  static const matchStart = '\u0002';
  static const matchEnd = '\u0003';
  static const _cut = '\u0004';

  Future<void> _ensureTable() => _table ??= _createOrReplaceTable().onError((e, st) {
    _table = null;
    Error.throwWithStackTrace(e!, st);
  });

  /// The table can always be filled again, so one with other columns is dropped.
  Future<void> _createOrReplaceTable() => _db.transaction(() async {
    final existing = await _db
        .customSelect("SELECT sql FROM sqlite_master WHERE name = 'books_fts'")
        .getSingleOrNull();
    if (existing?.read<String>('sql') == _createTable) return;
    if (existing != null) await _db.customStatement('DROP TABLE books_fts');
    await _db.customStatement(_createTable);
  });

  /// Replaces the text of a book. A book without text is remembered as well, or
  /// it would be read again for every search.
  Future<void> indexBook({
    required String bookId,
    required List<BookChapterContent> chapters,
  }) async {
    await _ensureTable();
    await _db.transaction(() async {
      await _db.customStatement('DELETE FROM books_fts WHERE bookId = ?', [bookId]);
      await _db.batch((b) {
        for (final chapter
            in chapters.isEmpty
                ? const [BookChapterContent(chapterIndex: 0, title: '', content: '')]
                : chapters) {
          b.customStatement(
            'INSERT INTO books_fts(bookId, chapterIndex, title, content) VALUES(?, ?, ?, ?)',
            [bookId, chapter.chapterIndex, chapter.title, _withoutYo(chapter.content)],
          );
        }
      });
    });
  }

  /// The next search reads the text of the book again.
  Future<void> removeBook(String bookId) async {
    await _ensureTable();
    await _db.customStatement('DELETE FROM books_fts WHERE bookId = ?', [bookId]);
  }

  Future<List<String>> booksWithoutIndex() async {
    await _ensureTable();
    final rows = await _db
        .customSelect(
          'SELECT id FROM saved_books WHERE deleted_at IS NULL '
          'AND id NOT IN (SELECT bookId FROM books_fts)',
        )
        .get();
    return [for (final row in rows) row.read<String>('id')];
  }

  /// Books write «ё» or «е» as they like, and SQLite takes them for two letters.
  static String _withoutYo(String text) => text.replaceAll('ё', 'е').replaceAll('Ё', 'Е');

  /// Every word has to occur in the chapter; the ending of a word may differ.
  static String? _matchFor(String query) {
    final words = [
      for (final word in _withoutYo(query).trim().split(RegExp(r'\s+')))
        // Quoted, so the signs of the FTS language are plain text.
        if (word.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
          '"${word.replaceAll('"', '""')}"${word.length > 2 ? '*' : ''}',
    ];
    return words.isEmpty ? null : words.join(' ');
  }

  /// The best chapters, at most [limit].
  Future<List<FtsSearchResult>> search(String query, {int limit = 50}) async {
    final match = _matchFor(query);
    if (match == null) return const [];
    await _ensureTable();
    // ORDER BY rank lets FTS5 sort by itself: snippets are cut only for the rows shown.
    final rows = await _db
        .customSelect(
          '''
          SELECT f.rowid AS id, f.bookId, f.chapterIndex, f.title, b.title AS bookTitle,
            snippet(books_fts, 3, char(2), char(3), char(4), 24) AS snippet
          FROM books_fts f JOIN saved_books b ON b.id = f.bookId AND b.deleted_at IS NULL
          WHERE books_fts MATCH ? ORDER BY f.rank LIMIT ?
          ''',
          variables: [Variable.withString(match), Variable.withInt(limit)],
        )
        .get();
    _logger.info('Text search: ${rows.length} chapters', name: 'FTS');
    return [
      for (final row in rows)
        FtsSearchResult(
          rowId: row.read<int>('id'),
          bookId: row.read<String>('bookId'),
          bookTitle: row.read<String>('bookTitle'),
          chapterIndex: row.read<int>('chapterIndex'),
          chapterTitle: row.read<String>('title'),
          rawSnippet: row.read<String>('snippet'),
        ),
    ];
  }

  /// The paragraph of [result]: the text has one line for every paragraph.
  Future<int> paragraphOf(FtsSearchResult result) async {
    final shown = result.rawSnippet.replaceAll(_cut, '');
    final row = await _db
        .customSelect(
          'SELECT substr(content, 1, instr(content, ?) - 1) AS before '
          'FROM books_fts WHERE rowid = ?',
          variables: [
            Variable.withString(shown.replaceAll(matchStart, '').replaceAll(matchEnd, '')),
            Variable.withInt(result.rowId),
          ],
        )
        .getSingleOrNull();
    final before = '${row?.read<String>('before') ?? ''}${shown.split(matchStart).first}';
    return '\n'.allMatches(before).length;
  }
}

/// Text of a chapter for the index: one line for every paragraph.
class BookChapterContent {
  const BookChapterContent({
    required this.chapterIndex,
    required this.title,
    required this.content,
  });

  final int chapterIndex;
  final String title;
  final String content;
}

class FtsSearchResult {
  const FtsSearchResult({
    required this.rowId,
    required this.bookId,
    required this.bookTitle,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.rawSnippet,
  });

  final int rowId;
  final String bookId;
  final String bookTitle;
  final int chapterIndex;
  final String chapterTitle;
  final String rawSnippet;

  /// Found words are between [FullTextSearchService.matchStart] and
  /// [FullTextSearchService.matchEnd].
  String get snippet =>
      rawSnippet.replaceAll(FullTextSearchService._cut, '…').replaceAll('\n', ' ');
}
