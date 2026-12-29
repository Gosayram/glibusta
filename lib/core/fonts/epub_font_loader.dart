import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../formats/archive_safety.dart';

class EpubFontLoader {
  static const int _maxFontBytes = 20 * 1024 * 1024;
  static final Set<String> _loadedPaths = {};

  static Future<Map<String, Uint8List>> loadFonts({
    required String epubPath,
    required Map<String, dynamic> fontMap,
  }) async {
    if (fontMap.isEmpty) return const {};

    try {
      final fontBytes = await Isolate.run(() => _readFonts(epubPath, fontMap));
      if (fontBytes.isEmpty) return const {};

      for (final entry in fontBytes.entries) {
        final loader = FontLoader(entry.key);
        loader.addFont(
          Future.syncValue(ByteData.sublistView(entry.value)),
        );
        await loader.load();
      }

      _loadedPaths.add(epubPath);
      return fontBytes;
    } on Object catch (e) {
      debugPrint('CRT-1.14: Font extraction failed: $e');
      return const {};
    }
  }

  static Map<String, Uint8List> _readFonts(String epubPath, Map<String, dynamic> fontMap) {
    final file = File(epubPath);
    if (!file.existsSync()) return const {};
    final archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
    return {
      for (final MapEntry(key: family, value: path) in fontMap.entries)
        if (_findInArchive(archive, _normalizePath('$path')) case final font?)
          family: ArchiveSafety.readEntryBytes(font, maxBytes: _maxFontBytes),
    };
  }

  static bool isLoaded(String epubPath) => _loadedPaths.contains(epubPath);

  static String _normalizePath(String path) {
    var p = path.replaceAll(r'\', '/');
    if (p.startsWith('/')) p = p.substring(1);
    return p;
  }

  static ArchiveFile? _findInArchive(Archive archive, String path) {
    for (final file in archive) {
      if (file.name == path) return file;
    }
    final lower = path.toLowerCase();
    for (final file in archive) {
      if (file.name.toLowerCase() == lower) return file;
    }
    final baseName = path.split('/').last.toLowerCase();
    for (final file in archive) {
      if (file.name.split('/').last.toLowerCase() == baseName) return file;
    }
    return null;
  }
}
