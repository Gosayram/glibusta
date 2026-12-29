import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('BookDao', () {
    test('insertBook and getAllBooks', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b2', title: 'Book 2'),
      );
      final books = await db.bookDao.getAllBooks();
      expect(books.length, 2);
    });

    test('reading changes the status of the book', () async {
      Future<String> read(double progress) async {
        await db.bookDao.upsertReadingProgress(
          ReadingProgressCompanion.insert(bookId: 'b1', progressPercent: Value(progress)),
        );
        return (await db.bookDao.getBookById('b1'))!.readingStatus;
      }

      await db.bookDao.insertBook(SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'));
      final changes = <String>[];
      final sub = db.bookDao.watchReadingStatuses().listen(changes.add);
      addTearDown(sub.cancel);

      expect(await read(0), 'none');
      expect(await read(0.1), 'reading');
      expect(await read(0.2), 'reading');
      expect(await read(1), 'finished');
      expect(await read(0.1), 'finished');

      // Read again on purpose: opening the last page once more is not the end.
      await read(1);
      await db.bookDao.updateReadingStatus('b1', 'reading');
      expect(await read(1), 'reading');

      await db.bookDao.updateReadingStatus('b1', 'dropped');
      expect(await read(0.5), 'dropped');
      await db.bookDao.updateReadingStatus('b1', 'wantToRead');
      expect(await read(0.6), 'reading');

      await pumpEventQueue();
      expect(changes.last, '[(reading, 1)]');
    });

    test('getBookById returns correct book', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      final book = await db.bookDao.getBookById('b1');
      expect(book, isNotNull);
      expect(book!.title, 'Book 1');
    });

    test('getBookById returns null for missing book', () async {
      final book = await db.bookDao.getBookById('nonexistent');
      expect(book, isNull);
    });

    test('deleteBook removes book', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      await db.into(db.readingSessions).insert(ReadingSessionsCompanion.insert(bookId: 'b1'));
      await db.readingTimeDao.addReadingTime('b1', DateTime.now(), 60);
      await db.bookDao.deleteBook('b1');
      final book = await db.bookDao.getBookById('b1');
      expect(book, isNull);
      // The time spent reading is still counted in the statistics.
      expect(await db.select(db.readingSessions).get(), hasLength(1));
      expect(await db.select(db.readingTime).get(), hasLength(1));
    });

    test('updateReadingStatus changes status', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      await db.bookDao.updateReadingStatus('b1', 'reading');
      final book = await db.bookDao.getBookById('b1');
      expect(book!.readingStatus, 'reading');
    });

    test('upsertReadingProgress creates and updates', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      await db.bookDao.upsertReadingProgress(
        ReadingProgressCompanion.insert(bookId: 'b1'),
      );
      final progress = await db.bookDao.getReadingProgress('b1');
      expect(progress, isNotNull);
      expect(progress!.bookId, 'b1');

      await db.bookDao.upsertReadingProgress(
        const ReadingProgressCompanion(
          bookId: Value('b1'),
          chapterIndex: Value(5),
        ),
      );
      final updated = await db.bookDao.getReadingProgress('b1');
      expect(updated!.chapterIndex, 5);
    });

    test('deleteReadingProgress removes progress', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      await db.bookDao.upsertReadingProgress(
        ReadingProgressCompanion.insert(bookId: 'b1'),
      );
      await db.bookDao.deleteReadingProgress('b1');
      final progress = await db.bookDao.getReadingProgress('b1');
      expect(progress, isNull);
    });

    test('getBooksWithProgress returns only books with progress', () async {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b1', title: 'Book 1'),
      );
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: 'b2', title: 'Book 2'),
      );
      await db.bookDao.upsertReadingProgress(
        ReadingProgressCompanion(
          bookId: const Value('b1'),
          lastRead: Value(DateTime(2024)),
        ),
      );
      final books = await db.bookDao.getBooksWithProgress();
      expect(books.length, 1);
      expect(books.first.id, 'b1');
    });

    test('startSession and endSession', () async {
      final sessionId = await db.bookDao.startSession('b1');
      expect(sessionId, greaterThan(0));
      await db.bookDao.endSession(sessionId, chaptersRead: 3);

      final sessions = await db.bookDao.getSessionsForDateRange(
        DateTime.now().subtract(const Duration(hours: 1)),
        DateTime.now().add(const Duration(hours: 1)),
      );
      expect(sessions.length, 1);
      expect(sessions.first.chaptersRead, 3);
      expect(sessions.first.endedAt, isNotNull);
    });

    test('getSessionsForDateRange filters correctly', () async {
      await db.bookDao.startSession('b1');
      final sessions = await db.bookDao.getSessionsForDateRange(
        DateTime.now().add(const Duration(days: 10)),
        DateTime.now().add(const Duration(days: 11)),
      );
      expect(sessions, isEmpty);
    });
  });
}
