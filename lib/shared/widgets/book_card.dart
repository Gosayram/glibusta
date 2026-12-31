import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/theme/app_radius.dart';
import '../../features/library/presentation/library_screen.dart';
import '../models/book.dart';
import 'adaptive_panel.dart';
import 'book_cover_image.dart';

/// Widest book card in a grid: grows with the font so that titles keep whole words,
/// but a phone still shows two cards in a row.
double bookCardExtent(BuildContext context, double extent) => math.max(
  extent,
  math.min(MediaQuery.textScalerOf(context).scale(extent), MediaQuery.sizeOf(context).width / 2),
);

class BookCard extends StatefulWidget {
  final Book book;

  /// Site the book was found on, where results of several sites are in one list.
  final String? sourceName;

  /// Off where one book can be on the screen twice.
  final bool useHero;
  final bool? isDownloaded;
  final double? progress;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onEditMetadata;
  final VoidCallback? onAddToCollection;

  final bool isPinned;
  final VoidCallback? onTogglePin;
  const BookCard({
    super.key,
    this.useHero = true,
    required this.book,
    this.sourceName,
    this.isDownloaded,
    this.progress,
    this.onTap,
    this.onLongPress,
    this.onEditMetadata,
    this.onAddToCollection,
  });
    this.isPinned = false,
    this.onTogglePin,

  @override
  State<BookCard> createState() => _BookCardState();
}

class _BookCardState extends State<BookCard> {
  bool _hovered = false;
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _activate() {
    final onTap = widget.onTap;
    if (onTap != null) {
      onTap();
    } else {
      unawaited(context.push('/book/${widget.book.id}', extra: widget.book.title));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final author = widget.book.displayAuthor;
    final format = widget.book.availableFormats.isNotEmpty
        ? widget.book.availableFormats.first.name.toUpperCase()
        : null;
    final focused = _focusNode.hasFocus;

    return RepaintBoundary(
      child: Semantics(
        label:
            'Книга: ${widget.book.title.isEmpty ? 'Без названия' : widget.book.title}'
            '${author.isNotEmpty ? ', $author' : ''}'
            '${widget.sourceName == null ? '' : ', ${widget.sourceName}'}',
        button: true,
        child: Focus(
          focusNode: _focusNode,
          onFocusChange: (hasFocus) {
            if (hasFocus) {
              Scrollable.ensureVisible(context, alignment: 0.5);
            }
          },
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) {
              if (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space) {
                _activate();
                return KeyEventResult.handled;
              }
            }
            return KeyEventResult.ignored;
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              onTap: _activate,
              onLongPress: widget.onLongPress ?? () => _showStatusMenu(context),
              onSecondaryTapDown: (details) => _showContextMenu(
                context,
                details.globalPosition,
              ),
              child: AnimatedScale(
                scale: _hovered || focused ? 1.025 : 1,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: focused
                              ? Border.all(color: theme.colorScheme.primary, width: 3)
                              : null,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // ponytail: memCache dims prevent full-res decode (~8MB each)
                            BookCoverImage(
                              book: widget.book,
                              memCacheWidth: 360,
                              useHero: widget.useHero,
                            ),
                            if (widget.book.readingStatus != ReadingStatus.none)
                              Positioned(
                                // The drawn cover has its title at the top.
                                bottom: 8,
                                right: 8,
                                child: _CoverBadge(
                                  icon: _statusIcon(widget.book.readingStatus),
                                  label: widget.book.readingStatus.label,
                                ),
                              ),
                            if (widget.isDownloaded == true)
                              const Positioned(
                                top: 8,
                                right: 8,
                                child: _CoverBadge(icon: Icons.download_done, label: 'Скачана'),
                              ),
                            if (widget.progress != null && widget.progress! > 0)
                              Positioned(
                                bottom: 0,
                                left: 0,
                                right: 0,
                                child: LinearProgressIndicator(value: widget.progress),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Room for three lines, so covers in one row have the same height.
                    // The label of the card already says the same words.
                    ExcludeSemantics(
                      child: SizedBox(
                        height:
                            MediaQuery.textScalerOf(context).scale(1) * (14 * 1.25 * 2 + 12 * 1.34),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.book.title.isNotEmpty ? widget.book.title : 'Без названия',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 14,
                                height: 1.25,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                [
                                  ?widget.sourceName,
                                  if (author.isNotEmpty) author,
                                  ?format,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showStatusMenu(BuildContext context) {
    unawaited(
      showAdaptivePanel<void>(
        context: context,
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  widget.book.title,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Divider(height: 1),
              ...ReadingStatus.values
                  .where((s) => s != ReadingStatus.none)
                  .map(
                    (status) => ListTile(
                      leading: Icon(
                        _statusIcon(status),
                        color: widget.book.readingStatus == status
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      title: Text(status.label),
                      trailing: widget.book.readingStatus == status
                          ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                          : null,
                      onTap: () {
                        Navigator.of(context).pop();
                        _updateReadingStatus(context, status);
                      },
                    ),
                  ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _showContextMenu(BuildContext context, Offset position) {
    final items = <PopupMenuEntry<VoidCallback>>[
      PopupMenuItem<VoidCallback>(
        value: () => context.push('/book/${widget.book.id}', extra: widget.book.title),
        child: const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('О книге'),
          dense: true,
          contentPadding: EdgeInsets.zero,
        ),
      ),
      PopupMenuItem<VoidCallback>(
        value: () => context.push('/reader/${widget.book.id}'),
        child: const ListTile(
          leading: Icon(Icons.play_arrow),
          title: Text('Читать'),
          dense: true,
          contentPadding: EdgeInsets.zero,
        ),
      ),
      PopupMenuItem<VoidCallback>(
        value: () => _showStatusMenu(context),
        child: ListTile(
          leading: Icon(_statusIcon(widget.book.readingStatus)),
          title: const Text('Статус'),
          dense: true,
          contentPadding: EdgeInsets.zero,
        ),
      if (widget.onTogglePin != null)
        PopupMenuItem<VoidCallback>(
          value: widget.onTogglePin,
          child: ListTile(
            leading: Icon(widget.isPinned ? Icons.push_pin : Icons.push_pin_outlined),
            title: Text(widget.isPinned ? 'Открепить' : 'Закрепить'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
      if (widget.onEditMetadata != null)
        PopupMenuItem<VoidCallback>(
          value: widget.onEditMetadata,
          child: const ListTile(
            leading: Icon(Icons.edit),
            title: Text('Редактировать'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      if (widget.onAddToCollection != null)
        PopupMenuItem<VoidCallback>(
          value: widget.onAddToCollection,
          child: const ListTile(
            leading: Icon(Icons.collections_bookmark_outlined),
            title: Text('Добавить в коллекцию'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
    ];

    unawaited(
      showMenu<VoidCallback>(
        context: context,
        position: RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          position.dx,
          position.dy,
        ),
        items: items,
      ).then((callback) {
        callback?.call();
      }),
    );
  }

  void _updateReadingStatus(BuildContext context, ReadingStatus status) {
    final container = ProviderScope.containerOf(context);
    final db = container.read(databaseProvider);
    unawaited(
      db.bookDao
          .updateReadingStatus(widget.book.id, status.name)
          .then(
            (updated) {
              if (updated == 0) {
                unawaited(SmartDialog.showToast('Сначала добавьте книгу в библиотеку'));
              }
              container.invalidate(libraryBooksProvider);
            },
            onError: (_) {
              container.invalidate(libraryBooksProvider);
            },
          ),
    );
  }

  IconData _statusIcon(ReadingStatus status) {
    switch (status) {
      case ReadingStatus.none:
        return Icons.remove_circle_outline;
      case ReadingStatus.wantToRead:
        return Icons.bookmark_border;
      case ReadingStatus.reading:
        return Icons.auto_stories;
      case ReadingStatus.finished:
        return Icons.check_circle_outline;
      case ReadingStatus.dropped:
        return Icons.cancel_outlined;
    }
  }
}

class _CoverBadge extends StatelessWidget {
  const _CoverBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: scheme.secondaryContainer, shape: BoxShape.circle),
      child: Icon(icon, size: 16, color: scheme.onSecondaryContainer, semanticLabel: label),
    );
  }
}
