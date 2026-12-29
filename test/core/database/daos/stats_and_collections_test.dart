import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/services/backup_service.dart';
import 'package:glibusta/core/services/stats_export_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    for (final id in ['a', 'b']) {
      await db.bookDao.insertBook(SavedBooksCompanion.insert(id: id, title: 'Книга $id'));
    }
  });

  tearDown(() => db.close());

  test('statistics of books come from the reading time', () async {
    await db.readingTimeDao.addReadingTime('a', DateTime(2026, 3), 60);
    await db.readingTimeDao.addReadingTime('b', DateTime(2026, 3), 90);
    await db.readingTimeDao.addReadingTime('b', DateTime(2026, 3, 2), 90);
    await db.bookDao.startSession('b');

    final stats = await db.readingTimeDao.getBookStats();

    expect(stats.map((s) => (s.bookId, s.totalTime.inSeconds, s.sessionsCount)), [
      ('b', 180, 1),
      ('a', 60, 0),
    ]);
    expect(stats.first.lastRead, DateTime(2026, 3, 2));
    expect(await StatsExportService(db).exportToCsv(), contains('"b","Книга b",3,1,'));
  });

  test('a collection counts only the books it shows', () async {
    final dao = db.collectionDao;
    await dao.insertCollection(CollectionsCompanion.insert(id: 'c', name: 'Полка'));
    await dao.addBookToCollection('a', 'c');
    await dao.addBookToCollection('b', 'c');
    expect(await dao.watchBookCounts().first, {'c': 2});

    await db.bookDao.softDeleteBook('a');
    expect(await dao.watchBookCounts().first, {'c': 1});

    await dao.removeBookFromAll('a');
    expect((await dao.getCollectionById('c'))!.bookIds, ['b']);
  });

  test('a copy with empty collections leaves no old links', () async {
    final service = BackupService(db: db, appVersion: '1');
    await db.collectionDao.insertCollection(CollectionsCompanion.insert(id: 'c', name: 'Полка'));
    final copy = await service.exportData();
    await db.collectionDao.addBookToCollection('a', 'c');

    expect((await service.importData(copy)).success, isTrue);

    expect(await db.collectionDao.getBooksInCollection('c'), isEmpty);
    expect((await db.collectionDao.getCollectionById('c'))!.bookIds, isEmpty);
  });
}
