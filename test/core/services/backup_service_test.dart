import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase source;
  late AppDatabase target;

  setUp(() async {
    source = AppDatabase.forTesting(NativeDatabase.memory());
    target = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({
      'theme_mode': 'dark',
      'reader_typo_a': '{"fontSize":22}',
      'session_name': 'secret',
    });
    await _fill(source, 'a', status: 'finished');
  });

  tearDown(() async {
    await source.close();
    await target.close();
  });

  Future<String> export() => BackupService(db: source, appVersion: '1').exportData();

  test('a copy brings back books, tags, statistics and settings', () async {
    final json = await export();
    expect(json, isNot(contains('secret')));
    SharedPreferences.setMockInitialValues({});
    await _fill(target, 'b');
    await _fill(target, 'a', status: 'reading');

    final result = await BackupService(db: target, appVersion: '1').importData(json);

    expect(result.error, isNull);
    final books = {for (final b in await target.select(target.savedBooks).get()) b.id: b};
    expect(books.keys, unorderedEquals(['a', 'b']), reason: 'own books stay');
    expect(books['a']!.readingStatus, 'finished');
    expect(books['a']!.authorIds, ['author']);
    expect((await target.select(target.bookTags).get()).map((t) => t.bookId), ['a']);
    expect((await target.select(target.readingTime).get()).single.date, DateTime(2026, 5, 2));
    expect((await target.select(target.perBookSettings).get()).single.bookId, 'a');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'dark');
    expect(prefs.getString('reader_typo_a'), '{"fontSize":22}');
  });

  test('a broken copy changes nothing', () async {
    await _fill(target, 'b');
    final data = jsonDecode(await export()) as Map<String, dynamic>;
    for (final breakIt in <void Function(Map<String, dynamic>)>[
      (d) => ((d['tables'] as Map)['reading_time'] as List).add({'book_id': 'x', 'date': 'abc'}),
      (d) => (((d['tables'] as Map)['saved_books'] as List)[0] as Map)['id'] = '../books',
      (d) => ((d['bookmarks'] as List)[0] as Map)['id'] = null,
    ]) {
      final broken = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
      breakIt(broken);
      final result = await BackupService(
        db: target,
        appVersion: '1',
      ).importData(jsonEncode(broken));

      expect(result.success, isFalse);
      expect((await target.select(target.savedBooks).get()).single.id, 'b');
      expect((await target.select(target.bookmarks).get()).single.bookId, 'b');
      expect((await target.select(target.readingTime).get()).single.bookId, 'b');
    }
  });

  test('another JSON file is refused, an old copy without tables is read', () async {
    final service = BackupService(db: target, appVersion: '1');
    expect((await service.importData('{"a":1}')).success, isFalse);
    expect((await service.importData('[]')).success, isFalse);

    final old = (jsonDecode(await export()) as Map<String, dynamic>)
      ..remove('tables')
      ..remove('preferences');
    expect((await service.importData(jsonEncode(old))).success, isTrue);
    expect((await target.select(target.bookmarks).get()).single.bookId, 'a');
  });
}

Future<void> _fill(AppDatabase db, String id, {String status = 'none'}) async {
  await db
      .into(db.savedBooks)
      .insert(
        SavedBooksCompanion.insert(
          id: id,
          title: id,
          authorIds: const Value(['author']),
          readingStatus: Value(status),
        ),
      );
  await db
      .into(db.bookmarks)
      .insert(
        BookmarksCompanion.insert(id: 'm$id', bookId: id, chapterIndex: 0, paragraphIndex: 0),
      );
  await db.into(db.bookTags).insert(BookTagsCompanion.insert(bookId: id, tagId: 'tag'));
  await db
      .into(db.readingTime)
      .insert(ReadingTimeCompanion.insert(bookId: id, date: DateTime(2026, 5, 2)));
  await db
      .into(db.perBookSettings)
      .insert(PerBookSettingsCompanion.insert(bookId: id, settingsJson: '{}'));
}
