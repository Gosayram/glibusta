import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/database/full_text_search.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/app_file_storage.dart';
import '../../../src/rust/api/api/api.dart' as rust_api;
import 'parsers/normalized_book.dart';

final class CacheSourceFingerprint {
  const CacheSourceFingerprint({
    required this.format,
    required this.fileSize,
    required this.fileMtime,
    required this.contentHash,
  });

  final String format;
  final int fileSize;
  final int fileMtime;
  final String? contentHash;
}

typedef CacheFingerprintProvider = Future<CacheSourceFingerprint?> Function(String bookId);

final class ReaderCacheService {
  ReaderCacheService({
    required CacheFingerprintProvider fingerprintProvider,
    required AppFileStorage storage,
    required AppLogger logger,
    FullTextSearchService? ftsService,
  }) : _fingerprintProvider = fingerprintProvider,
       _storage = storage,
       _logger = logger,
       _ftsService = ftsService;

  final CacheFingerprintProvider _fingerprintProvider;
  final AppFileStorage _storage;
  final FullTextSearchService? _ftsService;
  final AppLogger _logger;
  final Map<String, Map<String, String>> _chapterChecksumsByBook = {};
  final LinkedHashMap<String, ReaderChapter> _chapterCache = LinkedHashMap<String, ReaderChapter>();
  static const int _chapterCacheMaxSize = 10;

  static const int _splitCacheVersion = 2;
  // Bump when the parsers' output changes, so books are parsed again.
  static const int _parserCacheVersion = 10;
  static int _temporaryFileSequence = 0;

  Future<String> get booksCacheDir async {
    final dir = await _storage.cacheDir();
    return dir.path;
  }

  Future<File> _getLegacyCacheFile(String bookId) async {
    _validateBookId(bookId);
    final dir = await booksCacheDir;
    return File('$dir/$bookId.json');
  }

  Future<Directory> getBookDir(String bookId) async {
    _validateBookId(bookId);
    final dir = await booksCacheDir;
    final bookDir = Directory('$dir/$bookId');
    if (!await bookDir.exists()) {
      await bookDir.create(recursive: true);
    }
    return bookDir;
  }

  Future<Directory> _getExistingBookDir(String bookId) async {
    _validateBookId(bookId);
    final dir = await booksCacheDir;
    return Directory('$dir/$bookId');
  }

  static void _validateBookId(String bookId) {
    if (!isSinglePathSegment(bookId)) {
      throw ArgumentError.value(bookId, 'bookId', 'must be a single path segment');
    }
  }

  /// Straight between objects and bytes, without a string of the whole chapter.
  static final _jsonBytes = json.fuse(utf8);

  /// Outside the UI thread: chapters and embedded covers take megabytes.
  static Future<List<List<int>>> _encodeBook(NormalizedBook book) => Isolate.run(
    () => [
      _jsonBytes.encode(book.toMetadata().toJson()),
      for (final chapter in book.chapters) _jsonBytes.encode(chapter.toJson()),
    ],
  );

  static Future<T> _decode<T>(Uint8List bytes, T Function(Map<String, dynamic>) fromJson) =>
      Isolate.run(() => fromJson(_jsonBytes.decode(bytes)! as Map<String, dynamic>));

  File _getMetadataFile(Directory bookDir) => File('${bookDir.path}/meta.json');

  File _getManifestFile(Directory bookDir) => File('${bookDir.path}/manifest.json');

  File _getChapterFile(Directory bookDir, int index) => File('${bookDir.path}/ch_$index.json');

  Future<void> _writeJsonAtomically(File target, Object? value) async {
    await _writeAtomically(target, _jsonBytes.encode(value));
  }

  Future<void> _writeAtomically(File target, List<int> contents) async {
    final tmp = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.${_temporaryFileSequence++}.tmp',
    );
    try {
      await tmp.writeAsBytes(contents, flush: true);
      await tmp.rename(target.path);
    } finally {
      try {
        if (await tmp.exists()) {
          await tmp.delete();
        }
      } on FileSystemException {
        // Preserve the write or rename error when cleanup itself also fails.
      }
    }
  }

  Future<NormalizedBookMetadata?> getMetadata(String bookId) async {
    try {
      final bookDir = await _getExistingBookDir(bookId);
      if (!await bookDir.exists()) return null;
      final metaFile = _getMetadataFile(bookDir);
      if (!await metaFile.exists()) return null;
      return await _decode(await metaFile.readAsBytes(), NormalizedBookMetadata.fromJson);
    } on Object catch (e) {
      _logger.warning(
        'Failed to read cached metadata: $e',
        name: 'ReaderCache',
        error: e,
      );
      return null;
    }
  }

  Future<bool> isCacheValid(
    String bookId,
    NormalizedBookMetadata meta,
  ) async {
    final bookDir = await _getExistingBookDir(bookId);
    if (!await bookDir.exists()) return false;
    return _isSplitCacheValid(bookId, bookDir, meta);
  }

  Future<ReaderChapter?> getChapter(String bookId, int index) async {
    final cacheKey = '$bookId:$index';
    final cached = _chapterCache[cacheKey];
    if (cached != null) {
      _chapterCache.remove(cacheKey);
      _chapterCache[cacheKey] = cached;
      return cached;
    }
    try {
      final bookDir = await _getExistingBookDir(bookId);
      if (!await bookDir.exists()) return null;
      final chapterFile = _getChapterFile(bookDir, index);
      if (!await chapterFile.exists()) return null;
      final json = await chapterFile.readAsBytes();
      final expectedChecksum = await _getChapterChecksum(bookId, bookDir, index);
      if (expectedChecksum != null && await _chapterChecksum(json) != expectedChecksum) {
        _logger.warning(
          'Cached chapter $index for $bookId failed integrity verification',
          name: 'ReaderCache',
        );
        return null;
      }
      final chapter = await _decode(json, ReaderChapter.fromJson);
      if (chapter.index != index) {
        _logger.warning(
          'Cached chapter $index for $bookId has mismatched chapter index ${chapter.index}',
          name: 'ReaderCache',
        );
        return null;
      }
      _chapterCache[cacheKey] = chapter;
      if (_chapterCache.length > _chapterCacheMaxSize) {
        _chapterCache.remove(_chapterCache.keys.first);
      }
      return chapter;
    } on Object catch (e) {
      _logger.warning(
        'Failed to load chapter $index for $bookId: $e',
        name: 'ReaderCache',
        error: e,
      );
      return null;
    }
  }

  /// A chapter of a cache that is out of date, read only for its text.
  Future<ReaderChapter?> getStaleChapter(String bookId, int index) async {
    try {
      final file = _getChapterFile(await _getExistingBookDir(bookId), index);
      return await _decode(await file.readAsBytes(), ReaderChapter.fromJson);
    } on Object {
      return null;
    }
  }

  Future<void> saveToCache(String bookId, NormalizedBook book) async {
    final cacheFile = await _getLegacyCacheFile(bookId);
    await cacheFile.writeAsString(jsonEncode(book.toJson()));
  }

  Future<void> putChapter(String bookId, ReaderChapter chapter) async {
    final bookDir = await getBookDir(bookId);
    final chapterFile = _getChapterFile(bookDir, chapter.index);
    await _writeJsonAtomically(chapterFile, chapter.toJson());
    final cacheKey = '$bookId:${chapter.index}';
    _chapterCache.remove(cacheKey);
    _chapterCache[cacheKey] = chapter;
    if (_chapterCache.length > _chapterCacheMaxSize) {
      _chapterCache.remove(_chapterCache.keys.first);
    }
  }

  Future<void> putBook(String bookId, NormalizedBook book) async {
    await _saveSplitCache(bookId, book);
  }

  Future<void> invalidate(
    String bookId, {
    bool preserveImages = false,
  }) async {
    final bookDir = await _getExistingBookDir(bookId);
    try {
      if (await bookDir.exists() && preserveImages) {
        final imagesDir = Directory('${bookDir.path}/epub_images');
        final hasImages = await imagesDir.exists();
        final backupPath =
            '${bookDir.path}.epub_images_bak_${DateTime.now().microsecondsSinceEpoch}';
        final imagesBackup = hasImages ? await imagesDir.rename(backupPath) : null;

        try {
          await bookDir.delete(recursive: true);
        } on Object {
          if (imagesBackup != null) {
            await imagesBackup.rename('${bookDir.path}/epub_images');
          }
          rethrow;
        }

        if (imagesBackup != null) {
          await bookDir.create(recursive: true);
          await imagesBackup.rename('${bookDir.path}/epub_images');
        }
      } else if (await bookDir.exists()) {
        await bookDir.delete(recursive: true);
      }

      // A stale split-cache manifest must not be bypassed by migrating the
      // pre-manifest cache back into place on the next open.
      final legacyCacheFile = await _getLegacyCacheFile(bookId);
      if (await legacyCacheFile.exists()) {
        await legacyCacheFile.delete();
      }
      _logger.info(
        'Reader cache invalidated for $bookId (preserveImages=$preserveImages)',
        name: 'ReaderCache',
      );
      _chapterChecksumsByBook.remove(bookId);
      _chapterCache.removeWhere((key, _) => key.startsWith('$bookId:'));
    } on Object catch (e) {
      _logger.warning(
        'Failed to invalidate reader cache for $bookId: $e',
        name: 'ReaderCache',
        error: e,
      );
    }
  }

  Future<NormalizedBook?> getCachedBook(String bookId) async {
    final cacheFile = await _getLegacyCacheFile(bookId);
    if (!await cacheFile.exists()) return null;
    try {
      final json = await cacheFile.readAsString();
      return NormalizedBook.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } on Object catch (e) {
      _logger.warning(
        'Failed to read cached book: $e',
        name: 'ReaderCache',
        error: e,
      );
      return null;
    }
  }

  Future<void> migrateLegacyCache(String bookId, NormalizedBook book) async {
    try {
      await _saveSplitCache(bookId, book);
    } on Object catch (e, st) {
      _logger.warning(
        'Legacy cache migration failed for $bookId: $e',
        name: 'ReaderCache',
        error: e,
        st: st,
      );
    }
  }

  Future<({int fileCount, int sizeBytes})> getStats() async {
    final baseDir = await booksCacheDir;
    final dir = Directory(baseDir);
    if (!await dir.exists()) {
      return (fileCount: 0, sizeBytes: 0);
    }
    var fileCount = 0;
    var sizeBytes = 0;
    try {
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File) {
          fileCount++;
          sizeBytes += await entity.length();
        }
      }
    } on Object catch (e) {
      _logger.warning(
        'Failed to compute cache stats: $e',
        name: 'ReaderCache',
        error: e,
      );
    }
    return (fileCount: fileCount, sizeBytes: sizeBytes);
  }

  Future<bool> _isSplitCacheValid(
    String bookId,
    Directory bookDir,
    NormalizedBookMetadata meta,
  ) async {
    _chapterChecksumsByBook.remove(bookId);
    final manifestFile = _getManifestFile(bookDir);
    if (await manifestFile.exists()) {
      try {
        final json = await manifestFile.readAsString();
        final manifest = jsonDecode(json) as Map<String, dynamic>;
        final version = manifest['version'] as int?;
        final parserVersion = manifest['parserVersion'] as int?;
        final cachedFormat = manifest['format'] as String?;
        final cachedFileSize = manifest['fileSize'] as int?;
        final cachedFileMtime = manifest['fileMtime'] as int?;
        final cachedContentHash = manifest['contentHash'] as String?;
        final chapterCount = manifest['chapterCount'] as int?;
        final chapters = (manifest['chapters'] as List<dynamic>?)?.cast<int>() ?? const <int>[];
        final chapterChecksums = manifest['chapterChecksums'] as Map<String, dynamic>?;
        final source = await _fingerprintProvider(bookId);
        if (source == null) {
          return false;
        }
        if (version != _splitCacheVersion ||
            parserVersion != _parserCacheVersion ||
            cachedFormat != source.format ||
            cachedFileSize != source.fileSize ||
            cachedFileMtime != source.fileMtime ||
            cachedContentHash != source.contentHash ||
            chapterCount != meta.chapterCount ||
            chapters.length != meta.chapterCount ||
            chapterChecksums == null ||
            chapterChecksums.length != meta.chapterCount) {
          return false;
        }
        if (chapters.toSet().length != meta.chapterCount ||
            chapters.any((index) => index < 0 || index >= meta.chapterCount)) {
          return false;
        }
        for (final index in chapters) {
          final checksum = chapterChecksums['$index'];
          if (checksum is! String || checksum.length != 64) return false;
          if (!await _getChapterFile(bookDir, index).exists()) return false;
        }
        _chapterChecksumsByBook[bookId] = chapterChecksums.map(
          (index, checksum) => MapEntry(index, checksum as String),
        );
        return true;
      } on Object catch (e) {
        _logger.warning(
          'Failed to validate split cache manifest: $e',
          name: 'ReaderCache',
          error: e,
        );
        return false;
      }
    }

    return false;
  }

  Future<void> _saveSplitCache(String bookId, NormalizedBook book) async {
    final bookDir = await getBookDir(bookId);
    final metaFile = _getMetadataFile(bookDir);
    final source = await _fingerprintProvider(bookId);
    final [metaJson, ...chapterJsons] = await _encodeBook(book);
    await _writeAtomically(metaFile, metaJson);
    final chapterChecksums = <String, String>{};
    for (final (i, chapter) in book.chapters.indexed) {
      final chapterFile = _getChapterFile(bookDir, chapter.index);
      final chapterJson = chapterJsons[i];
      await _writeAtomically(chapterFile, chapterJson);
      chapterChecksums['${chapter.index}'] = await _chapterChecksum(chapterJson);
    }
    await _writeJsonAtomically(
      _getManifestFile(bookDir),
      {
        'version': _splitCacheVersion,
        'parserVersion': _parserCacheVersion,
        'bookId': bookId,
        'format': source?.format,
        'fileSize': source?.fileSize,
        'fileMtime': source?.fileMtime,
        'contentHash': source?.contentHash,
        'chapterCount': book.chapters.length,
        'chapters': book.chapters.map((chapter) => chapter.index).toList(),
        'chapterChecksums': chapterChecksums,
      },
    );
    _chapterChecksumsByBook[bookId] = Map<String, String>.from(chapterChecksums);

    try {
      await _ftsService?.removeBook(bookId);
    } on Object catch (e) {
      _logger.warning('Old search text of $bookId stays: $e', name: 'Cache', error: e);
    }
  }

  Future<String?> _getChapterChecksum(String bookId, Directory bookDir, int index) async {
    final cachedChecksums = _chapterChecksumsByBook[bookId];
    if (cachedChecksums != null) return cachedChecksums['$index'];

    final manifestFile = _getManifestFile(bookDir);
    if (!await manifestFile.exists()) return null;
    final manifest = jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    final checksums = manifest['chapterChecksums'];
    if (checksums is! Map<String, dynamic>) return null;
    final parsedChecksums = <String, String>{};
    for (final MapEntry<String, dynamic> entry in checksums.entries) {
      if (entry.value is String) parsedChecksums[entry.key] = entry.value as String;
    }
    _chapterChecksumsByBook[bookId] = parsedChecksums;
    return parsedChecksums['$index'];
  }

  static Future<String> _chapterChecksum(List<int> json) => rust_api.sha256Hash(bytes: json);

  /// Runs [use] over the saved chapters, in their order and in another isolate,
  /// or gives null when the book is not in the cache.
  Future<T?> withChapters<T>(String bookId, T Function(Iterable<ReaderChapter>) use) async {
    final bookDir = await _getExistingBookDir(bookId);
    if (!await _getManifestFile(bookDir).exists()) return null;
    return _inIsolate(bookDir.path, use);
  }

  // Static: the isolate must not take the service along.
  static Future<T> _inIsolate<T>(String path, T Function(Iterable<ReaderChapter>) use) =>
      Isolate.run(() {
        final chapterFile = RegExp(r'ch_(\d+)\.json$');
        final files = [
          for (final file in Directory(path).listSync().whereType<File>())
            if (chapterFile.firstMatch(file.path) case final match?)
              (index: int.parse(match[1]!), file: file),
        ]..sort((a, b) => a.index.compareTo(b.index));
        // Lazy: one chapter is in memory at a time.
        return use(
          files.map(
            (entry) => ReaderChapter.fromJson(
              _jsonBytes.decode(entry.file.readAsBytesSync())! as Map<String, dynamic>,
            ),
          ),
        );
      });

  /// Text of an opened book for the search, or null when it is not in the cache.
  Future<List<BookChapterContent>?> readText(String bookId) async {
    return withChapters(bookId, (saved) {
      final chapters = <BookChapterContent>[];
      for (final chapter in saved) {
        final content = [
          for (final block in chapter.blocks) spokenText(block.text).replaceAll('\n', ' '),
        ].join('\n');
        if (content.trim().isEmpty) continue;
        chapters.add(
          BookChapterContent(
            chapterIndex: chapter.index,
            title: spokenText(chapter.title),
            content: content,
          ),
        );
      }
      return chapters;
    });
  }
}
