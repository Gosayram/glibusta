import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../bookmarks/data/bookmark_repository.dart';
import '../../highlights/presentation/highlight_providers.dart';
import '../../highlights/presentation/highlights_notes_screen.dart';
import '../../notes/data/note_repository.dart';
import '../../quotes/data/quote_repository.dart';
import '../data/parsers/normalized_book.dart';
import '../domain/reader.dart';
import 'toc_hierarchy.dart';

class TableOfContentsSheet extends StatelessWidget {
  final String bookId;
  final NormalizedBookMetadata metadata;
  final int currentChapterIndex;
  final double currentChapterProgress;
  final ValueChanged<ReaderPosition> onJumpToPosition;
  final Map<int, ReaderChapter> loadedChapters;
  final bool isDynamicallyLoading;

  const TableOfContentsSheet({
    super.key,
    required this.bookId,
    required this.metadata,
    required this.currentChapterIndex,
    this.currentChapterProgress = 0.0,
    required this.onJumpToPosition,
    this.loadedChapters = const {},
    this.isDynamicallyLoading = false,
  });

  static void show(
    BuildContext context, {
    required String bookId,
    required NormalizedBookMetadata metadata,
    required int currentChapterIndex,
    double currentChapterProgress = 0.0,
    required ValueChanged<ReaderPosition> onJumpToPosition,
    Map<int, ReaderChapter> loadedChapters = const {},
    bool isDynamicallyLoading = false,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => _TableOfContentsContent(
          bookId: bookId,
          metadata: metadata,
          currentChapterIndex: currentChapterIndex,
          currentChapterProgress: currentChapterProgress,
          onJumpToPosition: onJumpToPosition,
          scrollController: scrollController,
          loadedChapters: loadedChapters,
          isDynamicallyLoading: isDynamicallyLoading,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}

class _TableOfContentsContent extends ConsumerStatefulWidget {
  /// Id in the library; the id in [metadata] comes from the parser and differs.
  final String bookId;
  final NormalizedBookMetadata metadata;
  final int currentChapterIndex;
  final double currentChapterProgress;
  final ValueChanged<ReaderPosition> onJumpToPosition;
  final ScrollController scrollController;
  final Map<int, ReaderChapter> loadedChapters;
  final bool isDynamicallyLoading;

  const _TableOfContentsContent({
    required this.bookId,
    required this.metadata,
    required this.currentChapterIndex,
    this.currentChapterProgress = 0.0,
    required this.onJumpToPosition,
    required this.scrollController,
    this.loadedChapters = const {},
    this.isDynamicallyLoading = false,
  });

  @override
  ConsumerState<_TableOfContentsContent> createState() => _TableOfContentsContentState();
}

class _TableOfContentsContentState extends ConsumerState<_TableOfContentsContent> {
  static const _estimatedEntryExtent = 56.0;
  static const _maxInitialPositionAttempts = 3;

  final Set<int> _collapsedGroups = {};
  final GlobalKey _currentChapterKey = GlobalKey();
  bool _hasPositionedCurrentChapter = false;
  int _initialPositionAttempts = 0;
  String _searchQuery = '';
  late final TextEditingController _searchController;
  late final BookmarkRepository _bookmarks;
  late final NoteRepository _notes;
  late final QuoteRepository _quotes;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    final database = ref.read(databaseProvider);
    _bookmarks = BookmarkRepository(database);
    _notes = NoteRepository(database);
    _quotes = QuoteRepository(database);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _positionCurrentChapter(List<TocEntry> visibleEntries) {
    if (_hasPositionedCurrentChapter) {
      return;
    }

    final currentEntryIndex = currentTocEntry(visibleEntries, widget.currentChapterIndex);
    if (currentEntryIndex < 0) {
      return;
    }

    _hasPositionedCurrentChapter = true;
    _scrollToCurrentChapter(currentEntryIndex);
  }

  void _toggleGroup(int groupId) {
    setState(() {
      if (_collapsedGroups.contains(groupId)) {
        _collapsedGroups.remove(groupId);
      } else {
        _collapsedGroups.add(groupId);
      }
    });
  }

  void _scrollToCurrentChapter(int currentEntryIndex) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.scrollController.hasClients) {
        if (mounted && _initialPositionAttempts < _maxInitialPositionAttempts) {
          _initialPositionAttempts++;
          _scrollToCurrentChapter(currentEntryIndex);
        }
        return;
      }

      final position = widget.scrollController.position;
      if (position.maxScrollExtent == 0 &&
          currentEntryIndex > 0 &&
          _initialPositionAttempts < _maxInitialPositionAttempts) {
        _initialPositionAttempts++;
        _scrollToCurrentChapter(currentEntryIndex);
        return;
      }
      final targetOffset =
          (currentEntryIndex * _estimatedEntryExtent) -
          (position.viewportDimension - _estimatedEntryExtent) / 2;
      widget.scrollController.jumpTo(
        targetOffset.clamp(0.0, position.maxScrollExtent),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final currentChapterContext = _currentChapterKey.currentContext;
        if (currentChapterContext == null) return;
        Scrollable.ensureVisible(currentChapterContext, alignment: 0.5);
      });
    });
  }

  Future<void> _delete(String what, Future<void> Function() delete) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Удалить $what?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) await delete();
  }

  @override
  Widget build(BuildContext context) {
    final entries = buildToc(widget.metadata, loadedChapters: widget.loadedChapters);
    final isSearching = _searchQuery.isNotEmpty;
    List<TocEntry> visibleEntries;
    if (isSearching) {
      final query = _searchQuery.toLowerCase();
      visibleEntries = entries
          .where((e) => e.title.replaceAll('\u00AD', '').toLowerCase().contains(query))
          .toList();
    } else {
      visibleEntries = visibleTocEntries(entries, _collapsedGroups);
    }
    _positionCurrentChapter(visibleEntries);

    // MD-8.1: compute max chapter size for visual bars
    final maxSize = widget.loadedChapters.values.fold<int>(
      0,
      (max, ch) => max > ch.blocks.length ? max : ch.blocks.length,
    );
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(
                  Icons.table_chart_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Содержание',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text(
                  '${widget.metadata.chapterCount} глав',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const TabBar(
            tabs: [
              Tab(text: 'Главы'),
              Tab(text: 'Закладки'),
              Tab(text: 'Заметки'),
              Tab(text: 'Цитаты'),
              Tab(text: 'Выделения'),
            ],
            isScrollable: true,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Поиск по главам...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        tooltip: 'Очистить',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onChanged: (value) => setState(() => _searchQuery = value.trim()),
            ),
          ),
          Expanded(
            // The lists would otherwise repeat the status bar inset.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: TabBarView(
                children: [
                  _buildChaptersTab(entries, visibleEntries, isSearching, maxSize),
                  _buildBookmarksTab(),
                  _buildNotesTab(),
                  _buildQuotesTab(),
                  _buildHighlightsTab(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChaptersTab(
    List<TocEntry> entries,
    List<TocEntry> visibleEntries,
    bool isSearching,
    int maxSize,
  ) {
    if (isSearching && visibleEntries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Глав не найдено',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final firstActive = currentTocEntry(visibleEntries, widget.currentChapterIndex);
    return ListView.builder(
      controller: widget.scrollController,
      itemCount: visibleEntries.length,
      itemBuilder: (context, index) {
        final entry = visibleEntries[index];
        final title = entry.title.isNotEmpty ? entry.title : 'Глава ${entry.index + 1}';
        final isActive = index == firstActive;
        final isGroup = entry.isGroup;
        final isCollapsed = _collapsedGroups.contains(entry.groupId);
        final isLoaded = widget.loadedChapters.containsKey(entry.index);
        final isUnloaded = !isLoaded && widget.isDynamicallyLoading;
        final groupToggleLabel = isCollapsed
            ? 'Развернуть раздел $title'
            : 'Свернуть раздел $title';

        // MD-8.1: chapter size bar
        final ch = widget.loadedChapters[entry.index];
        final blockCount = ch?.blocks.length ?? 0;
        final barFraction = maxSize > 0 ? blockCount / maxSize : 0.0;

        return ListTile(
          // Headings share the chapter's index; only its first entry is the anchor.
          key: index == firstActive
              ? _currentChapterKey
              : ValueKey('toc-entry-${entry.index}-${entry.blockIndex}-$index'),
          contentPadding: EdgeInsets.only(
            left: 16.0 + entry.depth * 16.0,
            right: 16,
          ),
          leading: isGroup
              ? Semantics(
                  key: ValueKey('toc-group-toggle-${entry.index}'),
                  button: true,
                  label: groupToggleLabel,
                  expanded: !isCollapsed,
                  onTap: () => _toggleGroup(entry.groupId),
                  child: ExcludeSemantics(
                    child: IconButton(
                      tooltip: groupToggleLabel,
                      visualDensity: VisualDensity.compact,
                      iconSize: 20,
                      onPressed: () => _toggleGroup(entry.groupId),
                      icon: Icon(
                        isCollapsed ? Icons.chevron_right : Icons.expand_more,
                        color: Theme.of(context).colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                  ),
                )
              : CircleAvatar(
                  radius: 16,
                  backgroundColor: isActive
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: isUnloaded
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          '${entry.index + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isActive
                                ? Theme.of(context).colorScheme.onPrimary
                                : Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: isActive
                  ? FontWeight.bold
                  : isGroup
                  ? FontWeight.w600
                  : FontWeight.normal,
              fontSize: isGroup ? 14 : 13,
              color: isUnloaded
                  ? Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5)
                  : isActive
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
          ),
          subtitle: isGroup
              ? null
              : isActive
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: LinearProgressIndicator(
                    value: widget.currentChapterProgress.clamp(0.0, 1.0),
                    minHeight: 2,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                )
              : entry.index < widget.currentChapterIndex
              ? Text(
                  'прочитано',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                )
              : isUnloaded
              ? Text(
                  'загрузка...',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              : null,
          trailing: isGroup || blockCount == 0
              ? null
              : SizedBox(
                  width: 40,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        height: 4,
                        width: 40 * barFraction.clamp(0.05, 1.0),
                        decoration: BoxDecoration(
                          color: isActive
                              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.6)
                              : Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$blockCount',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
          dense: true,
          onTap: () {
            Navigator.of(context).pop();
            final progress = progressAtChapter(entry.index, widget.metadata.chapterCount);
            widget.onJumpToPosition(
              ReaderPosition(
                bookId: widget.bookId,
                chapterIndex: entry.index,
                paragraphIndex: entry.blockIndex,
                progressPercent: progress,
                updatedAt: DateTime.now(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBookmarksTab() {
    return StreamBuilder<List<Bookmark>>(
      stream: _bookmarks.watchBookmarks(widget.bookId),
      builder: (context, snapshot) {
        final bookmarks = snapshot.data ?? const <Bookmark>[];
        if (bookmarks.isEmpty) return const Center(child: Text('Нет закладок'));
        final titles = widget.metadata.chapterTitles;
        return ListView.builder(
          itemCount: bookmarks.length,
          itemBuilder: (context, index) {
            final bookmark = bookmarks[index];
            final subtitle =
                bookmark.selectedText ??
                (bookmark.chapterIndex >= 0 &&
                        bookmark.chapterIndex < titles.length &&
                        titles[bookmark.chapterIndex].isNotEmpty
                    ? titles[bookmark.chapterIndex]
                    : 'Глава ${bookmark.chapterIndex + 1}');
            return ListTile(
              leading: const Icon(Icons.bookmark, size: 20),
              title: Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              subtitle: Text('Глава ${bookmark.chapterIndex + 1}'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: 'Удалить закладку',
                onPressed: () => _delete('закладку', () => _bookmarks.deleteBookmark(bookmark.id)),
              ),
              onTap: () {
                Navigator.of(context).pop();
                widget.onJumpToPosition(
                  ReaderPosition(
                    bookId: widget.bookId,
                    chapterIndex: bookmark.chapterIndex,
                    paragraphIndex: bookmark.paragraphIndex,
                    localOffset: bookmark.localOffset * 100,
                    updatedAt: DateTime.now(),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildNotesTab() {
    return StreamBuilder<List<Note>>(
      stream: _notes.watchNotes(widget.bookId),
      builder: (context, snapshot) {
        final notes = snapshot.data ?? const <Note>[];
        if (notes.isEmpty) return const Center(child: Text('Нет заметок'));
        return ListView.builder(
          itemCount: notes.length,
          itemBuilder: (context, index) {
            final note = notes[index];
            return ListTile(
              leading: const Icon(Icons.note_outlined, size: 20),
              title: Text(
                note.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('Глава ${note.chapterIndex + 1}'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: 'Удалить заметку',
                onPressed: () => _delete('заметку', () => _notes.deleteNote(note.id)),
              ),
              onTap: () {
                Navigator.of(context).pop();
                widget.onJumpToPosition(
                  ReaderPosition(
                    bookId: widget.bookId,
                    chapterIndex: note.chapterIndex,
                    paragraphIndex: note.paragraphIndex,
                    localOffset: note.localOffset * 100,
                    updatedAt: DateTime.now(),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildHighlightsTab() {
    final highlights =
        ref.watch(bookHighlightsProvider(widget.bookId)).value ?? const <TextHighlight>[];
    if (highlights.isEmpty) return const Center(child: Text('Нет выделений'));
    return ListView.builder(
      itemCount: highlights.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return ListTile(
            leading: const Icon(Icons.ios_share, size: 20),
            title: const Text('Все выделения и экспорт'),
            onTap: () => context.push('/highlights/${Uri.encodeComponent(widget.bookId)}'),
          );
        }
        final highlight = highlights[index - 1];
        return ListTile(
          leading: Icon(Icons.format_color_text, size: 20, color: highlightColor(highlight.color)),
          title: Text(
            highlight.selectedText.replaceAll('\u00AD', ''),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text('Глава ${highlight.chapterIndex + 1}'),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            tooltip: 'Удалить выделение',
            onPressed: () => _delete(
              'выделение',
              () => ref.read(highlightRepositoryProvider).deleteHighlight(highlight.id),
            ),
          ),
          onTap: () {
            Navigator.of(context).pop();
            widget.onJumpToPosition(
              ReaderPosition(
                bookId: widget.bookId,
                chapterIndex: highlight.chapterIndex,
                paragraphIndex: highlight.blockIndex,
                updatedAt: DateTime.now(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildQuotesTab() {
    return StreamBuilder<List<Quote>>(
      stream: _quotes.watchQuotes(widget.bookId),
      builder: (context, snapshot) {
        final quotes = snapshot.data ?? const <Quote>[];
        if (quotes.isEmpty) return const Center(child: Text('Нет цитат'));
        return ListView.builder(
          itemCount: quotes.length,
          itemBuilder: (context, index) {
            final quote = quotes[index];
            final subtitle = [
              quote.beforeContext,
              quote.selectedText,
              quote.afterContext,
            ].whereType<String>().where((value) => value.trim().isNotEmpty).join(' ');
            return ListTile(
              leading: const Icon(Icons.format_quote, size: 20),
              title: Text(
                subtitle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('Глава ${quote.chapterIndex + 1}'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: 'Удалить цитату',
                onPressed: () => _delete('цитату', () => _quotes.deleteQuote(quote.id)),
              ),
              onTap: () {
                Navigator.of(context).pop();
                widget.onJumpToPosition(
                  ReaderPosition(
                    bookId: widget.bookId,
                    chapterIndex: quote.chapterIndex,
                    paragraphIndex: quote.paragraphIndex,
                    updatedAt: DateTime.now(),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
