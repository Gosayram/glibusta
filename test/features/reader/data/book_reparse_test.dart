import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/logging/app_logger.dart';
import 'package:glibusta/core/platform/app_file_storage.dart';
import 'package:glibusta/features/library/domain/book_file_repository.dart';
import 'package:glibusta/features/reader/data/book_open_service.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/data/place_keeper.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements AppFileStorage {}

class _MockFiles extends Mock implements BookFileRepository {}

class _Service extends BookOpenService {
  // The parent's parameter is private.
  // ignore: matching_super_parameters
  _Service(super.storage, super.files, {required super.logger, super.places});

  NormalizedBook? next;

  @override
  Future<NormalizedBook> openBook(String bookId) async => next ?? (throw StateError('cut off'));
}

NormalizedBook _book(List<String> texts) => NormalizedBook(
  id: 'b',
  title: '',
  authors: const [],
  chapters: [
    ReaderChapter(
      index: 0,
      title: '',
      blocks: [for (final (i, text) in texts.indexed) ReaderBlock(index: i, text: text)],
    ),
  ],
);

void main() {
  test('a bookmark finds its text even when the first new parsing was cut off', () async {
    final root = await Directory.systemTemp.createTemp('reparse_');
    addTearDown(() => root.delete(recursive: true));
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final source = File('${root.path}/b.txt');
    await source.writeAsString('text');
    final storage = _MockStorage();
    when(storage.cacheDir).thenAnswer((_) async => root);
    final files = _MockFiles();
    when(() => files.getFilePath('b')).thenAnswer((_) async => source.path);
    when(() => files.getContentHash('b')).thenAnswer((_) async => 'hash');
    when(() => files.getChosenEncoding('b')).thenAnswer((_) async => null);
    final service = _Service(storage, files, logger: AppLogger(), places: PlaceKeeper(db));

    await service.cache.putBook('b', _book(['Начало', 'Место']));
    await db
        .into(db.bookmarks)
        .insert(
          BookmarksCompanion.insert(id: 'm', bookId: 'b', chapterIndex: 0, paragraphIndex: 1),
        );
    // An older version of the parser wrote this cache.
    final manifest = File('${(await service.cache.getBookDir('b')).path}/manifest.json');
    final json = jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
    await manifest.writeAsString(jsonEncode({...json, 'parserVersion': 0}));

    await expectLater(service.openBookWithCache('b'), throwsStateError);
    service.next = _book(['Начало', 'Вставка', 'Место']);
    await service.openBookWithCache('b');

    expect((await db.select(db.bookmarks).getSingle()).paragraphIndex, 2);
    expect((await service.loadChapter('b', 0))!.blocks, hasLength(3));
  });
}
