import 'dart:io';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';

/// A backup keeps the list of books, not their files.
Future<bool> isBookFileMissing(SavedBook book) async =>
    book.filePath.isNotEmpty && !await File(book.filePath).exists();

final class DuplicateChecker {
  DuplicateChecker(this._database);

  final AppDatabase _database;

  /// A book in the trash is not a duplicate: importing it again restores it.
  /// So is a book restored from a backup: the import brings its file back.
  /// The hash covers only the beginning of the file, so the size must match too.
  Future<bool> exists(String hash, int fileSize) async {
    final rows =
        await (_database.select(_database.savedBooks)..where(
              (t) =>
                  t.contentHash.equals(hash) &
                  t.deletedAt.isNull() &
                  (t.fileSize.isNull() | t.fileSize.equals(fileSize)),
            ))
            .get();
    for (final row in rows) {
      if (!await isBookFileMissing(row)) return true;
    }
    return false;
  }
}
