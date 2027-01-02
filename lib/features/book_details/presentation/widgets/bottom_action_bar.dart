import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/formats/format_capability.dart';
import '../../../../core/http/http_client.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/platform/adaptive_context.dart';
import '../../../../core/services/opds_service.dart' show filesOfSameBook;
import '../../../../shared/models/book.dart';
import '../../../../shared/models/download_task.dart';
import '../../../downloads/presentation/download_queue.dart';
import '../../../search/data/composite_source.dart';
import '../../../search/presentation/search_controller.dart';
import '../../../search/presentation/search_screen.dart' show searchLocation;
import '../book_details_providers.dart';
import '../reading_launcher.dart';
import 'format_selection_sheet.dart';

class BottomActionBar extends ConsumerWidget {
  final Book book;
  final BookDetails details;

  const BottomActionBar({super.key, required this.book, required this.details});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final downloadStateAsync = ref.watch(bookDownloadStateProvider(book.id));
    final downloadState =
        downloadStateAsync.whenOrNull(data: (s) => s) ?? BookDownloadState.notDownloaded;
    final isDownloading = downloadState == BookDownloadState.downloading;
    final task = isDownloading
        ? ref
              .watch(activeDownloadsProvider)
              .value
              ?.where((task) => task.bookId == book.id && task.status == DownloadStatus.running)
              .firstOrNull
        : null;
    final total = task?.totalBytes ?? 0;
    final progress = total > 0 ? (task?.downloadedBytes ?? 0) / total : null;
    final saved = ref.watch(savedBookProvider(book.id)).value;
    final isDownloaded =
        downloadState == BookDownloadState.downloaded || (saved != null && saved.deletedAt == null);
    final hasFormats = details.availableFormats.isNotEmpty;
    final bestFormat = book.availableFormats.isNotEmpty
        ? book.availableFormats.first
        : BookFormat.unknown;
    final isDocumentOnly = bestFormat.isDocumentOnly;
    final readLabel = isDocumentOnly ? 'Документ' : 'Читать';

    final buttons = [
      FilledButton.icon(
        onPressed: () => unawaited(
          startReading(
            context,
            ref,
            book,
            isDownloaded: isDownloaded,
            availableFormats: details.availableFormats,
          ),
        ),
        icon: Icon(isDocumentOnly ? Icons.description : Icons.play_arrow),
        label: Text(readLabel),
      ),
      if (!isDownloaded)
        OutlinedButton.icon(
          onPressed: !isDownloading ? () => _startDownload(context, ref, book, details) : null,
          icon: isDownloading
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, value: progress),
                )
              : const Icon(Icons.download),
          label: Text(switch ((isDownloading, progress)) {
            (false, _) => 'Скачать',
            (true, null) => 'Загрузка…',
            (true, final part?) => '${(part * 100).floor()} %',
          }),
        ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        // The site has the page but not the book, for example at the owner's request.
        child: !isDownloaded && !hasFormats
            ? FilledButton.icon(
                onPressed: () => context.go(searchLocation(book.title)),
                icon: const Icon(Icons.search),
                label: const Text('Искать в других источниках'),
              )
            : context.isCrampedByPrint
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: buttons,
              )
            : Row(
                spacing: 12,
                children: [for (final button in buttons) Expanded(child: button)],
              ),
      ),
    );
  }

  Future<void> _startDownload(
    BuildContext context,
    WidgetRef ref,
    Book book,
    BookDetails details,
  ) async {
    final formats = details.availableFormats;
    if (formats.isEmpty) return;

    final selectedFormat = await showModalBottomSheet<BookFormat>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FormatSelectionSheet(
        bookTitle: book.title,
        formats: formats,
      ),
    );

    if (selectedFormat == null || !context.mounted) return;

    final source = ref.read(bookSourceProvider);
    final queue = ref.read(downloadQueueProvider);

    try {
      final url = await source.getDownloadUrl(book.id, selectedFormat);
      await queue.enqueue(
        bookId: book.id,
        bookTitle: book.title,
        format: selectedFormat,
        sourceUrl: url,
        otherFiles: [
          // Empty unless the book was opened from the search.
          ...filesOfSameBook(
            book.title,
            book.authorNames.firstOrNull,
            ref.read(searchControllerProvider).catalogs.expand((results) => results.entries),
          ),
          for (final site in ref.read(httpClientProvider).sites)
            (format: selectedFormat, url: url.replaceFirst(RegExp('^https?://[^/]+'), site)),
        ],
      );
      if (context.mounted) {
        final wait = ref.read(downloadWaitReasonProvider);
        unawaited(
          SmartDialog.showToast(
            'Загрузка ${wait == null ? '' : '$wait: '}${book.title} (${selectedFormat.name})',
          ),
        );
      }
    } on Object catch (e) {
      AppLogger().severe(
        'Download failed while enqueuing book ${book.id}',
        name: 'BookDetails',
        error: e,
      );
      if (context.mounted) {
        unawaited(SmartDialog.showToast('Ошибка загрузки'));
      }
    }
  }
}
