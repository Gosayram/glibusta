import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/tables.dart';
import 'package:glibusta/features/book_details/presentation/book_details_providers.dart';
import 'package:glibusta/features/book_details/presentation/book_details_screen.dart';
import 'package:glibusta/features/search/data/composite_source.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:glibusta/shared/widgets/book_cover_image.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('the page of a downloaded book shows the cover kept with the file', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.bookDao.insertBook(
      SavedBooksCompanion.insert(
        id: 'local',
        title: 'Книга',
        filePath: const Value('/book.fb2'),
        coverPath: const Value('/cover.jpg'),
      ),
    );
    const book = Book(
      id: 'site',
      title: 'Книга',
      authorIds: [],
      genreIds: [],
      description: null,
      coverUrl: null,
      publishDate: null,
      availableFormats: [],
      source: BookSourceInfo(sourceId: 's', sourceUrl: ''),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          bookDetailsProvider.overrideWith(
            (ref, id) async => const BookDetails(
              book: book,
              description: null,
              availableFormats: [],
              downloadUrls: [],
            ),
          ),
          libraryBookIdProvider.overrideWith((ref, id) => Stream.value('local')),
          chaptersForBookProvider.overrideWith((ref, id) async => null),
        ],
        child: const MaterialApp(home: BookDetailsScreen(bookId: 'site')),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<BookCoverImage>(find.byType(BookCoverImage)).book.coverPath, '/cover.jpg');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await db.close();
  });
}
