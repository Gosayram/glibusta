import 'dart:io';

import 'package:background_downloader/background_downloader.dart' as bd;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/downloads/data/download_listener.dart';
import 'package:glibusta/features/downloads/domain/download_repository.dart';
import 'package:glibusta/features/downloads/presentation/download_queue.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements DownloadRepository {}

class _MockQueue extends Mock implements DownloadQueue {}

class _MockStorage extends Mock implements bd.PersistentStorage {}

void main() {
  group('downloads left by the session before', () {
    late Directory folder;
    late _MockRepository repository;
    late _MockQueue queue;
    final storage = _MockStorage();

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.bbflight.background_downloader'),
        (_) async => null,
      );
      when(storage.initialize).thenAnswer((_) async {});
      when(storage.retrieveAllPausedTasks).thenAnswer((_) async => []);
      when(storage.retrieveAllResumeData).thenAnswer((_) async => []);
      when(storage.retrieveAllTaskRecords).thenAnswer((_) async => []);
      bd.FileDownloader(persistentStorage: storage);
    });

    setUp(() {
      folder = Directory.systemTemp.createTempSync('stale_downloads_');
      repository = _MockRepository();
      queue = _MockQueue();
      when(() => storage.retrieveTaskRecord(any())).thenAnswer((_) async => null);
      when(() => repository.updateStatus(any(), DownloadStatus.failed)).thenAnswer((_) async {});
      when(() => queue.onDownloadComplete(any())).thenAnswer((_) async {});
    });

    tearDown(() => folder.deleteSync(recursive: true));

    DownloadTask task({int? totalBytes, int? size, DownloadStatus status = .running}) {
      final path = '${folder.path}/1.epub';
      if (size != null) File(path).writeAsBytesSync(List.filled(size, 1));
      return DownloadTask(
        id: '1',
        bookId: '1',
        format: BookFormat.epub,
        sourceUrl: 'https://lib.example/1',
        targetPath: path,
        status: status,
        downloadedBytes: 0,
        totalBytes: totalBytes,
      );
    }

    Future<void> recover(DownloadTask task, {DownloadTask? now}) {
      when(repository.getAllDownloads).thenAnswer((_) async => [task]);
      when(() => repository.getDownloadById('1')).thenAnswer((_) async => now ?? task);
      return DownloadListener(repository, queue).recoverStaleDownloads();
    }

    void verifyCompleted() {
      verify(() => queue.onDownloadComplete('1')).called(1);
      verifyNever(() => repository.updateStatus('1', DownloadStatus.failed));
    }

    void verifyFailed() {
      verify(() => repository.updateStatus('1', DownloadStatus.failed)).called(1);
      verifyNever(() => queue.onDownloadComplete('1'));
    }

    test('a whole file is added to the library', () async {
      await recover(task(totalBytes: 10, size: 10));
      verifyCompleted();
    });

    test('a whole file of unknown size is added to the library', () async {
      when(() => storage.retrieveTaskRecord('1')).thenAnswer(
        (_) async => bd.TaskRecord(
          bd.DownloadTask(taskId: '1', url: 'https://lib.example/1'),
          bd.TaskStatus.complete,
          1,
          -1,
        ),
      );
      await recover(task(size: 10));
      verifyCompleted();
    });

    test('a part of a file and a missing file end as failed', () async {
      await recover(task(totalBytes: 10, size: 4));
      verifyFailed();
      File('${folder.path}/1.epub').deleteSync();
      await recover(task(totalBytes: 10, status: .queued));
      verifyFailed();
    });

    test('a download that has ended meanwhile is left alone', () async {
      await recover(
        task(totalBytes: 10),
        now: task(status: .completed),
      );
      verifyNever(() => queue.onDownloadComplete('1'));
      verifyNever(() => repository.updateStatus('1', DownloadStatus.failed));
    });
  });

  test('a file missing on the site ends the download as failed', () async {
    final repository = _MockRepository();
    final queue = _MockQueue();
    when(() => repository.updateStatus('1', DownloadStatus.failed)).thenAnswer((_) async {});

    await DownloadListener(repository, queue).onUpdate(
      bd.TaskStatusUpdate(
        bd.DownloadTask(url: 'https://lib.example/1', metaData: '{"taskId":"1"}'),
        bd.TaskStatus.notFound,
      ),
    );

    verify(() => repository.updateStatus('1', DownloadStatus.failed)).called(1);
    verify(
      () => queue.onStatusChanged(
        '1',
        DownloadStatus.failed,
        connectionLost: any(named: 'connectionLost'),
      ),
    ).called(1);
  });
}
