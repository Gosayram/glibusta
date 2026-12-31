import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/platform/app_file_storage.dart';
import '../../reader/data/parsers/format_detector.dart';
import 'book_import_service.dart';

final libraryScannerProvider = Provider<LibraryScanner>((ref) {
  final importService = ref.watch(bookImportServiceProvider);
  final storage = ref.watch(appFileStorageProvider);
  return LibraryScanner(importService, storage);
});

/// Result of a library scan operation.
class ScanResult {
  final int imported;
  final int skipped;
  final int errors;
  final String? error;

  const ScanResult({this.imported = 0, this.skipped = 0, this.errors = 0, this.error});

  bool get hasError => error != null;
  bool get isEmpty => imported == 0 && skipped == 0 && errors == 0;
}

/// Lazy background scanner for the books directory.
class LibraryScanner {
  LibraryScanner(this._importService, this._storage);

  final BookImportService _importService;
  final AppFileStorage _storage;
  final _logger = AppLogger();
  bool _scanning = false;

  /// Broken files with their sizes: the scan at every start does not parse them again.
  static const _failedKey = 'library_scan_failed';

  bool get isScanning => _scanning;

  /// The scan at start must not bring back a book that the reader deleted for good.
  /// A scan by hand still takes these files.
  static Future<void> passOver(Iterable<String> paths) async {
    final marks = <String>[];
    for (final path in paths) {
      final file = File(path);
      if (await file.exists()) marks.add('${await file.length()}:$path');
    }
    if (marks.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_failedKey, {...?prefs.getStringList(_failedKey), ...marks}.toList());
  }

  /// Scan the books directory for new files and import them.
  /// Runs lazily in background — non-blocking.
  Future<void> scanLazy() async {
    if (_scanning) return;
    _scanning = true;
    try {
      await _doScan(retryFailed: false);
    } on Object catch (e) {
      _logger.warning('Library scan failed: $e', name: 'LibraryScanner', error: e);
    } finally {
      _scanning = false;
    }
  }

  /// Scan with result callback — for manual rescan from settings.
  Future<ScanResult> scanWithResult() async {
    if (_scanning) {
      return const ScanResult(error: 'Сканирование уже выполняется');
    }
    _scanning = true;
    try {
      return await _doScan(retryFailed: true);
    } on Object catch (e) {
      _logger.warning('Library scan failed: $e', name: 'LibraryScanner', error: e);
      return ScanResult(error: e.toString());
    } finally {
      _scanning = false;
    }
  }

  Future<ScanResult> _doScan({required bool retryFailed}) async {
    final dirsToScan = <String>[];

    final booksDir = await _storage.booksDir();
    if (await booksDir.exists()) {
      dirsToScan.add(booksDir.path);
    }

    const downloadDir = '/storage/emulated/0/Download/Glibusta';
    if (await Directory(downloadDir).exists()) {
      dirsToScan.add(downloadDir);
    }

    if (dirsToScan.isEmpty) return const ScanResult();

    final importableFiles = <File>[];
    for (final dirPath in dirsToScan) {
      await for (final file in BookImportService.listFiles(Directory(dirPath))) {
        if (importableExtensions.contains(file.path.split('.').last.toLowerCase())) {
          importableFiles.add(file);
        }
      }
    }

    if (importableFiles.isEmpty) {
      return const ScanResult();
    }

    var imported = 0;
    var skipped = 0;
    var errors = 0;

    final known = await _importService.knownFileSizes();
    final prefs = await SharedPreferences.getInstance();
    final failedBefore = {...?prefs.getStringList(_failedKey)};
    final failed = <String>[];
    for (final file in importableFiles) {
      var mark = file.path;
      ImportResult result;
      try {
        final size = await file.length();
        // shortcut: same path and size means the same book; hash again if files get edited in place.
        if (known[file.path] == size) {
          skipped++;
          continue;
        }
        mark = '$size:${file.path}';
        if (!retryFailed && failedBefore.contains(mark)) {
          failed.add(mark);
          skipped++;
          continue;
        }
        result = await _importService.importFile(file.path, restoreTrashed: false);
      } on Object catch (e) {
        result = ImportResult.failure('$e');
      }
      if (result.isSuccess) {
        imported++;
      } else if (result.isDuplicate) {
        skipped++;
      } else {
        errors++;
        failed.add(mark);
      }
    }
    // Books deleted for good while the scan was running.
    final added = {...?prefs.getStringList(_failedKey)}.difference(failedBefore);
    await prefs.setStringList(_failedKey, {...failed, ...added}.toList());

    _logger.info(
      'Scan complete: $imported imported, $skipped skipped, $errors errors',
      name: 'LibraryScanner',
    );
    return ScanResult(imported: imported, skipped: skipped, errors: errors);
  }
}
