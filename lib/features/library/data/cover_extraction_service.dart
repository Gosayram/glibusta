import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

import '../../../core/formats/archive_safety.dart';
import '../../../core/platform/app_file_storage.dart';
import '../../reader/data/parsers/format_detector.dart';

final coverExtractionServiceProvider = Provider<CoverExtractionService>((ref) {
  return CoverExtractionService(ref.watch(appFileStorageProvider));
});

class CoverExtractionService {
  final AppFileStorage _storage;

  CoverExtractionService(this._storage);

  /// Extract cover from book file and save normalized to covers dir.
  /// [coverBytes] can be provided by the parser (e.g. MOBI) to skip
  /// redundant extraction from the file.
  Future<String?> extractAndSaveCover({
    required String bookId,
    required String filePath,
    required String format,
    Uint8List? coverBytes,
  }) async {
    try {
      final jpg = await _coverJpg(filePath, formatFromDbString(format), coverBytes);
      if (jpg == null) return null;

      final coversDir = await _storage.coversDir();
      await coversDir.create(recursive: true);
      final file = File('${coversDir.path}/$bookId.jpg');
      await file.writeAsBytes(jpg, flush: true);
      return file.path;
    } on Object catch (_) {
      return null;
    }
  }

  static const int _maxCoverPixels = 40 * 1000 * 1000;
  static const int _minCoverSide = 64;

  /// Unpacking the book and decoding the picture take hundreds of milliseconds,
  /// so they run outside the UI isolate. Static: the closure must not capture
  /// the service.
  static Future<Uint8List?> _coverJpg(String filePath, BookFormat format, Uint8List? coverBytes) =>
      Isolate.run(() {
        final bytes =
            coverBytes ??
            switch (format) {
              BookFormat.epub => _extractEpubCover(File(filePath).readAsBytesSync()),
              BookFormat.fb2 => _extractFb2Cover(File(filePath).readAsBytesSync()),
              BookFormat.cbz ||
              BookFormat.cbr => _extractComicCover(File(filePath).readAsBytesSync()),
              _ => null,
            };
        if (bytes == null || bytes.isEmpty) return null;
        // A small file can declare a picture that does not fit into memory.
        final decoder = img.findDecoderForData(bytes);
        final size = decoder?.startDecode(bytes);
        if (size == null || size.width * size.height > _maxCoverPixels) return null;
        // An icon blown up to a cover is a blur, the drawn cover is better.
        if (size.width < _minCoverSide || size.height < _minCoverSide) return null;
        final decoded = decoder!.decode(bytes);
        if (decoded == null) return null;
        return img.encodeJpg(
          img.copyResize(decoded, width: 320, maintainAspect: true),
          quality: 82,
        );
      });

  /// Extract cover bytes from EPUB file.
  static Uint8List? _extractEpubCover(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      ArchiveSafety.validateZip(archive);

      // Find cover from metadata
      final opfFile = _findOpfFile(archive);
      if (opfFile == null) return null;

      final opfContent = utf8.decode(
        ArchiveSafety.readEntryBytes(
          opfFile,
          maxBytes: ArchiveSafety.maxSingleEntryBytes,
        ),
        allowMalformed: true,
      );
      final doc = XmlDocument.parse(opfContent);

      // Find cover image ID from metadata
      final coverId = _findCoverId(doc);
      if (coverId == null) return null;

      // Find cover href from manifest
      final coverHref = _findManifestHref(doc, coverId);
      if (coverHref == null) return null;

      // Get cover bytes from archive
      final coverFile = _findArchiveFile(archive, coverHref);
      if (coverFile == null) return null;

      return ArchiveSafety.readEntryBytes(
        coverFile,
        maxBytes: ArchiveSafety.maxSingleEntryBytes,
      );
    } on Object catch (_) {
      return null;
    }
  }

  /// Extract cover bytes from FB2 file.
  static Uint8List? _extractFb2Cover(Uint8List bytes) {
    try {
      final text = utf8.decode(bytes, allowMalformed: true);
      final doc = XmlDocument.parse(text);

      // Find coverpage > image href
      final coverHref = doc
          .findAllElements('coverpage')
          .expand((e) => e.findAllElements('image'))
          .map((e) => e.getAttribute('l:href') ?? e.getAttribute('href'))
          .whereType<String>()
          .firstOrNull;

      if (coverHref == null) return null;

      final imageId = coverHref.replaceFirst('#', '');
      final binary = doc
          .findAllElements('binary')
          .firstWhereOrNull(
            (XmlNode e) => e.getAttribute('id') == imageId,
          );

      if (binary == null) return null;

      final base64Data = binary.innerText.replaceAll(RegExp(r'\s+'), '');
      return base64Decode(base64Data);
    } on Object catch (_) {
      return null;
    }
  }

  /// Extract first image from CBZ/CBR (ZIP archive) as cover.
  static Uint8List? _extractComicCover(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      ArchiveSafety.validateZip(archive);
      final imageExts = {'.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'};
      final imageFiles =
          archive.files
              .where((f) => f.isFile && imageExts.any((ext) => f.name.toLowerCase().endsWith(ext)))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      if (imageFiles.isEmpty) return null;
      return ArchiveSafety.readEntryBytes(
        imageFiles.first,
        maxBytes: ArchiveSafety.maxSingleEntryBytes,
      );
    } on Object catch (_) {
      return null;
    }
  }

  static ArchiveFile? _findOpfFile(Archive archive) {
    // Try META-INF/container.xml first
    final containerFile = archive.files.firstWhereOrNull(
      (ArchiveFile f) => f.name == 'META-INF/container.xml',
    );
    if (containerFile != null) {
      try {
        final content = containerFile.content;
        final containerDoc = XmlDocument.parse(
          String.fromCharCodes(content as List<int>),
        );
        final rootFilePath = containerDoc
            .findAllElements('rootfile')
            .firstOrNull
            ?.getAttribute('full-path');
        if (rootFilePath != null) {
          return archive.files.firstWhereOrNull(
            (ArchiveFile f) => f.name == rootFilePath,
          );
        }
      } on Object catch (_) {}
    }
    // Fallback: find any .opf file
    return archive.files.firstWhereOrNull(
      (ArchiveFile f) => f.name.endsWith('.opf'),
    );
  }

  static String? _findCoverId(XmlDocument doc) {
    // Try <meta name="cover" content="cover-image"/>
    return doc
        .findAllElements('meta')
        .where((XmlElement e) => e.getAttribute('name') == 'cover')
        .map((XmlElement e) => e.getAttribute('content'))
        .whereType<String>()
        .firstOrNull;
  }

  static String? _findManifestHref(XmlDocument doc, String id) {
    return doc
        .findAllElements('item')
        .where((XmlElement e) => e.getAttribute('id') == id)
        .map((XmlElement e) => e.getAttribute('href'))
        .whereType<String>()
        .firstOrNull;
  }

  static ArchiveFile? _findArchiveFile(Archive archive, String href) {
    final normalized = href.startsWith('/') ? href.substring(1) : href;
    return archive.files.firstWhereOrNull(
      (ArchiveFile f) => f.name == normalized || f.name.endsWith('/$normalized'),
    );
  }
}
