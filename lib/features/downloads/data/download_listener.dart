import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart' as bd;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connectivity/offline_mode.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/models/download_task.dart';
import '../domain/download_repository.dart';
import '../presentation/download_queue.dart';
import 'background_download_service.dart';
import 'download_repository.dart';

final downloadListenerProvider = Provider<DownloadListener>((ref) {
  final repository = ref.watch(downloadRepositoryProvider);
  final queue = ref.watch(downloadQueueProvider);
  final listener = DownloadListener(repository, queue);
  ref.onDispose(() => listener.dispose());
  ref.listen(networkStateProvider, (_, next) {
    final network = next.value;
    if (network != null &&
        ref.read(autoResumeOnWifiProvider) &&
        canStartDownload(
          network: network,
          allowMobileDownloads: ref.read(allowMobileDownloadsProvider),
        )) {
      unawaited(queue.retryInterrupted());
    }
  });
  return listener;
});

/// Listens to [bd.FileDownloader] updates and maps them to
/// [DownloadRepository] state changes + [DownloadQueue] callbacks.
class DownloadListener {
  DownloadListener(this._repository, this._queue);

  final DownloadRepository _repository;
  final DownloadQueue _queue;
  final _logger = AppLogger();
  StreamSubscription<bd.TaskUpdate>? _subscription;

  void startListening() {
    unawaited(_subscription?.cancel());
    _subscription = bd.FileDownloader().updates.listen(onUpdate);
    _logger.info('DownloadListener started', name: 'DownloadListener');
    unawaited(_start());
  }

  /// Gets the news of the time without the app, starts again what the system has
  /// killed, and only then looks for downloads nobody works on.
  Future<void> _start() async {
    final downloader = bd.FileDownloader();
    try {
      await _queue.loadTasks();
    } on Object catch (e) {
      _logger.warning('Downloads are not loaded: $e', name: 'DownloadListener', error: e);
    }
    try {
      await downloader.start(doRescheduleKilledTasks: false, autoCleanDatabase: true);
      await Future<void>.delayed(const Duration(seconds: 3));
      await downloader.rescheduleKilledTasks();
    } on Object catch (e) {
      _logger.warning('Downloader start failed: $e', name: 'DownloadListener', error: e);
    }
    await recoverStaleDownloads();
  }

  /// Recover downloads stuck in running/queued status from a previous app session.
  @visibleForTesting
  Future<void> recoverStaleDownloads() async {
    try {
      final allTasks = await _repository.getAllDownloads();
      final stale = allTasks
          .where((t) => t.status == DownloadStatus.running || t.status == DownloadStatus.queued)
          .toList();
      if (stale.isEmpty) return;
      // The system may still be downloading them, and new ones start meanwhile.
      final live = {
        for (final task in await bd.FileDownloader().allTasks(allGroups: true))
          BackgroundDownloadService.extractTaskId(task),
      };
      stale.removeWhere((t) => live.contains(t.id));
      if (stale.isEmpty) return;
      _logger.info(
        'Recovering ${stale.length} stale download(s)',
        name: 'DownloadListener',
      );
      for (final task in stale) {
        final path = task.targetPath;
        final fileExists = path != null && await File(path).exists();
        // ponytail: measure actual file size, not estimated downloadedBytes
        // which is progress*total rounded — can falsely report completion.
        final actualSize = fileExists ? await File(path).length() : 0;
        final total = task.totalBytes ?? 0;
        // Not every site tells the size.
        final record = await bd.FileDownloader().database.recordForId(task.id);
        final looksComplete =
            fileExists &&
            (record?.status == bd.TaskStatus.complete || total > 0 && actualSize >= total);
        if (looksComplete) {
          _logger.info(
            'Stale download file complete, completing: ${task.id}',
            name: 'DownloadListener',
          );
          unawaited(_queue.onDownloadComplete(task.id));
        } else {
          // Its import may have ended while the others were looked at.
          final now = await _repository.getDownloadById(task.id);
          if (now == null || now.status != task.status) continue;
          final reason = fileExists ? 'incomplete' : 'missing';
          _logger.warning(
            'Stale download file $reason, marking failed: ${task.id}',
            name: 'DownloadListener',
          );
          await _repository.updateStatus(task.id, DownloadStatus.failed);
          _queue.onStatusChanged(task.id, DownloadStatus.failed);
        }
      }
    } on Object catch (e) {
      _logger.warning('Stale recovery failed: $e', name: 'DownloadListener');
    }
  }

  @visibleForTesting
  Future<void> onUpdate(bd.TaskUpdate update) async {
    switch (update) {
      case bd.TaskStatusUpdate():
        await _onStatusUpdate(update);
      case bd.TaskProgressUpdate():
        await _onProgressUpdate(update);
    }
  }

  /// The downloader keeps finished tasks in plain files, the session must not stay there.
  Future<void> _forget(bd.Task task) async {
    if (!task.headers.containsKey('Cookie')) return;
    try {
      await bd.FileDownloader().database.deleteRecordWithId(task.taskId);
    } on Object catch (e) {
      _logger.warning('Download record is not removed: $e', name: 'DownloadListener', error: e);
    }
  }

  Future<void> _onStatusUpdate(bd.TaskStatusUpdate update) async {
    final taskId = BackgroundDownloadService.extractTaskId(update.task);
    if (taskId == null) return;

    switch (update.status) {
      case bd.TaskStatus.complete:
        _logger.info('Download complete: $taskId', name: 'DownloadListener');
        unawaited(_queue.onDownloadComplete(taskId).whenComplete(() => _forget(update.task)));

      case bd.TaskStatus.canceled:
        _logger.info('Download canceled: $taskId', name: 'DownloadListener');
        unawaited(_repository.updateStatus(taskId, DownloadStatus.canceled));
        _queue.onStatusChanged(taskId, DownloadStatus.canceled);
        unawaited(_forget(update.task));

      // The site has no such file: final too, no other status comes after it.
      case bd.TaskStatus.failed || bd.TaskStatus.notFound:
        _logger.warning(
          'Download failed (${update.status.name}): $taskId',
          name: 'DownloadListener',
        );
        unawaited(_repository.updateStatus(taskId, DownloadStatus.failed));
        _queue.onStatusChanged(
          taskId,
          DownloadStatus.failed,
          connectionLost: update.exception is bd.TaskConnectionException,
        );
        unawaited(_forget(update.task));

      case bd.TaskStatus.paused:
        _logger.info('Download paused: $taskId', name: 'DownloadListener');
        unawaited(_repository.updateStatus(taskId, DownloadStatus.paused));
        _queue.onStatusChanged(taskId, DownloadStatus.paused);

      case bd.TaskStatus.enqueued:
        _logger.info('Download enqueued: $taskId', name: 'DownloadListener');
        unawaited(_repository.updateStatus(taskId, DownloadStatus.queued));
        _queue.onStatusChanged(taskId, DownloadStatus.queued);

      case bd.TaskStatus.running:
        unawaited(_repository.updateStatus(taskId, DownloadStatus.running));
        _queue.onStatusChanged(taskId, DownloadStatus.running);

      case bd.TaskStatus.waitingToRetry:
        _logger.info('Download retrying: $taskId', name: 'DownloadListener');
    }
  }

  Future<void> _onProgressUpdate(bd.TaskProgressUpdate update) async {
    final taskId = BackgroundDownloadService.extractTaskId(update.task);
    // Below zero it is a status, not a part of the file.
    if (taskId == null || update.progress < 0) return;

    final totalBytes = update.expectedFileSize > 0 ? update.expectedFileSize : 0;
    final downloadedBytes = (update.progress * totalBytes).round();

    unawaited(_repository.updateProgress(taskId, downloadedBytes, totalBytes));
    _queue.onProgressChanged(taskId, downloadedBytes, totalBytes);
  }

  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }
}
