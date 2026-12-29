import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/notifications/download_notification_service.dart';
import 'package:glibusta/core/services/background_task_provider.dart';
import 'package:glibusta/core/services/task_queue_service.dart';
import 'package:glibusta/features/downloads/data/background_download_service.dart';
import 'package:glibusta/features/downloads/domain/download_repository.dart';
import 'package:glibusta/features/downloads/presentation/download_queue.dart';
import 'package:glibusta/features/library/data/book_import_service.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:mocktail/mocktail.dart';

class MockDownloadRepository extends Mock implements DownloadRepository {}

class MockBackgroundDownloadService extends Mock implements BackgroundDownloadService {}

class MockDownloadNotificationService extends Mock implements DownloadNotificationService {}

class MockBookImportService extends Mock implements BookImportService {}

class MockTaskQueueService extends Mock implements TaskQueueService {}

void main() {
  late MockDownloadRepository mockRepo;
  late MockBackgroundDownloadService mockBgDownload;
  late MockDownloadNotificationService mockNotificationService;
  late MockBookImportService mockBookImport;
  late MockTaskQueueService mockTaskQueue;

  setUpAll(() {
    registerFallbackValue(DownloadStatus.queued);
    registerFallbackValue(BookFormat.epub);
    registerFallbackValue(
      const DownloadTask(
        id: '',
        bookId: '',
        bookTitle: '',
        format: BookFormat.epub,
        sourceUrl: '',
        targetPath: '',
        status: DownloadStatus.queued,
        downloadedBytes: 0,
        totalBytes: 0,
      ),
    );
  });

  setUp(() {
    mockRepo = MockDownloadRepository();
    mockBgDownload = MockBackgroundDownloadService();
    mockNotificationService = MockDownloadNotificationService();
    mockBookImport = MockBookImportService();
    mockTaskQueue = MockTaskQueueService();
    when(() => mockNotificationService.cancel(any())).thenAnswer((_) async {});
    when(() => mockNotificationService.showCompleted(any())).thenAnswer((_) async {});
    when(() => mockNotificationService.showFailed(any(), any())).thenAnswer((_) async {});
    when(
      () => mockNotificationService.showProgress(
        task: any(named: 'task'),
        speedBytesPerSec: any(named: 'speedBytesPerSec'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockRepo.removeDownload(any())).thenAnswer((_) async {});
    when(() => mockRepo.cancelDownload(any())).thenAnswer((_) async {});
    when(() => mockRepo.updateStatus(any(), any())).thenAnswer((_) async {});
    when(() => mockRepo.getAllDownloads()).thenAnswer((_) async => const []);
  });

  group('pause', () {
    test('ignores non-running task', () async {
      final queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );
      await queue.pause('nonexistent');
      verifyNever(() => mockRepo.updateStatus(any(), any()));
      queue.dispose();
    });
  });

  group('cancel', () {
    test('cancels nonexistent task without error', () async {
      final queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );
      await queue.cancel('nonexistent');
      verifyNever(() => mockRepo.cancelDownload(any()));
      queue.dispose();
    });
  });

  group('remove', () {
    test('removes task from queue and calls repo', () async {
      final queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );
      when(() => mockBgDownload.cancel(any())).thenAnswer((_) async {});
      await queue.remove('nonexistent');
      verify(() => mockRepo.removeDownload('nonexistent')).called(1);
      queue.dispose();
    });
  });

  group('finished downloads', () {
    const saved = DownloadTask(
      id: 'task-1',
      bookId: 'remote',
      bookTitle: 'Book',
      format: BookFormat.epub,
      sourceUrl: 'https://example.com/b1.epub',
      targetPath: '/tmp/glib_missing.epub',
      status: DownloadStatus.canceled,
      downloadedBytes: 0,
      totalBytes: 0,
    );
    late DownloadQueue queue;

    setUp(() {
      queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );
      when(() => mockRepo.getAllDownloads()).thenAnswer((_) async => [saved]);
      when(() => mockRepo.getDownloadById('task-1')).thenAnswer((_) async => saved);
    });

    tearDown(() => queue.dispose());

    test('the download is finished only after the import, and once', () async {
      const task = DownloadTask(
        id: 'task-1',
        bookId: 'remote',
        format: BookFormat.epub,
        sourceUrl: 'https://example.org/b1.epub',
        targetPath: '/tmp/glib_missing.epub',
        status: DownloadStatus.running,
        downloadedBytes: 0,
        totalBytes: 0,
      );
      when(() => mockRepo.getDownloadById('task-1')).thenAnswer((_) async => task);
      when(() => mockRepo.linkToLibrary(any(), any())).thenAnswer((_) async {});
      final import = Completer<ImportResult>();
      when(
        () => mockTaskQueue.run<ImportResult>(
          type: BackgroundTaskType.import,
          message: any(named: 'message'),
          task: any(named: 'task'),
        ),
      ).thenAnswer((_) => import.future);

      final reports = [queue.onDownloadComplete('task-1'), queue.onDownloadComplete('task-1')];
      await pumpEventQueue();
      verifyNever(() => mockRepo.updateStatus(any(), DownloadStatus.completed));

      import.complete(ImportResult.success('Book', bookId: 'saved'));
      await Future.wait(reports);
      verify(() => mockRepo.linkToLibrary('task-1', 'saved')).called(1);
      verify(() => mockRepo.updateStatus('task-1', DownloadStatus.completed)).called(1);
    });

    test('a page of the site instead of the book is a failed download', () async {
      final dir = await Directory.systemTemp.createTemp('glib_html');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/1.pdf');
      await file.writeAsString('\uFEFF\n<!DOCTYPE html><html><body>Не найдено</body></html>');
      when(
        () => mockRepo.getDownloadById('task-1'),
      ).thenAnswer(
        (_) async => saved.copyWith(status: DownloadStatus.running, targetPath: file.path),
      );

      await queue.onDownloadComplete('task-1');

      verifyZeroInteractions(mockTaskQueue);
      verify(() => mockRepo.updateStatus('task-1', DownloadStatus.failed)).called(1);
      expect(file.existsSync(), isFalse);
    });

    test('a download the site cannot continue is not paused', () async {
      when(
        () => mockRepo.getAllDownloads(),
      ).thenAnswer((_) async => [saved.copyWith(status: DownloadStatus.running)]);
      when(() => mockBgDownload.pause('task-1')).thenAnswer((_) async => false);
      await queue.onDownloadsChanged.first;

      expect(await queue.pause('task-1'), isFalse);
      expect((await queue.onDownloadsChanged.first).single.status, DownloadStatus.running);
      verifyNever(() => mockRepo.updateStatus(any(), any()));
    });

    test('a download that lost the connection starts again when it is back', () async {
      const running = DownloadStatus.running;
      when(
        () => mockRepo.getAllDownloads(),
      ).thenAnswer((_) async => [saved.copyWith(status: running)]);
      when(() => mockBgDownload.cancel(any())).thenAnswer((_) async {});
      when(
        () => mockRepo.startDownload(
          bookId: any(named: 'bookId'),
          bookTitle: any(named: 'bookTitle'),
          format: any(named: 'format'),
          sourceUrl: any(named: 'sourceUrl'),
        ),
      ).thenAnswer((_) async => saved.copyWith(id: 'task-2', status: DownloadStatus.queued));
      when(
        () => mockBgDownload.enqueue(
          taskId: any(named: 'taskId'),
          bookId: any(named: 'bookId'),
          bookTitle: any(named: 'bookTitle'),
          format: any(named: 'format'),
          sourceUrl: any(named: 'sourceUrl'),
        ),
      ).thenAnswer((_) async => 'task-2');
      await queue.onDownloadsChanged.first;

      queue.onStatusChanged('task-1', DownloadStatus.failed, connectionLost: true);
      await queue.retryInterrupted();
      await queue.retryInterrupted();

      expect((await queue.onDownloadsChanged.first).single.id, 'task-2');
      verify(() => mockRepo.removeDownload('task-1')).called(1);
    });

    test('a cancelled download is not imported', () async {
      await queue.onDownloadComplete('task-1');

      verifyZeroInteractions(mockTaskQueue);
      verifyNever(() => mockRepo.updateStatus(any(), DownloadStatus.completed));
    });

    test('retry replaces the old entry with a new download', () async {
      when(
        () => mockRepo.getAllDownloads(),
      ).thenAnswer((_) async => [saved, saved.copyWith(id: 'older')]);
      when(() => mockBgDownload.cancel(any())).thenAnswer((_) async {});
      when(
        () => mockRepo.startDownload(
          bookId: 'remote',
          bookTitle: 'Book',
          format: BookFormat.epub,
          sourceUrl: saved.sourceUrl,
        ),
      ).thenAnswer((_) async => saved.copyWith(id: 'task-2', status: DownloadStatus.queued));
      when(
        () => mockBgDownload.enqueue(
          taskId: 'task-2',
          bookId: 'remote',
          bookTitle: 'Book',
          format: BookFormat.epub,
          sourceUrl: saved.sourceUrl,
        ),
      ).thenAnswer((_) async => 'task-2');
      await queue.onDownloadsChanged.first;

      await queue.retry('task-1');

      expect((await queue.onDownloadsChanged.first).map((t) => t.id), ['task-2', 'older']);
      verify(() => mockRepo.removeDownload('task-1')).called(1);
    });
  });

  test('a failed download goes on with the next file of the book', () async {
    final queue = DownloadQueue(
      mockRepo,
      mockBgDownload,
      mockNotificationService,
      mockBookImport,
      mockTaskQueue,
    );
    addTearDown(queue.dispose);
    when(() => mockBgDownload.cancel(any())).thenAnswer((_) async {});
    when(
      () => mockBgDownload.enqueue(
        taskId: any(named: 'taskId'),
        bookId: any(named: 'bookId'),
        bookTitle: any(named: 'bookTitle'),
        format: any(named: 'format'),
        sourceUrl: any(named: 'sourceUrl'),
      ),
    ).thenAnswer((_) async => '');
    when(
      () => mockRepo.startDownload(
        bookId: any(named: 'bookId'),
        bookTitle: any(named: 'bookTitle'),
        format: any(named: 'format'),
        sourceUrl: any(named: 'sourceUrl'),
      ),
    ).thenAnswer((call) async {
      final url = call.namedArguments[#sourceUrl] as String;
      return DownloadTask(
        id: url,
        bookId: 'book',
        bookTitle: 'Book',
        format: call.namedArguments[#format] as BookFormat,
        sourceUrl: url,
        targetPath: null,
        status: DownloadStatus.queued,
        downloadedBytes: 0,
        totalBytes: 0,
      );
    });

    await queue.enqueue(
      bookId: 'book',
      bookTitle: 'Book',
      format: BookFormat.fb2,
      sourceUrl: 'a',
      otherFiles: const [
        (format: BookFormat.rtf, url: 'c'),
        (format: BookFormat.fb2, url: 'a'),
        (format: BookFormat.epub, url: 'b'),
      ],
    );
    queue.onStatusChanged('a', DownloadStatus.failed);
    await pumpEventQueue();

    final [second] = await queue.onDownloadsChanged.first;
    expect((second.sourceUrl, second.format), ('b', BookFormat.epub));
    verifyNever(() => mockNotificationService.showFailed(any(), any()));

    queue.onStatusChanged('b', DownloadStatus.failed);
    await pumpEventQueue();
    queue.onStatusChanged('c', DownloadStatus.failed);
    await pumpEventQueue();

    expect((await queue.onDownloadsChanged.first).single.status, DownloadStatus.failed);
    verify(() => mockNotificationService.showFailed(any(), any())).called(1);

    await queue.retry('c');

    expect((await queue.onDownloadsChanged.first).single.sourceUrl, 'a');
  });

  group('onDownloadsChanged', () {
    test('emits empty list initially', () async {
      final queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );
      final tasks = await queue.onDownloadsChanged.first.timeout(const Duration(seconds: 2));
      expect(tasks, isEmpty);
      queue.dispose();
    });
  });

  group('enqueue', () {
    test('calls repo.startDownload and adds task', () async {
      const task = DownloadTask(
        id: 'task-1',
        bookId: 'b1',
        bookTitle: 'Book 1',
        format: BookFormat.epub,
        sourceUrl: 'https://example.com/b1.epub',
        targetPath: '/tmp/b1.epub',
        status: DownloadStatus.queued,
        downloadedBytes: 0,
        totalBytes: 0,
      );

      when(
        () => mockRepo.startDownload(
          bookId: 'b1',
          bookTitle: 'Book 1',
          format: BookFormat.epub,
          sourceUrl: 'https://example.com/b1.epub',
        ),
      ).thenAnswer((_) async => task);
      when(
        () => mockBgDownload.enqueue(
          taskId: any(named: 'taskId'),
          bookId: any(named: 'bookId'),
          bookTitle: any(named: 'bookTitle'),
          format: any(named: 'format'),
          sourceUrl: any(named: 'sourceUrl'),
        ),
      ).thenAnswer((_) async => 'task-1');

      final queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );
      await queue.enqueue(
        bookId: 'b1',
        bookTitle: 'Book 1',
        format: BookFormat.epub,
        sourceUrl: 'https://example.com/b1.epub',
      );

      verify(
        () => mockRepo.startDownload(
          bookId: 'b1',
          bookTitle: 'Book 1',
          format: BookFormat.epub,
          sourceUrl: 'https://example.com/b1.epub',
        ),
      ).called(1);

      await Future<void>.delayed(const Duration(milliseconds: 200));
      queue.dispose();
    });

    test('marks the task failed when the native downloader rejects it', () async {
      const task = DownloadTask(
        id: 'task-1',
        bookId: 'b1',
        bookTitle: 'Book 1',
        format: BookFormat.epub,
        sourceUrl: 'https://example.com/b1.epub',
        targetPath: '/tmp/b1.epub',
        status: DownloadStatus.queued,
        downloadedBytes: 0,
        totalBytes: 0,
      );
      when(
        () => mockRepo.startDownload(
          bookId: 'b1',
          bookTitle: 'Book 1',
          format: BookFormat.epub,
          sourceUrl: 'https://example.com/b1.epub',
        ),
      ).thenAnswer((_) async => task);
      when(
        () => mockBgDownload.enqueue(
          taskId: any(named: 'taskId'),
          bookId: any(named: 'bookId'),
          bookTitle: any(named: 'bookTitle'),
          format: any(named: 'format'),
          sourceUrl: any(named: 'sourceUrl'),
        ),
      ).thenThrow(StateError('native scheduler unavailable'));

      final queue = DownloadQueue(
        mockRepo,
        mockBgDownload,
        mockNotificationService,
        mockBookImport,
        mockTaskQueue,
      );

      await expectLater(
        queue.enqueue(
          bookId: 'b1',
          bookTitle: 'Book 1',
          format: BookFormat.epub,
          sourceUrl: 'https://example.com/b1.epub',
        ),
        throwsA(isA<StateError>()),
      );

      verify(() => mockRepo.updateStatus('task-1', DownloadStatus.failed)).called(1);
      queue.dispose();
    });
  });
}
