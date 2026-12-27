import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/adaptive_context.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/search_query.dart';
import '../../../shared/widgets/book_card.dart';
import '../../../shared/widgets/book_list_item.dart';
import 'search_controller.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialCategory});

  final String? initialCategory;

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

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _searchController,
          autofocus: true,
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
        if (state.isLoading) const LinearProgressIndicator(),
        if (state.error != null) _buildErrorCard(context, state),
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
    if (state.books.isEmpty && state.authors.isEmpty) {
      if (state.isLoading || state.error != null) return const SizedBox.shrink();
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

    final resultChildren = _buildResultChildren(context, state);

    return RefreshIndicator(
      onRefresh: () async {
        final query = ref.read(searchControllerProvider).lastQuery;
        if (query.isNotEmpty) {
          await ref.read(searchControllerProvider.notifier).search(query);
        }
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollEndNotification &&
              notification.metrics.pixels >= notification.metrics.maxScrollExtent - 200) {
            unawaited(ref.read(searchControllerProvider.notifier).loadMore());
          }
          return false;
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

  List<Widget> _buildResultChildren(BuildContext context, SearchState state) {
    final children = <Widget>[];

    if (state.authors.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Авторы',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      );
      for (final author in state.authors) {
        children.add(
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
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(context.push('/author/${author.id}')),
            ),
          ),
        );
      }
      children.add(const SizedBox(height: 8));
    }

    if (state.books.isNotEmpty) {
      if (state.authors.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Книги',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        );
      }
      if (context.isCompact) {
        for (final book in state.books) {
          children.add(
            BookListItem(
              book: book,
              onTap: () => unawaited(context.push('/reader/${book.id}')),
            ),
          );
        }
      } else {
        children.add(
          GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: context.isExpanded ? 220 : 180,
              mainAxisSpacing: 20,
              crossAxisSpacing: 16,
              childAspectRatio: 0.54,
            ),
            itemCount: state.books.length,
            itemBuilder: (context, index) {
              final book = state.books[index];
              return BookCard(
                key: ValueKey(book.id),
                book: book,
                onTap: () => unawaited(context.push('/reader/${book.id}')),
              );
            },
          ),
        );
      }
      if (state.hasMore) {
        children.add(
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      }
    }

    if (state.isLoading && state.books.isEmpty && state.authors.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return children;
  }
}
