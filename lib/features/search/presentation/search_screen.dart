import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/adaptive_context.dart';
import '../../../core/services/opds_service.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/search_query.dart';
import '../../../shared/widgets/book_card.dart';
import '../../../shared/widgets/book_list_item.dart';
import '../../../shared/widgets/whole_words_text.dart';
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
  final _searchFocus = FocusNode();
  final _genreController = TextEditingController();
  final _yearFromController = TextEditingController();
  final _yearToController = TextEditingController();
  Timer? _searchDebounce;
  Timer? _genreDebounce;
  bool _filtersExpanded = false;

  /// Result sections shown in full.
  final _expanded = <String>{};
  static const _collapsedCount = 5;
  static const _languages = {'ru': 'Русский', 'en': 'Английский'};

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
    _genreController.dispose();
    _yearFromController.dispose();
    _yearToController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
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

  void _setLanguageFilter(String? language) {
    final filters = ref.read(searchControllerProvider).filters;
    ref.read(searchControllerProvider.notifier).setFilters(filters.copyWith(language: language));
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _genreDebounce?.cancel();
    _genreController.clear();
    _yearFromController.clear();
    _yearToController.clear();
    ref.read(searchControllerProvider.notifier).setFilters(const SearchFilters());
  }

  void _setYears() {
    DateTime? year(TextEditingController controller) {
      final value = int.tryParse(controller.text);
      return value == null || value < 1000 ? null : DateTime(value);
    }

    final filters = ref.read(searchControllerProvider).filters;
    ref
        .read(searchControllerProvider.notifier)
        .setFilters(
          filters.copyWith(dateFrom: year(_yearFromController), dateTo: year(_yearToController)),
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
          focusNode: _searchFocus,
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
                      _searchFocus.requestFocus();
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
      useRootNavigator: true,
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
              label: Text(_languages[language] ?? language),
              onDeleted: () => _setLanguageFilter(null),
            ),
          if (filters.dateFrom case final from?)
            InputChip(
              label: Text('с ${from.year} года'),
              onDeleted: () {
                _yearFromController.clear();
                _setYears();
              },
            ),
          if (filters.dateTo case final to?)
            InputChip(
              label: Text('по ${to.year} год'),
              onDeleted: () {
                _yearToController.clear();
                _setYears();
              },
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
          'Язык',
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
            for (final MapEntry(key: code, value: name) in _languages.entries)
              FilterChip(
                label: Text(name),
                selected: filters.language == code,
                onSelected: (on) => _setLanguageFilter(on ? code : null),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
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
        const SizedBox(height: 10),
        Row(
          spacing: 8,
          children: [
            for (final (controller, label) in [
              (_yearFromController, 'Год от'),
              (_yearToController, 'Год до'),
            ])
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: InputDecoration(
                    labelText: label,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onChanged: (_) => _setYears(),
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
              title: WholeWordsText(author.name),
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
        if (results.entries.where((e) => matchesFilters(e, state.filters)).toList()
            case final entries
            when entries.isNotEmpty || results.entries.isNotEmpty && results.nextUrl != null) ...[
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

  /// Which sources did not answer and what the filters left.
  Widget _buildNotes(BuildContext context, SearchState state) {
    final mainName = ref.watch(opdsCatalogsProvider).first.name;
    final failed = [
      if (state.error != null) mainName,
      for (final results in state.catalogs)
        if (results.failed) results.catalog.name,
    ];
    final found = state.catalogs.expand((results) => results.entries);
    final areAllHidden =
        state.books.isEmpty &&
        found.isNotEmpty &&
        !found.any((entry) => matchesFilters(entry, state.filters));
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
          if (areAllHidden)
            Text('Под фильтры ничего не подошло. Ослабьте их или загрузите ещё.', style: style)
          else if (state.filters.hasFilters && found.isNotEmpty)
            Text(
              'Если источник не сообщает язык, жанр или год, книга остаётся в списке.',
              style: style,
            ),
        ],
      ),
    );
  }
}
