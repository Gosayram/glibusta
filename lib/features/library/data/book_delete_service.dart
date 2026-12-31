import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/database/app_database.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/app_file_storage.dart';
import 'library_scanner.dart';

final bookDeleteServiceProvider = Provider<BookDeleteService>((ref) {
  final db = ref.watch(databaseProvider);
  final storage = ref.watch(appFileStorageProvider);
  return BookDeleteService(db, storage);
});

class BookDeleteService {
  final AppDatabase _db;
  final AppFileStorage _storage;
  final _logger = AppLogger();

  BookDeleteService(this._db, this._storage);

  Future<void> removeFromLibrary(String bookId) async {
    await _db.bookDao.softDeleteBook(bookId);
    _logger.info('Soft-deleted from library: $bookId', name: 'BookDelete');
  }

  Future<void> restoreFromTrash(String bookId) async {
    await _db.bookDao.restoreBook(bookId);
    _logger.info('Restored from trash: $bookId', name: 'BookDelete');
  }

  Future<void> purgeTrash() async {
    final deletedBooks = await _db.bookDao.getDeletedBooks();
    var purged = 0;
    for (final book in deletedBooks) {
      try {
        await deleteBookCompletely(book.id);
        purged++;
      } on Object catch (e) {
        _logger.warning('Failed to purge ${book.id}: $e', name: 'BookDelete', error: e);
      }
    }
    _logger.info('Purged $purged/${deletedBooks.length} books from trash', name: 'BookDelete');
  }

  Future<List<SavedBook>> getTrashBooks() => _db.bookDao.getDeletedBooks();

  Future<void> deleteBookCompletely(String bookId) async {
    final targetPaths = <String>{};
    String? sourcePath;

    await _db.transaction(() async {
      final book = await _db.bookDao.getBookById(bookId);
      final filePath = book?.filePath ?? '';
      sourcePath = book?.sourceUrl;
      // A catalogue download keeps the id of its source and points at the library file.
      final downloads =
          await (_db.delete(_db.downloads)..where(
                (d) =>
                    d.bookId.equals(bookId) |
                    (filePath.isEmpty ? const Constant(false) : d.targetPath.equals(filePath)),
              ))
              .goAndReturn();
      targetPaths.addAll([filePath, ...downloads.map((d) => d.targetPath).nonNulls]);

      await (_db.delete(_db.readingProgress)..where((t) => t.bookId.equals(bookId))).go();
      await (_db.delete(_db.bookmarks)..where((t) => t.bookId.equals(bookId))).go();
      await (_db.delete(_db.quotes)..where((t) => t.bookId.equals(bookId))).go();
      await (_db.delete(_db.notes)..where((t) => t.bookId.equals(bookId))).go();
      await _db.collectionDao.removeBookFromAll(bookId);
      await (_db.delete(_db.textHighlights)..where((t) => t.bookId.equals(bookId))).go();
      await (_db.delete(_db.bookTags)..where((t) => t.bookId.equals(bookId))).go();
      await (_db.delete(_db.perBookSettings)..where((t) => t.bookId.equals(bookId))).go();
      await _db.bookDao.deleteBook(bookId);

      _logger.info('Deleted completely: $bookId', name: 'BookDelete');
    });

    // A path of a row may come from a backup file: only the app's own books go.
    final ownDirs = [await _storage.booksDir(), await _storage.downloadsDir()];
    targetPaths.removeWhere((path) => !ownDirs.any((dir) => p.isWithin(dir.path, path)));
    for (final targetPath in targetPaths) {
      try {
        final file = File(targetPath);
        if (await file.exists()) {
          await file.delete();
          _logger.info('Deleted file: $targetPath', name: 'BookDelete');
        }
      } on Object catch (e) {
        _logger.warning('File deletion failed: $e', name: 'BookDelete', error: e);
      }
    }

    try {
      await LibraryScanner.passOver([?sourcePath, ...targetPaths]);
    } on Object catch (e) {
      _logger.warning('Deleted book may come back: $e', name: 'BookDelete', error: e);
    }

    if (!isSinglePathSegment(bookId)) return;
    try {
      final cacheDir = await _storage.cacheDir();
      final bookDir = Directory('${cacheDir.path}/$bookId');
      if (await bookDir.exists()) {
        await bookDir.delete(recursive: true);
      }
      final legacyCache = File('${cacheDir.path}/$bookId.json');
      if (await legacyCache.exists()) {
        await legacyCache.delete();
      }
      final coversDir = await _storage.coversDir();
      final coverFile = File('${coversDir.path}/$bookId.jpg');
      if (await coverFile.exists()) {
        await coverFile.delete();
      }
    } on Object catch (e) {
      _logger.warning('Cache cleanup failed for $bookId: $e', name: 'BookDelete', error: e);
    }
  }
}
