import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File file;

  // The migration copies the library next to it before it changes anything.
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('upgrade_');
    file = File('${dir.path}/glibusta/glibusta.sqlite');
    await file.parent.create();
    for (final name in ['path_provider', 'path_provider_2']) {
      final channel = MethodChannel('plugins.flutter.io/$name');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
  });
  tearDown(() => dir.delete(recursive: true));

  Set<String> indexes(Database raw) => {
    for (final row in raw.select(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND sql IS NOT NULL",
    ))
      row['name'] as String,
  };

  /// A library with one book, turned back to [version] by [change].
  Future<Set<String>> makeOld(int version, void Function(Database raw) change) async {
    final db = AppDatabase.forTesting(NativeDatabase(file));
    await db.bookDao.insertBook(SavedBooksCompanion.insert(id: 'b1', title: 'Book'));
    await db.close();
    final raw = sqlite3.open(file.path);
    final all = indexes(raw);
    change(raw);
    raw
      ..userVersion = version
      ..close();
    return all;
  }

  Future<Set<String>> upgrade() async {
    final db = AppDatabase.forTesting(NativeDatabase(file));
    expect((await db.bookDao.getAllBooks()).single.id, 'b1');
    await db.close();
    final raw = sqlite3.open(file.path);
    addTearDown(raw.close);
    expect(raw.userVersion, 20);
    return indexes(raw);
  }

  test('an upgraded library gets the indexes of a new one and keeps its books', () async {
    final expected = await makeOld(19, (raw) {
      // One index is already there: a part of the users got it with a new table.
      for (final name in indexes(raw).difference({'idx_book_tags_tag_id'})) {
        raw.execute('DROP INDEX $name');
      }
    });
    expect(expected, hasLength(13));
    expect(await upgrade(), expected);
    expect(File('${file.path}.v19.bak').existsSync(), isTrue);
  });

  test('a library of the very first build, without most tables, is upgraded', () async {
    final expected = await makeOld(1, (raw) {
      const first = {
        'saved_books',
        'downloads',
        'reading_progress',
        'genres',
        'authors',
      };
      final tables = raw.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
      );
      raw.execute('PRAGMA foreign_keys = OFF');
      for (final row in tables.where((row) => !first.contains(row['name']))) {
        raw.execute('DROP TABLE ${row['name']}');
      }
    });
    expect(await upgrade(), expected);
  });
}
