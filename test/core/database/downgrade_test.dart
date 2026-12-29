import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('an older build does not drop a library of a newer one', () async {
    final dir = await Directory.systemTemp.createTemp('downgrade_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.db');
    final newer = AppDatabase.forTesting(NativeDatabase(file));
    await newer.bookDao.insertBook(SavedBooksCompanion.insert(id: 'b1', title: 'Book'));
    await newer.close();
    final raw = sqlite3.open(file.path)..userVersion = 999;
    raw.close();

    final older = AppDatabase.forTesting(NativeDatabase(file));
    await expectLater(older.bookDao.getAllBooks(), throwsStateError);
    await older.close();

    final after = sqlite3.open(file.path);
    expect(after.select('SELECT id FROM saved_books').single['id'], 'b1');
    expect(after.userVersion, 999);
    after.close();
  });
}
