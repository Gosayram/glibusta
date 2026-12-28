import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_radius.dart';
import '../models/book.dart';
import 'book_cover_image.dart';

/// One book as a row: cover, title, author and formats.
class BookListItem extends StatelessWidget {
  const BookListItem({
    super.key,
    required this.book,
    this.sourceName,
    this.onTap,
    this.onLongPress,
  });

  final Book book;

  /// Site the book was found on, where results of several sites are in one list.
  final String? sourceName;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (book.displayAuthor.isNotEmpty) book.displayAuthor,
      if (book.availableFormats.isNotEmpty)
        book.availableFormats.map((f) => f.name.toUpperCase()).join(', '),
      ?sourceName,
    ].join(' · ');

    return BookRow(
      cover: BookCoverImage(book: book, memCacheWidth: 156),
      title: book.title.isNotEmpty ? book.title : 'Без названия',
      details: details,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// The look of one row with a book, whatever source it is from.
class BookRow extends StatelessWidget {
  const BookRow({
    super.key,
    required this.cover,
    required this.title,
    required this.details,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(vertical: 8),
    this.onTap,
    this.onLongPress,
  });

  final Widget cover;
  final String title;
  final String details;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: SizedBox(
                width: 52,
                height: 78,
                child: cover,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 8),
              IconTheme.merge(
                data: IconThemeData(color: theme.colorScheme.onSurfaceVariant),
                child: trailing,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
