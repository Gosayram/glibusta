import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/opds_service.dart';
import '../../../shared/models/book.dart';
import '../../../shared/widgets/book_list_item.dart';
import '../../book_details/presentation/widgets/format_selection_sheet.dart';
import '../../downloads/presentation/download_queue.dart';

/// A catalogue entry: a tap downloads a book or opens a section.
class OpdsEntryTile extends ConsumerWidget {
  const OpdsEntryTile({
    super.key,
    required this.entry,
    required this.onOpenSection,
    this.sourceName,
    this.otherEntries = const [],
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  final OpdsEntry entry;
  final void Function(String title, String url) onOpenSection;

  /// Shown where entries of several catalogues are in one list.
  final String? sourceName;

  /// Where to look for the same book when its file does not download.
  final Iterable<OpdsEntry> otherEntries;
  final EdgeInsetsGeometry padding;

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final format = entry.downloads.length == 1
        ? entry.downloads.keys.first
        : await showModalBottomSheet<BookFormat>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            builder: (_) => FormatSelectionSheet(
              bookTitle: entry.title,
              formats: entry.downloads.keys.toList(),
            ),
          );
    if (format == null) return;
    final url = entry.downloads[format]!;
    try {
      await ref
          .read(downloadQueueProvider)
          .enqueue(
            bookId: const Uuid().v5(Namespace.url.value, url),
            bookTitle: entry.title,
            format: format,
            sourceUrl: url,
            otherFiles: [
              for (final MapEntry(:key, :value) in entry.downloads.entries)
                (format: key, url: value),
              ...filesOfSameBook(entry.title, entry.author, otherEntries),
            ],
          );
      final wait = ref.read(downloadWaitReasonProvider);
      unawaited(
        SmartDialog.showToast('Загрузка${wait == null ? '' : ' $wait'}: ${entry.title}'),
      );
    } on Object {
      unawaited(SmartDialog.showToast('Не удалось начать загрузку'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectionUrl = entry.sectionUrl;
    final isBook = entry.downloads.isNotEmpty;
    final placeholder = Icon(sectionUrl == null ? Icons.menu_book_outlined : Icons.folder_outlined);
    final details = [
      ?entry.author,
      if (isBook)
        entry.downloads.keys.map((format) => format.name.toUpperCase()).join(', ')
      else if (sectionUrl == null)
        'нет подходящего файла',
      ?sourceName,
    ].join(' · ');

    return BookRow(
      padding: padding,
      cover: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: entry.coverUrl == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: entry.coverUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 156,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
      title: entry.title,
      details: details,
      trailing: isBook
          ? const Icon(Icons.download)
          : sectionUrl == null
          ? null
          : const Icon(Icons.chevron_right),
      onTap: isBook
          ? () => unawaited(_download(context, ref))
          : sectionUrl == null
          ? null
          : () => onOpenSection(entry.title, sectionUrl),
    );
  }
}
