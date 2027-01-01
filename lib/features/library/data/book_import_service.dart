import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/errors/failures.dart';
import '../../../core/formats/archive_safety.dart';
import '../../../core/formats/book_file_size_policy.dart';
import '../../../core/formats/format_capability.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/app_file_storage.dart';
import '../../../src/rust/api/api/api.dart' as rust_api;
import '../../reader/data/parsers/book_parser.dart';
import '../../reader/data/parsers/format_detector.dart';
import '../../reader/data/parsers/normalized_book.dart';
import '../../reader/data/parsers/parser_lookup.dart';
import 'cover_extraction_service.dart';
import 'inspectors/book_inspection_result.dart';
import 'inspectors/duplicate_checker.dart';

final bookImportServiceProvider = Provider<BookImportService>((ref) {
  final database = ref.watch(databaseProvider);
  final storage = ref.watch(appFileStorageProvider);
  final coverService = ref.watch(coverExtractionServiceProvider);
  return BookImportService(database, storage, coverService);
});

class BookImportService {
  final AppDatabase _database;
  final AppFileStorage _storage;
  final CoverExtractionService _coverService;
  final _logger = AppLogger();

  BookImportService(
    this._database,
    this._storage,
    this._coverService, {
    List<BookParser>? parsers,
  }) : _overrides = parsers != null
           ? {
               for (final p in parsers)
                 for (final f in BookFormat.values)
                   if (p.supports(f)) f: p,
             }
           : null;
  final Map<BookFormat, BookParser>? _overrides;
  final Map<String, Future<ImportResult>> _importLocks = {};

  BookParser? _parserForExtension(String ext) =>
      _overrides?[formatForExtension(ext)] ?? lookupParserForExtension(ext);

  BookParser _parserFor(BookFormat fmt) => _overrides?[fmt] ?? lookupParserFor(fmt);
  final Map<String, Future<ImportResult>> _contentImportLocks = {};

  static Future<String> generateAuthorId(String name) async {
    final normalized = name.trim().toLowerCase();
    final bytes = utf8.encode(normalized);
    final hash = await rust_api.sha256Hash(bytes: bytes);
    return 'author_${hash.substring(0, 16)}';
  }

  /// Import a file from its inspection result.
  Future<ImportResult> importFromInspection(
    BookFileInspectionResult inspection,
  ) async {
    _logger.info(
      'Import from inspection: ${inspection.decision.name} - ${inspection.title ?? inspection.path}',
      name: 'Import',
    );
    if (inspection.decision == ImportDecision.duplicate) {
      return ImportResult.duplicate(inspection.title ?? 'unknown', inspection.hash);
    }
    if (inspection.decision == ImportDecision.corrupted) {
      return ImportResult.failure(inspection.reason ?? 'Файл повреждён');
    }
    if (inspection.decision == ImportDecision.unsupported) {
      return ImportResult.failure(inspection.reason ?? 'Формат не поддерживается');
    }

    return _coalesceImport(inspection.path, () async {
      if (inspection.decision == ImportDecision.importAsDocument) {
        return _doDocumentImport(inspection);
      }
      // An uncertain guess is not forced; the reader can choose the encoding.
      final isSure = inspection.decision != ImportDecision.needsEncodingSelection;
      return _doImport(inspection.path, forcedEncoding: isSure ? inspection.encoding : null);
    });
  }

  /// Import a file by path (runs full inspection + import).
  ///
  /// A book that is in the trash is restored, unless [restoreTrashed] is false:
  /// background scans must not bring back what the user deleted.
  ///
  /// [fallbackTitle] names a book whose file has no title of its own.
  Future<ImportResult> importFile(
    String filePath, {
    bool restoreTrashed = true,
    String? fallbackTitle,
  }) async {
    final ext = filePath.split('.').last.toLowerCase();
    if (!importableExtensions.contains(ext)) {
      return ImportResult.failure('Формат не поддерживается: .$ext');
    }
    final file = File(filePath);
    if (!await file.exists()) {
      return ImportResult.failure('Файл не найден: $filePath');
    }
    final size = await file.length();
    if (size < 100) {
      return ImportResult.failure('Файл слишком мал: $size байт');
    }
    final format = bookFormatForImportExtension(ext);
    if (isBookFileTooLarge(format, size)) {
      return ImportResult.failure(bookFileTooLargeMessage(format, size));
    }
    return _coalesceImport(filePath, () async {
      if (format.isDocumentOnly) {
        final File? unpacked;
        try {
          unpacked = await _unpackDocument(filePath, ext);
        } on Object catch (e) {
          _logger.warning('Cannot unpack $filePath: $e', name: 'Import', error: e);
          return ImportResult.failure('Не удалось распаковать файл');
        }
        try {
          return await _doDocumentImport(
            BookFileInspectionResult(
              path: unpacked?.path ?? filePath,
              format: format,
              decision: ImportDecision.importAsDocument,
              hash: '',
              title: fallbackTitle,
              fileSize: size,
            ),
            restoreTrashed: restoreTrashed,
          );
        } finally {
          if (unpacked != null) await unpacked.parent.delete(recursive: true);
        }
      }
      return _doImport(filePath, restoreTrashed: restoreTrashed, fallbackTitle: fallbackTitle);
    });
  }

  /// Catalogues send some PDF and DjVu books inside a ZIP. Returns the document
  /// from it, or null when the file is the document itself.
  Future<File?> _unpackDocument(String path, String ext) async {
    final head = await File(path).openRead(0, 4).expand((b) => b).toList();
    if (!listEquals(head, const [0x50, 0x4B, 0x03, 0x04])) return null;
    // Stored as is by an older version: unpacking would add a second book.
    if (await _findByHash(await _contentHash(File(path))) != null) return null;

    final bytes = await Isolate.run(() {
      final archive = ZipDecoder().decodeBytes(File(path).readAsBytesSync());
      ArchiveSafety.validateZip(archive);
      // Long names come cut: "Yuzhnaya_Ukraina-djvu".
      final files = archive.files.where((f) => f.isFile);
      final document = files.length == 1
          ? files.single
          : files.firstWhere((f) => f.name.toLowerCase().endsWith('.$ext'));
      return ArchiveSafety.readEntryBytes(document, maxBytes: ArchiveSafety.maxSingleEntryBytes);
    });
    final dir = await Directory.systemTemp.createTemp('book_');
    return File('${dir.path}/${path.split('/').last}').writeAsBytes(bytes);
  }

  /// Shares one in-flight import result among requests for the same local file.
  ///
  /// A wait-then-retry lock still runs a second import after the first finishes,
  /// which can turn a simultaneous import into a spurious "duplicate" result.
  Future<ImportResult> _coalesceImport(
    String filePath,
    Future<ImportResult> Function() import,
  ) {
    final normalizedPath = filePath.replaceAll(r'\', '/');
    return _coalesceByKey(_importLocks, normalizedPath, import);
  }

  /// Shares one in-flight import after its content identity is known.
  ///
  /// The format and explicit encoding remain part of the key because both can
  /// change how identical bytes are interpreted.
  Future<ImportResult> _coalesceContentImport(
    _ImportCtx ctx,
    Future<ImportResult> Function() import,
  ) {
    final key = _contentImportKey(ctx.contentHash, ctx.format, ctx.forcedEncoding);
    return _coalesceByKey(_contentImportLocks, key, import);
  }

  String _contentImportKey(String contentHash, BookFormat format, String? forcedEncoding) =>
      '$contentHash:${format.name}:${forcedEncoding ?? ''}';

  Future<ImportResult> _coalesceByKey(
    Map<String, Future<ImportResult>> locks,
    String key,
    Future<ImportResult> Function() import,
  ) {
    final activeImport = locks[key];
    if (activeImport != null) return activeImport;

    late final Future<ImportResult> result;
    result = Future.sync(import).whenComplete(() {
      if (identical(locks[key], result)) {
        final removedImport = locks.remove(key);
        assert(
          identical(removedImport, result),
          'An import lock must only remove its own in-flight result.',
        );
      }
    });
    locks[key] = result;
    return result;
  }

  Future<ImportResult> _doImport(
    String filePath, {
    String? forcedEncoding,
    bool restoreTrashed = true,
    String? fallbackTitle,
  }) async {
    final ctx = _ImportCtx(
      filePath: filePath,
      title: fallbackTitle,
      forcedEncoding: forcedEncoding,
      restoreTrashed: restoreTrashed,
    );

    final inspectResult = await _inspect(ctx);
    if (inspectResult != null) return inspectResult;

    await _readAndHash(ctx);
    return _coalesceContentImport(ctx, () => _completeBookImport(ctx));
  }

  Future<ImportResult> _completeBookImport(_ImportCtx ctx) async {
    final dedupResult = await _deduplicate(ctx);
    if (dedupResult != null) return dedupResult;

    final parseResult = await _parseMetadata(ctx);
    if (parseResult != null) return parseResult;

    try {
      await _copyToStorage(ctx);
      await _registerBookInDb(ctx);
    } on Object catch (e) {
      _logger.warning('Import failed for ${ctx.filePath}: $e', name: 'Import', error: e);
      await _cleanupFailedImport(ctx);
      return ImportResult.failure(_friendlyImportError(e));
    }

    _scheduleCoverExtraction(ctx);
    return ImportResult.success(ctx.known?.title ?? ctx.book!.title, bookId: ctx.bookId);
  }

  Future<ImportResult> _doDocumentImport(
    BookFileInspectionResult inspection, {
    bool restoreTrashed = true,
  }) async {
    final ctx = _ImportCtx(
      filePath: inspection.path,
      inspection: inspection,
      restoreTrashed: restoreTrashed,
    );

    final inspectResult = await _inspectDocument(ctx);
    if (inspectResult != null) return inspectResult;

    await _readAndHash(ctx);
    return _coalesceContentImport(ctx, () => _completeDocumentImport(ctx));
  }

  Future<ImportResult> _completeDocumentImport(_ImportCtx ctx) async {
    final dedupResult = await _deduplicate(ctx);
    if (dedupResult != null) return dedupResult;

    ctx.title =
        ctx.inspection!.title ?? ctx.filePath.split('/').last.replaceAll(RegExp(r'\.[^.]+$'), '');

    try {
      await _copyToStorage(ctx);
      await _registerDocumentInDb(ctx);
    } on Object catch (e) {
      _logger.warning(
        'Document import failed for ${ctx.filePath}: $e',
        name: 'Import',
        error: e,
      );
      await _cleanupFailedImport(ctx);
      return ImportResult.failure(_friendlyImportError(e));
    }

    return ImportResult.success(ctx.known?.title ?? ctx.title!, bookId: ctx.bookId);
  }

  Future<ImportResult?> _inspect(_ImportCtx ctx) async {
    ctx.file = File(ctx.filePath);
    if (!await ctx.file.exists()) {
      return ImportResult.failure('Файл не найден: ${ctx.filePath}');
    }
    ctx.ext = ctx.filePath.split('.').last.toLowerCase();
    ctx.format = bookFormatForImportExtension(ctx.ext);
    final size = await ctx.file.length();
    if (isBookFileTooLarge(ctx.format, size)) {
      return ImportResult.failure(bookFileTooLargeMessage(ctx.format, size));
    }
    return null;
  }

  Future<ImportResult?> _inspectDocument(_ImportCtx ctx) async {
    ctx.file = File(ctx.filePath);
    if (!await ctx.file.exists()) {
      return ImportResult.failure('Файл не найден: ${ctx.filePath}');
    }
    ctx.ext = ctx.filePath.split('.').last.toLowerCase();
    ctx.format = bookFormatForImportExtension(ctx.ext);
    if (ctx.format == BookFormat.unknown) {
      return ImportResult.failure('Формат не поддерживается: .${ctx.ext}');
    }
    final size = await ctx.file.length();
    if (isBookFileTooLarge(ctx.format, size)) {
      return ImportResult.failure(bookFileTooLargeMessage(ctx.format, size));
    }
    return null;
  }

  Future<void> _readAndHash(_ImportCtx ctx) async {
    final fileSize = await ctx.file.length();
    if (fileSize == 0) {
      throw StateError('Файл пуст: ${ctx.filePath}');
    }
    if (isBookFileTooLarge(ctx.format, fileSize)) {
      throw StateError(bookFileTooLargeMessage(ctx.format, fileSize));
    }
    ctx.fileSize = fileSize;
    ctx.contentHash = await _contentHash(ctx.file, inspected: ctx.inspection?.hash);
  }

  Future<ImportResult?> _deduplicate(_ImportCtx ctx) async {
    final existing = await _findByHash(ctx.contentHash);
    if (existing != null) {
      if (existing.deletedAt != null && ctx.restoreTrashed) {
        ctx
          ..known = existing
          ..bookId = existing.id;
        return _restoreFromTrash(existing);
      }
      if (existing.deletedAt == null && await isBookFileMissing(existing)) {
        ctx
          ..known = existing
          ..bookId = existing.id;
        return null;
      }
      _logger.info(
        'Duplicate detected: ${existing.title} (${ctx.contentHash.substring(0, 8)})',
        name: 'Import',
      );
      return ImportResult.duplicate(
        existing.title,
        ctx.contentHash,
        existingBookId: existing.id,
      );
    }
    return null;
  }

  /// Returns null when the stored file is gone and a full import must follow.
  Future<ImportResult?> _restoreFromTrash(SavedBook book) async {
    await _database.bookDao.restoreBook(book.id);
    if (!await File(book.filePath).exists()) return null;
    return ImportResult.success(book.title, bookId: book.id);
  }

  Future<ImportResult?> _parseMetadata(_ImportCtx ctx) async {
    final parser =
        _parserForExtension(ctx.ext) ?? (ctx.ext == 'zip' ? _parserFor(BookFormat.fb2) : null);
    if (parser == null) {
      return ImportResult.failure(_unsupportedReaderMessage(ctx.ext));
    }

    try {
      try {
        ctx.book = await _parseBook(parser, ctx);
      } on ParserFailure catch (_) {
        if (ctx.ext != 'zip') rethrow;
        ctx.book = await _parseBook(_parserFor(BookFormat.cbz), ctx);
        ctx.format = BookFormat.cbz;
      }

      final book = ctx.book!;
      final fileName = ctx.filePath.split('/').last.replaceAll(RegExp(r'\.[^.]+$'), '');
      if (ctx.title != null && (book.title.trim().isEmpty || book.title == fileName)) {
        ctx.book = NormalizedBook(
          id: book.id,
          title: ctx.title!,
          authors: book.authors,
          description: book.description,
          coverUrl: book.coverUrl,
          chapters: book.chapters,
          metadata: book.metadata,
          fonts: book.fonts,
        );
      }

      ctx.coverBytes = _coverBytesForBook(ctx.book!);
    } on Object catch (e) {
      return ImportResult.failure(_friendlyImportError(e));
    }
    return null;
  }

  Future<NormalizedBook> _parseBook(BookParser parser, _ImportCtx ctx) async {
    final forcedEncoding = ctx.forcedEncoding;
    if (forcedEncoding == null) {
      return parser.parseFile(ctx.filePath);
    }
    final bytes = ctx.bytes ??= await ctx.file.readAsBytes();
    return parser.parse(
      bytes,
      fileName: ctx.filePath.split('/').last,
      forcedEncoding: forcedEncoding,
    );
  }

  Future<void> _copyToStorage(_ImportCtx ctx) async {
    ctx.targetFile = await _storage.bookFile(ctx.bookId, ctx.format);
    // A library scan finds files that already are in the storage; copying a file
    // onto itself truncates it.
    if (ctx.targetFile!.path == ctx.file.path) return;
    await ctx.targetFile!.parent.create(recursive: true);
    // A copy cut off by the end of the app must not look like a book to the scan.
    final part = File('${ctx.targetFile!.path}.part');
    try {
      await ctx.file.copy(part.path);
      await part.rename(ctx.targetFile!.path);
    } on Object {
      if (await part.exists()) await part.delete();
      rethrow;
    }
  }

  Future<void> _registerBookInDb(_ImportCtx ctx) async {
    if (ctx.known case final known?) {
      await _relinkKnownBook(ctx, known, formatToDbString(ctx.format));
      return;
    }
    final book = ctx.book!;
    ctx.authorIds = [];
    final authorCompanions = <AuthorsCompanion>[];
    for (final authorName in book.authors) {
      final authorId = await generateAuthorId(authorName);
      ctx.authorIds.add(authorId);
      authorCompanions.add(AuthorsCompanion.insert(id: authorId, name: authorName));
    }
    await _database.batch((batch) {
      batch.insertAllOnConflictUpdate(_database.authors, authorCompanions);
    });

    await _database.transaction(() async {
      await _database
          .into(_database.savedBooks)
          .insertOnConflictUpdate(
            SavedBooksCompanion.insert(
              id: ctx.bookId,
              title: book.title,
              authorIds: Value(ctx.authorIds),
              description: Value(book.description),
              coverUrl: Value(_linkedCover(book.coverUrl)),
              sourceUrl: Value(ctx.sourceUrl ?? ctx.filePath),
              contentHash: Value(ctx.contentHash),
              fileSize: Value(ctx.fileSize),
              filePath: Value(ctx.targetFile!.path),
              detectedEncoding: Value(ctx.forcedEncoding),
              encodingSource: ctx.forcedEncoding != null
                  ? const Value('manual')
                  : const Value.absent(),
              userForcedEncoding: Value(ctx.forcedEncoding),
              storageMode: const Value('internal'),
              externalUri: const Value(null),
            ),
          );

      await _database
          .into(_database.downloads)
          .insertOnConflictUpdate(
            DownloadsCompanion.insert(
              id: ctx.bookId,
              bookId: ctx.bookId,
              bookTitle: Value(book.title),
              format: formatToDbString(ctx.format),
              sourceUrl: ctx.sourceUrl ?? ctx.filePath,
              targetPath: Value(ctx.targetFile!.path),
              status: DownloadStatusDb.completed,
            ),
          );
      await _database.seriesDao.saveSeriesOfBook(ctx.bookId, book.metadata);
    });
  }

  /// The book gets its file back. Its title, authors, description and encoding may be
  /// the reader's own, so they stay.
  Future<void> _relinkKnownBook(_ImportCtx ctx, SavedBook known, String format) =>
      _database.transaction(() async {
        final source = ctx.sourceUrl ?? ctx.filePath;
        await (_database.update(_database.savedBooks)..where((t) => t.id.equals(known.id))).write(
          SavedBooksCompanion(
            sourceUrl: Value(source),
            fileSize: Value(ctx.fileSize),
            filePath: Value(ctx.targetFile!.path),
            storageMode: const Value('internal'),
            externalUri: const Value(null),
          ),
        );
        await _database
            .into(_database.downloads)
            .insertOnConflictUpdate(
              DownloadsCompanion.insert(
                id: known.id,
                bookId: known.id,
                bookTitle: Value(known.title),
                format: format,
                sourceUrl: source,
                targetPath: Value(ctx.targetFile!.path),
                status: DownloadStatusDb.completed,
              ),
            );
      });

  Future<void> _registerDocumentInDb(_ImportCtx ctx) async {
    if (ctx.known case final known?) {
      await _relinkKnownBook(ctx, known, ctx.format.name);
      return;
    }
    await _database.transaction(() async {
      await _database
          .into(_database.savedBooks)
          .insertOnConflictUpdate(
            SavedBooksCompanion.insert(
              id: ctx.bookId,
              title: ctx.title!,
              authorIds: const Value([]),
              description: Value(_documentDescription(ctx.format)),
              sourceUrl: Value(ctx.sourceUrl ?? ctx.filePath),
              contentHash: Value(ctx.contentHash),
              fileSize: Value(ctx.fileSize),
              filePath: Value(ctx.targetFile!.path),
              storageMode: const Value('internal'),
              externalUri: const Value(null),
            ),
          );

      await _database
          .into(_database.downloads)
          .insertOnConflictUpdate(
            DownloadsCompanion.insert(
              id: ctx.bookId,
              bookId: ctx.bookId,
              bookTitle: Value(ctx.title!),
              format: ctx.format.name,
              sourceUrl: ctx.sourceUrl ?? ctx.filePath,
              targetPath: Value(ctx.targetFile!.path),
              status: DownloadStatusDb.completed,
            ),
          );
    });
  }

  void _scheduleCoverExtraction(_ImportCtx ctx) {
    unawaited(() async {
      try {
        await _extractCoverBackground(
          ctx.bookId,
          ctx.targetFile!.path,
          ctx.ext,
          coverBytes: ctx.coverBytes,
        );
      } on Object catch (e, st) {
        _logger.warning('Cover extraction for ${ctx.bookId}: $e', name: 'Import', error: e, st: st);
      }
    }());
  }

  Future<void> _cleanupFailedImport(_ImportCtx ctx) async {
    try {
      if (ctx.targetFile != null) {
        final f = ctx.targetFile!;
        if (f.path != ctx.file.path && await f.exists()) await f.delete();
      }
      if (ctx.known == null) await _deletePartialImportRows(ctx.bookId);
    } on Object catch (e) {
      _logger.warning(
        'Failed to cleanup failed import for ${ctx.bookId}: $e',
        name: 'Import',
        error: e,
      );
    }
  }

  String _friendlyImportError(Object e) {
    final msg = e.toString();
    if (msg.contains('Permission denied') || msg.contains('EPERM')) {
      return 'Нет доступа к файлу. Проверьте разрешения приложения.';
    }
    if (msg.contains('No space left') || msg.contains('ENOSPC')) {
      return 'Недостаточно места на диске.';
    }
    if (msg.contains('FileSystemException')) {
      return 'Ошибка файловой системы: $e';
    }
    return 'Ошибка при импорте: $e';
  }

  Future<ImportBatchResult> importDirectory(
    String dirPath, {
    bool Function()? isCancelled,
    void Function(int current, int total, String fileName)? onProgress,
  }) async {
    _logger.info('Import directory: $dirPath', name: 'Import');
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      _logger.warning('Directory not found: $dirPath', name: 'Import');
      return ImportBatchResult(directory: dirPath, results: [], error: 'Директория не найдена');
    }

    final importableFiles = <String>[];
    await for (final entity in listFiles(dir)) {
      final ext = entity.path.split('.').last.toLowerCase();
      if (importableExtensions.contains(ext)) importableFiles.add(entity.path);
    }
    return importFiles(
      importableFiles,
      directory: dirPath,
      isCancelled: isCancelled,
      onProgress: onProgress,
    );
  }

  /// Imports [paths] one after another.
  Future<ImportBatchResult> importFiles(
    List<String> paths, {
    String directory = '',
    bool Function()? isCancelled,
    void Function(int current, int total, String fileName)? onProgress,
  }) async {
    final fileResults = <ImportFileResult>[];

    for (final (i, path) in paths.indexed) {
      if (isCancelled != null && isCancelled()) {
        _logger.info('Batch import cancelled', name: 'Import');
        break;
      }

      onProgress?.call(i + 1, paths.length, path.split('/').last);

      var size = 0;
      ImportResult result;
      try {
        size = await File(path).length();
        result = await importFile(path);
      } on Object catch (e) {
        // One unreadable file must not end the import of the others.
        result = ImportResult.failure(_friendlyImportError(e));
      }
      fileResults.add(
        ImportFileResult(path: path, sizeBytes: size, result: result),
      );

      if (!result.isSuccess && !result.isDuplicate) {
        _logger.warning(
          'Batch import failed for $path (${formatBytes(size)}): ${result.error}',
          name: 'Import',
        );
      }
    }

    final batch = ImportBatchResult(
      directory: directory,
      fileResults: fileResults,
    );
    _logger.info(
      'Batch import complete: ${batch.successCount} imported, '
      '${batch.duplicateCount} duplicates, ${batch.failureCount} errors',
      name: 'Import',
    );
    return batch;
  }

  /// Files of [dir] and its folders; a folder without access is passed over.
  static Stream<File> listFiles(Directory dir) => dir
      .list(recursive: true, followLinks: false)
      .handleError((Object _) {}, test: (e) => e is FileSystemException)
      .where((entity) => entity is File)
      .cast<File>();

  /// Sizes of the files that already became books, by path. A book that lost its own
  /// copy is left out: the scan brings the file back.
  Future<Map<String, int>> knownFileSizes() async {
    final sizes = <String, int>{};
    for (final (:filePath, :sourceUrl, :size) in await _database.bookDao.getFileSizes()) {
      if (sourceUrl != null && sourceUrl.startsWith('/') && sourceUrl != filePath) {
        if (!await File(filePath).exists()) continue;
        sizes[sourceUrl] = size;
      }
      sizes[filePath] = size;
    }
    return sizes;
  }

  /// Sizes of the files that took a hash of the beginning in this run: their
  /// rows may not be written yet.
  final _sizeByHead = <String, int>{};

  static const _headSize = 65536;

  /// The hash of the beginning names a book. Another book can begin with the same
  /// 64 KB, a cover for example: then the size and the end of the file count too.
  Future<String> _contentHash(File file, {String? inspected}) async {
    final head = inspected == null || inspected.isEmpty
        ? await rust_api.calculateHash(path: file.path)
        : inspected;
    final size = await file.length();
    if (size <= _headSize) return head;

    final end = await file.openRead(size - _headSize).expand((bytes) => bytes).toList();
    final full = await rust_api.sha256Hash(bytes: [...utf8.encode('$head:$size:'), ...end]);
    if (await _findByHash(full) != null) return full;
    final known = await _findByHash(head);
    if (known != null) return (known.fileSize ?? size) == size ? head : full;
    return _sizeByHead.putIfAbsent(head, () => size) == size ? head : full;
  }

  Future<SavedBook?> _findByHash(String hash) async {
    final rows = await (_database.select(
      _database.savedBooks,
    )..where((t) => t.contentHash.equals(hash))).get();
    // Rows in the trash count too: their files share the same storage path.
    return rows.where((row) => row.deletedAt == null).firstOrNull ?? rows.firstOrNull;
  }

  Future<void> _deletePartialImportRows(String bookId) async {
    await _database.transaction(() async {
      await (_database.delete(_database.downloads)..where((row) => row.bookId.equals(bookId))).go();
      await (_database.delete(_database.savedBooks)..where((row) => row.id.equals(bookId))).go();
    });
  }

  Future<void> _extractCoverBackground(
    String bookId,
    String filePath,
    String format, {
    Uint8List? coverBytes,
  }) async {
    try {
      _logger.info('Extracting cover for $bookId', name: 'Import');
      final coverPath = await _coverService.extractAndSaveCover(
        bookId: bookId,
        filePath: filePath,
        format: format,
        coverBytes: coverBytes,
      );
      if (coverPath != null) {
        await (_database.update(_database.savedBooks)..where((t) => t.id.equals(bookId))).write(
          SavedBooksCompanion(
            coverPath: Value(coverPath),
            coverStatus: const Value('ready'),
          ),
        );
        _logger.info('Cover extracted for $bookId: $coverPath', name: 'Import');
      } else {
        _logger.info('No cover found for $bookId', name: 'Import');
      }
    } on Object catch (e) {
      _logger.warning('Cover extraction failed for $bookId: $e', name: 'Import', error: e);
    }
  }

  /// An embedded picture is saved as a file. As text in the row it would be read
  /// again with every list of books.
  String? _linkedCover(String? url) => (url?.startsWith('data:') ?? false) ? null : url;

  Uint8List? _coverBytesForBook(NormalizedBook book) {
    final metadataCover = book.metadata?['mobiCoverBytes'];
    if (metadataCover is Uint8List && metadataCover.isNotEmpty) {
      return metadataCover;
    }
    return coverBytesFromDataUri(book.coverUrl);
  }
}

/// Decodes parser-provided image data without allowing a malformed cover URL
/// to fail book import. Rust MOBI parsing exposes cover data through `coverUrl`
/// because arbitrary JSON metadata is opaque across the bridge.
@visibleForTesting
Uint8List? coverBytesFromDataUri(String? coverUrl, {int maxBytes = 50 * 1024 * 1024}) {
  if (coverUrl == null) return null;
  final separator = coverUrl.indexOf(',');
  if (separator <= 0) return null;
  final metadata = coverUrl.substring(0, separator).toLowerCase();
  if (!metadata.startsWith('data:image/') || !metadata.contains(';base64')) {
    return null;
  }
  final encoded = coverUrl.substring(separator + 1);
  final maxEncodedBytes = ((maxBytes + 2) ~/ 3) * 4;
  if (encoded.length > maxEncodedBytes) return null;
  try {
    final decoded = base64Decode(encoded);
    return decoded.length <= maxBytes ? Uint8List.fromList(decoded) : null;
  } on FormatException {
    return null;
  }
}

class _ImportCtx {
  _ImportCtx({
    required this.filePath,
    this.forcedEncoding,
    this.inspection,
    this.restoreTrashed = true,
    this.title,
  });

  final String filePath;
  final bool restoreTrashed;
  final String? forcedEncoding;
  final BookFileInspectionResult? inspection;
  String? sourceUrl;

  late final String ext;
  late BookFormat format;
  late final File file;
  Uint8List? bytes;
  late final int fileSize;
  late final String contentHash;
  late String bookId = contentHash;

  /// The library already had this book, only its file was gone.
  SavedBook? known;
  String? title;
  NormalizedBook? book;
  File? targetFile;
  List<String> authorIds = [];
  Uint8List? coverBytes;
}

@visibleForTesting
BookFormat bookFormatForImportExtension(String ext) {
  final lower = ext.toLowerCase();
  if (lower == 'zip') return BookFormat.fb2;
  return formatForExtension(lower);
}

String _unsupportedReaderMessage(String ext) {
  final upper = ext.toUpperCase();
  return '$upper распознан, но чтение этого формата пока не поддерживается';
}

String _documentDescription(BookFormat format) {
  return switch (format) {
    BookFormat.pdf => 'PDF документ',
    BookFormat.djvu => 'DjVu документ',
    _ => '${format.name.toUpperCase()} документ',
  };
}

class ImportResult {
  final bool isSuccess;
  final bool isDuplicate;
  final String? title;
  final String? error;
  final String? hash;
  final String? bookId;
  final String? existingBookId;

  ImportResult._({
    this.isSuccess = false,
    this.isDuplicate = false,
    this.title,
    this.error,
    this.hash,
    this.bookId,
    this.existingBookId,
  });

  factory ImportResult.success(String title, {String? bookId}) =>
      ImportResult._(isSuccess: true, title: title, bookId: bookId);
  factory ImportResult.duplicate(String title, String hash, {String? existingBookId}) =>
      ImportResult._(isDuplicate: true, title: title, hash: hash, existingBookId: existingBookId);
  factory ImportResult.failure(String error) => ImportResult._(error: error);
}

class ImportBatchResult {
  final String directory;
  final List<ImportFileResult> fileResults;
  final String? error;

  ImportBatchResult({
    required this.directory,
    List<ImportResult>? results,
    List<ImportFileResult>? fileResults,
    this.error,
  }) : fileResults =
           fileResults ??
           [
             for (final result in results ?? const <ImportResult>[])
               ImportFileResult(path: '', sizeBytes: null, result: result),
           ];

  List<ImportResult> get results => fileResults.map((item) => item.result).toList();

  int get successCount => results.where((r) => r.isSuccess).length;
  int get duplicateCount => results.where((r) => r.isDuplicate).length;
  int get failureCount => results.where((r) => !r.isSuccess && !r.isDuplicate).length;

  List<ImportFileResult> get failures => fileResults
      .where(
        (item) => !item.result.isSuccess && !item.result.isDuplicate,
      )
      .toList();
}

class ImportFileResult {
  final String path;
  final int? sizeBytes;
  final ImportResult result;

  const ImportFileResult({
    required this.path,
    required this.sizeBytes,
    required this.result,
  });
}
