import 'dart:async';
import 'dart:convert';

import 'package:background_downloader/background_downloader.dart' as bd;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_repository.dart';
import '../../../core/config/app_settings.dart';
import '../../../core/connectivity/offline_mode.dart';
import '../../../core/http/app_interceptors.dart' show sessionCookie;
import '../../../core/http/user_agent.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/models/book.dart';
import '../domain/download_repository.dart';
import 'download_repository.dart';

String sanitizeBookId(String id) {
  var s = id.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
  while (s.startsWith('.')) {
    s = s.substring(1);
  }
  s = s.trim();
  if (s.isEmpty) s = 'unnamed';
  if (s.length > 200) s = s.substring(0, 200);
  return s;
}

final backgroundDownloadServiceProvider = Provider<BackgroundDownloadService>((ref) {
  final repository = ref.watch(downloadRepositoryProvider);
  ref.listen(
    appSettingsControllerProvider.select((s) => s.maxConcurrentDownloads),
    (_, limit) => unawaited(
      bd.FileDownloader().configure(
        globalConfig: [
          (bd.Config.holdingQueue, (limit, null, null)),
          // A silent site must soon give way to the next source.
          (bd.Config.requestTimeout, const Duration(seconds: 20)),
        ],
      ),
    ),
    fireImmediately: true,
  );
  // From the storage first: the provider starts with «only Wi-Fi» until it has read it.
  unawaited(
    ref
        .read(downloadPolicyPersistenceProvider.future)
        .then((policy) => _requireWifi(!policy.allowMobileDownloads)),
  );
  ref.listen(allowMobileDownloadsProvider, (_, allowed) => unawaited(_requireWifi(!allowed)));
  return BackgroundDownloadService(repository, (url) async {
    try {
      // Waits for the storage: a download may go on before any other request.
      final auth = await ref.read(authStateProvider.future);
      final baseUrl = ref.read(appSettingsControllerProvider).baseUrl;
      return sessionCookie(auth.session, Uri.parse(url), baseUrl);
    } on Object {
      return null; // The last sign-in has failed: download as a guest.
    }
  });
});

Future<void> _requireWifi(bool required) async {
  final wanted = required ? bd.RequireWiFi.forAllTasks : bd.RequireWiFi.forNoTasks;
  try {
    // A change starts running downloads again, so only a real one is sent.
    if (await bd.FileDownloader().getRequireWiFiSetting() == wanted) return;
    await bd.FileDownloader().requireWiFi(wanted);
  } on Object catch (e) {
    AppLogger().warning('Could not set the network rule: $e', name: 'BackgroundDownload', error: e);
  }
}

/// Wraps [bd.FileDownloader] from background_downloader to handle
/// enqueue/pause/resume/cancel with proper model mapping.
class BackgroundDownloadService {
  BackgroundDownloadService(this._repository, this._cookieFor);

  final DownloadRepository _repository;

  /// The session for the address, null when it must not get one.
  final Future<String?> Function(String url) _cookieFor;
  final _logger = AppLogger();
  final _fileDownloader = bd.FileDownloader();

  /// Map from our taskId → background_downloader task.
  final Map<String, bd.DownloadTask> _bdTasks = {};

  /// Enqueue a download via background_downloader.
  ///
  /// Returns the taskId (same as our DownloadTask.id).
  Future<String> enqueue({
    required String taskId,
    required String bookId,
    required String bookTitle,
    required BookFormat format,
    required String sourceUrl,
  }) async {
    final bdTask = await _task(taskId, bookId, bookTitle, format, sourceUrl);
    _bdTasks[taskId] = bdTask;
    if (!await _fileDownloader.enqueue(bdTask)) {
      _bdTasks.remove(taskId);
      throw StateError('The system has refused the download');
    }
    _logger.info('Enqueued download: $taskId (${format.name})', name: 'BackgroundDownload');
    return taskId;
  }

  Future<bd.DownloadTask> _task(
    String taskId,
    String bookId,
    String? bookTitle,
    BookFormat format,
    String sourceUrl,
  ) async => bd.DownloadTask(
    taskId: taskId,
    url: sourceUrl,
    headers: {
      // Some sites answer only to a browser.
      'User-Agent': await DeviceUserAgent.get(),
      // A redirect to another host does not take it along: the downloader drops it.
      'Cookie': ?await _cookieFor(sourceUrl),
    },
    filename: '${sanitizeBookId(bookId)}.${format.name}',
    baseDirectory: bd.BaseDirectory.applicationSupport,
    directory: 'glibusta/downloads',
    updates: bd.Updates.statusAndProgress,
    allowPause: true,
    retries: 1,
    metaData: jsonEncode({
      'taskId': taskId,
      'bookId': bookId,
      'bookTitle': bookTitle,
      'format': format.name,
    }),
  );

  /// The task with this id. After a restart it is built again from the database:
  /// the downloader knows its tasks by id.
  Future<bd.DownloadTask?> _find(String taskId) async {
    final known = _bdTasks[taskId];
    if (known != null) return known;
    final saved = await _repository.getDownloadById(taskId);
    if (saved == null) return null;
    return _bdTasks[taskId] = await _task(
      taskId,
      saved.bookId,
      saved.bookTitle,
      saved.format,
      saved.sourceUrl,
    );
  }

  /// Pause a running download; false when the site does not support it, a pause
  /// would lose the download then.
  Future<bool> pause(String taskId) async {
    final bdTask = await _find(taskId);
    if (bdTask == null) return false;
    final canResume = await _fileDownloader
        .taskCanResume(bdTask)
        .timeout(const Duration(seconds: 5), onTimeout: () => false);
    if (!canResume || !await _fileDownloader.pause(bdTask)) return false;
    _logger.info('Paused download: $taskId', name: 'BackgroundDownload');
    return true;
  }

  /// Resume a paused download.
  Future<void> resume(String taskId) async {
    final bdTask = await _find(taskId);
    if (bdTask == null) return;
    // Nothing saved to continue from: start over.
    if (!await _fileDownloader.resume(bdTask)) await _fileDownloader.enqueue(bdTask);
    _logger.info('Resumed download: $taskId', name: 'BackgroundDownload');
  }

  /// Cancel a download.
  Future<void> cancel(String taskId) async {
    final bdTask = await _find(taskId);
    if (bdTask == null) return;
    await _fileDownloader.cancel(bdTask);
    _bdTasks.remove(taskId);
    _logger.info('Cancelled download: $taskId', name: 'BackgroundDownload');
  }

  /// Remove a task from tracking.
  void removeTask(String taskId) {
    _bdTasks.remove(taskId);
  }

  /// Extract taskId from a background_downloader [bd.Task] metadata.
  static String? extractTaskId(bd.Task bdTask) {
    try {
      final dynamic metaData = bdTask.metaData;
      final String metaStr = metaData is String ? metaData : '{}';
      final meta = jsonDecode(metaStr) as Map<String, dynamic>;
      return meta['taskId'] as String?;
    } on Object {
      return null;
    }
  }
}
