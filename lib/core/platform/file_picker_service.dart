import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Unified file picker that delegates to the best native picker per platform.
///
/// Primary: `file_picker` (richer API, progress, cleanup, directory support)
/// Fallback: `file_selector` (official Flutter team, security hardening)
class BookFilePicker {
  static const _bookExtensions = [
    'epub',
    'fb2',
    'zip',
    'txt',
    'rtf',
    'pdf',
    'mobi',
    'azw',
    'azw3',
    'prc',
    'djvu',
    'djv',
    'docx',
    'docm',
    'cbz',
    'cbr',
  ];

  /// Android filters by MIME type and has none for FB2, MOBI, DJVU and others,
  /// so these files would be greyed out. The importer checks the format itself.
  static final bool _showAllFiles = Platform.isAndroid;

  /// Android copies every picked file into the cache and never deletes it.
  /// Call at start only: an import may still be reading its copy later.
  static Future<void> deleteOldCopies() async {
    if (Platform.isAndroid) await FilePicker.clearTemporaryFiles();
  }

  /// Pick a single book file.
  /// Returns the file path or null if cancelled.
  Future<String?> pickBookFile() async {
    final file = await FilePicker.pickFile(
      type: _showAllFiles ? FileType.any : FileType.custom,
      allowedExtensions: _showAllFiles ? null : _bookExtensions,
    );
    return file?.path;
  }

  /// Pick multiple book files.
  /// Returns list of file paths (empty if cancelled).
  Future<List<String>> pickBookFiles() async {
    final result = await FilePicker.pickFiles(
      type: _showAllFiles ? FileType.any : FileType.custom,
      allowedExtensions: _showAllFiles ? null : _bookExtensions,
    );
    return result.where((f) => f.path != null).map((f) => f.path!).toList();
  }

  /// Pick a single file with the given extensions.
  /// Returns the file path or null if cancelled.
  Future<String?> pickFile(List<String> allowedExtensions) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    return file?.path;
  }

  /// Asks where to save [text]; false if cancelled.
  Future<bool> saveFile(String fileName, String text) =>
      saveBytes(fileName, utf8.encode(text), 'application/json');

  Future<bool> saveBytes(String fileName, Uint8List bytes, String mimeType) async =>
      await FilePicker.saveFile(fileName: fileName, mimeType: mimeType, bytes: bytes) != null;

  /// Pick a directory for batch import.
  /// Returns the directory path or null if cancelled.
  Future<String?> pickDirectory() async {
    // shortcut: the importer walks real paths; move to pickDirectory() once it can read content:// URIs.
    // ignore: deprecated_member_use
    return FilePicker.getDirectoryPath(
      dialogTitle: 'Выберите папку с книгами',
    );
  }
}
