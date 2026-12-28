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
            filePath: const Value('/book.djvu'),
            contentHash: const Value('hash'),
          ),
        );
    expect(await checker.exists('hash'), isTrue);

    await db.update(db.savedBooks).write(SavedBooksCompanion(deletedAt: Value(DateTime.utc(2026))));
    expect(await checker.exists('hash'), isFalse);
  });
}
