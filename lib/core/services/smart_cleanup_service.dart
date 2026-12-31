import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../database/app_database.dart';
import '../logging/app_logger.dart';
import '../platform/app_file_storage.dart';
import '../utils/format_utils.dart';

class CleanupResult {
  const CleanupResult({
    required this.tempFilesRemoved,
    required this.cacheFilesRemoved,
    required this.orphanFilesFound,
    required this.heavyBooks,
    required this.bytesFreed,
  });

  final int tempFilesRemoved;
  final int cacheFilesRemoved;
  final int orphanFilesFound;
  final List<HeavyBook> heavyBooks;
  final int bytesFreed;
}

class HeavyBook {
  const HeavyBook({
    required this.id,
    required this.title,
    required this.filePath,
    required this.sizeBytes,
  });

  final String id;
  final String title;
  final String filePath;
  final int sizeBytes;

  String get sizeHuman => formatBytes(sizeBytes);
}

class SmartCleanupService {
  SmartCleanupService(this._db, this._logger);
  final AppDatabase _db;
  final AppLogger _logger;

  Future<(int count, int bytes)> cleanupTempFiles([List<Directory>? folders]) async {
    int count = 0;
    int bytes = 0;
    try {
      await for (final file in temporaryFiles(folders)) {
        final stat = await file.stat();
        if (DateTime.now().difference(stat.modified) > const Duration(hours: 1)) {
          bytes += stat.size;
          await file.delete();
          count++;
        }
      }
    } on Object catch (e) {
      _logger.warning('Temp cleanup failed: $e', name: 'Cleanup');
    }
    _logger.info('Cleaned $count temp files ($bytes bytes)', name: 'Cleanup');
    return (count, bytes);
  }

  Future<int> cleanupCacheFiles(String cacheDir) async {
    int count = 0;
    try {
      final dir = Directory(cacheDir);
      if (!await dir.exists()) return 0;

      bool isOld(FileStat stat) =>
          DateTime.now().difference(stat.modified) > const Duration(days: 7);

      await for (final entity in dir.list()) {
        if (entity is Directory) {
          // A parsed book: its pictures weigh more than the text, and one is of
          // no use without the other. It goes whole or stays whole.
          final files = await entity.list(recursive: true).where((e) => e is File).toList();
          final stats = await Future.wait(files.map((file) => file.stat()));
          if (stats.isEmpty || !stats.every(isOld)) continue;
          await entity.delete(recursive: true);
          count += files.length;
        } else if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if ((ext == '.json' || ext == '.tmp' || ext == '.cache') && isOld(await entity.stat())) {
            await entity.delete();
            count++;
          }
        }
      }
    } on Object catch (e) {
      _logger.warning('Cache cleanup failed: $e', name: 'Cleanup');
    }
    return count;
  }

  Future<List<String>> findOrphanFiles(String booksDir) async {
    final orphans = <String>[];
    try {
      final books = await _db.select(_db.savedBooks).get();
      final downloads = await _db.select(_db.downloads).get();
      // By name: the folder of the app may have another path after a restore.
      final known = {
        for (final book in books) p.basename(book.filePath),
        for (final download in downloads) p.basename(download.targetPath ?? ''),
      };

      final dir = Directory(booksDir);
      if (!await dir.exists()) return [];

      await for (final entity in dir.list(recursive: true)) {
        if (entity is! File || known.contains(p.basename(entity.path))) continue;
        // A book that is being added now has a file before it has a record.
        final age = DateTime.now().difference((await entity.stat()).modified);
        if (age > const Duration(hours: 1)) orphans.add(entity.path);
      }
    } on Object catch (e) {
      _logger.warning('Orphan detection failed: $e', name: 'Cleanup');
    }
    return orphans;
  }

  /// Deletes those of [paths] that are still in no record.
  Future<(int count, int bytes)> deleteOrphanFiles(String booksDir, List<String> paths) async {
    var count = 0;
    var bytes = 0;
    final orphans = await findOrphanFiles(booksDir);
    for (final path in paths.where(orphans.contains)) {
      try {
        final file = File(path);
        final size = await file.length();
        await file.delete();
        bytes += size;
        count++;
      } on Object catch (e) {
        _logger.warning('Orphan file is not deleted: $e', name: 'Cleanup', error: e);
      }
    }
    return (count, bytes);
  }

  Future<List<HeavyBook>> findHeavyBooks({
    int topN = 10,
    int minSizeBytes = 5 * 1024 * 1024,
  }) async {
    final heavy = <HeavyBook>[];
    try {
      final books = await (_db.select(
        _db.savedBooks,
      )..where((b) => b.fileSize.isBiggerOrEqualValue(minSizeBytes))).get();

      for (final book in books) {
        final file = File(book.filePath);
        if (await file.exists()) {
          final stat = await file.stat();
          heavy.add(
            HeavyBook(
              id: book.id,
              title: book.title,
              filePath: book.filePath,
              sizeBytes: stat.size,
            ),
          );
        }
      }

      heavy.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    } on Object catch (e) {
      _logger.warning('Heavy book detection failed: $e', name: 'Cleanup');
    }
    return heavy.take(topN).toList();
  }
}

// --- Riverpod providers ---

final smartCleanupServiceProvider = Provider<SmartCleanupService>(
  (ref) => SmartCleanupService(ref.watch(databaseProvider), AppLogger()),
);
