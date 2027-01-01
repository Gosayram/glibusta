import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/database/app_database.dart';
import '../../../../shared/models/book.dart';
import '../../../library/presentation/library_screen.dart' show libraryBooksProvider;
import '../book_details_providers.dart';

class ReadingStatusSelector extends ConsumerWidget {
  final String bookId;

  const ReadingStatusSelector({super.key, required this.bookId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedBookAsync = ref.watch(savedBookProvider(bookId));
    final theme = Theme.of(context);
    // The status is kept with the book of the library; without it the buttons do nothing.
    if (savedBookAsync.value == null) return const SizedBox.shrink();

    final currentStatus =
        savedBookAsync.whenOrNull(
          data: (book) {
            if (book == null) return ReadingStatus.none;
            return ReadingStatus.values.firstWhere(
              (e) => e.name == book.readingStatus,
              orElse: () => ReadingStatus.none,
            );
          },
        ) ??
        ReadingStatus.none;

    final statuses = ReadingStatus.values.where((s) => s != ReadingStatus.none).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Статус чтения',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final status in statuses)
                _StatusChip(
                  status: status,
                  isSelected: currentStatus == status,
                  onTap: () => _updateStatus(context, ref, status),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _updateStatus(BuildContext context, WidgetRef ref, ReadingStatus status) {
    final db = ref.read(databaseProvider);
    unawaited(
      db.bookDao
          .updateReadingStatus(bookId, status.name)
          .then(
            (updated) {
              if (updated == 0) {
                unawaited(SmartDialog.showToast('Сначала скачайте книгу'));
                return;
              }
              ref.invalidate(savedBookProvider(bookId));
              ref.invalidate(libraryBooksProvider);
              unawaited(SmartDialog.showToast('Статус: ${status.label}'));
            },
            onError: (_) {
              ref.invalidate(savedBookProvider(bookId));
              unawaited(SmartDialog.showToast('Не удалось изменить статус'));
            },
          ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final ReadingStatus status;
  final bool isSelected;
  final VoidCallback onTap;

  const _StatusChip({
    required this.status,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = isSelected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;

    return Material(
      color: isSelected ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _statusIcon(status),
                size: 18,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  status.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _statusIcon(ReadingStatus status) => switch (status) {
    ReadingStatus.wantToRead => Icons.bookmark_border,
    ReadingStatus.reading => Icons.auto_stories,
    ReadingStatus.finished => Icons.check_circle_outline,
    _ => Icons.remove_circle_outline,
  };
}
