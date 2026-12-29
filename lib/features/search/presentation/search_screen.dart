import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/adaptive_context.dart';
import '../../../core/services/opds_service.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/search_query.dart';
import '../../../shared/widgets/book_card.dart';
import '../../../shared/widgets/book_list_item.dart';
import '../../catalog/presentation/opds_entry_tile.dart';
import 'search_controller.dart';

/// Address of the search that starts with [query].
String searchLocation(String query) =>
    Uri(path: '/catalog/search', queryParameters: {'q': query}).toString();

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialCategory, this.initialQuery});

  final String? initialCategory;
  final String? initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchController = TextEditingController();
  final _genreController = TextEditingController();
  final _languageController = TextEditingController();
  Timer? _searchDebounce;
  Timer? _genreDebounce;
  Timer? _languageDebounce;
  bool _filtersExpanded = false;

  /// Result sections shown in full.
  final _expanded = <String>{};
  static const _collapsedCount = 5;

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(searchControllerProvider.notifier).loadHistory());
    if (widget.initialCategory != null && widget.initialCategory!.isNotEmpty) {
      _genreController.text = widget.initialCategory!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _setGenreFilter(widget.initialCategory!);
      });
    }
    _submitInitialQuery();
  }

  @override
  void didUpdateWidget(SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery) _submitInitialQuery();
  }

  void _submitInitialQuery() {
    final query = widget.initialQuery;
    if (query == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _submit(query);
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _genreDebounce?.cancel();
    _languageDebounce?.cancel();
    _genreController.dispose();
    _languageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) {
      ref.read(searchControllerProvider.notifier).clearResults();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(ref.read(searchControllerProvider.notifier).search(value.trim()));
    });
  }

  void _setFormatFilter(BookFormat? format) {
    final filters = ref.read(searchControllerProvider).filters;
    ref
        .read(searchControllerProvider.notifier)
        .setFilters(
          filters.copyWith(format: format),
        );
  }

  void _setGenreFilter(String value) {
    final filters = ref.read(searchControllerProvider).filters;
    ref
        .read(searchControllerProvider.notifier)
        .setFilters(
          filters.copyWith(genre: value.trim().isEmpty ? null : value.trim()),
        );
  }

  void _setLanguageFilter(String value) {
    final filters = ref.read(searchControllerProvider).filters;
    ref
        .read(searchControllerProvider.notifier)
        .setFilters(
          filters.copyWith(
            language: value.trim().isEmpty ? null : value.trim(),
          ),
        );
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _genreDebounce?.cancel();
    _languageDebounce?.cancel();
    _genreController.clear();
    _languageController.clear();
    ref.read(searchControllerProvider.notifier).setFilters(const SearchFilters());
  }

  void _setDateRange(DateTime? from, DateTime? to) {
    final filters = ref.read(searchControllerProvider).filters;
    ref
        .read(searchControllerProvider.notifier)
        .setFilters(
          filters.copyWith(
            dateFrom: from,
            dateTo: to,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    ref.listen(searchControllerProvider.select((state) => state.lastQuery), (_, _) {
      setState(_expanded.clear);
    });

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _searchController,
          autofocus: widget.initialQuery == null,
          textInputAction: TextInputAction.search,
          style: Theme.of(context).textTheme.titleMedium,
          decoration: const InputDecoration(
            hintText: 'Книга или автор',
            filled: false,
            border: InputBorder.none,
          ),
          onChanged: _onSearchChanged,
          onSubmitted: _submit,
        ),
        actions: [
          ListenableBuilder(
            listenable: _searchController,
            builder: (_, _) => _searchController.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Очистить',
                    onPressed: () {
                      _searchController.clear();
                      _onSearchChanged('');
                    },
                  ),
          ),
          IconButton(
            isSelected: _filtersExpanded || state.filters.hasFilters,
            icon: const Icon(Icons.tune),
            tooltip: 'Фильтры',
            onPressed: () {
              if (context.isCompact) {
                _showFilterSheet();
              } else {
                setState(() => _filtersExpanded = !_filtersExpanded);
              }
            },
          ),
        ],
      ),
      body: context.isCompact
          ? _buildResultsPane(context, state)
          : _buildTabletLayout(context, state),
    );
  }

  void _submit(String value) {
    final query = value.trim();
    _searchDebounce?.cancel();
    if (query.isEmpty) return;
    _searchController.text = query;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(ref.read(searchControllerProvider.notifier).search(query));
  }

  void _showFilterSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            24 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
          ),
          child: _buildFilters(context, ref.watch(searchControllerProvider)),
        ),
      ),
    );
  }

  Widget _buildResultsPane(BuildContext context, SearchState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.filters.hasFilters) _buildActiveFilterChips(context, state),
        if (state.isSearching) const LinearProgressIndicator(),
        if (state.allFailed)
          _buildErrorCard(context, state)
        else if (state.isEmpty)
          _buildNotes(context, state),
        Expanded(child: _buildResults(context, state)),
      ],
    );
  }

  Widget _buildTabletLayout(BuildContext context, SearchState state) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_filtersExpanded)
          SizedBox(
            width: 320,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: _buildFilters(context, state),
            ),
          ),
        Expanded(child: _buildResultsPane(context, state)),
      ],
    );
  }

  Widget _buildActiveFilterChips(BuildContext context, SearchState state) {
    final filters = state.filters;
    String date(DateTime d) => MaterialLocalizations.of(context).formatCompactDate(d);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(
        spacing: 8,
        children: [
          if (filters.format case final format?)
            InputChip(
              label: Text(format.name.toUpperCase()),
              onDeleted: () => _setFormatFilter(null),
            ),
          if (filters.genre case final genre? when genre.isNotEmpty)
            InputChip(
              label: Text(genre),
              onDeleted: () {
                _genreController.clear();
                _setGenreFilter('');
              },
            ),
          if (filters.language case final language? when language.isNotEmpty)
            InputChip(
              label: Text(language),
              onDeleted: () {
                _languageController.clear();
                _setLanguageFilter('');
              },
            ),
          if (filters.dateFrom case final from?)
            InputChip(
              label: Text('с ${date(from)}'),
              onDeleted: () => _setDateRange(null, filters.dateTo),
            ),
          if (filters.dateTo case final to?)
            InputChip(
              label: Text('по ${date(to)}'),
              onDeleted: () => _setDateRange(filters.dateFrom, null),
            ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context, SearchState state) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        color: Theme.of(context).colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Не удалось выполнить поиск',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Проверьте подключение к интернету и попробуйте снова',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () {
                  final query = state.lastQuery;
                  if (query.isNotEmpty) {
                    unawaited(ref.read(searchControllerProvider.notifier).search(query));
                  }
                },
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilters(BuildContext context, SearchState state) {
    final filters = state.filters;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Формат',
          style: theme.textTheme.titleSmall?.copyWith(
            color: cs.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final format in BookFormat.values)
              if (format != BookFormat.unknown)
                FilterChip(
                  label: Text(format.name.toUpperCase()),
                  selected: filters.format == format,
                  onSelected: (on) => _setFormatFilter(on ? format : null),
                ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Параметры',
          style: theme.textTheme.titleSmall?.copyWith(
            color: cs.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _genreController,
                decoration: const InputDecoration(
                  labelText: 'Жанр',
                  hintText: 'фантастика',
                  isDense: true,
                  prefixIcon: Icon(Icons.category_outlined, size: 20),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onSubmitted: (value) {
                  _genreDebounce?.cancel();
                  _setGenreFilter(value);
                },
                onChanged: (value) {
                  _genreDebounce?.cancel();
                  _genreDebounce = Timer(const Duration(milliseconds: 500), () {
                    _setGenreFilter(value);
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _languageController,
                decoration: const InputDecoration(
                  labelText: 'Язык',
                  hintText: 'ru',
                  isDense: true,
                  prefixIcon: Icon(Icons.translate, size: 20),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onSubmitted: (value) {
                  _languageDebounce?.cancel();
                  _setLanguageFilter(value);
                },
                onChanged: (value) {
                  _languageDebounce?.cancel();
                  _languageDebounce = Timer(const Duration(milliseconds: 500), () {
                    _setLanguageFilter(value);
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text(
                  filters.dateFrom != null
                      ? 'С: ${filters.dateFrom!.day}.${filters.dateFrom!.month}.${filters.dateFrom!.year}'
                      : 'Дата от',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: filters.dateFrom ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) {
                    _setDateRange(picked, filters.dateTo);
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text(
                  filters.dateTo != null
                      ? 'По: ${filters.dateTo!.day}.${filters.dateTo!.month}.${filters.dateTo!.year}'
                      : 'Дата до',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: filters.dateTo ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) {
                    _setDateRange(filters.dateFrom, picked);
                  }
                },
              ),
            ),
          ],
        ),
        if (filters.hasFilters) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.close, size: 16),
              label: const Text('Сбросить фильтры'),
              onPressed: _clearFilters,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildResults(BuildContext context, SearchState state) {
    if (state.isEmpty) {
      if (state.isSearching || state.allFailed) return const SizedBox.shrink();
      final searched = _searchController.text.trim().isNotEmpty && state.lastQuery.isNotEmpty;
      if (!searched && state.history.isNotEmpty) return _buildHistory(context, state);
      final theme = Theme.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            searched
                ? 'Ничего не нашлось. Проверьте написание или уберите фильтры.'
                : 'Введите название книги или фамилию автора',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    // Notes come after the books: a silent site must not push them down.
    final resultChildren = [
      ..._buildResultChildren(context, state),
      _buildNotes(context, state),
    ];

    return RefreshIndicator(
      onRefresh: () async {
        final query = ref.read(searchControllerProvider).lastQuery;
        if (query.isNotEmpty) {
          await ref.read(searchControllerProvider.notifier).search(query);
        }
      },
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        itemCount: resultChildren.length,
        itemBuilder: (context, index) => resultChildren[index],
      ),
    );
  }

  Widget _buildHistory(BuildContext context, SearchState state) {
    return ListView(
      children: [
        ListTile(
          title: Text('Недавние запросы', style: Theme.of(context).textTheme.titleMedium),
          trailing: TextButton(
            onPressed: () => unawaited(ref.read(searchControllerProvider.notifier).clearHistory()),
            child: const Text('Очистить'),
          ),
        ),
        for (final query in state.history)
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(query),
            onTap: () {
              _searchController.text = query;
              _submit(query);
            },
          ),
      ],
    );
  }

  /// Results by source, a few from each, so that a long answer of one source does
  /// not hide the others.
  List<Widget> _buildResultChildren(BuildContext context, SearchState state) {
    final controller = ref.read(searchControllerProvider.notifier);
    final mainName = ref.watch(opdsCatalogsProvider).first.name;
    final format = state.filters.format;

    List<T> visible<T>(String section, List<T> items) =>
        _expanded.contains(section) ? items : items.take(_collapsedCount).toList();

    Widget more(
      String section,
      int count, {
      bool isLoading = false,
      VoidCallback? loadNext,
    }) {
      final isCollapsed = !_expanded.contains(section) && count > _collapsedCount;
      if (!isCollapsed && loadNext == null) return const SizedBox(height: 8);
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: isCollapsed
              ? () => setState(() => _expanded.add(section))
              : isLoading
              ? null
              : () {
                  _expanded.add(section);
                  loadNext!();
                },
          child: Text(
            isCollapsed
                ? 'Показать ещё ${count - _collapsedCount}'
                : isLoading
                ? 'Загрузка…'
                : 'Загрузить ещё',
          ),
        ),
      );
    }

    final books = visible('main', state.books);
    return [
      if (state.authors.isNotEmpty) ...[
        _sectionTitle(context, 'Авторы'),
        for (final author in visible('authors', state.authors))
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                child: Text(
                  author.name.isNotEmpty ? author.name[0].toUpperCase() : '?',
                ),
              ),
              title: Text(author.name),
              subtitle: Text(mainName),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(context.push('/author/${author.id}')),
            ),
          ),
        more('authors', state.authors.length),
      ],
      if (state.books.isNotEmpty) ...[
        _sectionTitle(context, mainName),
        if (context.isCompact)
          for (final book in books)
            BookListItem(
              book: book,
              sourceName: mainName,
              onTap: () => unawaited(context.push('/book/${book.id}', extra: book.title)),
            )
        else
          GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: bookCardExtent(context, context.isExpanded ? 220 : 180),
              mainAxisSpacing: 20,
              crossAxisSpacing: 16,
              childAspectRatio: 0.54,
            ),
            itemCount: books.length,
            itemBuilder: (context, index) {
              final book = books[index];
              return BookCard(
                key: ValueKey(book.id),
                book: book,
                sourceName: mainName,
                onTap: () => unawaited(context.push('/book/${book.id}', extra: book.title)),
              );
            },
          ),
        more(
          'main',
          state.books.length,
          isLoading: state.isLoading,
          loadNext: state.hasMore ? () => unawaited(controller.loadMore()) : null,
        ),
      ],
      for (final (index, results) in state.catalogs.indexed)
        if (_withFormat(results.entries, format) case final entries when entries.isNotEmpty) ...[
          _sectionTitle(context, results.catalog.name),
          for (final entry in visible('$index', entries))
            Material(
              type: MaterialType.transparency,
              child: OpdsEntryTile(
                entry: entry,
                sourceName: results.catalog.name,
                otherEntries: state.catalogs.expand((results) => results.entries),
                padding: const EdgeInsets.symmetric(vertical: 8),
                onOpenSection: (title, url) =>
                    unawaited(context.push('/opds', extra: (title: title, url: url))),
              ),
            ),
          more(
            '$index',
            entries.length,
            isLoading: results.isLoading,
            loadNext: results.nextUrl == null
                ? null
                : () => unawaited(controller.loadMoreFromCatalog(index)),
          ),
        ],
    ];
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  /// Entries without a file stay: their formats are known only on their page.
  List<OpdsEntry> _withFormat(List<OpdsEntry> entries, BookFormat? format) => format == null
      ? entries
      : entries
            .where((entry) => entry.downloads.isEmpty || entry.downloads.containsKey(format))
            .toList();

  /// Which sources did not answer and which filters only the main one knows.
  Widget _buildNotes(BuildContext context, SearchState state) {
    final mainName = ref.watch(opdsCatalogsProvider).first.name;
    final failed = [
      if (state.error != null) mainName,
      for (final results in state.catalogs)
        if (results.failed) results.catalog.name,
    ];
    final filters = state.filters;
    final hasMainOnlyFilters =
        filters.genre != null ||
        filters.language != null ||
        filters.dateFrom != null ||
        filters.dateTo != null;
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: state.isEmpty ? 16 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (failed.isNotEmpty)
            Row(
              children: [
                Expanded(child: Text('Не ответили: ${failed.join(', ')}', style: style)),
                TextButton(
                  onPressed: () => unawaited(
                    ref.read(searchControllerProvider.notifier).search(state.lastQuery),
                  ),
                  child: const Text('Повторить'),
                ),
              ],
            ),
          if (hasMainOnlyFilters && state.catalogs.any((results) => results.entries.isNotEmpty))
            Text('Жанр, язык и дата учитываются только на «$mainName»', style: style),
        ],
      ),
    );
  }
}
