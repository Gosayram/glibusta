import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_radius.dart';
import '../models/book.dart';
import 'book_cover_image.dart';

/// One book as a row: cover, title, author and formats.
class BookListItem extends StatelessWidget {
  const BookListItem({super.key, required this.book, this.onTap, this.onLongPress});

  final Book book;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      if (book.displayAuthor.isNotEmpty) book.displayAuthor,
      if (book.availableFormats.isNotEmpty)
        book.availableFormats.map((f) => f.name.toUpperCase()).join(', '),
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: SizedBox(
                width: 52,
                height: 78,
                child: BookCoverImage(book: book, memCacheWidth: 156),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title.isNotEmpty ? book.title : 'Без названия',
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
          ],
        ),
      ),
    );
  }
}
