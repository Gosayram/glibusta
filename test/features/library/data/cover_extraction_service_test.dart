import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/platform/app_file_storage.dart';
import 'package:glibusta/features/library/data/book_import_service.dart';
import 'package:glibusta/features/library/data/cover_extraction_service.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

class _FakeAppFileStorage implements AppFileStorage {
  final String baseDir;
  _FakeAppFileStorage(this.baseDir);

  @override
  Future<File> bookFile(String bookId, dynamic format) async =>
      File(p.join(baseDir, 'books', '$bookId.${format.toString().split('.').last}'));

  @override
  Future<File> downloadFile(String bookId, dynamic format) async =>
      File(p.join(baseDir, 'downloads', '$bookId.${format.toString().split('.').last}'));

  @override
  Future<File> coverFile(String bookId) async => File(p.join(baseDir, 'covers', '$bookId.jpg'));

  @override
  Future<Directory> booksDir() async {
    final dir = Directory(p.join(baseDir, 'books'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<Directory> downloadsDir() async {
    final dir = Directory(p.join(baseDir, 'downloads'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<Directory> coversDir() async {
    final dir = Directory(p.join(baseDir, 'covers'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<Directory> cacheDir() async {
    final dir = Directory(p.join(baseDir, 'cache'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<Directory> tempDir() async {
    final dir = Directory(p.join(baseDir, 'temp'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<Directory> catalogCoversDir() async {
    final dir = Directory(p.join(baseDir, 'catalog_covers'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<Directory> dbDir() async {
    final dir = Directory(p.join(baseDir, 'db'));
    await dir.create(recursive: true);
    return dir;
  }
}

void main() {
  late CoverExtractionService service;
  late _FakeAppFileStorage storage;
  late Directory tempDir;
  late Uint8List validJpegBytes;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cover_test_');
    storage = _FakeAppFileStorage(tempDir.path);
    service = CoverExtractionService(storage);
    final red = img.Image(width: 100, height: 100);
    img.fill(red, color: img.ColorRgb8(255, 0, 0));
    validJpegBytes = Uint8List.fromList(img.encodeJpg(red, quality: 85));
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('extractAndSaveCover with pre-extracted coverBytes', () {
    test('uses coverBytes when provided for epub format', () async {
      final fakeFile = File('${tempDir.path}/dummy.epub');
      await fakeFile.writeAsBytes([0]);

      final result = await service.extractAndSaveCover(
        bookId: 'test_epub_cover',
        filePath: fakeFile.path,
        format: 'epub',
        coverBytes: validJpegBytes,
      );

      expect(result, isNotNull);
      expect(result, contains('test_epub_cover.jpg'));
      final coverFile = File(result!);
      expect(await coverFile.exists(), isTrue);
    });

    test('does not decode a picture that is too big for the memory', () async {
      final huge = img.Image(width: 6400, height: 6400, format: img.Format.uint1, numChannels: 1);

      final result = await service.extractAndSaveCover(
        bookId: 'huge',
        filePath: '${tempDir.path}/dummy.epub',
        format: 'epub',
        coverBytes: img.encodePng(huge),
      );

      expect(result, isNull);
    });

    test('an icon is not a cover', () async {
      final result = await service.extractAndSaveCover(
        bookId: 'icon',
        filePath: '${tempDir.path}/dummy.epub',
        format: 'epub',
        coverBytes: img.encodePng(img.Image(width: 16, height: 16)),
      );

      expect(result, isNull);
    });

    test('uses coverBytes when provided for mobi format', () async {
      final fakeFile = File('${tempDir.path}/dummy.mobi');
      await fakeFile.writeAsBytes([0]);

      final result = await service.extractAndSaveCover(
        bookId: 'test_mobi_cover',
        filePath: fakeFile.path,
        format: 'mobi',
        coverBytes: validJpegBytes,
      );

      expect(result, isNotNull);
      expect(result, contains('test_mobi_cover.jpg'));
    });

    test('normalizes a parser-provided MOBI data-uri cover', () async {
      final fakeFile = File('${tempDir.path}/data_uri.mobi');
      await fakeFile.writeAsBytes([0]);
      final dataUri = 'data:image/jpeg;base64,${base64Encode(validJpegBytes)}';

      final coverBytes = coverBytesFromDataUri(dataUri);
      final result = await service.extractAndSaveCover(
        bookId: 'test_mobi_data_uri_cover',
        filePath: fakeFile.path,
        format: 'mobi',
        coverBytes: coverBytes,
      );

      expect(coverBytes, validJpegBytes);
      expect(result, contains('test_mobi_data_uri_cover.jpg'));
      expect(img.decodeImage(await File(result!).readAsBytes()), isNotNull);
    });

    test('rejects malformed or non-image parser cover data URIs', () {
      expect(coverBytesFromDataUri('data:image/png;base64,not-base64'), isNull);
      expect(coverBytesFromDataUri('data:text/plain;base64,Y292ZXI='), isNull);
    });

    test('falls back to file extraction when coverBytes is null', () async {
      final fakeFile = File('${tempDir.path}/empty.epub');
      await fakeFile.writeAsBytes([0]);

      final result = await service.extractAndSaveCover(
        bookId: 'test_no_cover',
        filePath: fakeFile.path,
        format: 'epub',
      );

      expect(result, isNull);
    });

    test('returns null for invalid coverBytes', () async {
      final fakeFile = File('${tempDir.path}/dummy.mobi');
      await fakeFile.writeAsBytes([0]);

      final result = await service.extractAndSaveCover(
        bookId: 'test_invalid_cover',
        filePath: fakeFile.path,
        format: 'mobi',
        coverBytes: Uint8List.fromList([0, 1, 2, 3]),
      );

      expect(result, isNull);
    });
  });
}
