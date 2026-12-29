import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/library/data/inspectors/duplicate_checker.dart';

void main() {
  test('a book in the trash is not a duplicate', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final checker = DuplicateChecker(db);
    await db
        .into(db.savedBooks)
        .insert(
          SavedBooksCompanion.insert(
            id: 'book',
            title: 'Book',
            filePath: Value(Platform.resolvedExecutable),
            contentHash: const Value('hash'),
            fileSize: const Value(10),
          ),
        );
    expect(await checker.exists('hash', 10), isTrue);
    expect(await checker.exists('hash', 11), isFalse);

    // A book from a backup has no file yet: importing it is not a duplicate.
    await db
        .update(db.savedBooks)
        .write(const SavedBooksCompanion(filePath: Value('/no/such/book.djvu')));
    expect(await checker.exists('hash', 10), isFalse);
    await db
        .update(db.savedBooks)
        .write(SavedBooksCompanion(filePath: Value(Platform.resolvedExecutable)));

    await db.update(db.savedBooks).write(SavedBooksCompanion(deletedAt: Value(DateTime.utc(2026))));
    expect(await checker.exists('hash', 10), isFalse);
  });
}
