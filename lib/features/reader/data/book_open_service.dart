import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/full_text_search.dart';
import '../../../core/errors/failures.dart';
import '../../../core/fonts/epub_font_loader.dart';
import '../../../core/formats/book_file_size_policy.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/app_file_storage.dart';
import '../../../src/rust/api/api/api.dart' as rust_api;
import '../../highlights/presentation/highlight_providers.dart';
import '../../library/domain/book_file_repository.dart';
import 'content_transformers.dart';
import 'parsers/format_detector.dart';
import 'parsers/normalized_book.dart';
import 'parsers/parser_lookup.dart';
import 'place_keeper.dart';
import 'reader_cache_service.dart';

enum BookOpenError {
  corruptFile('Файл повреждён. Попробуйте загрузить заново.'),
  unsupportedFormat('Формат не поддерживается.'),
  missingContent('Содержимое книги отсутствует или повреждено.'),
  emptyBook('Книга не содержит текста.');

  const BookOpenError(this.userMessage);
  final String userMessage;
}

BookOpenError _classifyBookOpenError(Object error) {
  final message = error.toString().toLowerCase();
  if (message.contains('zip') ||
      message.contains('archive') ||
      message.contains('corrupt') ||
      message.contains('mimetype') ||
      message.contains('unexpected end') ||
      message.contains('invalid header') ||
      message.contains('bad zip') ||
      message.contains('загру') ||
      error is ArchiveException) {
    return BookOpenError.corruptFile;
  }
  if ((message.contains('opf') ||
          message.contains('container.xml') ||
          message.contains('rootfile') ||
          message.contains('package document') ||
          message.contains('not found')) &&
      message.contains('epub')) {
    return BookOpenError.missingContent;
  }
  if (message.contains('unsupported') || message.contains('не поддерживается')) {
    return BookOpenError.unsupportedFormat;
  }
  return BookOpenError.corruptFile;
}

BookOpenFailure _toBookOpenFailure(Object error) {
  final classified = _classifyBookOpenError(error);
  switch (classified) {
    case BookOpenError.corruptFile:
      return CorruptFileFailure(error.toString());
    case BookOpenError.missingContent:
      return MissingContentFailure(error.toString());
    case BookOpenError.unsupportedFormat:
      return UnsupportedFormatFailure(error.toString());
    case BookOpenError.emptyBook:
      return const CacheCorruptedFailure('Книга не содержит текста');
  }
}

final bookOpenServiceProvider = Provider<BookOpenService>((ref) {
  final storage = ref.watch(appFileStorageProvider);
  final fileRepo = ref.watch(bookFileRepositoryProvider);
  final ftsService = ref.watch(fullTextSearchProvider);
  final logger = ref.watch(appLoggerProvider);
  final highlights = ref.watch(highlightRepositoryProvider);
  return BookOpenService(
    storage,
    fileRepo,
    logger: logger,
    ftsService: ftsService,
    places: PlaceKeeper(ref.watch(databaseProvider)),
    onParsed: (bookId, book) => highlights.reanchorHighlights(
      bookId: bookId,
      chapterBlockTexts: {
        for (final chapter in book.chapters)
          chapter.index: [for (final block in chapter.blocks) block.text],
      },
    ),
  );
});

class BookOpenService {
  final BookFileRepository _fileRepo;
  final AppLogger _logger;
  final Future<void> Function(String bookId, NormalizedBook book)? _onParsed;
  final PlaceKeeper? _places;
  late final ReaderCacheService cache;

  BookOpenService(
    AppFileStorage storage,
    this._fileRepo, {
    required AppLogger logger,
    FullTextSearchService? ftsService,
    Future<void> Function(String bookId, NormalizedBook book)? onParsed,
    PlaceKeeper? places,
  }) : _logger = logger,
       _places = places,
       _onParsed = onParsed {
    cache = ReaderCacheService(
      fingerprintProvider: _computeCacheFingerprint,
      storage: storage,
      logger: logger,
      ftsService: ftsService,
    );
  }

  static const Duration _openingTimeout = Duration(minutes: 2);

  static final _parsers = parserForFormatMap;

  /// The first opening of a book: parsing, pictures and the cache. It cannot be
  /// stopped, so «Повторить» after a timeout and a second opening wait for the one
  /// that is still running: two of them spoil each other's files.
  static final _running = <Object, Future<NormalizedBook>>{};

  @visibleForTesting
  static Future<NormalizedBook> shareOpening(Object key, Future<NormalizedBook> Function() parse) =>
      _running[key] ??= parse().whenComplete(() => _running.remove(key)?.ignore());

  Future<NormalizedBook> openBook(String bookId) async {
    final cid = 'open-$bookId-${DateTime.now().millisecondsSinceEpoch}';
    _logger.info('Opening book', name: 'Reader', cid: cid);
    final filePath = await _fileRepo.getFilePath(bookId);
    if (filePath == null || filePath.isEmpty) {
      throw const BookMissingFailure('Книга не найдена в загрузках');
    }

    final file = File(filePath);
    if (!await file.exists()) {
      throw const BookMissingFailure('Файл книги не найден');
    }

    int fileSize;
    try {
      fileSize = await file.length();
    } on FileSystemException {
      throw const BookMissingFailure('Файл книги не найден');
    }
    if (fileSize == 0) {
      throw const CacheCorruptedFailure('Файл пуст');
    }

    final format = detectBookFormat(filePath);
    if (format == BookFormat.unknown) {
      throw UnsupportedFormatFailure(
        'Формат не поддерживается: ${(await _fileRepo.getFormat(bookId)).name}',
      );
    }
    if (isBookFileTooLarge(format, fileSize)) {
      throw UnsupportedFormatFailure(bookFileTooLargeMessage(format, fileSize));
    }

    if (format == BookFormat.pdf || format == BookFormat.djvu) {
      throw const UnsupportedFormatFailure('Формат не поддерживается');
    }

    return _parseInIsolate(format, filePath, bookId);
  }

  Future<NormalizedBook> _parseInIsolate(
    BookFormat bookFormat,
    String filePath, [
    String? bookId,
  ]) async {
    final parser = _parsers[bookFormat];
    if (parser == null) {
      throw UnsupportedFormatFailure('Формат не поддерживается: ${bookFormat.name}');
    }
    NormalizedBook book;
    var format = bookFormat;
    try {
      book = await parser.parseFile(
        filePath,
        forcedEncoding: bookId == null ? null : await _fileRepo.getChosenEncoding(bookId),
      );
    } on ParserFailure catch (e) {
      if (filePath.toLowerCase().endsWith('.zip')) {
        final cbzParser = _parsers[BookFormat.cbz]!;
        book = await cbzParser.parseFile(filePath);
        format = BookFormat.cbz;
      } else {
        throw _toBookOpenFailure(e);
      }
    }
    final cleaned = book.withCleanedBlocks();
    final pipeline = ContentTransformerPipeline([
      RichSpanColorTransformer(),
    ]);
    final transformed = pipeline.transform(cleaned);

    if (bookId != null &&
        (format == BookFormat.epub ||
            format == BookFormat.docx ||
            format == BookFormat.cbz ||
            format == BookFormat.cbr)) {
      return _materializeArchiveImages(transformed, filePath, bookId, format);
    }
    return transformed;
  }

  Future<NormalizedBook> _materializeArchiveImages(
    NormalizedBook book,
    String filePath,
    String bookId,
    BookFormat format,
  ) async {
    final assetIds = <String>{
      for (final chapter in book.chapters)
        for (final block in chapter.blocks)
          if (block.type == BlockType.image)
            if (block.imageUrl case final String assetId when !assetId.startsWith('data:')) assetId,
    };
    if (assetIds.isEmpty) return book;

    final bookDir = await cache.getBookDir(bookId);
    final imagesDir = Directory('${bookDir.path}/docx_images');
    await imagesDir.create(recursive: true);
    if (format == BookFormat.cbr) {
      // RAR is read only from start to end, so all pages come in one pass.
      return book.withResolvedImageUrls(
        await rust_api.extractCbrPages(path: filePath, directory: imagesDir.path),
      );
    }
    final resolved = <String, String>{};

    for (final assetId in assetIds) {
      File? temporaryFile;
      try {
        final imageFile = File('${imagesDir.path}/${_docxImageFileName(assetId)}');
        final bytes = await rust_api.getAssetBytes(path: filePath, assetId: assetId);
        if (bytes.isEmpty || bytes.lengthInBytes == 0) continue;
        temporaryFile = File('${imageFile.path}.tmp');
        await temporaryFile.writeAsBytes(bytes, flush: true);
        await temporaryFile.rename(imageFile.path);
        resolved[assetId] = imageFile.path;
      } on Object catch (e, st) {
        if (temporaryFile != null) {
          try {
            await temporaryFile.delete();
          } on Object catch (_) {}
        }
        _logger.warning(
          'Unable to materialize archive image $assetId',
          name: 'Reader',
          error: e,
          st: st,
        );
      }
    }

    return book.withResolvedImageUrls(resolved);
  }

  static String _docxImageFileName(String assetId) =>
      Uri.encodeComponent(assetId).replaceAll('%', '_');

  Future<CacheSourceFingerprint?> _computeCacheFingerprint(
    String bookId,
  ) async {
    final filePath = await _fileRepo.getFilePath(bookId);
    if (filePath == null || filePath.isEmpty) {
      return null;
    }

    final file = File(filePath);
    if (!await file.exists()) {
      return null;
    }

    final stat = await file.stat();
    final contentHash = await _fileRepo.getContentHash(bookId);
    final encoding = await _fileRepo.getChosenEncoding(bookId);
    return CacheSourceFingerprint(
      format: [detectBookFormat(filePath).name, ?encoding].join(':'),
      fileSize: stat.size,
      fileMtime: stat.modified.millisecondsSinceEpoch,
      contentHash: contentHash,
    );
  }

  Future<NormalizedBookMetadata?> getCachedMetadata(String bookId) async {
    final metadata = await cache.getMetadata(bookId);
    if (metadata == null || !await cache.isCacheValid(bookId, metadata)) {
      return null;
    }
    return metadata;
  }

  Future<ReaderChapter?> loadChapter(String bookId, int index) => cache.getChapter(bookId, index);

  Future<void> invalidateBookCache(
    String bookId, {
    bool preserveImages = false,
  }) => cache.invalidate(bookId, preserveImages: preserveImages);

  Future<NormalizedBook?> getCachedBook(String bookId) => cache.getCachedBook(bookId);

  Future<NormalizedBook> openBookWithCache(
    String bookId, {
    bool loadChapters = true,
  }) async {
    final cid = 'cache-$bookId-${DateTime.now().millisecondsSinceEpoch}';
    final sw = Stopwatch()..start();
    // Its cache is being written: it is neither valid nor stale yet.
    if (_running[bookId] case final running?) return _wait(running);
    var places = const <KeptPlace>[];
    final cachedMeta = await cache.getMetadata(bookId);
    if (cachedMeta != null) {
      final isComplete = await cache.isCacheValid(bookId, cachedMeta);
      if (!isComplete) {
        _logger.warning(
          'Split cache is stale or incomplete for $bookId; reparsing source',
          name: 'Reader',
        );
        places = await _collectPlaces(bookId);
        await cache.invalidate(bookId, preserveImages: true);
      } else {
        _logger.info(
          'Cache HIT (split) for $bookId in ${sw.elapsedMilliseconds}ms',
          name: 'Reader',
          cid: cid,
        );
        if (!loadChapters) {
          final book = _bookFromMetadata(cachedMeta);
          await _loadEmbeddedFonts(book, bookId);
          return book;
        }
        final chapters = <ReaderChapter>[];
        for (var i = 0; i < cachedMeta.chapterCount; i++) {
          try {
            final chapter = await cache.getChapter(bookId, i);
            if (chapter != null) chapters.add(chapter);
          } on Object {
            // Corrupt chapter cache — skip, will be re-fetched
          }
        }
        if (chapters.length == cachedMeta.chapterCount) {
          final book = NormalizedBook(
            id: cachedMeta.id,
            title: cachedMeta.title,
            authors: cachedMeta.authors,
            description: cachedMeta.description,
            coverUrl: cachedMeta.coverUrl,
            chapters: chapters,
            metadata: cachedMeta.metadata,
          );
          await _loadEmbeddedFonts(book, bookId);
          return book;
        }
        _logger.warning(
          'Split cache lost chapters while loading $bookId; reparsing source',
          name: 'Reader',
        );
        places = await _collectPlaces(bookId);
        await cache.invalidate(bookId, preserveImages: true);
      }
    }

    final cached = await cache.getCachedBook(bookId);
    if (cached != null) {
      _logger.info(
        'Cache HIT (legacy) for $bookId in ${sw.elapsedMilliseconds}ms',
        name: 'Reader',
        cid: cid,
      );
      unawaited(cache.migrateLegacyCache(bookId, cached));
      await _loadEmbeddedFonts(cached, bookId);
      return cached;
    }

    _logger.info(
      'Cache MISS for $bookId, parsing fresh',
      name: 'Reader',
      cid: cid,
    );
    return _wait(shareOpening(bookId, () => _openIntoCache(bookId, places)));
  }

  static Future<NormalizedBook> _wait(Future<NormalizedBook> opening) => opening.timeout(
    _openingTimeout,
    onTimeout: () => throw TimeoutException('Разбор книги занял слишком много времени.'),
  );

  Future<List<KeptPlace>> _collectPlaces(String bookId) async {
    try {
      return await _places?.collect(bookId, (i) => cache.getStaleChapter(bookId, i)) ?? const [];
    } on Object catch (e) {
      _logger.warning('Places of $bookId are not kept: $e', name: 'Reader', error: e);
      return const [];
    }
  }

  Future<NormalizedBook> _openIntoCache(String bookId, List<KeptPlace> places) async {
    final book = await openBook(bookId);
    await cache.putBook(bookId, book);
    try {
      await _places?.restore(places, book);
      await _onParsed?.call(bookId, book);
    } on Object catch (e) {
      _logger.warning(
        'Places and highlights of $bookId are not moved: $e',
        name: 'Reader',
        error: e,
      );
    }
    await _loadEmbeddedFonts(book, bookId);
    return book;
  }

  Future<void> _loadEmbeddedFonts(NormalizedBook book, String bookId) async {
    final fontMap = book.metadata?['fonts'];
    if (fontMap is! Map || fontMap.isEmpty) return;
    final filePath = await _fileRepo.getFilePath(bookId);
    if (filePath == null) return;
    await EpubFontLoader.loadFonts(
      epubPath: filePath,
      fontMap: Map<String, dynamic>.from(fontMap),
    );
  }

  NormalizedBook _bookFromMetadata(NormalizedBookMetadata metadata) {
    return NormalizedBook(
      id: metadata.id,
      title: metadata.title,
      authors: metadata.authors,
      description: metadata.description,
      coverUrl: metadata.coverUrl,
      chapters: metadata.buildChapters(),
      metadata: metadata.metadata,
    );
  }
}
