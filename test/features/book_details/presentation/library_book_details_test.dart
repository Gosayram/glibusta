import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/tables.dart';
import 'package:glibusta/features/book_details/presentation/book_details_providers.dart';
import 'package:glibusta/features/search/data/composite_source.dart';

void main() {
  test('a library book is described from the database, not from a site', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        bookSourceProvider.overrideWith((ref) => throw StateError('no network')),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await db.bookDao.insertBook(SavedBooksCompanion.insert(id: 'local', title: 'Книга'));
    container.listen(bookDetailsProvider('local'), (_, _) {});

    final details = await container.read(bookDetailsProvider('local').future);

    expect(details.book.title, 'Книга');
  });

  test('a downloaded book of a site is found in the library by its file', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final ids = <String?>[];
    container.listen(libraryBookIdProvider('site'), (_, id) => ids.add(id.value));
    await pumpEventQueue();

    await db.bookDao.insertBook(
      SavedBooksCompanion.insert(id: 'local', title: 'Книга', filePath: const Value('/book.fb2')),
    );
    await db
        .into(db.downloads)
        .insert(
          DownloadsCompanion.insert(
            id: 'task',
            bookId: 'site',
            format: 'fb2',
            sourceUrl: '',
            status: DownloadStatusDb.completed,
            targetPath: const Value('/book.fb2'),
          ),
        );
    await pumpEventQueue();

    expect(ids, ['site', 'local']);
  });
}
