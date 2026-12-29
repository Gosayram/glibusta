import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'book_dao.g.dart';

@DriftAccessor(
  tables: [
    SavedBooks,
    ReadingProgress,
    ReadingSessions,
    Bookmarks,
    Notes,
    Quotes,
    TextHighlights,
    ReadingTime,
    BookCollections,
  ],
)
class BookDao extends DatabaseAccessor<AppDatabase> with _$BookDaoMixin {
  BookDao(super.attachedDatabase);

  Future<List<SavedBook>> getAllBooks() async =>
      (select(savedBooks)..where((t) => t.deletedAt.isNull())).get();

  Future<List<SavedBook>> getPagedBooks({
    required int limit,
    int offset = 0,
    List<OrderingTerm Function($SavedBooksTable t)>? orderBy,
    String? formatFilter,
    List<String>? bookIds,
  }) async {
    final query = select(savedBooks)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            (formatFilter != null ? t.filePath.like('%.$formatFilter') : const Constant(true)) &
            (bookIds != null ? t.id.isIn(bookIds) : const Constant(true)),
      )
      ..limit(limit, offset: offset);
    if (orderBy != null) {
      query.orderBy(orderBy);
    } else {
      query.orderBy([(t) => OrderingTerm.desc(t.addedAt)]);
    }
    return query.get();
  }

  /// Matches titles, authors and descriptions. LIKE in SQLite ignores case only
  /// for Latin letters, so the comparison is done here.
  Future<List<SavedBook>> searchBooks(String query, {String? formatFilter}) async {
    final text = query.trim().toLowerCase();
    final books =
        await (select(savedBooks)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    (formatFilter != null
                        ? t.filePath.like('%.$formatFilter')
                        : const Constant(true)),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.title)]))
            .get();
    final authors = {
      for (final author in await attachedDatabase.authorDao.getAllAuthors())
        if (author.name.toLowerCase().contains(text)) author.id,
    };
    return books
        .where(
          (b) =>
              b.title.toLowerCase().contains(text) ||
              (b.description?.toLowerCase().contains(text) ?? false) ||
              b.authorIds.any(authors.contains),
        )
        .toList();
  }

  Future<List<SavedBook>> searchBooksPaged(
    String query, {
    required int limit,
    int offset = 0,
    String? formatFilter,
  }) async =>
      (await searchBooks(query, formatFilter: formatFilter)).skip(offset).take(limit).toList();

  Future<SavedBook?> getBookById(String id) async =>
      (select(savedBooks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<SavedBook?> watchBookById(String bookId) {
    return (select(savedBooks)..where((t) => t.id.equals(bookId))).watchSingleOrNull();
  }

  Future<List<SavedBook>> getBooksByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    return (select(savedBooks)..where((t) => t.id.isIn(ids))).get();
  }

  Future<List<ReadingProgressData>> getAllReadingProgress() async {
    final query = select(readingProgress).join([
      innerJoin(savedBooks, savedBooks.id.equalsExp(readingProgress.bookId)),
    ])..where(savedBooks.deletedAt.isNull());
    final rows = await query.get();
    return rows.map((row) => row.readTable(readingProgress)).toList();
  }

  Future<int> insertBook(SavedBooksCompanion entry) =>
      into(savedBooks).insertOnConflictUpdate(entry);

  /// Reading sessions and time stay: they are the reader's statistics.
  Future<int> deleteBook(String id) => transaction(() async {
    await (delete(readingProgress)..where((t) => t.bookId.equals(id))).go();
    await (delete(bookmarks)..where((t) => t.bookId.equals(id))).go();
    await (delete(notes)..where((t) => t.bookId.equals(id))).go();
    await (delete(quotes)..where((t) => t.bookId.equals(id))).go();
    await (delete(textHighlights)..where((t) => t.bookId.equals(id))).go();
    await (delete(bookCollections)..where((t) => t.bookId.equals(id))).go();
    // ponytail: FTS table may not exist yet — guard with try/catch.
    try {
      await attachedDatabase.customStatement(
        'DELETE FROM books_fts WHERE bookId = ?',
        [id],
      );
    } on Object catch (_) {}
    return (delete(savedBooks)..where((t) => t.id.equals(id))).go();
  });

  Future<int> softDeleteBook(String id) =>
      (update(savedBooks)..where((t) => t.id.equals(id))).write(
        SavedBooksCompanion(deletedAt: Value(DateTime.now())),
      );

  Future<int> restoreBook(String id) => (update(savedBooks)..where((t) => t.id.equals(id))).write(
    const SavedBooksCompanion(deletedAt: Value(null)),
  );

  Future<List<SavedBook>> getDeletedBooks() =>
      (select(savedBooks)..where((t) => t.deletedAt.isNotNull())).get();

  Future<int> purgeDeletedBooks() async {
    final deletedIds = await getDeletedBooks().then((books) => books.map((b) => b.id).toList());
    if (deletedIds.isEmpty) return 0;
    return transaction(() async {
      await (delete(readingProgress)..where((t) => t.bookId.isIn(deletedIds))).go();
      await (delete(bookmarks)..where((t) => t.bookId.isIn(deletedIds))).go();
      await (delete(notes)..where((t) => t.bookId.isIn(deletedIds))).go();
      await (delete(quotes)..where((t) => t.bookId.isIn(deletedIds))).go();
      await (delete(textHighlights)..where((t) => t.bookId.isIn(deletedIds))).go();
      await (delete(bookCollections)..where((t) => t.bookId.isIn(deletedIds))).go();
      // ponytail: FTS table may not exist yet — guard with try/catch.
      try {
        for (final id in deletedIds) {
          await attachedDatabase.customStatement(
            'DELETE FROM books_fts WHERE bookId = ?',
            [id],
          );
        }
      } on Object catch (_) {}
      return (delete(savedBooks)..where((t) => t.deletedAt.isNotNull())).go();
    });
  }

  /// Sizes of the book files by path: both the stored copy and the file it came
  /// from. Books in the trash count too.
  Future<Map<String, int>> getFileSizes() async {
    final query = selectOnly(savedBooks)
      ..addColumns([savedBooks.filePath, savedBooks.sourceUrl, savedBooks.fileSize])
      ..where(savedBooks.fileSize.isNotNull());
    return {
      for (final row in await query.get())
        for (final path in [row.read(savedBooks.filePath), row.read(savedBooks.sourceUrl)])
          ?path: row.read(savedBooks.fileSize)!,
    };
  }

  /// Older versions kept the cover picture as text in the row, up to several
  /// megabytes each. Books whose cover is saved as a file do not need it.
  Future<int> dropEmbeddedCovers() =>
      (update(savedBooks)..where((t) => t.coverStatus.equals('ready') & t.coverUrl.like('data:%')))
          .write(const SavedBooksCompanion(coverUrl: Value(null)));

  Future<String?> getBookIdByPath(String path) async =>
      (await (select(
                  savedBooks,
                )
                ..where((t) => t.filePath.equals(path))
                ..limit(1))
              .getSingleOrNull())
          ?.id;

  /// The import writes other values for an encoding it has found itself.
  static const chosenByReader = 'reader';

  /// Null returns to the detected encoding.
  Future<int> chooseEncoding(String bookId, String? encoding) =>
      (update(savedBooks)..where((t) => t.id.equals(bookId))).write(
        SavedBooksCompanion(
          encodingSource: Value(encoding == null ? null : chosenByReader),
          userForcedEncoding: Value(encoding),
        ),
      );

  Future<int> updateReadingStatus(String bookId, String status) =>
      (update(savedBooks)..where((t) => t.id.equals(bookId))).write(
        SavedBooksCompanion(readingStatus: Value(status)),
      );

  Future<int> updateBook({
    required String bookId,
    String? title,
    List<String>? authorIds,
    List<String>? genreIds,
    String? description,
  }) {
    final companion = SavedBooksCompanion(
      title: title != null ? Value(title) : const Value.absent(),
      authorIds: authorIds != null ? Value(authorIds) : const Value.absent(),
      genreIds: genreIds != null ? Value(genreIds) : const Value.absent(),
      description: description != null ? Value(description) : const Value.absent(),
    );
    return (update(savedBooks)..where((t) => t.id.equals(bookId))).write(companion);
  }

  Future<ReadingProgressData?> getReadingProgress(String bookId) async =>
      (select(readingProgress)..where((t) => t.bookId.equals(bookId))).getSingleOrNull();

  /// Changes when the reader starts or finishes a book, not when books are added.
  Stream<String> watchReadingStatuses() {
    final count = savedBooks.id.count();
    final query = selectOnly(savedBooks)
      ..addColumns([savedBooks.readingStatus, count])
      ..where(savedBooks.readingStatus.equals('none').not())
      ..groupBy([savedBooks.readingStatus]);
    return query
        .watch()
        .map((rows) => [for (final r in rows) (r.read(savedBooks.readingStatus), r.read(count))])
        .map((counts) => '$counts')
        .distinct();
  }

  /// Also marks the book as being read, and as finished when its end is reached.
  /// A status that the user chose for a finished or dropped book stays.
  Future<void> upsertReadingProgress(ReadingProgressCompanion entry) => transaction(() async {
    final bookId = entry.bookId.value;
    final progress = entry.progressPercent.present ? entry.progressPercent.value : 0.0;
    final before = (await getReadingProgress(bookId))?.progressPercent ?? 0;
    await into(readingProgress).insertOnConflictUpdate(entry);
    if (progress <= 0) return;
    final isFinished = progress >= 1 && before < 1;
    await (update(savedBooks)..where(
          (t) =>
              t.id.equals(bookId) &
              t.readingStatus.isIn(['none', 'wantToRead', if (isFinished) 'reading']),
        ))
        .write(SavedBooksCompanion(readingStatus: Value(isFinished ? 'finished' : 'reading')));
  });

  Future<int> deleteReadingProgress(String bookId) =>
      (delete(readingProgress)..where((t) => t.bookId.equals(bookId))).go();

  Future<List<SavedBook>> getPagedBooksWithProgress({
    required int limit,
    int offset = 0,
    bool ascending = true,
    String? formatFilter,
    List<String>? bookIds,
  }) async {
    final direction = ascending ? OrderingMode.asc : OrderingMode.desc;
    final query =
        select(savedBooks).join([
            leftOuterJoin(readingProgress, readingProgress.bookId.equalsExp(savedBooks.id)),
          ])
          ..where(
            savedBooks.deletedAt.isNull() &
                (formatFilter != null
                    ? savedBooks.filePath.like('%.$formatFilter')
                    : const Constant(true)) &
                (bookIds != null ? savedBooks.id.isIn(bookIds) : const Constant(true)),
          )
          ..orderBy([
            OrderingTerm(expression: readingProgress.progressPercent, mode: direction),
            OrderingTerm(expression: savedBooks.id),
          ])
          ..limit(limit, offset: offset);
    final rows = await query.get();
    return rows.map((row) => row.readTable(savedBooks)).toList();
  }

  Future<List<SavedBook>> getBooksWithProgress() async {
    final query = select(savedBooks).join([
      innerJoin(
        readingProgress,
        readingProgress.bookId.equalsExp(savedBooks.id),
      ),
    ]);
    query.where(savedBooks.deletedAt.isNull());
    query.orderBy([OrderingTerm.desc(readingProgress.lastRead)]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(savedBooks)).toList();
  }

  Stream<List<SavedBook>> watchBooksWithProgress() {
    final query = select(savedBooks).join([
      innerJoin(
        readingProgress,
        readingProgress.bookId.equalsExp(savedBooks.id),
      ),
    ]);
    query.where(savedBooks.deletedAt.isNull());
    query.orderBy([OrderingTerm.desc(readingProgress.lastRead)]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(savedBooks)).toList(),
    );
  }

  Future<int> startSession(String bookId) =>
      into(readingSessions).insert(ReadingSessionsCompanion.insert(bookId: bookId));

  Future<void> endSession(int sessionId, {int chaptersRead = 0}) =>
      (update(readingSessions)..where((t) => t.id.equals(sessionId))).write(
        ReadingSessionsCompanion(
          endedAt: Value(DateTime.now()),
          chaptersRead: Value(chaptersRead),
        ),
      );

  Future<List<ReadingSession>> getSessionsForDateRange(
    DateTime start,
    DateTime end,
  ) =>
      (select(readingSessions)
            ..where((t) => t.startedAt.isBetweenValues(start, end))
            ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
          .get();

  Future<Map<DateTime, int>> getDailyReadingMinutes(int days) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days));

    final sessions = await getSessionsForDateRange(start, now);
    final dailyMinutes = <DateTime, int>{};

    for (final session in sessions) {
      final day = DateTime(
        session.startedAt.year,
        session.startedAt.month,
        session.startedAt.day,
      );
      final minutes = session.endedAt?.difference(session.startedAt).inMinutes ?? 0;
      dailyMinutes[day] = (dailyMinutes[day] ?? 0) + minutes;
    }

    return dailyMinutes;
  }
}
