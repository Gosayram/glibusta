import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../../core/auth/auth_repository.dart' as auth;
import '../../../shared/models/book.dart';
import '../../../shared/models/download_task.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/error_state_widget.dart';
import '../../auth/presentation/login_screen.dart';
import '../../reader/domain/reader.dart';
import '../../search/presentation/search_screen.dart' show searchLocation;
import '../data/book_comments_service.dart';
import 'book_details_providers.dart';
import 'widgets/book_header.dart';
import 'widgets/bottom_action_bar.dart';
import 'widgets/reading_status_selector.dart';
import 'widgets/reading_summary_card.dart';
import 'widgets/series_info_section.dart';

class BookDetailsScreen extends ConsumerWidget {
  final String bookId;

  /// Known from the list; lets the user look for the book elsewhere when the
  /// site with this page does not answer.
  final String? title;

  const BookDetailsScreen({super.key, required this.bookId, this.title});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailsAsync = ref.watch(bookDetailsProvider(bookId));

    return Scaffold(
      appBar: const AdaptiveAppBar(title: Text('О книге')),
      body: detailsAsync.when(
        data: (BookDetails details) => BookDetailsContent(details: details, bookId: bookId),
        loading: () => const Skeletonizer(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton.replace(
                      child: Bone(width: 120, height: 180),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Bone(width: 120, height: 12),
                          SizedBox(height: 8),
                          Bone(width: 80, height: 12),
                          SizedBox(height: 8),
                          Bone(width: 120, height: 12),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 24),
                Bone(height: 40),
                SizedBox(height: 16),
                Bone(height: 100),
              ],
            ),
          ),
        ),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 64),
              const SizedBox(height: 16),
              const Text('Не удалось загрузить страницу книги', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => ref.invalidate(bookDetailsProvider(bookId)),
                child: const Text('Повторить'),
              ),
              if (title case final title? when title.isNotEmpty)
                TextButton(
                  onPressed: () => context.go(searchLocation(title)),
                  child: const Text('Искать в других источниках'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class BookDetailsContent extends ConsumerStatefulWidget {
  final BookDetails details;
  final String bookId;

  const BookDetailsContent({super.key, required this.details, required this.bookId});

  @override
  ConsumerState<BookDetailsContent> createState() => BookDetailsContentState();
}

class BookDetailsContentState extends ConsumerState<BookDetailsContent>
    with TickerProviderStateMixin {
  TabController? _tabController;
  int _lastTabCount = 0;

  String get _libraryId => ref.watch(libraryBookIdProvider(widget.bookId)).value ?? widget.bookId;

  final _scrollController = ScrollController();

  /// The header of the book may leave no place for the tab: moves the tabs to the top.
  void _showTab() {
    final position = _scrollController.position;
    _scrollController.animateTo(
      math.max(position.pixels, position.maxScrollExtent - _TabBarDelegate.height),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The cover kept with the file is there even when the site is not.
    final book = widget.details.book.copyWith(
      coverPath: ref.watch(savedBookProvider(_libraryId)).value?.coverPath,
    );
    final theme = Theme.of(context);

    final chaptersAsync = ref.watch(chaptersForBookProvider(_libraryId));
    final bookmarksAsync = ref.watch(bookmarksForBookProvider(_libraryId));
    final quotesAsync = ref.watch(quotesForBookProvider(_libraryId));

    final hasChapters =
        chaptersAsync.hasValue &&
        chaptersAsync.value != null &&
        chaptersAsync.value!.chapters.isNotEmpty;
    final hasBookmarks =
        bookmarksAsync.hasValue && bookmarksAsync.value != null && bookmarksAsync.value!.isNotEmpty;
    final hasQuotes =
        quotesAsync.hasValue && quotesAsync.value != null && quotesAsync.value!.isNotEmpty;

    final tabs = <Widget>[];
    final tabViews = <Widget>[];

    tabs.add(const Tab(text: 'Описание'));
    tabViews.add(_DescriptionTab(description: widget.details.description ?? book.description));

    if (hasChapters) {
      tabs.add(const Tab(text: 'Главы'));
      tabViews.add(_ChaptersTab(bookId: _libraryId));
    }

    if (hasBookmarks) {
      tabs.add(const Tab(text: 'Закладки'));
      tabViews.add(_BookmarksTab(bookId: _libraryId));
    }

    if (hasQuotes) {
      tabs.add(const Tab(text: 'Цитаты'));
      tabViews.add(_QuotesTab(bookId: _libraryId));
    }

    // Comments live on the site; a library book has none.
    if (ref.watch(savedBookProvider(widget.bookId)).value == null) {
      tabs.add(const Tab(text: 'Комментарии'));
      tabViews.add(_CommentsTab(bookId: widget.bookId));
    }

    final tabCount = tabs.length;
    if (tabCount != _lastTabCount) {
      final previousIndex = _tabController?.index ?? 0;
      _tabController?.dispose();
      _lastTabCount = tabCount;
      _tabController = TabController(length: tabCount, vsync: this);
      if (previousIndex < tabCount) {
        _tabController!.index = previousIndex;
      }
    }

    final controller = _tabController!;
    if (controller.index >= tabCount) {
      controller.index = 0;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 900;
        if (isWide) {
          return _buildWideLayout(
            context,
            book,
            theme,
            controller,
            tabs,
            tabViews,
          );
        }
        return _buildNarrowLayout(
          context,
          book,
          theme,
          controller,
          tabs,
          tabViews,
        );
      },
    );
  }

  Widget _buildNarrowLayout(
    BuildContext context,
    Book book,
    ThemeData theme,
    TabController controller,
    List<Widget> tabs,
    List<Widget> tabViews,
  ) {
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            controller: _scrollController,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: BookHeader(book: book, details: widget.details),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: ReadingSummaryCard(bookId: _libraryId),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: SeriesInfoSection(bookId: _libraryId),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: ReadingStatusSelector(bookId: _libraryId),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabBarDelegate(
                  tabController: controller,
                  theme: theme,
                  tabs: tabs,
                  onTap: (_) => _showTab(),
                ),
              ),
              SliverFillRemaining(
                child: TabBarView(
                  controller: controller,
                  children: tabViews,
                ),
              ),
            ],
          ),
        ),
        BottomActionBar(book: book, details: widget.details),
      ],
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    Book book,
    ThemeData theme,
    TabController controller,
    List<Widget> tabs,
    List<Widget> tabViews,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(24),
                sliver: SliverToBoxAdapter(
                  child: BookHeader(book: book, details: widget.details),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverToBoxAdapter(
                  child: ReadingSummaryCard(bookId: _libraryId),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverToBoxAdapter(
                  child: SeriesInfoSection(bookId: _libraryId),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                sliver: SliverToBoxAdapter(
                  child: ReadingStatusSelector(bookId: _libraryId),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(24),
                sliver: SliverToBoxAdapter(
                  child: BottomActionBar(book: book, details: widget.details),
                ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 3,
          child: Column(
            children: [
              Material(
                child: TabBar(
                  controller: controller,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: tabs,
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: controller,
                  children: tabViews,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  static const double height = 48;

  final TabController tabController;
  final ThemeData theme;
  final List<Widget> tabs;

  final ValueChanged<int> onTap;

  _TabBarDelegate({
    required this.tabController,
    required this.theme,
    required this.tabs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: TabBar(
        controller: tabController,
        tabs: tabs,
        // Equal parts of a narrow screen cut the long words.
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        onTap: onTap,
        labelStyle: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: theme.textTheme.labelMedium,
      ),
    );
  }

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) =>
      tabController != oldDelegate.tabController ||
      theme != oldDelegate.theme ||
      tabs.length != oldDelegate.tabs.length;
}

class _DescriptionTab extends StatelessWidget {
  final String? description;

  const _DescriptionTab({this.description});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (description == null || description!.isEmpty) {
      return Center(
        child: Text('Нет описания', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Text(description!, style: theme.textTheme.bodyMedium),
    );
  }
}

void _openAt(BuildContext context, String bookId, int chapter, [int paragraph = 0]) => unawaited(
  context.push(
    '/reader/$bookId',
    extra: ReaderPosition(
      bookId: bookId,
      chapterIndex: chapter,
      paragraphIndex: paragraph,
      updatedAt: DateTime.now(),
    ),
  ),
);

class _ChaptersTab extends ConsumerWidget {
  final String bookId;

  const _ChaptersTab({required this.bookId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final chaptersAsync = ref.watch(chaptersForBookProvider(bookId));

    return chaptersAsync.when(
      data: (book) {
        if (book == null) {
          return Center(
            child: Text(
              'Откройте книгу, чтобы увидеть главы',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          );
        }
        final chapters = book.chapters;
        return ListView.builder(
          itemCount: chapters.length,
          itemBuilder: (context, index) {
            return ListTile(
              key: ValueKey(chapters[index].index),
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: Text('${index + 1}', style: theme.textTheme.labelSmall),
              ),
              title: Text(chapters[index].title, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => _openAt(context, bookId, chapters[index].index),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: Text(
          'Откройте книгу, чтобы увидеть главы',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _BookmarksTab extends ConsumerWidget {
  final String bookId;

  const _BookmarksTab({required this.bookId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bookmarksAsync = ref.watch(bookmarksForBookProvider(bookId));

    return bookmarksAsync.when(
      data: (bookmarks) {
        if (bookmarks.isEmpty) {
          return Center(
            child: Text(
              'Нет закладок',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          );
        }
        return ListView.builder(
          itemCount: bookmarks.length,
          itemBuilder: (context, index) {
            final bookmark = bookmarks[index];
            return ListTile(
              key: ValueKey(bookmark.id),
              leading: const Icon(Icons.bookmark, size: 20),
              title: Text(
                bookmark.selectedText ?? 'Глава ${bookmark.chapterIndex + 1}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: bookmark.note != null ? Text(bookmark.note!) : null,
              onTap: () => _openAt(context, bookId, bookmark.chapterIndex, bookmark.paragraphIndex),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: Text(
          'Нет закладок',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _QuotesTab extends ConsumerWidget {
  final String bookId;

  const _QuotesTab({required this.bookId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final quotesAsync = ref.watch(quotesForBookProvider(bookId));

    return quotesAsync.when(
      data: (quotes) {
        if (quotes.isEmpty) {
          return Center(
            child: Text('Нет цитат', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
          );
        }
        return ListView.builder(
          itemCount: quotes.length,
          itemBuilder: (context, index) {
            final quote = quotes[index];
            return Padding(
              key: ValueKey(quote.id),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.format_quote, size: 16, color: theme.colorScheme.primary),
                          const SizedBox(width: 4),
                          Text(
                            'Глава ${quote.chapterIndex + 1}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        quote.selectedText,
                        style: theme.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (quote.note != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(quote.note!, style: theme.textTheme.bodySmall),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: Text('Нет цитат', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
      ),
    );
  }
}

class _CommentsTab extends ConsumerStatefulWidget {
  final String bookId;

  const _CommentsTab({required this.bookId});

  @override
  ConsumerState<_CommentsTab> createState() => _CommentsTabState();
}

class _CommentsTabState extends ConsumerState<_CommentsTab> {
  final _commentController = TextEditingController();
  final _commentFocus = FocusNode();
  bool _isPosting = false;

  /// The review as it was sent from here last, empty after it is deleted.
  String? _change;

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final commentsAsync = ref.watch(commentsForBookProvider(widget.bookId));
    final authData = ref.watch(auth.authStateProvider).value;
    final isAuthenticated = authData?.isAuthenticated ?? false;

    return commentsAsync.when(
      data: (comments) => _buildBody(theme, _withMine(comments, isAuthenticated), isAuthenticated),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _buildBody(theme, null, isAuthenticated),
    );
  }

  /// A mirror keeps copies of pages: an old one does not know the last change, and one
  /// made for another reader has a review that is not for everybody.
  List<BookComment> _withMine(List<BookComment> comments, bool isAuthenticated) {
    if (!isAuthenticated) {
      return [
        for (final c in comments)
          if (c.id != BookComment.hiddenId) c,
      ];
    }
    final change = _change;
    if (change == null) return comments;
    return [
      if (change.isNotEmpty)
        BookComment(id: BookComment.hiddenId, author: '', text: change, isMine: true),
      for (final c in comments)
        if (!c.isMine) c,
    ];
  }

  /// One list with the field on top: the tab may get only a strip of the screen.
  Widget _buildBody(ThemeData theme, List<BookComment>? comments, bool isAuthenticated) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildField(isAuthenticated, hasMine: isAuthenticated && _hasMine(comments)),
        const SizedBox(height: 16),
        if (comments == null)
          ErrorStateWidget(
            message: 'Не удалось загрузить комментарии',
            onRetry: () => ref.invalidate(commentsForBookProvider(widget.bookId)),
          )
        else if (comments.isEmpty)
          Text(
            'Нет комментариев',
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          )
        else
          for (final comment in comments)
            _buildComment(theme, comment, isMine: comment.isMine && isAuthenticated),
      ],
    );
  }

  bool _hasMine(List<BookComment>? comments) => comments?.any((c) => c.isMine) ?? false;

  Widget _buildField(bool isAuthenticated, {required bool hasMine}) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _commentController,
            focusNode: _commentFocus,
            decoration: InputDecoration(
              hintText: hasMine ? 'Новый текст отзыва' : 'Комментарий',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            enabled: isAuthenticated,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _postComment(),
          ),
        ),
        const SizedBox(width: 8),
        if (!isAuthenticated)
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LoginScreen(),
              ),
            ),
            child: const Text('Войти'),
          )
        else
          IconButton.filled(
            tooltip: 'Отправить комментарий',
            onPressed: _isPosting ? null : _postComment,
            icon: _isPosting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send, size: 18),
          ),
      ],
    );
  }

  Widget _buildComment(ThemeData theme, BookComment comment, {required bool isMine}) {
    return Card(
      key: ValueKey(comment.id),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.person, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    isMine ? 'Ваш отзыв' : comment.author,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                if (comment.createdAt case final date?) ...[
                  const SizedBox(width: 8),
                  Text(
                    _formatDate(date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (isMine) ...[
                  IconButton(
                    tooltip: 'Изменить отзыв',
                    onPressed: _isPosting
                        ? null
                        : () {
                            _commentController.text = comment.text;
                            _commentFocus.requestFocus();
                          },
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'Удалить отзыв',
                    onPressed: _isPosting ? null : _deleteComment,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(comment.text, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteComment() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить отзыв?'),
        content: const Text('Он пропадёт и со страницы книги на сайте.'),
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
    if (confirmed != true || !mounted) return;
    final session = ref.read(auth.authStateProvider).value?.session;
    if (session == null) return;
    setState(() => _isPosting = true);
    final success = await ref
        .read(bookCommentsServiceProvider)
        .deleteComment(bookId: widget.bookId, cookies: session.cookies);
    if (!mounted) return;
    setState(() {
      _isPosting = false;
      if (success) _change = '';
    });
    unawaited(SmartDialog.showToast(success ? 'Отзыв удалён' : 'Не удалось удалить отзыв'));
    if (success) ref.invalidate(commentsForBookProvider(widget.bookId));
  }

  Future<void> _postComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _isPosting) return;

    final authState = ref.read(auth.authStateProvider).value;
    if (authState?.session == null) return;

    setState(() => _isPosting = true);
    try {
      final service = ref.read(bookCommentsServiceProvider);
      final cookies = authState!.session!.cookies;
      final comments = ref.read(commentsForBookProvider(widget.bookId)).value;
      final success = await service.postComment(
        bookId: widget.bookId,
        body: text,
        cookies: cookies,
        isChange: _change?.isNotEmpty ?? (_hasMine(comments) ? true : null),
      );
      if (success && mounted) {
        _change = text;
        _commentController.clear();
        unawaited(SmartDialog.showToast('Комментарий отправлен'));
        ref.invalidate(commentsForBookProvider(widget.bookId));
      } else if (mounted) {
        unawaited(SmartDialog.showToast('Не удалось отправить комментарий'));
      }
    } on Object catch (_) {
      if (mounted) {
        unawaited(SmartDialog.showToast('Ошибка отправки'));
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  String _formatDate(DateTime dt) {
    return '${dt.day}.${dt.month}.${dt.year}';
  }
}
