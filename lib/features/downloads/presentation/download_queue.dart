import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glibusta/features/downloads/data/download_listener.dart' show DownloadListener;

import '../../../core/connectivity/offline_mode.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/notifications/download_notification_service.dart';
import '../../../core/services/background_task_provider.dart';
import '../../../core/services/opds_service.dart' show BookFile;
import '../../../core/services/task_queue_service.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/download_task.dart';
import '../../library/data/book_import_service.dart';
import '../data/background_download_service.dart';
import '../data/download_repository.dart';
import '../domain/download_repository.dart';

final downloadQueueProvider = Provider<DownloadQueue>((ref) {
  final repository = ref.watch(downloadRepositoryProvider);
  final bgDownload = ref.watch(backgroundDownloadServiceProvider);
  final notificationService = ref.watch(downloadNotificationServiceProvider);
  final bookImport = ref.watch(bookImportServiceProvider);
  final taskQueue = ref.watch(taskQueueProvider);
  final queue = DownloadQueue(
    repository,
    bgDownload,
    notificationService,
    bookImport,
    taskQueue,
  );
  ref.onDispose(() => queue.dispose());
  return queue;
});

final activeDownloadsProvider = StreamProvider<List<DownloadTask>>((ref) {
  final queue = ref.watch(downloadQueueProvider);
  return queue.onDownloadsChanged;
});

/// Why new downloads do not start now, null when they do.
final downloadWaitReasonProvider = Provider<String?>((ref) {
  final network = ref.watch(networkStateProvider).value;
  return switch (network?.kind) {
    NetworkKind.offline => 'ждёт сеть',
    NetworkKind.mobile when !ref.watch(allowMobileDownloadsProvider) => 'ждёт Wi-Fi',
    _ => null,
  };
});

/// Orchestrates downloads using background_downloader.
///
/// The actual download is delegated to [BackgroundDownloadService].
/// This class manages the in-memory state and emits UI updates.
class DownloadQueue {
  DownloadQueue(
    this._repository,
    this._bgDownload,
    this._notificationService,
    this._bookImport,
    this._taskQueue,
  );

  final DownloadRepository _repository;
  final BackgroundDownloadService _bgDownload;
  final DownloadNotificationService _notificationService;
  final BookImportService _bookImport;
  final TaskQueueService _taskQueue;
  final _logger = AppLogger();

  final _downloadsController = StreamController<List<DownloadTask>>.broadcast();
  final _progressController = StreamController<DownloadTask>.broadcast();

  final Map<String, DownloadTask> _tasks = {};

  /// Other files of the same book, tried in turn when a download fails.
  /// shortcut: kept in memory, so a restart in the middle leaves only «Повторить».
  final Map<String, List<BookFile>> _otherFiles = {};
  static const _maxOtherFiles = 4;

  /// The file chosen first and its replacements: «Повторить» starts from it again,
  /// because without a connection all of them fail.
  final Map<String, List<BookFile>> _allFiles = {};
  final Map<(String, BookFormat), Future<String>> _pendingEnqueues = {};
  final Set<String> _importing = {};

  /// Failed because the connection was lost, started again when it is back.
  /// shortcut: kept in memory, so after a restart only «Скачать снова» is left.
  final Set<String> _interrupted = {};
  List<DownloadTask> _latestTasks = [];
  Future<void>? _tasksHydration;
  bool _disposed = false;

  Stream<List<DownloadTask>> get onDownloadsChanged async* {
    await _hydrateTasks();
    if (_disposed) return;
    yield _latestTasks;
    yield* _downloadsController.stream;
  }

  Stream<DownloadTask> get onProgress => _progressController.stream;

  Future<String> enqueue({
    required String bookId,
    required String bookTitle,
    required BookFormat format,
    required String sourceUrl,
    List<BookFile> otherFiles = const [],
  }) {
    final key = (bookId, format);
    final pending = _pendingEnqueues[key];
    if (pending != null) return pending;

    late final Future<String> enqueue;
    enqueue =
        _enqueue(
          bookId: bookId,
          bookTitle: bookTitle,
          format: format,
          sourceUrl: sourceUrl,
          otherFiles: otherFiles,
        ).whenComplete(() {
          _pendingEnqueues.remove(key)?.ignore();
        });
    _pendingEnqueues[key] = enqueue;
    return enqueue;
  }

  Future<String> _enqueue({
    required String bookId,
    required String bookTitle,
    required BookFormat format,
    required String sourceUrl,
    required List<BookFile> otherFiles,
  }) async {
    await _hydrateTasks();

    // Deduplicate: skip if same bookId+format is already active.
    for (final existing in _tasks.values) {
      if (existing.bookId == bookId && existing.format == format && _isActive(existing.status)) {
        return existing.id;
      }
    }

    final task = await _repository.startDownload(
      bookId: bookId,
      bookTitle: bookTitle,
      format: format,
      sourceUrl: sourceUrl,
    );

    // The wanted format from another source first, then the formats that read best.
    final others = [
      for (final other in {format, ...BookFormat.values})
        ...otherFiles.where((file) => file.format == other && file.url != sourceUrl),
    ].take(_maxOtherFiles).toList();
    _otherFiles[task.id] = others;
    _allFiles[task.id] = [(format: format, url: sourceUrl), ...others];

    // Newest first, as after a restart.
    final older = {..._tasks};
    _tasks
      ..clear()
      ..[task.id] = task
      ..addAll(older);
    _emitUpdate();

    // Enqueue in background_downloader.
    try {
      await _bgDownload.enqueue(
        taskId: task.id,
        bookId: bookId,
        bookTitle: bookTitle,
        format: format,
        sourceUrl: sourceUrl,
      );
    } on Object catch (error, stackTrace) {
      final failedTask = task.copyWith(status: DownloadStatus.failed);
      _tasks[task.id] = failedTask;
      _emitUpdate();
      try {
        await _repository.updateStatus(task.id, DownloadStatus.failed);
      } on Object catch (persistenceError, persistenceStackTrace) {
        _logger.warning(
          'Could not persist failed download ${task.id}: $persistenceError',
          name: 'DownloadQueue',
          error: persistenceError,
          st: persistenceStackTrace,
        );
      }
      _logger.warning(
        'Could not enqueue download ${task.id}: $error',
        name: 'DownloadQueue',
        error: error,
        st: stackTrace,
      );
      rethrow;
    }

    return task.id;
  }

  static bool _isActive(DownloadStatus status) =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.running ||
      status == DownloadStatus.paused;

  Future<void> _hydrateTasks() async {
    final hydration = _tasksHydration;
    if (hydration != null) return hydration;

    final load = _loadPersistedTasks();
    _tasksHydration = load;
    try {
      await load;
    } on Object {
      if (identical(_tasksHydration, load)) {
        _tasksHydration = null;
      }
      rethrow;
    }
  }

  Future<void> _loadPersistedTasks() async {
    final persistedTasks = await _repository.getAllDownloads();
    if (_disposed) return;
    for (final task in persistedTasks) {
      // An import writes a row whose id is the book's and whose file is the
      // library copy: removing it from this list would delete the book.
      if (task.id == task.bookId) continue;
      _tasks.putIfAbsent(task.id, () => task);
    }
    _latestTasks = _tasks.values.toList();
  }

  /// False when the site cannot continue a file from the middle: the download goes on.
  Future<bool> pause(String taskId) async {
    final task = _tasks[taskId];
    if (task == null || task.status != DownloadStatus.running) return true;

    if (!await _bgDownload.pause(taskId)) return false;
    await _repository.updateStatus(taskId, DownloadStatus.paused);
    _tasks[taskId] = task.copyWith(status: DownloadStatus.paused);
    _emitUpdate();
    return true;
  }

  Future<void> resume(String taskId) async {
    final task = _tasks[taskId];
    if (task == null || task.status != DownloadStatus.paused) return;

    await _bgDownload.resume(taskId);
    await _repository.updateStatus(taskId, DownloadStatus.queued);
    _tasks[taskId] = task.copyWith(status: DownloadStatus.queued);
    _emitUpdate();
  }

  Future<void> cancel(String taskId) async {
    final task = _tasks[taskId];
    if (task == null) return;

    _otherFiles.remove(taskId);
    await _bgDownload.cancel(taskId);
    await _tryDeleteFile(task.targetPath);
    await _repository.cancelDownload(taskId);
    _tasks[taskId] = task.copyWith(status: DownloadStatus.canceled);
    _bgDownload.removeTask(taskId);
    _emitUpdate();
  }

  /// Starts a failed or cancelled download again, in place of the old entry.
  Future<void> retry(String taskId) async {
    final task = _tasks[taskId];
    if (task == null || _isActive(task.status) || task.status == DownloadStatus.completed) return;
    final files = _allFiles[taskId] ?? [(format: task.format, url: task.sourceUrl)];
    await remove(taskId);
    await enqueue(
      bookId: task.bookId,
      bookTitle: task.bookTitle ?? '',
      format: files.first.format,
      sourceUrl: files.first.url,
      otherFiles: files.sublist(1),
    );
  }

  Future<void> retryInterrupted() async {
    final ids = _interrupted.toList();
    _interrupted.clear();
    for (final id in ids) {
      await retry(id);
    }
  }

  /// Replaces a failed download with the next file of the same book; false when
  /// there is none.
  bool _tryOtherFile(DownloadTask task) {
    final files = _otherFiles.remove(task.id);
    if (files == null || files.isEmpty) return false;
    final [next, ...rest] = files;
    final all = _allFiles[task.id]!;
    _logger.info('Trying another file of the book: ${next.format.name}', name: 'DownloadQueue');
    unawaited(() async {
      try {
        await remove(task.id);
        final id = await enqueue(
          bookId: task.bookId,
          bookTitle: task.bookTitle ?? '',
          format: next.format,
          sourceUrl: next.url,
          otherFiles: rest,
        );
        _allFiles[id] = all;
      } on Object catch (e) {
        _logger.warning('Could not try another file: $e', name: 'DownloadQueue', error: e);
      }
    }());
    return true;
  }

  Future<void> remove(String taskId) async {
    _otherFiles.remove(taskId);
    _allFiles.remove(taskId);
    final task = _tasks[taskId];
    await _bgDownload.cancel(taskId);
    // A finished download points at the library copy: only the entry goes away.
    if (task != null && task.status != DownloadStatus.completed) {
      await _tryDeleteFile(task.targetPath);
    }
    _tasks.remove(taskId);
    _bgDownload.removeTask(taskId);
    await _repository.removeDownload(taskId);
    _emitUpdate();
  }

  /// Called by [DownloadListener] when a download completes.
  /// Runs the full BookImportService pipeline.
  Future<void> onDownloadComplete(String taskId) async {
    var task = _tasks[taskId];

    // After restart, _tasks is empty. Load from DB.
    if (task == null) {
      final dbTask = await _repository.getDownloadById(taskId);
      if (dbTask == null) {
        _logger.warning(
          'onDownloadComplete: taskId $taskId not found in DB',
          name: 'DownloadQueue',
        );
        return;
      }
      task = dbTask;
      _tasks[taskId] = task;
    }

    if (task.status == DownloadStatus.completed) return;
    // The last bytes can arrive after the user has cancelled.
    if (task.status == DownloadStatus.canceled) {
      await _tryDeleteFile(task.targetPath);
      return;
    }

    // The downloader and the recovery after a restart can both report the same file.
    if (!_importing.add(taskId)) return;
    try {
      await _import(task);
    } finally {
      _importing.remove(taskId);
    }
  }

  /// The download is finished only when the book is in the library: until then a
  /// restart finds the file and imports it again.
  Future<void> _import(DownloadTask task) async {
    final taskId = task.id;
    final targetPath = task.targetPath;
    _bgDownload.removeTask(taskId);

    ImportResult? result;
    try {
      if (targetPath != null && !await _isWebPage(File(targetPath))) {
        result = await _taskQueue.run<ImportResult>(
          type: BackgroundTaskType.import,
          message: 'Импорт: ${task.bookTitle ?? targetPath.split('/').last}',
          task: () => _bookImport.importFile(targetPath, fallbackTitle: task.bookTitle),
        );
        final libraryId = result.bookId ?? result.existingBookId;
        if (libraryId != null) await _repository.linkToLibrary(taskId, libraryId);
      }
    } on Object catch (e) {
      _logger.warning(
        'Import error after download for $taskId: $e',
        name: 'DownloadQueue',
        error: e,
      );
    }
    await _tryDeleteFile(targetPath);

    if (result != null && (result.isSuccess || result.isDuplicate)) {
      _logger.info(
        '${result.isSuccess ? 'Book imported' : 'Downloaded book is duplicate'}: ${result.title}',
        name: 'DownloadQueue',
      );
      _otherFiles.remove(taskId);
      await _repository.updateStatus(taskId, DownloadStatus.completed);
      // Removed from the list meanwhile.
      if (!_tasks.containsKey(taskId)) return;
      _tasks[taskId] = task.copyWith(status: DownloadStatus.completed);
      _emitUpdate();
      unawaited(_notificationService.showCompleted(task));
      return;
    }

    _logger.warning(
      'The downloaded file is not a book: ${result?.error ?? 'no import'}',
      name: 'DownloadQueue',
    );
    await _repository.updateStatus(taskId, DownloadStatus.failed);
    if (_tasks.containsKey(taskId)) onStatusChanged(taskId, DownloadStatus.failed);
  }

  /// Whether a site has sent its page (an error, a sign-in form) instead of a book.
  static Future<bool> _isWebPage(File file) async {
    if (!await file.exists()) return false;
    final head = latin1.decode(
      await file.openRead(0, 1024).expand((chunk) => chunk).toList(),
    );
    return _webPage.hasMatch(head);
  }

  static final _webPage = RegExp(
    r'^[^<\w]*(<\?xml[^>]*>\s*)?(<!--.*?-->\s*)*<(!doctype\s+html|html|head|body)\b',
    caseSensitive: false,
    dotAll: true,
  );

  /// Called by [DownloadListener] when a download status changes.
  void onStatusChanged(String taskId, DownloadStatus status, {bool connectionLost = false}) {
    final task = _tasks[taskId];
    if (task == null) return;

    _tasks[taskId] = task.copyWith(status: status);
    if (status == DownloadStatus.canceled || status == DownloadStatus.failed) {
      _bgDownload.removeTask(taskId);
    }
    if (status == DownloadStatus.failed && _tryOtherFile(task)) return;
    if (connectionLost) _interrupted.add(taskId);
    _emitUpdate();

    // Show notification for terminal states.
    if (status == DownloadStatus.failed) {
      unawaited(_notificationService.showFailed(task, null));
    } else if (status == DownloadStatus.canceled) {
      unawaited(_notificationService.cancel(taskId));
    }
  }

  /// Called by [DownloadListener] when progress updates.
  void onProgressChanged(String taskId, int downloaded, int total) {
    final task = _tasks[taskId];
    if (task == null) return;

    final updated = task.copyWith(
      downloadedBytes: downloaded,
      totalBytes: total,
    );
    _tasks[taskId] = updated;
    _progressController.add(updated);
    _emitUpdate();
  }

  void _emitUpdate() {
    if (_disposed) return;
    _latestTasks = _tasks.values.toList();
    _downloadsController.add(_latestTasks);
  }

  // ponytail: best-effort cleanup — download files are disposable intermediates.
  Future<void> _tryDeleteFile(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } on Object catch (e) {
      _logger.warning('Could not delete $path: $e', name: 'DownloadQueue');
    }
  }

  void dispose() {
    _disposed = true;
    _tasks.clear();
    unawaited(_downloadsController.close());
    unawaited(_progressController.close());
  }
}
