import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/tables.dart' show DownloadStatusDb;
import 'package:glibusta/core/platform/app_file_storage.dart';
import 'package:glibusta/features/downloads/data/download_repository.dart';
import 'package:glibusta/features/home/presentation/reading_stats_provider.dart';
import 'package:glibusta/features/library/data/book_delete_service.dart';
import 'package:glibusta/features/library/data/book_repository_impl.dart';
import 'package:glibusta/features/library/domain/book_file_repository.dart';
import 'package:glibusta/features/library/presentation/continue_reading_provider.dart';
import 'package:glibusta/features/reader/presentation/reader_entry_screen.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late Directory dir;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dir = await Directory.systemTemp.createTemp('library_consistency_');
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        appFileStorageProvider.overrideWithValue(_Storage(dir)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<File> addBook(String id) async {
    final file = await File('${dir.path}/$id.fb2').writeAsString('book');
    await db.bookDao.insertBook(
      SavedBooksCompanion.insert(id: id, title: 'Book', filePath: Value(file.path)),
    );
    return file;
  }

  Future<String> addDownload(String bookId) async {
    final task = await container
        .read(downloadRepositoryProvider)
        .startDownload(bookId: bookId, bookTitle: 'Book', format: BookFormat.fb2, sourceUrl: 'u');
    await db.downloadDao.updateDownloadStatus(task.id, DownloadStatusDb.completed);
    return task.id;
  }

  test('a book in the trash is not offered to continue reading', () async {
    for (final id in ['b1', 'b2']) {
      await addBook(id);
      await db
          .into(db.readingProgress)
          .insert(ReadingProgressCompanion.insert(bookId: id, progressPercent: const Value(0.5)));
    }
    await db.bookDao.softDeleteBook('b1');

    final shown = await container.read(continueReadingProvider.future);

    expect(shown.map((b) => b.book.id), ['b2']);
  });

  test('an edited book keeps its author', () async {
    await addBook('b1');
    final books = container.read(bookRepositoryProvider);
    final book = (await books.getBookById('b1'))!;

    await books.updateBook(
      book.copyWith(authorIds: const ['Иванов'], authorNames: const ['Иванов']),
    );

    expect((await books.getBookById('b1'))!.authorNames, ['Иванов']);
  });

  test('a book downloaded twice is deleted together with its file', () async {
    final file = await addBook('b1');
    await addDownload('b1');
    final linked = await addDownload('remote');
    await addDownload('b1');
    await container.read(downloadRepositoryProvider).linkToLibrary(linked, 'b1');

    await container.read(bookDeleteServiceProvider).deleteBookCompletely('b1');

    expect(file.existsSync(), isFalse);
    expect(await db.bookDao.getBookById('b1'), isNull);
    expect(await db.downloadDao.getAllDownloads(), isEmpty);
  });

  test('a book without a download entry is deleted together with its file', () async {
    final file = await addBook('b1');

    await container.read(bookDeleteServiceProvider).deleteBookCompletely('b1');

    expect(file.existsSync(), isFalse);
  });

  test('a row from a hostile backup deletes nothing outside the library', () async {
    final outside = await File(
      '${dir.path}/../${dir.uri.pathSegments[dir.uri.pathSegments.length - 2]}.keep',
    ).writeAsString('keep');
    addTearDown(() => outside.delete());
    final own = await addBook('b1');
    for (final id in ['..', '../${dir.path.split('/').last}']) {
      await db.bookDao.insertBook(
        SavedBooksCompanion.insert(id: id, title: 'Book', filePath: Value(outside.path)),
      );
      await container.read(bookDeleteServiceProvider).deleteBookCompletely(id);
      expect(await db.bookDao.getBookById(id), isNull);
    }

    expect(outside.existsSync(), isTrue);
    expect(own.existsSync(), isTrue);
  });

  test('a download linked to a library book is finished at once', () async {
    await addBook('b1');
    final task = await addDownload('remote');
    await db.downloadDao.updateDownloadStatus(task, DownloadStatusDb.running);

    await container.read(downloadRepositoryProvider).linkToLibrary(task, 'b1');

    expect((await db.downloadDao.getAllDownloads()).single.status, DownloadStatusDb.completed);
  });

  test('a catalogue download opens as the library book', () async {
    final file = await addBook('b1');
    final task = await addDownload('remote');
    await container.read(downloadRepositoryProvider).linkToLibrary(task, 'b1');

    final provider = readerFilePathProvider('remote');
    container.listen(provider, (_, _) {});
    final opened = await container.read(provider.future);

    expect(opened, (path: file.path, exists: true, bookId: 'b1'));
  });

  test('only an encoding chosen by the reader is forced', () async {
    await addBook('b1');
    final files = container.read(bookFileRepositoryProvider);
    await (db.update(db.savedBooks)).write(
      const SavedBooksCompanion(
        encodingSource: Value('manual'),
        userForcedEncoding: Value('koi8-r'),
      ),
    );
    expect(await files.getChosenEncoding('b1'), isNull);

    await db.bookDao.chooseEncoding('b1', 'windows-1251');
    expect(await files.getChosenEncoding('b1'), 'windows-1251');
    await db.bookDao.chooseEncoding('b1', null);
    expect(await files.getChosenEncoding('b1'), isNull);
  });

  test('a reading session without an end adds no time', () async {
    final start = DateTime.now().subtract(const Duration(hours: 30));
    for (final end in [null, start.add(const Duration(minutes: 5))]) {
      await db
          .into(db.readingSessions)
          .insert(
            ReadingSessionsCompanion.insert(
              bookId: 'b1',
              startedAt: Value(start),
              endedAt: Value(end),
            ),
          );
    }

    expect((await container.read(readingStatsProvider.future)).totalMinutes, 5);
  });
}

class _Storage implements AppFileStorage {
  _Storage(this.root);

  final Directory root;

  @override
  Future<File> downloadFile(String bookId, BookFormat format) async =>
      File('${root.path}/download-$bookId.${format.name}');

  @override
  Future<Directory> booksDir() async => root;

  @override
  Future<Directory> downloadsDir() async => root;

  @override
  Future<Directory> cacheDir() async => root;

  @override
  Future<Directory> coversDir() async => root;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
