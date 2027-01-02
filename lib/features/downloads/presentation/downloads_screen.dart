import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/adaptive_context.dart';
import '../../../core/utils/format_utils.dart';
import '../../../shared/models/download_task.dart';
import '../../../shared/widgets/error_state_widget.dart';
import '../../../shared/widgets/whole_words_text.dart';
import '../../search/presentation/search_screen.dart' show searchLocation;
import 'download_queue.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloadsAsync = ref.watch(activeDownloadsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Загрузки'),
        actions: [
          downloadsAsync.when(
            data: (List<DownloadTask> downloads) {
              final active = downloads
                  .where((DownloadTask d) => d.status == DownloadStatus.running)
                  .length;
              return active > 0
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: Text('В работе: $active'),
                      ),
                    )
                  : const SizedBox.shrink();
            },
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: downloadsAsync.when(
        data: (List<DownloadTask> downloads) {
          if (downloads.isEmpty) {
            final theme = Theme.of(context);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.download_outlined, size: 56, color: theme.colorScheme.primary),
                    const SizedBox(height: 16),
                    Text('Загрузок пока нет', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      'Здесь появятся книги, которые вы скачаете из каталога',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.tonal(
                      onPressed: () {
                        final shell = StatefulNavigationShell.of(context);
                        shell.goBranch(1, initialLocation: true);
                      },
                      child: const Text('Перейти в каталог'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding:
                const EdgeInsets.symmetric(vertical: 8) +
                EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
            itemCount: downloads.length,
            itemBuilder: (BuildContext context, int index) {
              final task = downloads[index];
              return DownloadTile(task: task);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => ErrorStateWidget(
          message: 'Не удалось загрузить загрузки',
          details: e.toString(),
          onRetry: () => ref.invalidate(activeDownloadsProvider),
        ),
      ),
    );
  }
}

class DownloadTile extends ConsumerWidget {
  final DownloadTask task;

  const DownloadTile({super.key, required this.task});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final queue = ref.read(downloadQueueProvider);
    final title = task.bookTitle ?? '';
    final total = task.totalBytes ?? 0;
    final inProgress =
        task.status == DownloadStatus.running || task.status == DownloadStatus.paused;
    final failed = task.status == DownloadStatus.failed;

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (task.status == DownloadStatus.running)
          IconButton(
            icon: const Icon(Icons.pause),
            tooltip: 'Приостановить',
            onPressed: () async {
              if (!await queue.pause(task.id)) {
                unawaited(SmartDialog.showToast('Этот сайт не поддерживает паузу'));
              }
            },
          ),
        if (task.status == DownloadStatus.paused)
          IconButton(
            icon: const Icon(Icons.play_arrow),
            tooltip: 'Продолжить',
            onPressed: () => queue.resume(task.id),
          ),
        if (failed || task.status == DownloadStatus.canceled)
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Скачать снова',
            onPressed: () => queue.retry(task.id),
          ),
        if (inProgress || task.status == DownloadStatus.queued)
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Отменить',
            onPressed: () => queue.cancel(task.id),
          )
        else
          IconButton(
            icon: const Icon(Icons.playlist_remove),
            tooltip: 'Убрать из списка',
            onPressed: () => queue.remove(task.id),
          ),
      ],
    );

    return ListTile(
      titleAlignment: ListTileTitleAlignment.top,
      onTap: task.status == DownloadStatus.completed && task.bookId.isNotEmpty
          ? () => context.push('/reader/${task.bookId}')
          : null,
      leading: CircleAvatar(
        backgroundColor: failed ? scheme.errorContainer : scheme.secondaryContainer,
        foregroundColor: failed ? scheme.onErrorContainer : scheme.onSecondaryContainer,
        child: Icon(_statusIcon(task.status), size: 20),
      ),
      title: WholeWordsText(
        title.isNotEmpty ? title : Uri.decodeComponent(task.sourceUrl.split('/').last),
        maxLines: 2,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              task.format.name.toUpperCase(),
              if (task.status == DownloadStatus.queued)
                ref.watch(downloadWaitReasonProvider) ?? _statusLabel(task.status)
              else
                _statusLabel(task.status),
              if (inProgress && total > 0)
                '${formatBytes(task.downloadedBytes ?? 0)} из ${formatBytes(total)}',
            ].join(' · '),
            style: TextStyle(color: failed ? scheme.error : null),
          ),
          if (failed && title.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => context.go(searchLocation(title)),
              child: const Text('Другие источники'),
            ),
          if (inProgress)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                value: total > 0 ? (task.downloadedBytes ?? 0) / total : null,
              ),
            ),
          if (context.isCrampedByPrint) actions,
        ],
      ),
      trailing: context.isCrampedByPrint ? null : actions,
    );
  }

  IconData _statusIcon(DownloadStatus status) => switch (status) {
    DownloadStatus.queued => Icons.schedule,
    DownloadStatus.running => Icons.download,
    DownloadStatus.paused => Icons.pause,
    DownloadStatus.completed => Icons.check,
    DownloadStatus.failed => Icons.error_outline,
    DownloadStatus.canceled => Icons.block,
  };

  String _statusLabel(DownloadStatus status) => switch (status) {
    DownloadStatus.queued => 'в очереди',
    DownloadStatus.running => 'скачивается',
    DownloadStatus.paused => 'на паузе',
    DownloadStatus.completed => 'готово',
    DownloadStatus.failed => 'не удалось скачать',
    DownloadStatus.canceled => 'отменено',
  };
}
