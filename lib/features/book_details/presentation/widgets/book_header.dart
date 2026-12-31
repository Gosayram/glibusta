import 'dart:async';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/formats/format_capability.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/models/download_task.dart';
import '../../../../shared/widgets/app_animations.dart';
import '../../../../shared/widgets/book_cover_image.dart';

class BookHeader extends StatelessWidget {
  final Book book;
  final BookDetails details;

  const BookHeader({super.key, required this.book, required this.details});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 130,
              height: 190,
              child: BookCoverImage(
                book: book,
                memCacheWidth: 260,
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text(
                book.title,
                // No cut here: this is the only place that shows the whole title.
                style: book.title.length > 50
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.headlineSmall,
              ),
              if (book.displayAuthor.isNotEmpty) ...[
                const SizedBox(height: 8),
                _BookAuthors(book: book),
              ],
              if (book.publishDate != null) ...[
                const SizedBox(height: 8),
                Text(
                  book.publishDate!.year.toString(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (details.availableFormats.isNotEmpty) ...[
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    return Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: details.availableFormats.map((f) {
                        final warning = f.warningLabel();
                        final isSupported = warning == null;
                        return Tooltip(
                          message: warning ?? f.name.toUpperCase(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: isSupported
                                  ? theme.colorScheme.secondaryContainer
                                  : theme.colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              f.name.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isSupported
                                    ? theme.colorScheme.onSecondaryContainer
                                    : theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    ).animate().contentFadeIn();
  }
}

/// The authors, each a way to the page with their other books.
class _BookAuthors extends StatefulWidget {
  const _BookAuthors({required this.book});

  final Book book;

  @override
  State<_BookAuthors> createState() => _BookAuthorsState();
}

class _BookAuthorsState extends State<_BookAuthors> {
  // A magazine has twenty authors: all of them would push the rest off the screen.
  static const _shownAtFirst = 3;

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = widget.book;
    final names = book.authorNames.isEmpty ? [book.displayAuthor] : book.authorNames;
    final hidden = _all || names.length <= _shownAtFirst + 1 ? 0 : names.length - _shownAtFirst;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, name) in names.take(names.length - hidden).indexed)
          if (_siteId(i, names.length) case final id?)
            _link(theme, name, () => unawaited(context.push('/author/$id')))
          else
            Text(
              name,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        if (hidden > 0) _link(theme, 'Ещё $hidden', () => setState(() => _all = true)),
      ],
    );
  }

  /// The number of the author on the site. An author of an imported file has an
  /// id made from the name, there is no page for it.
  String? _siteId(int index, int count) {
    final ids = widget.book.authorIds;
    if (ids.length != count) return null;
    return RegExp(r'^\d{1,9}$').hasMatch(ids[index]) ? ids[index] : null;
  }

  Widget _link(ThemeData theme, String text, VoidCallback onTap) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                text,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
