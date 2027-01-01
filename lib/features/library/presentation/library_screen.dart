import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:glibusta/core/utils/format_utils.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/file_picker_service.dart';
import '../../../core/services/background_task_provider.dart';
import '../../../core/services/tag_service.dart';
import '../../../core/services/task_queue_service.dart';
import '../../../core/storage/storage_bridge_impl.dart';
import '../../../core/theme/app_radius.dart';
import '../../../shared/models/book.dart';
import '../../../shared/widgets/book_card.dart';
import '../../../shared/widgets/book_card_skeleton.dart';
import '../../../shared/widgets/book_cover_image.dart';
import '../../../shared/widgets/book_drop_zone.dart';
import '../../../shared/widgets/book_list_item.dart';
import '../../../shared/widgets/error_state_widget.dart';
import '../../../shared/widgets/restorable_scroll_view.dart';
import '../../../shared/widgets/whole_words_text.dart';
import '../../collections/presentation/user_collections_provider.dart';
import '../../settings/presentation/tag_management_screen.dart' show showCreateTagDialog;
import '../data/book_data_export.dart';
import '../data/book_delete_service.dart';
import '../data/book_import_service.dart';
import '../data/book_repository_impl.dart';
import '../data/inspectors/book_inspection_provider.dart';
import '../data/inspectors/book_inspection_result.dart';
import '../domain/book_repository.dart';
import 'continue_reading_provider.dart';
import 'library_sort.dart';
import 'library_view_mode_provider.dart';
import 'pinned_books_provider.dart';

part 'library_screen.g.dart';

const _pageSize = 50;
const _allBooks = 1 << 31;

SliverGridDelegate _gridDelegate(BuildContext context) => SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: bookCardExtent(context, 200),
  mainAxisSpacing: 20,
  crossAxisSpacing: 16,
  childAspectRatio: 0.54,
);
SliverGridDelegate _compactGridDelegate(BuildContext context) =>
    SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: bookCardExtent(context, 130),
      mainAxisSpacing: 16,
      crossAxisSpacing: 12,
      childAspectRatio: 0.48,
    );

/// Tells the library screen that books have changed: invalidate it after a change.
/// It carries no books, reading all of them only for the news would be slow.
@riverpod
Object libraryBooks(Ref ref) {
  final statuses = ref
      .watch(databaseProvider)
      .bookDao
      .watchReadingStatuses()
      .skip(1)
      .listen((_) => ref.invalidateSelf());
  ref.onDispose(statuses.cancel);
  return Object();
}

final _trashBooksProvider = FutureProvider.autoDispose<List<SavedBook>>(
  (ref) => ref.watch(bookDeleteServiceProvider).getTrashBooks(),
);

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  bool _isSearchOpen = false;
  String _searchQuery = '';
  LibrarySort _sort = LibrarySort.recentlyAdded;
  ReadingStatus? _statusFilter;
  String? _selectedCollectionId;
  String? _selectedCollectionName;
  String? _selectedFormat;
  String? _selectedTagId;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  /// Stands for the open menu in the history of the screen.
  LocalHistoryEntry? _menuHistory;
  final Set<String> _selectedBookIds = {};
  bool _showTrash = false;
  String? _openingBookId;

  final List<Book> _loadedBooks = [];
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _paginationError;
  int _loadGeneration = 0;
  Timer? _searchDebounce;

  /// Number of the file in the folder that is being imported.
  ({int current, int total})? _batchImport;
  bool _isImportStopped = false;

  bool get _selectionMode => _selectedBookIds.isNotEmpty;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  BookSortField get _sortField {
    switch (_sort) {
      case LibrarySort.recentlyAdded:
        return BookSortField.addedAt;
      case LibrarySort.title:
        return BookSortField.title;
      case LibrarySort.author:
        // Author sort is performed client-side by `sortLibraryBooks`; there is
        // no author column on SavedBooks, so fall back to addedAt here.
        return BookSortField.addedAt;
      case LibrarySort.progress:
        return BookSortField.progress;
    }
  }

  bool get _sortAscending => _sort == LibrarySort.title || _sort == LibrarySort.progress;

  void _resetPagination() {
    _loadedBooks.clear();
    _hasMore = true;
    _isLoadingMore = false;
    _paginationError = null;
    _loadGeneration++;
  }

  /// Loads a page, or with [all] every book that is left.
  Future<void> _loadNextPage({bool all = false}) async {
    if (_isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    // The order by author is made here, and a search reads the whole table anyway.
    final limit = all || _sort == LibrarySort.author || _searchQuery.trim().isNotEmpty
        ? _allBooks
        : _pageSize;
    final gen = _loadGeneration;
    try {
      final newBooks = await _fetch(limit: limit, offset: _loadedBooks.length);
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        if (newBooks.length < limit) {
          _hasMore = false;
        }
        _loadedBooks.addAll(newBooks);
        _isLoadingMore = false;
      });
    } on Object catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _isLoadingMore = false;
        _paginationError = e.toString();
      });
    }
  }

  Future<List<Book>> _fetch({required int limit, required int offset}) {
    final repository = ref.read(bookRepositoryProvider);
    final query = _searchQuery.trim();
    if (query.isNotEmpty) {
      return repository.searchBooksPaged(
        query,
        limit: limit,
        offset: offset,
        formatFilter: _selectedFormat,
      );
    }
    return repository.getPagedBooks(
      limit: limit,
      offset: offset,
      sortField: _sortField,
      ascending: _sortAscending,
      formatFilter: _selectedFormat,
      collectionId: _selectedCollectionId,
    );
  }

  /// Reads the shown books again after a change made elsewhere. They stay on the
  /// screen meanwhile, or the list would jump to its start.
  Future<void> _refresh() async {
    if (_loadedBooks.isEmpty) return _reload();
    final gen = ++_loadGeneration;
    _isLoadingMore = false;
    // One more page: an imported book must not push the last shown one out.
    final limit = !_hasMore ? _allBooks : _loadedBooks.length + _pageSize;
    try {
      final books = await _fetch(limit: limit, offset: 0);
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _hasMore = books.length >= limit;
        _paginationError = null;
        _loadedBooks
          ..clear()
          ..addAll(books);
      });
    } on Object catch (e) {
      if (mounted && gen == _loadGeneration) setState(() => _paginationError = e.toString());
    }
  }

  /// Loaded books that pass the filters the database query does not apply.
  List<Book> get _visibleBooks {
    var books = _loadedBooks;
    for (final ids in [
      if (_selectedCollectionId case final id?) ref.read(collectionBookIdsProvider(id)).value,
      if (_selectedTagId case final id?) ref.read(bookIdsWithTagProvider(id)).value,
    ]) {
      books = books.where((b) => ids?.contains(b.id) ?? false).toList();
    }
    if (_statusFilter != null) {
      books = books.where((b) => b.readingStatus == _statusFilter).toList();
    }
    return _sort == LibrarySort.author ? sortLibraryBooks(books, _sort) : books;
  }

  bool get _hasFilters =>
      _selectedCollectionId != null ||
      _selectedTagId != null ||
      _statusFilter != null ||
      _selectedFormat != null ||
      _searchQuery.trim().isNotEmpty;

  void _reload([VoidCallback? change]) {
    setState(() {
      change?.call();
      _resetPagination();
    });
    unawaited(_loadNextPage());
  }

  void _clearFilters() => _reload(() {
    _selectedCollectionId = null;
    _selectedCollectionName = null;
    _selectedTagId = null;
    _statusFilter = null;
    _selectedFormat = null;
    _isSearchOpen = false;
    _searchQuery = '';
    _searchController.clear();
  });

  Future<void> _openBook(String id) async {
    if (_openingBookId == id) return;
    _openingBookId = id;
    try {
      await context.push('/reader/$id');
    } finally {
      _openingBookId = null;
      if (mounted) ref.invalidate(continueReadingProvider);
    }
  }

  void _invalidateAndReload(WidgetRef ref) {
    ref
      ..invalidate(continueReadingProvider)
      ..invalidate(pinnedBooksListProvider);
    unawaited(_refresh());
  }

  @override
  Widget build(BuildContext context) {
    // The list is loaded in pages, so a change made elsewhere has to reload it.
    ref.listen(libraryBooksProvider, (_, _) => _invalidateAndReload(ref));
    // Keeps the books of the chosen filters at hand for [_visibleBooks].
    if (_selectedCollectionId case final id?) ref.watch(collectionBookIdsProvider(id));
    if (_selectedTagId case final id?) ref.watch(bookIdsWithTagProvider(id));
    final hasRunningTasks = ref.watch(
      backgroundTaskProvider.select(
        (tasks) => tasks.any((t) => t.status == BackgroundTaskStatus.running),
      ),
    );

    if (_loadedBooks.isEmpty && !_isLoadingMore && _paginationError == null) {
      unawaited(_loadNextPage());
    }

    final nothingYet =
        _loadedBooks.isEmpty &&
        !_isLoadingMore &&
        !_hasMore &&
        !_hasFilters &&
        _paginationError == null;

    return PopScope(
      canPop: !_selectionMode && !_isSearchOpen && !_showTrash,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_menuHistory case final menu?) return menu.remove();
        if (_selectionMode) return _exitSelectionMode();
        if (_showTrash) return setState(() => _showTrash = false);
        _toggleSearch();
      },
      child: Scaffold(
        appBar: _selectionMode ? _buildSelectionAppBar(ref) : _buildNormalAppBar(ref),
        floatingActionButton: _showTrash || _selectionMode || nothingYet
            ? null
            : FloatingActionButton(
                // The default tag flies into buttons of other screens and leaves this one hidden.
                heroTag: null,
                tooltip: 'Добавить книги',
                onPressed: () => _showImportSheet(context, ref),
                child: const Icon(Icons.add),
              ),
        body: Column(
          children: [
            if (_batchImport case (:final current, :final total)?)
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          total == 0 ? 'Ищу книги в папке…' : 'Импорт: $current из $total',
                        ),
                      ),
                      TextButton(
                        onPressed: _isImportStopped
                            ? null
                            : () => setState(() => _isImportStopped = true),
                        child: Text(_isImportStopped ? 'Останавливаю…' : 'Остановить'),
                      ),
                    ],
                  ),
                ),
              ),
            if (hasRunningTasks)
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: SizedBox(
                  height: 3,
                  child: LinearProgressIndicator(
                    backgroundColor: Colors.transparent,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            if (!_showTrash && !nothingYet) _buildFilterBar(context),
            if (_isSearchOpen && !_showTrash)
              ListTile(
                leading: const Icon(Icons.manage_search),
                title: const Text('Искать в тексте книг'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(
                  context.push(
                    Uri(
                      path: '/text-search',
                      queryParameters: {'q': _searchController.text.trim()},
                    ).toString(),
                  ),
                ),
              ),
            Expanded(
              child: _showTrash
                  ? _buildTrashView(context, ref)
                  : BookDropZone(
                      onBooksDropped: (paths) => unawaited(_importPaths(context, ref, paths)),
                      child: RefreshIndicator(
                        onRefresh: () async {
                          _resetPagination();
                          ref.invalidate(libraryBooksProvider);
                          await _loadNextPage();
                        },
                        child: _buildPagedContent(context, ref),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPagedContent(BuildContext context, WidgetRef ref) {
    if (_paginationError != null && _loadedBooks.isEmpty) {
      return ErrorStateWidget(
        message: 'Не удалось загрузить библиотеку',
        details: _paginationError,
        onRetry: () {
          setState(() => _resetPagination());
          unawaited(_loadNextPage());
        },
      );
    }

    if (_loadedBooks.isEmpty && _isLoadingMore) {
      return Skeletonizer.zone(
        child: GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: _gridDelegate(context),
          itemCount: 6,
          itemBuilder: (_, _) => const BookCardSkeleton(),
        ),
      );
    }

    return _buildBooksGrid(context, ref, _visibleBooks);
  }

  PreferredSizeWidget _buildNormalAppBar(WidgetRef ref) {
    return AppBar(
      scrolledUnderElevation: 0, // one surface with the filters below
      title: _showTrash
          ? const Text('Корзина')
          : _isSearchOpen
          ? TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Название или автор',
                filled: false,
                border: InputBorder.none,
              ),
              onChanged: (value) {
                _searchDebounce?.cancel();
                _searchDebounce = Timer(const Duration(milliseconds: 300), () {
                  if (!mounted) return;
                  setState(() {
                    _searchQuery = value;
                    _resetPagination();
                  });
                  unawaited(_loadNextPage());
                });
              },
            )
          : const Text('Библиотека'),
      automaticallyImplyLeading: false,
      leading: _showTrash
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Назад',
              onPressed: () => setState(() => _showTrash = false),
            )
          : null,
      actions: [
        if (!_showTrash) ...[
          IconButton(
            icon: Icon(_isSearchOpen ? Icons.close : Icons.search),
            tooltip: _isSearchOpen ? 'Закрыть поиск' : 'Поиск',
            onPressed: _toggleSearch,
          ),
          _buildViewMenu(),
        ],
        if (_showTrash)
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            tooltip: 'Очистить корзину',
            onPressed: () => _purgeTrash(context, ref),
          ),
      ],
    );
  }

  AppBar _buildSelectionAppBar(WidgetRef ref) {
    return AppBar(
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: 'Отмена',
        onPressed: _exitSelectionMode,
      ),
      title: Text(
        '${_selectedBookIds.length}',
        semanticsLabel: '${_selectedBookIds.length} выбрано',
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.select_all),
          tooltip: 'Выбрать все',
          onPressed: _selectAllBooks,
        ),
        IconButton(
          icon: const Icon(Icons.upload_file),
          tooltip: 'Экспорт данных',
          onPressed: () => _batchExport(context, ref),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Удалить',
          onPressed: () => _batchDelete(context, ref),
        ),
        if (_selectedBookIds.length == 1) _buildBookMenu(_selectedBookIds.single),
      ],
    );
  }

  /// What a right click on a book offers, for touch screens.
  Widget _buildBookMenu(String bookId) {
    Future<void> open(void Function(Book book) action) async {
      final book = await ref.read(bookRepositoryProvider).getBookById(bookId);
      if (book == null || !mounted) return;
      _exitSelectionMode();
      action(book);
    }

    final isPinned = ref.watch(pinnedBooksProvider).value?.contains(bookId) ?? false;
    return _menu(
      button: (toggle) => IconButton(
        icon: const Icon(Icons.more_vert),
        tooltip: 'Действия с книгой',
        onPressed: toggle,
      ),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.info_outline),
          onPressed: () => open((book) => context.push('/book/${book.id}', extra: book.title)),
          child: const Text('О книге'),
        ),
        MenuItemButton(
          leadingIcon: Icon(isPinned ? Icons.push_pin : Icons.push_pin_outlined),
          onPressed: () => open((book) => ref.read(pinnedBooksProvider.notifier).toggle(book.id)),
          child: Text(isPinned ? 'Открепить' : 'Закрепить'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.folder_outlined),
          onPressed: () => open((book) => _showCollectionPicker(context, ref, book)),
          child: const Text('В коллекцию'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.label_outline),
          onPressed: () => open((book) => _showTagPicker(context, book)),
          child: const Text('Теги'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.edit_outlined),
          onPressed: () => open((book) => _showEditMetadata(context, ref, book)),
          child: const Text('Редактировать'),
        ),
      ],
    );
  }

  /// A [MenuAnchor] that the back button closes: by itself it lets back leave the app.
  Widget _menu({
    required Widget Function(VoidCallback toggle) button,
    required List<Widget> menuChildren,
  }) {
    late MenuController controller;
    return MenuAnchor(
      onOpen: () {
        final entry = LocalHistoryEntry(
          onRemove: () {
            if (_menuHistory != null) controller.close();
          },
        );
        ModalRoute.of(context)?.addLocalHistoryEntry(entry);
        _menuHistory = entry;
      },
      onClose: () {
        final entry = _menuHistory;
        _menuHistory = null;
        entry?.remove();
      },
      builder: (_, menu, _) {
        controller = menu;
        return button(() => menu.isOpen ? menu.close() : menu.open());
      },
      menuChildren: menuChildren,
    );
  }

  /// View, order and trash: things changed rarely share one menu.
  Widget _buildViewMenu() {
    final viewMode = ref.watch(libraryViewModeProvider).value ?? LibraryViewMode.grid;

    Widget item(String label, {required bool selected, required VoidCallback onPressed}) =>
        MenuItemButton(
          leadingIcon: Icon(selected ? Icons.check : null),
          onPressed: onPressed,
          child: Text(label),
        );

    return _menu(
      button: (toggle) => IconButton(
        icon: const Icon(Icons.more_vert),
        tooltip: 'Вид и порядок',
        onPressed: toggle,
      ),
      menuChildren: [
        for (final mode in LibraryViewMode.values)
          item(
            switch (mode) {
              LibraryViewMode.grid => 'Крупные обложки',
              LibraryViewMode.list => 'Список',
              LibraryViewMode.compact => 'Мелкие обложки',
            },
            selected: mode == viewMode,
            onPressed: () => ref.read(libraryViewModeProvider.notifier).setMode(mode),
          ),
        const Divider(),
        for (final sort in LibrarySort.values)
          item(
            sort.label,
            selected: sort == _sort,
            onPressed: () => _reload(() => _sort = sort),
          ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.delete_outline),
          onPressed: () => setState(() => _showTrash = true),
          child: const Text('Корзина'),
        ),
      ],
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    const statuses = [
      (ReadingStatus.reading, 'Читаю'),
      (ReadingStatus.none, 'Непрочитано'),
      (ReadingStatus.finished, 'Прочитано'),
    ];
    const formats = ['epub', 'fb2', 'pdf', 'mobi', 'txt', 'djvu', 'docx', 'cbz'];
    final tags = ref.watch(allTagsProvider).value ?? const <Tag>[];
    final selectedTag = tags.where((tag) => tag.id == _selectedTagId).firstOrNull;

    final chips = <Widget>[
      for (final (status, label) in statuses)
        FilterChip(
          label: Text(label),
          selected: _statusFilter == status,
          onSelected: (on) => _reload(() => _statusFilter = on ? status : null),
        ),
      _menu(
        button: (toggle) => FilterChip(
          label: Text(_selectedFormat?.toUpperCase() ?? 'Формат'),
          deleteIcon: const Icon(Icons.arrow_drop_down),
          deleteButtonTooltipMessage: 'Выбрать формат',
          onDeleted: toggle,
          selected: _selectedFormat != null,
          onSelected: (_) => toggle(),
        ),
        menuChildren: [
          for (final format in [null, ...formats])
            MenuItemButton(
              leadingIcon: Icon(format == _selectedFormat ? Icons.check : null),
              onPressed: () => _reload(() => _selectedFormat = format),
              child: Text(format?.toUpperCase() ?? 'Любой'),
            ),
        ],
      ),
      FilterChip(
        label: Text(_selectedCollectionName ?? 'Коллекция'),
        deleteIcon: const Icon(Icons.arrow_drop_down),
        deleteButtonTooltipMessage: 'Выбрать коллекцию',
        onDeleted: () => _showCollectionFilterSheet(context, ref),
        selected: _selectedCollectionId != null,
        onSelected: (_) => _showCollectionFilterSheet(context, ref),
      ),
      if (tags.isNotEmpty)
        _menu(
          button: (toggle) => FilterChip(
            label: Text(selectedTag?.name ?? 'Тег'),
            deleteIcon: const Icon(Icons.arrow_drop_down),
            deleteButtonTooltipMessage: 'Выбрать тег',
            onDeleted: toggle,
            selected: selectedTag != null,
            onSelected: (_) => toggle(),
          ),
          menuChildren: [
            for (final tag in [null, ...tags])
              MenuItemButton(
                leadingIcon: Icon(tag?.id == _selectedTagId ? Icons.check : null),
                onPressed: () => _reload(() => _selectedTagId = tag?.id),
                child: Text(tag?.name ?? 'Любой'),
              ),
          ],
        ),
    ];

    return Row(
      children: [
        // Outside the scrolled row: the chosen filter may be out of sight there.
        if (_hasFilters)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8, bottom: 4),
            child: IconButton.filledTonal(
              icon: const Icon(Icons.filter_alt_off_outlined),
              tooltip: 'Сбросить фильтры',
              onPressed: _clearFilters,
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(_hasFilters ? 8 : 16, 4, 16, 8),
            child: Row(spacing: 8, children: chips),
          ),
        ),
      ],
    );
  }

  void _enterSelectionMode(String bookId) {
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _selectedBookIds.add(bookId));
  }

  void _toggleSelection(String bookId) {
    setState(() {
      if (_selectedBookIds.contains(bookId)) {
        _selectedBookIds.remove(bookId);
      } else {
        _selectedBookIds.add(bookId);
      }
    });
  }

  void _toggleSearch() {
    setState(() {
      _isSearchOpen = !_isSearchOpen;
      if (!_isSearchOpen) {
        _searchDebounce?.cancel();
        _searchController.clear();
        _searchQuery = '';
        _resetPagination();
        unawaited(_loadNextPage());
      } else {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _exitSelectionMode() {
    setState(() => _selectedBookIds.clear());
  }

  Future<void> _selectAllBooks() async {
    // Replaces a page that is being loaded right now.
    _loadGeneration++;
    _isLoadingMore = false;
    await _loadNextPage(all: true);
    if (!mounted || !_selectionMode) return;
    setState(() {
      _selectedBookIds
        ..clear()
        ..addAll(_visibleBooks.map((b) => b.id));
    });
  }

  Future<void> _batchDelete(BuildContext context, WidgetRef ref) async {
    final count = _selectedBookIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          count == 1
              ? 'Удалить книгу?'
              : 'Удалить $count ${pluralRu(count, 'книгу', 'книги', 'книг')}?',
        ),
        content: Text(count == 1 ? 'Она переместится в корзину' : 'Они переместятся в корзину'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final service = ref.read(bookDeleteServiceProvider);
    final ids = _selectedBookIds.toList();
    _exitSelectionMode();
    for (final id in ids) {
      try {
        await service.removeFromLibrary(id);
      } on Object catch (e) {
        AppLogger().warning('Delete failed: $e', name: 'Library', error: e);
      }
    }
    _invalidateAndReload(ref);
    if (context.mounted) {
      _showUndoSnackBar(context, ref, ids, count);
    }
  }

  void _showUndoSnackBar(
    BuildContext context,
    WidgetRef ref,
    List<String> bookIds,
    int count,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            count == 1 ? 'Книга в корзине' : '$count ${_pluralBooks(count)} в корзине',
          ),
          persist: false,
          action: SnackBarAction(
            label: 'Отменить',
            onPressed: () {
              final service = ref.read(bookDeleteServiceProvider);
              unawaited(
                Future(() async {
                  for (final id in bookIds) {
                    try {
                      await service.restoreFromTrash(id);
                    } on Object catch (e) {
                      AppLogger().warning('Restore failed: $e', name: 'Library', error: e);
                    }
                  }
                  if (!context.mounted) return;
                  _invalidateAndReload(ref);
                }),
              );
            },
          ),
          duration: const Duration(seconds: 10),
        ),
      );
  }

  Future<void> _batchExport(BuildContext context, WidgetRef ref) async {
    final format = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Формат экспорта'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'json'),
            child: const Text('JSON'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'txt'),
            child: const Text('TXT'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'md'),
            child: const Text('Markdown'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'csv'),
            child: const Text('CSV'),
          ),
        ],
      ),
    );
    if (format == null || !context.mounted) return;

    final db = ref.read(databaseProvider);
    final selectedBooks = await ref
        .read(bookRepositoryProvider)
        .getBooksByIds(_selectedBookIds.toList());

    final allHighlights = <TextHighlight>[];
    final allBookmarks = <Bookmark>[];
    final allNotes = <Note>[];

    for (final book in selectedBooks) {
      final highlights = await db.highlightDao.getHighlightsForBook(book.id);
      final bookmarks = await (db.select(
        db.bookmarks,
      )..where((b) => b.bookId.equals(book.id))).get();
      final notes = await (db.select(
        db.notes,
      )..where((n) => n.bookId.equals(book.id))).get();
      allHighlights.addAll(highlights);
      allBookmarks.addAll(bookmarks);
      allNotes.addAll(notes);
    }

    if (allHighlights.isEmpty && allBookmarks.isEmpty && allNotes.isEmpty) {
      if (context.mounted) {
        unawaited(SmartDialog.showToast('Нет данных для экспорта'));
      }
      return;
    }

    final tmpDir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    late final File file;

    if (format == 'txt') {
      final content = buildBookExportTxt(
        bookTitle: selectedBooks.map((b) => b.title).join(', '),
        highlights: allHighlights,
        bookmarks: allBookmarks,
        notes: allNotes,
      );
      file = File('${tmpDir.path}/glibusta_batch_export_$ts.txt');
      await file.writeAsString(content);
    } else if (format == 'md') {
      final content = buildBookExportMarkdown(
        bookTitle: selectedBooks.map((b) => b.title).join(', '),
        highlights: allHighlights,
        bookmarks: allBookmarks,
        notes: allNotes,
      );
      file = File('${tmpDir.path}/glibusta_batch_export_$ts.md');
      await file.writeAsString(content);
    } else if (format == 'csv') {
      final content = buildBookExportCsv(
        bookTitle: selectedBooks.map((b) => b.title).join(', '),
        highlights: allHighlights,
        bookmarks: allBookmarks,
        notes: allNotes,
      );
      file = File('${tmpDir.path}/glibusta_batch_export_$ts.csv');
      await file.writeAsString(content);
    } else {
      final jsonMap = {
        'books': selectedBooks.map((b) => b.title).toList(),
        'exported_at': DateTime.now().toIso8601String(),
        'highlights_count': allHighlights.length,
        'bookmarks_count': allBookmarks.length,
        'notes_count': allNotes.length,
        'highlights': allHighlights
            .map(
              (h) => {
                'book_id': h.bookId,
                'selected_text': h.selectedText,
                'color': h.color,
                'note': h.noteText,
                'created_at': h.createdAt.toIso8601String(),
              },
            )
            .toList(),
        'bookmarks': allBookmarks
            .map(
              (b) => {
                'book_id': b.bookId,
                'chapter_index': b.chapterIndex,
                'selected_text': b.selectedText,
                'note': b.note,
                'created_at': b.createdAt.toIso8601String(),
              },
            )
            .toList(),
        'notes': allNotes
            .map(
              (n) => {
                'book_id': n.bookId,
                'content': n.content,
                'created_at': n.createdAt.toIso8601String(),
              },
            )
            .toList(),
      };
      final jsonStr = const JsonEncoder.withIndent('  ').convert(jsonMap);
      file = File('${tmpDir.path}/glibusta_batch_export_$ts.json');
      await file.writeAsString(jsonStr);
    }

    if (!context.mounted) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text:
            'Экспорт данных: ${selectedBooks.length} '
            "${pluralRu(selectedBooks.length, 'книга', 'книги', 'книг')}",
      ),
    );
    if (!mounted) return;
    _exitSelectionMode();
  }

  String _pluralBooks(int count) => pluralRu(count, 'книга', 'книги', 'книг');

  Future<void> _importBook(BuildContext context, WidgetRef ref) async {
    try {
      final paths = await BookFilePicker().pickBookFiles();
      if (context.mounted) await _importPaths(context, ref, paths);
    } on Object catch (e) {
      AppLogger().warning('Picking files failed: $e', name: 'Library', error: e);
      unawaited(SmartDialog.showToast('Не удалось импортировать книгу'));
    }
  }

  /// Several books end with a summary, one book with a message about it.
  Future<void> _importPaths(BuildContext context, WidgetRef ref, List<String> paths) async {
    if (paths.isEmpty) return;
    if (paths.length > 1) {
      return _importBatch(
        context,
        ref,
        'Импорт файлов...',
        (service, isCancelled, onProgress) =>
            service.importFiles(paths, isCancelled: isCancelled, onProgress: onProgress),
      );
    }
    try {
      final filePath = paths.single;
      final inspection = await ref.read(bookFileInspectionProvider(filePath).future);

      if (inspection.decision == ImportDecision.duplicate) {
        if (context.mounted) {
          unawaited(SmartDialog.showToast('Дубликат: ${inspection.title ?? inspection.reason}'));
        }
        return;
      }

      if (inspection.decision == ImportDecision.corrupted) {
        if (context.mounted) {
          unawaited(SmartDialog.showToast('Ошибка: ${inspection.reason}'));
        }
        return;
      }

      if (inspection.decision == ImportDecision.unsupported) {
        if (context.mounted) {
          unawaited(SmartDialog.showToast('Формат не поддерживается'));
        }
        return;
      }

      final service = ref.read(bookImportServiceProvider);
      final importResult = await ref
          .read(taskQueueProvider)
          .run<ImportResult>(
            type: BackgroundTaskType.import,
            message: 'Импорт: ${inspection.title ?? filePath.split('/').last}',
            task: () => service.importFromInspection(inspection),
          );
      if (context.mounted) {
        unawaited(
          SmartDialog.showToast(
            importResult.isSuccess
                ? 'Импортировано: ${importResult.title}'
                : importResult.isDuplicate
                ? 'Дубликат: ${importResult.title}'
                : 'Ошибка: ${importResult.error}',
          ),
        );
      }
      _invalidateAndReload(ref);
    } on Object catch (e) {
      AppLogger().warning('Import failed: $e', name: 'Library', error: e);
      unawaited(SmartDialog.showToast('Не удалось импортировать книгу'));
    }
  }

  /// The books of a folder that the user picks, or of [path].
  Future<void> _importFolder(BuildContext context, WidgetRef ref, {String? path}) async {
    try {
      if (!await StorageBridgeImpl().requestFolderAccess()) {
        // Without it a folder looks empty.
        unawaited(SmartDialog.showToast('Без доступа к файлам папку не прочитать'));
        return;
      }
      final dirPath = path ?? await BookFilePicker().pickDirectory();
      if (dirPath == null || !context.mounted) return;
      await _importBatch(
        context,
        ref,
        'Импорт папки...',
        (service, isCancelled, onProgress) =>
            service.importDirectory(dirPath, isCancelled: isCancelled, onProgress: onProgress),
      );
    } on Object catch (e) {
      AppLogger().warning('Import failed: $e', name: 'Library', error: e);
      unawaited(SmartDialog.showToast('Не удалось импортировать папку'));
    }
  }

  Future<void> _importBatch(
    BuildContext context,
    WidgetRef ref,
    String message,
    Future<ImportBatchResult> Function(
      BookImportService service,
      bool Function() isCancelled,
      void Function(int current, int total, String fileName) onProgress,
    )
    import,
  ) async {
    if (_batchImport != null) {
      unawaited(SmartDialog.showToast('Импорт уже идёт'));
      return;
    }
    final service = ref.read(bookImportServiceProvider);
    setState(() {
      _batchImport = (current: 0, total: 0);
      _isImportStopped = false;
    });
    try {
      final result = await ref
          .read(taskQueueProvider)
          .run<ImportBatchResult>(
            type: BackgroundTaskType.directoryScan,
            message: message,
            task: () => import(
              service,
              () => _isImportStopped,
              (current, total, _) {
                if (mounted) setState(() => _batchImport = (current: current, total: total));
              },
            ),
          );
      if (context.mounted) _showImportSummaryDialog(context, result);
      _invalidateAndReload(ref);
    } on Object catch (e) {
      AppLogger().warning('Import failed: $e', name: 'Library', error: e);
      unawaited(SmartDialog.showToast('Не удалось импортировать книги'));
    } finally {
      if (mounted) setState(() => _batchImport = null);
    }
  }

  void _showImportSummaryDialog(BuildContext context, ImportBatchResult batch) {
    final failures = batch.failures;
    final hasErrors = failures.isNotEmpty;
    if (!hasErrors &&
        !_isImportStopped &&
        batch.error == null &&
        batch.duplicateCount == 0 &&
        batch.successCount > 0) {
      unawaited(SmartDialog.showToast('Добавлено книг: ${batch.successCount}'));
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: Icon(
          hasErrors ? Icons.info_outline : Icons.check_circle_outline,
          color: hasErrors
              ? Theme.of(ctx).colorScheme.secondary
              : Theme.of(ctx).colorScheme.primary,
          size: 32,
        ),
        title: Text(
          _isImportStopped
              ? 'Импорт остановлен'
              : hasErrors
              ? 'Импорт завершён с ошибками'
              : 'Импорт завершён',
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _summaryRow(
                Icons.check,
                'Импортировано',
                '${batch.successCount}',
                Theme.of(ctx).colorScheme.primary,
              ),
              if (batch.duplicateCount > 0)
                _summaryRow(
                  Icons.copy,
                  'Уже были в библиотеке',
                  '${batch.duplicateCount}',
                  Theme.of(ctx).colorScheme.secondary,
                ),
              if (hasErrors)
                _summaryRow(
                  Icons.error_outline,
                  'Ошибок',
                  '${batch.failureCount}',
                  Theme.of(ctx).colorScheme.error,
                ),
              if (batch.error case final error?) Text(error),
              if (hasErrors) ...[
                const SizedBox(height: 12),
                Text(
                  'Ошибки:',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 4),
                ...failures
                    .take(5)
                    .map(
                      (f) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '  ${f.path.split('/').last}: ${f.result.error ?? "неизвестная ошибка"}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                if (failures.length > 5)
                  Text(
                    '  ... и ещё ${failures.length - 5}',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(IconData icon, String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Text(label),
          const Spacer(),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildTrashView(BuildContext context, WidgetRef ref) {
    final service = ref.read(bookDeleteServiceProvider);
    return ref
        .watch(_trashBooksProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorStateWidget(
            message: 'Не удалось открыть корзину',
            onRetry: () => ref.invalidate(_trashBooksProvider),
          ),
          data: (books) {
            if (books.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: 64,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Корзина пуста',
                      style: TextStyle(
                        fontSize: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: books.length,
              itemBuilder: (_, index) {
                final book = books[index];
                return ListTile(
                  leading: const Icon(Icons.book_outlined),
                  title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.restore),
                        tooltip: 'Восстановить',
                        onPressed: () async {
                          await service.restoreFromTrash(book.id);
                          if (context.mounted) {
                            ref.invalidate(_trashBooksProvider);
                            _invalidateAndReload(ref);
                          }
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_forever,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        tooltip: 'Удалить навсегда',
                        onPressed: () async {
                          final confirmed = await _confirmPurge(
                            context,
                            title: 'Удалить навсегда?',
                            text: 'Книга «${book.title}», её закладки и заметки будут удалены',
                            action: 'Удалить',
                          );
                          if (!confirmed) return;
                          await service.deleteBookCompletely(book.id);
                          if (context.mounted) {
                            ref.invalidate(_trashBooksProvider);
                          }
                        },
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
  }

  Future<bool> _confirmPurge(
    BuildContext context, {
    required String title,
    required String text,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _purgeTrash(BuildContext context, WidgetRef ref) async {
    final confirmed = await _confirmPurge(
      context,
      title: 'Очистить корзину?',
      text: 'Все книги в корзине будут удалены навсегда',
      action: 'Очистить',
    );
    if (!confirmed) return;
    final service = ref.read(bookDeleteServiceProvider);
    await service.purgeTrash();
    if (context.mounted) {
      ref.invalidate(_trashBooksProvider);
      unawaited(SmartDialog.showToast('Корзина очищена'));
    }
  }

  void _showImportSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Добавить книги',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.file_open),
              title: const Text('Файлы'),
              subtitle: const Text('EPUB, FB2, MOBI, PDF, DJVU, CBZ, DOCX, RTF, TXT'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_importBook(context, ref));
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder),
              title: const Text('Папка'),
              subtitle: const Text('Все книги из папки'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_importFolder(context, ref));
              },
            ),
            // The system picker refuses this folder, though most books land there.
            if (Platform.isAndroid)
              ListTile(
                leading: const Icon(Icons.download),
                title: const Text('Загрузки телефона'),
                subtitle: const Text('Все книги из папки Download'),
                onTap: () {
                  Navigator.pop(ctx);
                  unawaited(_importFolder(context, ref, path: '/storage/emulated/0/Download'));
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showCollectionFilterSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => _CollectionFilterSheet(
        selectedCollectionId: _selectedCollectionId,
        onSelect: (id, name) {
          Navigator.pop(ctx);
          _reload(() {
            _selectedCollectionId = id;
            _selectedCollectionName = name;
          });
        },
      ),
    );
  }

  void _showTagPicker(BuildContext context, Book book) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _TagPickerSheet(book: book),
    );
  }

  void _showCollectionPicker(BuildContext context, WidgetRef ref, Book book) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => _CollectionPickerSheet(book: book),
    );
  }

  void _showEditMetadata(BuildContext context, WidgetRef ref, Book book) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => EditMetadataSheet(book: book),
    );
  }

  Widget _buildBooksGrid(BuildContext context, WidgetRef ref, List<Book> books) {
    if (books.isEmpty && !_isLoadingMore && !(_hasMore && _hasFilters)) {
      final filtered = _hasFilters;
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    filtered ? Icons.filter_alt_off_outlined : Icons.auto_stories_outlined,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  WholeWordsText(
                    filtered ? 'Под эти условия книг нет' : 'Ваша библиотека пуста',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    filtered
                        ? 'Измените фильтры или запрос'
                        : 'Добавьте файлы с устройства или найдите книгу в каталоге',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (filtered)
                    FilledButton.tonal(
                      onPressed: _clearFilters,
                      child: const Text('Сбросить фильтры'),
                    )
                  else ...[
                    FilledButton.icon(
                      onPressed: () => _showImportSheet(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить книги'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () {
                        final shell = StatefulNavigationShell.of(context);
                        shell.goBranch(1, initialLocation: true);
                      },
                      child: const Text('Перейти в каталог'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final pinnedIds = switch (ref.watch(pinnedBooksProvider)) {
      AsyncData(:final value) => value,
      _ => <String>[],
    };
    // Pinned books come first even when their page is not loaded yet.
    final pinnedBooksList = _hasFilters
        ? books.where((b) => pinnedIds.contains(b.id)).toList()
        : ref.watch(pinnedBooksListProvider).value ?? const <Book>[];
    final unpinnedBooks = books.where((b) => !pinnedIds.contains(b.id)).toList();

    final continueReadingAsync = ref.watch(continueReadingProvider);
    final continueBooks = switch (continueReadingAsync) {
      AsyncData(:final value) => value,
      _ => <ContinueReadingBook>[],
    };

    return RestorableCustomScrollView(
      restorationId: 'library-books-scroll',
      slivers: [
        if (continueBooks.isNotEmpty && !_hasFilters) ...[
          _sectionTitle('Продолжить чтение'),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    for (final item in continueBooks)
                      _ContinueReadingCard(item: item, onTap: () => _openBook(item.book.id)),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (pinnedBooksList.isNotEmpty) ...[
          _sectionTitle('Закреплённые'),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: _buildBookSliver(context, ref, pinnedBooksList),
          ),
        ],
        if ((continueBooks.isNotEmpty && !_hasFilters) || pinnedBooksList.isNotEmpty)
          _sectionTitle('Все книги')
        else
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        SliverPadding(
          // Room for the button floating over the last row.
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
          sliver: _buildBookSliver(context, ref, unpinnedBooks),
        ),
        if (_hasMore)
          SliverLayoutBuilder(
            builder: (_, constraints) {
              // The next page is loaded only when the end of the list comes near.
              if (constraints.remainingCacheExtent <= 0) {
                return const SliverToBoxAdapter(child: SizedBox.shrink());
              }
              if (_paginationError == null) unawaited(_loadNextPage());
              return SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: _paginationError == null
                        ? const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : TextButton(
                            onPressed: () => setState(() => _paginationError = null),
                            child: const Text('Не удалось загрузить. Повторить'),
                          ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _sectionTitle(String title) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
    sliver: SliverToBoxAdapter(
      child: Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
    ),
  );

  Widget _buildBookSliver(BuildContext context, WidgetRef ref, List<Book> books) {
    final viewMode = ref.watch(libraryViewModeProvider).value ?? LibraryViewMode.grid;

    void onTap(Book book) =>
        _selectionMode ? _toggleSelection(book.id) : unawaited(_openBook(book.id));

    if (viewMode == LibraryViewMode.list) {
      return SliverList.builder(
        itemCount: books.length,
        itemBuilder: (context, index) {
          final book = books[index];
          return _wrapWithSelection(
            context,
            ref,
            book,
            BookListItem(
              key: ValueKey(book.id),
              book: book,
              onTap: () => onTap(book),
              onLongPress: _selectionMode ? null : () => _enterSelectionMode(book.id),
            ),
          );
        },
      );
    }

    return SliverGrid.builder(
      gridDelegate: viewMode == LibraryViewMode.compact
          ? _compactGridDelegate(context)
          : _gridDelegate(context),
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        return _wrapWithSelection(
          context,
          ref,
          book,
          BookCard(
            key: ValueKey(book.id),
            book: book,
            onTap: () => onTap(book),
            onLongPress: _selectionMode ? null : () => _enterSelectionMode(book.id),
            onEditMetadata: () => _showEditMetadata(context, ref, book),
            onAddToCollection: () => _showCollectionPicker(context, ref, book),
            isPinned: ref.watch(pinnedBooksProvider).value?.contains(book.id) ?? false,
            onTogglePin: () => unawaited(ref.read(pinnedBooksProvider.notifier).toggle(book.id)),
          ),
        );
      },
    );
  }

  Widget _wrapWithSelection(
    BuildContext context,
    WidgetRef ref,
    Book book,
    Widget child,
  ) {
    if (!_selectionMode) return child;
    final selected = _selectedBookIds.contains(book.id);
    return Stack(
      children: [
        // The mark is only seen: a screen reader has to say it.
        MergeSemantics(
          child: Semantics(selected: selected, child: child),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: AnimatedOpacity(
            opacity: selected ? 1 : 0.5,
            duration: const Duration(milliseconds: 150),
            child: Container(
              decoration: BoxDecoration(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(2),
              child: Icon(
                selected ? Icons.check : Icons.circle_outlined,
                size: 20,
                color: selected
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TagPickerSheet extends ConsumerStatefulWidget {
  const _TagPickerSheet({required this.book});

  final Book book;

  @override
  ConsumerState<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends ConsumerState<_TagPickerSheet> {
  late Set<String> _selectedTagIds;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedTagIds = {};
    unawaited(_loadTags());
  }

  Future<void> _loadTags() async {
    final tagService = ref.read<TagService>(tagServiceProvider);
    final bookTags = await tagService.getTagsForBook(widget.book.id);
    if (mounted) {
      setState(() {
        _selectedTagIds = bookTags.map((t) => t.id).toSet();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tagsAsync = ref.watch(allTagsProvider);

    return DraggableScrollableSheet(
      minChildSize: 0.3,
      maxChildSize: 0.8,
      expand: false,
      builder: (ctx, scrollController) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Теги',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: tagsAsync.when(
                data: (tags) {
                  if (tags.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.label_off, size: 48),
                          const SizedBox(height: 16),
                          const Text('Нет тегов'),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _createTag,
                            child: const Text('Создать тег'),
                          ),
                        ],
                      ),
                    );
                  }
                  return ListView.builder(
                    controller: scrollController,
                    itemCount: tags.length,
                    itemBuilder: (_, index) {
                      final tag = tags[index];
                      final isSelected = _selectedTagIds.contains(tag.id);
                      return CheckboxListTile(
                        secondary: CircleAvatar(
                          backgroundColor: _parseColor(tag.color),
                          radius: 12,
                        ),
                        title: Text(tag.name),
                        value: isSelected,
                        onChanged: (value) {
                          setState(() {
                            if (value == true) {
                              _selectedTagIds.add(tag.id);
                            } else {
                              _selectedTagIds.remove(tag.id);
                            }
                          });
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Ошибка: $e')),
              ),
            ),
            if (!_isLoading)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: _createTag,
                      icon: const Icon(Icons.add),
                      label: const Text('Новый'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => _saveTags(ctx),
                      child: const Text('Сохранить'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createTag() async {
    final tag = await showCreateTagDialog(context, ref.read(tagServiceProvider));
    if (tag != null && mounted) setState(() => _selectedTagIds.add(tag.id));
  }

  Future<void> _saveTags(BuildContext ctx) async {
    final tagService = ref.read(tagServiceProvider);
    await tagService.setBookTags(widget.book.id, _selectedTagIds.toList());
    if (ctx.mounted) {
      Navigator.pop(ctx);
      unawaited(SmartDialog.showToast('Теги сохранены'));
    }
  }

  Color _parseColor(String hex) {
    final clean = hex.replaceFirst('#', '');
    final parsed = int.tryParse(clean, radix: 16);
    if (parsed == null) return const Color(0xFFFFEB3B);
    return Color(0xFF000000 | parsed);
  }
}

class EditMetadataSheet extends ConsumerStatefulWidget {
  const EditMetadataSheet({required this.book, super.key});

  final Book book;

  @override
  ConsumerState<EditMetadataSheet> createState() => _EditMetadataSheetState();
}

class _EditMetadataSheetState extends ConsumerState<EditMetadataSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _descriptionController;
  bool _saving = false;

  /// «Дюма, Александр» is one author, so such names are parted by «;».
  late final _hasCommaNames = widget.book.authorNames.any((name) => name.contains(','));
  late final _authorsText = widget.book.authorNames.join(_hasCommaNames ? '; ' : ', ');

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.book.title);
    _authorController = TextEditingController(text: _authorsText);
    _descriptionController = TextEditingController(text: widget.book.description ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Редактировать метаданные',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Закрыть',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Название',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Введите название';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _authorController,
                  decoration: const InputDecoration(
                    labelText: 'Автор',
                    hintText: 'Иванов, Петров',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Описание',
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Сохранить'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final authorsText = _authorController.text;
      final authorNames = authorsText == _authorsText
          ? widget.book.authorNames
          : authorsText
                .split(_hasCommaNames || authorsText.contains(';') ? ';' : ',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();

      final updated = widget.book.copyWith(
        title: _titleController.text.trim(),
        authorIds: authorsText == _authorsText ? widget.book.authorIds : authorNames,
        authorNames: authorNames,
        description: _descriptionController.text.trim(),
      );

      final repository = ref.read(bookRepositoryProvider);
      await repository.updateBook(updated);
      ref.invalidate(libraryBooksProvider);

      if (mounted) {
        Navigator.pop(context);
        unawaited(SmartDialog.showToast('Метаданные сохранены'));
      }
    } on Object catch (e) {
      if (mounted) {
        unawaited(SmartDialog.showToast('Ошибка сохранения: $e'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _CollectionFilterSheet extends ConsumerWidget {
  const _CollectionFilterSheet({
    required this.selectedCollectionId,
    required this.onSelect,
  });

  final String? selectedCollectionId;
  final void Function(String? id, String? name) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collectionsAsync = ref.watch(userCollectionsProvider);

    return DraggableScrollableSheet(
      minChildSize: 0.3,
      maxChildSize: 0.7,
      expand: false,
      builder: (ctx, scrollController) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Фильтр по коллекции',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: collectionsAsync.when(
                data: (collections) {
                  return ListView(
                    controller: scrollController,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.library_books_outlined),
                        title: const Text('Все книги'),
                        trailing: selectedCollectionId == null
                            ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                            : null,
                        onTap: () => onSelect(null, null),
                      ),
                      if (collections.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Нет коллекций. Создайте их на экране «Коллекции».',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      for (final col in collections)
                        ListTile(
                          leading: Icon(
                            Icons.folder,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: Text(col.name),
                          trailing: selectedCollectionId == col.id
                              ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                              : null,
                          onTap: () => onSelect(col.id, col.name),
                        ),
                    ],
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Ошибка: $e')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectionPickerSheet extends ConsumerStatefulWidget {
  const _CollectionPickerSheet({required this.book});

  final Book book;

  @override
  ConsumerState<_CollectionPickerSheet> createState() => _CollectionPickerSheetState();
}

class _CollectionPickerSheetState extends ConsumerState<_CollectionPickerSheet> {
  late Set<String> _selectedCollectionIds;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedCollectionIds = {};
    unawaited(_loadCollections());
  }

  Future<void> _loadCollections() async {
    final db = ref.read(databaseProvider);
    final bookCollections = await db.collectionDao.getCollectionsForBook(widget.book.id);
    if (mounted) {
      setState(() {
        _selectedCollectionIds = bookCollections.map((c) => c.id).toSet();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final collectionsAsync = ref.watch(userCollectionsProvider);

    return DraggableScrollableSheet(
      minChildSize: 0.3,
      maxChildSize: 0.8,
      expand: false,
      builder: (ctx, scrollController) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Добавить в коллекцию',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: collectionsAsync.when(
                data: (collections) {
                  if (collections.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.collections_bookmark_outlined,
                            size: 48,
                          ),
                          const SizedBox(height: 16),
                          const Text('Нет коллекций'),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _createCollectionFromPicker,
                            child: const Text('Создать коллекцию'),
                          ),
                        ],
                      ),
                    );
                  }
                  return ListView.builder(
                    controller: scrollController,
                    itemCount: collections.length,
                    itemBuilder: (_, index) {
                      final col = collections[index];
                      final isSelected = _selectedCollectionIds.contains(col.id);
                      return CheckboxListTile(
                        secondary: Icon(
                          Icons.folder,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        title: Text(col.name),
                        value: isSelected,
                        onChanged: (value) {
                          setState(() {
                            if (value == true) {
                              _selectedCollectionIds.add(col.id);
                            } else {
                              _selectedCollectionIds.remove(col.id);
                            }
                          });
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Ошибка: $e')),
              ),
            ),
            if (!_isLoading)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: _createCollectionFromPicker,
                      icon: const Icon(Icons.add),
                      label: const Text('Новая'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => _saveCollections(ctx),
                      child: const Text('Сохранить'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCollectionFromPicker() async {
    final controller = TextEditingController();
    if (!mounted) return;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новая коллекция'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Название коллекции',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Создать'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      final db = ref.read(databaseProvider);
      final id = const Uuid().v4();
      await db.collectionDao.insertCollection(CollectionsCompanion.insert(id: id, name: result));
      if (mounted) {
        setState(() => _selectedCollectionIds.add(id));
        unawaited(SmartDialog.showToast('Коллекция «$result» создана'));
      }
    }
  }

  Future<void> _saveCollections(BuildContext ctx) async {
    final db = ref.read(databaseProvider);
    final existing = await db.collectionDao.getCollectionsForBook(widget.book.id);
    final existingIds = existing.map((c) => c.id).toSet();

    for (final id in _selectedCollectionIds.difference(existingIds)) {
      await db.collectionDao.addBookToCollection(widget.book.id, id);
    }
    for (final id in existingIds.difference(_selectedCollectionIds)) {
      await db.collectionDao.removeBookFromCollection(widget.book.id, id);
    }

    if (ctx.mounted) {
      Navigator.pop(ctx);
      unawaited(SmartDialog.showToast('Коллекции обновлены'));
    }
  }
}

class _ContinueReadingCard extends StatelessWidget {
  const _ContinueReadingCard({required this.item, required this.onTap});

  final ContinueReadingBook item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = item.book;
    final percent = '${(item.progress * 100).round()}%';

    return SizedBox(
      width: 300,
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.colorScheme.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  // The same cover is in the grid below: two heroes would clash.
                  child: SizedBox(
                    width: 72,
                    height: 108,
                    child: BookCoverImage(book: book, memCacheWidth: 216, useHero: false),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WholeWordsText(
                        book.title.isNotEmpty ? book.title : 'Без названия',
                        maxLines: 2,
                        // The card without its cover, gap and padding.
                        width: 300 - 72 - 16 - 24,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (book.displayAuthor.isNotEmpty)
                        Text(
                          book.displayAuthor,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: LinearProgressIndicator(
                              value: item.progress,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          Text(percent, style: theme.textTheme.labelMedium),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
