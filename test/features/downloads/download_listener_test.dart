import 'package:background_downloader/background_downloader.dart' as bd;
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/downloads/data/download_listener.dart';
import 'package:glibusta/features/downloads/domain/download_repository.dart';
import 'package:glibusta/features/downloads/presentation/download_queue.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements DownloadRepository {}

class _MockQueue extends Mock implements DownloadQueue {}

void main() {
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
