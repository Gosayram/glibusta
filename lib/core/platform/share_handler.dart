import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/library/data/book_import_service.dart';
import '../logging/app_logger.dart';
import '../services/background_task_provider.dart';
import '../services/task_queue_service.dart';
import '../storage/storage_bridge_impl.dart';

typedef SharedBookImporter =
    Future<ImportResult> Function(String filePath, {String? fallbackTitle});
typedef SharedUriCache = Future<String?> Function(String uri);

/// Books sent from other apps. The native side keeps their addresses until they
/// are taken, so a file sent before the app is ready is not lost.
class ShareHandler {
  ShareHandler({
    required TaskQueueService taskQueue,
    SharedUriCache? cacheSharedUri,
    @visibleForTesting bool forceEnable = false,
  }) : _taskQueue = taskQueue,
       _cacheSharedUri = cacheSharedUri ?? StorageBridgeImpl().copyToCache,
       _forceEnable = forceEnable;

  static const channel = MethodChannel('com.gosayram.glibusta/share');

  var _generation = 0;
  final TaskQueueService _taskQueue;
  final SharedUriCache _cacheSharedUri;
  final bool _forceEnable;
  final _logger = AppLogger();

  /// [openBook] is for the one file a person has tapped in another app: they want to
  /// read it, not only to have it in the library.
  void init(
    BuildContext context,
    SharedBookImporter importFile, {
    void Function(String bookId)? openBook,
  }) {
    if (!_forceEnable && !Platform.isAndroid) return;
    final generation = ++_generation;
    channel.setMethodCallHandler((_) => _takeFiles(context, importFile, openBook, generation));
    unawaited(_takeFiles(context, importFile, openBook, generation));
  }

  Future<void> _takeFiles(
    BuildContext context,
    SharedBookImporter importFile,
    void Function(String bookId)? openBook,
    int generation,
  ) async {
    try {
      final files = await channel.invokeListMethod<Map<Object?, Object?>>('take') ?? const [];
      if (files.isEmpty) return;
      _logger.info('Shared ${files.length} files', name: 'Share');
      for (final file in files) {
        if (_generation != generation || !context.mounted) return;
        await _importSharedFile(
          file['uri']! as String,
          file['name'] as String?,
          context,
          importFile,
          files.length == 1 && file['open'] == true ? openBook : null,
          generation,
        );
      }
    } on Object catch (e, st) {
      _logger.warning('Shared files are not read: $e', name: 'Share', error: e, st: st);
    }
  }

  Future<void> _importSharedFile(
    String uri,
    String? name,
    BuildContext context,
    SharedBookImporter importFile,
    void Function(String bookId)? openBook,
    int generation,
  ) async {
    final shownName = name ?? 'файл';
    String? copy;
    try {
      copy = await _cacheSharedUri(uri);
      if (!context.mounted || _generation != generation) return;
      if (copy == null) {
        await SmartDialog.showToast('Не удалось открыть: $shownName');
        return;
      }

      final path = copy;
      final result = await _taskQueue.run<ImportResult>(
        type: BackgroundTaskType.import,
        message: 'Импорт: $shownName',
        task: () => importFile(path, fallbackTitle: name?.replaceFirst(RegExp(r'\.\w+$'), '')),
      );
      if (!context.mounted || _generation != generation) return;
      final bookId = result.bookId ?? result.existingBookId;
      if (openBook != null && bookId != null) {
        openBook(bookId);
        return;
      }
      await SmartDialog.showToast(
        result.isSuccess
            ? 'Импортировано: ${result.title}'
            : result.isDuplicate
            ? 'Дубликат: ${result.title}'
            : 'Ошибка: ${result.error}',
      );
    } on Object catch (e, st) {
      _logger.warning('Shared file import failed: $e', name: 'Share', error: e, st: st);
      if (!context.mounted || _generation != generation) return;
      await SmartDialog.showToast('Не удалось импортировать: $shownName');
    } finally {
      if (copy != null) await _deleteCopy(File(copy));
    }
  }

  Future<void> _deleteCopy(File copy) async {
    try {
      if (await copy.exists()) await copy.delete();
    } on FileSystemException catch (e) {
      _logger.warning('Shared copy is not deleted: $e', name: 'Share', error: e);
    }
  }

  void dispose() {
    _generation++;
    channel.setMethodCallHandler(null);
  }
}
