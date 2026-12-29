import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/formats/book_file_size_policy.dart';
import 'package:glibusta/core/platform/app_file_storage.dart';
import 'package:glibusta/core/storage/external_book_file.dart';
import 'package:glibusta/core/storage/storage_bridge.dart';
import 'package:glibusta/features/library/data/book_import_service.dart';
import 'package:glibusta/features/library/data/cover_extraction_service.dart';
import 'package:glibusta/features/library/data/inspectors/book_inspection_result.dart';
import 'package:glibusta/features/library/data/library_scanner.dart';
import 'package:glibusta/features/reader/data/parsers/book_parser.dart';
import 'package:glibusta/features/reader/data/parsers/format_detector.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/src/rust/api/api/api.dart' as rust_api;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late BookImportService service;
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tempDir = await Directory.systemTemp.createTemp('import_test_');
    final storage = _TestAppFileStorage(tempDir);
    service = BookImportService(db, storage, CoverExtractionService(storage));
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('importFile', () {
    test('uses the path parser without loading a normal import into Dart memory', () async {
      final parser = _RecordingParser();
      service = BookImportService(
        db,
        _TestAppFileStorage(tempDir),
        CoverExtractionService(_TestAppFileStorage(tempDir)),
        parsers: [parser],
      );
      final file = File('${tempDir.path}/path_based.epub');
      await file.writeAsBytes(List<int>.filled(200, 1));

      final result = await service.importFile(file.path);

      expect(result.isSuccess, isTrue);
      expect(parser.parseFileCalls, 1);
      expect(parser.parseCalls, 0);
    });

    test('a file without its own title takes the given one', () async {
      final file = File('${tempDir.path}/26d2e96f.djvu');
      await file.writeAsBytes(List<int>.filled(200, 1));

      final result = await service.importFile(file.path, fallbackTitle: 'Южная Украина');

      expect(result.title, 'Южная Украина');
      expect((await db.bookDao.getAllBooks()).single.title, 'Южная Украина');
    });

    test('a book restored from a backup gets its file back and keeps its status', () async {
      final file = File('${tempDir.path}/a.txt');
      await file.writeAsString('Глава 1\n\n${'Текст книги. ' * 30}');
      final id = (await service.importFile(file.path)).bookId!;
      final stored = File((await db.bookDao.getBookById(id))!.filePath);
      await db.bookDao.updateReadingStatus(id, 'finished');
      expect((await service.importFile(file.path)).isDuplicate, isTrue);

      await stored.delete();
      expect((await service.importFile(file.path)).isSuccess, isTrue);

      expect(stored.existsSync(), isTrue);
      expect((await db.bookDao.getBookById(id))!.readingStatus, 'finished');
    });

    test('a document sent inside a ZIP is unpacked', () async {
      final document = Uint8List.fromList(List<int>.generate(300, (i) => i % 251));
      final file = File('${tempDir.path}/book.djvu');
      await file.writeAsBytes(
        ZipEncoder().encode(Archive()..addFile(ArchiveFile.bytes('Long_name-djvu', document))),
      );

      final result = await service.importFile(file.path, fallbackTitle: 'Книга');

      expect(result.isSuccess, isTrue, reason: result.error);
      final stored = (await db.bookDao.getAllBooks()).single;
      expect(await File(stored.filePath).readAsBytes(), document);
      expect((await service.importFile(file.path)).isDuplicate, isTrue);
    });

    test('books that begin with the same cover stay different books', () async {
      final cover = List<int>.filled(70000, 1);
      final first = File('${tempDir.path}/first.djvu');
      final second = File('${tempDir.path}/second.djvu');
      await first.writeAsBytes([...cover, 1, 2]);
      await second.writeAsBytes([...cover, 3, 4, 5]);

      // At once: the row of the first is not written yet.
      final results = await Future.wait([
        service.importFile(first.path),
        service.importFile(second.path),
      ]);

      expect(results.map((result) => result.isSuccess), everyElement(isTrue));
      final ids = {for (final book in await db.bookDao.getAllBooks()) book.id};
      expect(ids, hasLength(2));
      // Books of older versions keep their id, progress and bookmarks hang on it.
      expect(ids, contains(await rust_api.calculateHash(path: first.path)));
      expect((await service.importFile(first.path)).isDuplicate, isTrue);
      expect((await service.importFile(second.path)).isDuplicate, isTrue);
    });

    test('a ZIP stored as is by an older version gets no second book', () async {
      final file = File('${tempDir.path}/old.djvu');
      await file.writeAsBytes(
        ZipEncoder().encode(Archive()..addFile(ArchiveFile.bytes('a.djvu', Uint8List(300)))),
      );
      final hash = await rust_api.calculateHash(path: file.path);
      await db
          .into(db.savedBooks)
          .insert(
            SavedBooksCompanion.insert(
              id: hash,
              title: 'Старая книга',
              authorIds: const Value([]),
              contentHash: Value(hash),
              filePath: Value(file.path),
            ),
          );

      final result = await service.importFile(file.path);

      expect(result.isDuplicate, isTrue);
      expect(await db.bookDao.getAllBooks(), hasLength(1));
    });

    test('an embedded cover is not kept as text in the row', () async {
      service = BookImportService(
        db,
        _TestAppFileStorage(tempDir),
        CoverExtractionService(_TestAppFileStorage(tempDir)),
        parsers: [_RecordingParser(coverUrl: 'data:image/png;base64,AAAA')],
      );
      final file = File('${tempDir.path}/cover.epub');
      await file.writeAsBytes(List<int>.filled(200, 1));

      expect((await service.importFile(file.path)).isSuccess, isTrue);

      expect((await db.bookDao.getAllBooks()).single.coverUrl, isNull);
    });

    test('old embedded covers are dropped only when the cover file exists', () async {
      for (final (id, status, url) in [
        ('file', 'ready', 'data:image/png;base64,AAAA'),
        ('none', 'none', 'data:image/png;base64,AAAA'),
        ('link', 'ready', 'https://example.org/c.jpg'),
      ]) {
        await db.bookDao.insertBook(
          SavedBooksCompanion.insert(
            id: id,
            title: id,
            authorIds: const Value([]),
            coverStatus: Value(status),
            coverUrl: Value(url),
          ),
        );
      }

      await db.bookDao.dropEmbeddedCovers();

      final urls = {for (final b in await db.bookDao.getAllBooks()) b.id: b.coverUrl};
      expect(urls, {
        'file': null,
        'none': 'data:image/png;base64,AAAA',
        'link': 'https://example.org/c.jpg',
      });
    });

    test('a scan does not read again the files that already are books', () async {
      final parser = _RecordingParser();
      final storage = _TestAppFileStorage(tempDir);
      service = BookImportService(db, storage, CoverExtractionService(storage), parsers: [parser]);
      final file = await storage.bookFile('new', BookFormat.epub);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(List<int>.filled(200, 1));
      final scanner = LibraryScanner(service, storage);

      expect((await scanner.scanWithResult()).imported, 1);
      final sizes = await service.knownFileSizes();
      expect(sizes[file.path], 200);
      expect((await scanner.scanWithResult()).imported, 0);

      await file.writeAsBytes(List<int>.filled(300, 2));
      expect((await scanner.scanWithResult()).imported, 1);
    });

    test('broken files neither stop a scan nor get parsed at every start', () async {
      final parser = _BrokenFilesParser();
      final storage = _TestAppFileStorage(tempDir);
      service = BookImportService(db, storage, CoverExtractionService(storage), parsers: [parser]);
      final good = await storage.bookFile('zz', BookFormat.epub);
      await good.parent.create(recursive: true);
      await good.writeAsBytes(List<int>.filled(200, 1));
      for (var i = 0; i < 5; i++) {
        await File('${good.parent.path}/a$i.epub').writeAsBytes(List<int>.filled(300 + i, 0));
      }
      final scanner = LibraryScanner(service, storage);

      await scanner.scanLazy();
      expect(await db.bookDao.getAllBooks(), hasLength(1));
      expect(parser.broken, 5);

      await scanner.scanLazy();
      expect(parser.broken, 5);
      expect((await scanner.scanWithResult()).errors, 5);
      expect(parser.broken, 10);
    });

    test('returns failure for unsupported extension', () async {
      final result = await service.importFile('/tmp/test.pdf');
      expect(result.isSuccess, isFalse);
      expect(result.error, contains('Формат не поддерживается'));
    });

    test('returns failure for nonexistent file', () async {
      final result = await service.importFile('/tmp/nonexistent_book.epub');
      expect(result.isSuccess, isFalse);
      expect(result.error, contains('не найден'));
    });

    test('returns failure for file too small', () async {
      final file = File('${tempDir.path}/tiny.epub');
      await file.writeAsBytes(List.filled(10, 0));
      final result = await service.importFile(file.path);
      expect(result.isSuccess, isFalse);
      expect(result.error, contains('слишком мал'));
    });
  });

  group('book in the trash', () {
    late File source;
    late String bookId;
    late File stored;

    setUp(() async {
      final storage = _TestAppFileStorage(tempDir);
      service = BookImportService(
        db,
        storage,
        CoverExtractionService(storage),
        parsers: [_RecordingParser()],
      );
      source = File('${tempDir.path}/trashed.epub');
      await source.writeAsBytes(List<int>.filled(200, 1));
      expect((await service.importFile(source.path)).isSuccess, isTrue);
      final book = (await db.bookDao.getAllBooks()).single;
      bookId = book.id;
      stored = File(book.filePath);
      await db.bookDao.softDeleteBook(bookId);
    });

    test('a library scan keeps the file and leaves the book in the trash', () async {
      final result = await service.importFile(stored.path, restoreTrashed: false);

      expect(result.isDuplicate, isTrue);
      expect(await stored.length(), 200);
      expect((await db.bookDao.getDeletedBooks()).single.id, bookId);
    });

    test('an explicit import restores the book', () async {
      final result = await service.importFile(source.path);

      expect(result.isSuccess, isTrue);
      expect(await stored.length(), 200);
      expect((await db.bookDao.getAllBooks()).single.id, bookId);
    });

    test('a stored file without a library record is imported in place', () async {
      await (db.delete(db.downloads)).go();
      await (db.delete(db.savedBooks)).go();

      final result = await service.importFile(stored.path, restoreTrashed: false);

      expect(result.isSuccess, isTrue);
      expect(await stored.length(), 200);
    });
  });

  group('concurrent imports', () {
    test('shares the first result for simultaneous imports of one file', () async {
      final file = File('${tempDir.path}/document.pdf');
      await file.writeAsBytes(List<int>.filled(200, 1));
      const hash = 'same-document-hash';
      final inspection = BookFileInspectionResult(
        path: file.path,
        format: BookFormat.pdf,
        decision: ImportDecision.importAsDocument,
        hash: hash,
        title: 'Document',
      );

      final results = await Future.wait([
        service.importFromInspection(inspection),
        service.importFromInspection(inspection),
      ]);

      expect(results, everyElement(isA<ImportResult>()));
      expect(results.map((result) => result.isSuccess), everyElement(isTrue));
      expect(results.first.title, results.last.title);
    });

    test('coalesces identical content imported from different paths', () async {
      final parseStarted = Completer<void>();
      final allowParsing = Completer<void>();
      final parser = _RecordingParser(
        parseStarted: parseStarted,
        parseFileGate: allowParsing.future,
      );
      final storage = _TestAppFileStorage(tempDir);
      service = BookImportService(
        db,
        storage,
        CoverExtractionService(storage),
        parsers: [parser],
      );
      final firstFile = File('${tempDir.path}/first.epub');
      final secondFile = File('${tempDir.path}/second.epub');
      final contents = List<int>.filled(200, 1);
      await firstFile.writeAsBytes(contents);
      await secondFile.writeAsBytes(contents);

      final firstImport = service.importFile(firstFile.path);
      await parseStarted.future;
      final secondImport = service.importFile(secondFile.path);

      // Let the second file reach the content lock while the first parser is
      // still blocked. Releasing immediately makes this race test depend on
      // the scheduler rather than the lock behaviour it is meant to cover.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(parser.parseFileCalls, 1);
      allowParsing.complete();

      final results = await Future.wait([firstImport, secondImport]);

      expect(results.map((result) => result.isSuccess), everyElement(isTrue));
      expect(parser.parseFileCalls, 1);
    });

    test('coalesces identical content imported from different external URIs', () async {
      final parseStarted = Completer<void>();
      final allowParsing = Completer<void>();
      final parser = _RecordingParser(
        parseStarted: parseStarted,
        parseFileGate: allowParsing.future,
      );
      final storage = _TestAppFileStorage(tempDir);
      service = BookImportService(
        db,
        storage,
        CoverExtractionService(storage),
        parsers: [parser],
      );
      final firstCacheFile = File('${tempDir.path}/external_first.epub');
      final secondCacheFile = File('${tempDir.path}/external_second.epub');
      final contents = List<int>.filled(200, 1);
      await firstCacheFile.writeAsBytes(contents);
      await secondCacheFile.writeAsBytes(contents);
      final bridge = _QueuedStorageBridge([firstCacheFile.path, secondCacheFile.path]);
      const firstExternal = ExternalBookFile(
        uri: 'content://books/first',
        name: 'first.epub',
        size: 200,
        extension: 'epub',
      );
      const secondExternal = ExternalBookFile(
        uri: 'content://books/second',
        name: 'second.epub',
        size: 200,
        extension: 'epub',
      );

      final firstImport = service.importFromExternal(firstExternal, bridge: bridge);
      await parseStarted.future;
      final secondImport = service.importFromExternal(secondExternal, bridge: bridge);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(parser.parseFileCalls, 1);
      expect(await secondCacheFile.exists(), isFalse);
      allowParsing.complete();

      final results = await Future.wait([firstImport, secondImport]);
      expect(results.map((result) => result.isSuccess), everyElement(isTrue));
      expect(bridge.copyCalls, 2);
      expect(bridge.requestedMaxBytes, everyElement(maxReadableBookBytes(BookFormat.epub)));
    });
  });

  group('bookFormatForImportExtension', () {
    test('maps fb2.zip imports to fb2 storage format', () {
      expect(bookFormatForImportExtension('zip'), BookFormat.fb2);
      expect(bookFormatForImportExtension('ZIP'), BookFormat.fb2);
    });

    test('maps document imports to document storage formats', () {
      expect(bookFormatForImportExtension('pdf'), BookFormat.pdf);
      expect(bookFormatForImportExtension('djvu'), BookFormat.djvu);
      expect(bookFormatForImportExtension('djv'), BookFormat.djvu);
      expect(bookFormatForImportExtension('rtf'), BookFormat.rtf);
    });
  });

  group('importDirectory', () {
    test('returns error for nonexistent directory', () async {
      final result = await service.importDirectory('/tmp/nonexistent_dir');
      expect(result.results, isEmpty);
      expect(result.error, contains('не найдена'));
    });

    test('imports supported files from directory', () async {
      final bookFile = File('${tempDir.path}/test.epub');
      await bookFile.writeAsBytes(List.filled(200, 0));

      final result = await service.importDirectory(tempDir.path);
      expect(result.results.length, 1);
    });

    test('goes on after broken files, reports progress and stops on request', () async {
      final storage = _TestAppFileStorage(tempDir);
      service = BookImportService(
        db,
        storage,
        CoverExtractionService(storage),
        parsers: [_BrokenFilesParser()],
      );
      final dir = await Directory('${tempDir.path}/folder').create();
      for (var i = 0; i < 6; i++) {
        await File('${dir.path}/$i.epub').writeAsBytes(List<int>.filled(200 + i, i == 5 ? 1 : 0));
      }

      final seen = <(int, int)>[];
      final all = await service.importDirectory(
        dir.path,
        onProgress: (current, total, _) => seen.add((current, total)),
      );
      expect((all.successCount, all.failureCount), (1, 5));
      expect(seen, [for (var i = 1; i <= 6; i++) (i, 6)]);

      var done = 0;
      final stopped = await service.importDirectory(
        dir.path,
        isCancelled: () => done == 2,
        onProgress: (_, _, _) => done++,
      );
      expect(stopped.fileResults, hasLength(2));
    });

    test('skips unsupported files', () async {
      final pdfFile = File('${tempDir.path}/test.pdf');
      await pdfFile.writeAsBytes(List.filled(200, 0));

      final result = await service.importDirectory(tempDir.path);
      expect(result.results, isEmpty);
    });
  });

  group('ImportBatchResult', () {
    test('failureCount excludes needsEncodingSelection', () async {
      final batch = ImportBatchResult(
        directory: '/x',
        results: [
          ImportResult.needsEncoding('A', null),
          ImportResult.failure('error'),
        ],
      );
      expect(batch.failureCount, 1);
    });
  });
}

final class _RecordingParser implements BookParser {
  _RecordingParser({this.parseStarted, this.parseFileGate, this.coverUrl});

  final String? coverUrl;

  int parseCalls = 0;
  int parseFileCalls = 0;
  final Completer<void>? parseStarted;
  final Future<void>? parseFileGate;

  @override
  Future<NormalizedBook> parse(
    Uint8List bytes, {
    String? fileName,
    String? forcedEncoding,
  }) async {
    parseCalls++;
    return const NormalizedBook(id: 'bytes', title: 'Bytes', authors: []);
  }

  @override
  Future<NormalizedBook> parseFile(String filePath, {String? forcedEncoding}) async {
    parseFileCalls++;
    if (parseStarted case final parseStarted? when !parseStarted.isCompleted) {
      parseStarted.complete();
    }
    await parseFileGate;
    return NormalizedBook(id: 'path', title: 'Path', authors: const [], coverUrl: coverUrl);
  }

  @override
  bool supports(BookFormat format) => format == BookFormat.epub;
}

/// A file that begins with zero is broken.
final class _BrokenFilesParser implements BookParser {
  int broken = 0;

  @override
  Future<NormalizedBook> parse(Uint8List bytes, {String? fileName, String? forcedEncoding}) =>
      throw UnimplementedError();

  @override
  Future<NormalizedBook> parseFile(String filePath, {String? forcedEncoding}) async {
    if (File(filePath).readAsBytesSync().first == 0) {
      broken++;
      throw const FormatException('broken');
    }
    return const NormalizedBook(id: 'good', title: 'Good', authors: []);
  }

  @override
  bool supports(BookFormat format) => format == BookFormat.epub;
}

final class _TestAppFileStorage implements AppFileStorage {
  const _TestAppFileStorage(this.root);

  final Directory root;

  Future<Directory> _directory(String name) async {
    final directory = Directory('${root.path}/$name');
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<File> bookFile(String bookId, BookFormat format) async {
    final directory = await booksDir();
    return File('${directory.path}/$bookId.${format.name}');
  }

  @override
  Future<File> downloadFile(String bookId, BookFormat format) async {
    final directory = await downloadsDir();
    return File('${directory.path}/$bookId.${format.name}');
  }

  @override
  Future<Directory> booksDir() => _directory('books');

  @override
  Future<Directory> downloadsDir() => _directory('downloads');

  @override
  Future<Directory> cacheDir() => _directory('cache');

  @override
  Future<Directory> catalogCoversDir() => _directory('catalog_covers');

  @override
  Future<File> coverFile(String bookId) async {
    final directory = await coversDir();
    return File('${directory.path}/$bookId.jpg');
  }

  @override
  Future<Directory> coversDir() => _directory('covers');

  @override
  Future<Directory> dbDir() => _directory('db');

  @override
  Future<Directory> tempDir() => _directory('temp');
}

final class _QueuedStorageBridge implements StorageBridge {
  _QueuedStorageBridge(this._paths);

  final List<String> _paths;
  int copyCalls = 0;
  final List<int?> requestedMaxBytes = [];

  @override
  Future<String?> copyToCache(String fileUri, {int? maxBytes}) async {
    requestedMaxBytes.add(maxBytes);
    final path = _paths[copyCalls];
    copyCalls++;
    return path;
  }

  @override
  Future<List<ExternalBookFile>> scanBooks(String folderUri) async => const [];

  @override
  Future<int> countBooks(String folderUri) async => 0;

  @override
  Future<String?> pickFolder() async => null;

  @override
  Future<List<String>> getPersistedUris() async => const [];

  @override
  Future<bool> forgetUri(String uri) async => true;
}
