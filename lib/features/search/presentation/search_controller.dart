import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Expression, OrderingTerm;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/http/http_client.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/services/opds_service.dart';
import '../../../core/theme/app_duration.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/search_query.dart';
import '../data/composite_source.dart';
import '../domain/book_source.dart';

part 'search_controller.g.dart';
part 'search_controller.freezed.dart';

@riverpod
class SearchControllerNotifier extends _$SearchControllerNotifier {
  CancelToken? _currentToken;
  CancelToken? _authorToken;
  CancelToken? _catalogToken;
  var _requestGeneration = 0;
  AppLogger get _logger => ref.read(appLoggerProvider);

  @override
  SearchState build() {
    ref.onDispose(() {
      _currentToken?.cancel();
      _currentToken = null;
      _authorToken?.cancel();
      _authorToken = null;
      _catalogToken?.cancel();
      _catalogToken = null;
    });
    return const SearchState();
  }

  BookSource get _source => ref.read(bookSourceProvider);

  bool _isCurrentRequest(int generation) => ref.mounted && generation == _requestGeneration;

  Future<void> search(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) {
      clearResults();
      return;
    }

    _logger.info('Searching: "$normalized"', name: 'Search');

    _currentToken?.cancel();
    _authorToken?.cancel();
    final generation = ++_requestGeneration;
    _currentToken = CancelToken();
    _authorToken = CancelToken();
    state = state.copyWith(
      isLoading: true,
      lastQuery: normalized,
      error: null,
    );
    // The search page of the main source knows no filters and tells nothing about
    // its books; the catalogue of the same source does.
    if (state.filters.hasFilters) {
      state = state.copyWith(
        books: const [],
        authors: const [],
        isLoading: false,
        hasMore: false,
      );
      return _searchCatalogs(normalized);
    }
    await (_searchMainSource(normalized, generation), _searchCatalogs(normalized)).wait;
  }

  Future<void> _searchMainSource(String normalized, int generation) async {
    final localAuthorToken = _authorToken;
    final searchQuery = SearchQuery(
      query: normalized,
      filters: state.filters,
    );

    try {
      final bookToken = CancelToken();
      _currentToken = bookToken;

      Object? bookError;
      Object? authorError;
      var booksShown = const <Book>[];
      var authorsShown = const <SearchAuthorResult>[];

      // Both at once, and what comes first is shown first.
      Future<SearchResultPage> loadBooks() async {
        try {
          final result = await _source.searchBooks(searchQuery, cancelToken: bookToken);
          if (_isCurrentRequest(generation) && result.books.isNotEmpty) {
            booksShown = result.books;
            state = state.copyWith(books: result.books, authors: authorsShown);
          }
          return result;
        } on Object catch (e) {
          if (isCancellation(e)) rethrow;
          bookError = e;
          _logger.warning('Book search failed: $e', name: 'Search', error: e);
          return SearchResultPage(
            books: const [],
            totalCount: 0,
            currentPage: searchQuery.page,
            totalPages: 0,
            hasNextPage: false,
          );
        }
      }

      Future<SearchAuthorsResultPage> loadAuthors() async {
        try {
          final result = await _source.searchAuthors(searchQuery, cancelToken: localAuthorToken);
          if (_isCurrentRequest(generation) && result.authors.isNotEmpty) {
            authorsShown = result.authors;
            state = state.copyWith(books: booksShown, authors: result.authors);
          }
          return result;
        } on Object catch (e) {
          if (isCancellation(e)) rethrow;
          authorError = e;
          _logger.warning('Author search failed: $e', name: 'Search', error: e);
          return const SearchAuthorsResultPage(authors: []);
        }
      }

      final (bookResult, authorResult) = await (loadBooks(), loadAuthors()).wait;

      if (!_isCurrentRequest(generation)) return;

      final searchError = bookError ?? authorError;
      if (bookResult.books.isEmpty && authorResult.authors.isEmpty && searchError != null) {
        state = state.copyWith(
          isLoading: false,
          error: searchError.toString(),
          books: const [],
          authors: const [],
        );
        return;
      }

      if (!_isCurrentRequest(generation)) return;
      _logger.info(
        'Search returned ${bookResult.books.length} books, ${authorResult.authors.length} authors',
        name: 'Search',
      );
      state = state.copyWith(
        books: bookResult.books,
        authors: authorResult.authors,
        isLoading: false,
        hasMore: bookResult.hasNextPage,
        currentPage: bookResult.currentPage,
        error: bookError != null && bookResult.books.isEmpty ? bookError.toString() : null,
      );
      if (bookResult.books.isNotEmpty || authorResult.authors.isNotEmpty) {
        await _rememberSearch(normalized);
      }
    } on Object catch (e, st) {
      // A cancelled search is always followed by another one or by a reset.
      if (!_isCurrentRequest(generation)) return;
      _logger.severe('Search failed: $e', name: 'Search', error: e, st: st);
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Asks every catalogue at once; each one has its own time limit and shows its
  /// books as soon as it answers.
  Future<void> _searchCatalogs(String query) async {
    _catalogToken?.cancel();
    final token = _catalogToken = CancelToken();
    // The first catalogue is the main source, which has its own search.
    final catalogs = ref.read(opdsCatalogsProvider).skip(state.filters.hasFilters ? 0 : 1).toList();
    state = state.copyWith(catalogs: [for (final catalog in catalogs) CatalogResults(catalog)]);
    await Future.wait([
      for (var i = 0; i < catalogs.length; i++)
        _loadCatalog(
          i,
          token,
          (service, cancel) => service.search(catalogs[i], query, cancelToken: cancel),
        ),
    ]);
    if (token.isCancelled || !ref.mounted) return;
    if (state.catalogs.any((results) => results.entries.isNotEmpty)) await _rememberSearch(query);
  }

  /// The next page of the catalogue number [index].
  Future<void> loadMoreFromCatalog(int index) async {
    final token = _catalogToken;
    final results = state.catalogs[index];
    final nextUrl = results.nextUrl;
    final query = state.lastQuery;
    if (token == null || nextUrl == null || results.isLoading) return;
    _setCatalog(index, results.copyWith(isLoading: true, failed: false));
    await _loadCatalog(
      index,
      token,
      (service, cancel) async =>
          onlyMatching(await service.fetchFeed(nextUrl, cancelToken: cancel), query),
    );
  }

  Future<void> _loadCatalog(
    int index,
    CancelToken searchToken,
    Future<OpdsFeed?> Function(OpdsService service, CancelToken cancelToken) load,
  ) async {
    final requestToken = CancelToken();
    unawaited(searchToken.whenCancel.then((_) => requestToken.cancel()));
    OpdsFeed? feed;
    var failed = false;
    try {
      feed = await Future.any([
        load(ref.read(opdsServiceProvider), requestToken).timeout(AppDuration.catalogSearch),
        // Dio may still be connecting: a new search does not wait for it.
        searchToken.whenCancel.then((_) => null),
      ]);
    } on Object catch (e) {
      failed = true;
      requestToken.cancel();
      // Only the number and the kind of error: the text may contain the address.
      if (!searchToken.isCancelled) {
        final reason = e is DioException
            ? '${e.type.name} ${e.response?.statusCode ?? e.error.runtimeType}'
            : '${e.runtimeType}';
        _logger.warning('Catalogue ${index + 1} failed: $reason', name: 'Search');
      }
    }
    if (searchToken.isCancelled || !ref.mounted) return;
    final results = state.catalogs[index];
    _setCatalog(
      index,
      results.copyWith(
        entries: [...results.entries, ...?feed?.entries],
        nextUrl: failed ? results.nextUrl : feed?.nextUrl,
        isLoading: false,
        failed: failed,
        hasSearch: failed || feed != null,
      ),
    );
  }

  void _setCatalog(int index, CatalogResults results) {
    state = state.copyWith(catalogs: [...state.catalogs]..[index] = results);
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore || state.lastQuery.isEmpty) return;

    final nextPage = state.currentPage + 1;
    _logger.info('Loading more: page $nextPage', name: 'Search');

    state = state.copyWith(isLoading: true);

    final searchQuery = SearchQuery(
      query: state.lastQuery,
      page: nextPage,
      filters: state.filters,
    );
    _currentToken?.cancel();
    _authorToken?.cancel();
    _currentToken = CancelToken();
    final generation = ++_requestGeneration;

    try {
      final result = await _source.searchBooks(searchQuery, cancelToken: _currentToken);
      if (!_isCurrentRequest(generation)) return;
      _logger.info('Load more returned ${result.books.length} results', name: 'Search');
      state = state.copyWith(
        books: [...state.books, ...result.books],
        isLoading: false,
        hasMore: result.hasNextPage,
        currentPage: result.currentPage,
        error: null,
      );
    } on Object catch (e, st) {
      if (isCancellation(e)) return;
      if (!_isCurrentRequest(generation)) return;
      _logger.severe('Load more failed: $e', name: 'Search', error: e, st: st);
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void setFilters(SearchFilters filters) {
    // Filters apply to what the catalogues already sent.
    if (filters.hasFilters == state.filters.hasFilters) {
      state = state.copyWith(filters: filters);
      return;
    }
    final query = state.lastQuery;
    state = state.copyWith(
      filters: filters,
      books: const [],
      authors: const [],
      catalogs: const [],
      isLoading: false,
      hasMore: false,
      currentPage: 0,
      error: null,
    );

    if (query.isNotEmpty) {
      unawaited(search(query));
    }
  }

  Future<void> loadHistory() async {
    final db = ref.read(databaseProvider);
    final rows =
        await (db.select(db.searchHistory)
              ..orderBy([
                (table) => OrderingTerm.desc(table.searchedAt),
                (table) => OrderingTerm.desc(table.id),
              ])
              ..limit(8))
            .get();
    if (!ref.mounted) return;
    state = state.copyWith(
      history: rows
          .map((row) => row.query.trim())
          .where((query) => query.isNotEmpty)
          .toSet()
          .toList(),
    );
  }

  Future<void> _rememberSearch(String query) async {
    try {
      await _saveSearch(query);
    } on Object catch (e, st) {
      _logger.warning('Failed to save search history: $e', name: 'Search', error: e, st: st);
    }
  }

  Future<void> _saveSearch(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return;

    final db = ref.read(databaseProvider);
    await db.transaction(() async {
      await (db.delete(db.searchHistory)..where(
            (table) => Expression.and([
              table.query.equals(normalized),
              table.type.equals('online'),
            ]),
          ))
          .go();
      await db
          .into(db.searchHistory)
          .insert(
            SearchHistoryCompanion.insert(
              query: normalized,
              type: 'online',
            ),
          );
    });

    if (!ref.mounted) return;
    await loadHistory();
  }

  Future<void> clearHistory() async {
    final db = ref.read(databaseProvider);
    await db.delete(db.searchHistory).go();
    if (!ref.mounted) return;
    state = state.copyWith(history: const []);
  }

  void clearResults() {
    _requestGeneration++;
    _currentToken?.cancel();
    _currentToken = null;
    _authorToken?.cancel();
    _authorToken = null;
    _catalogToken?.cancel();
    _catalogToken = null;
    state = state.copyWith(
      books: const [],
      authors: const [],
      catalogs: const [],
      isLoading: false,
      error: null,
      hasMore: false,
      lastQuery: '',
    );
  }
}

/// What one catalogue answered to the current search.
@freezed
abstract class CatalogResults with _$CatalogResults {
  const factory CatalogResults(
    LibraryLink catalog, {
    @Default([]) List<OpdsEntry> entries,
    String? nextUrl,
    @Default(true) bool isLoading,
    @Default(false) bool failed,
    @Default(true) bool hasSearch,
  }) = _CatalogResults;
}

@freezed
abstract class SearchState with _$SearchState {
  const factory SearchState({
    @Default([]) List<Book> books,
    @Default([]) List<SearchAuthorResult> authors,
    @Default([]) List<CatalogResults> catalogs,

    /// The main source is still loading; the catalogues have their own flag.
    @Default(false) bool isLoading,

    /// The main source failed.
    String? error,
    @Default(false) bool hasMore,
    @Default(0) int currentPage,
    @Default('') String lastQuery,
    @Default([]) List<String> history,
    @Default(SearchFilters()) SearchFilters filters,
  }) = _SearchState;

  const SearchState._();

  bool get isSearching => isLoading || catalogs.any((results) => results.isLoading);

  bool get isEmpty =>
      books.isEmpty && authors.isEmpty && catalogs.every((results) => results.entries.isEmpty);

  /// No source answered, so there is nothing to say about the query itself.
  bool get allFailed =>
      (error != null || filters.hasFilters && catalogs.isNotEmpty) &&
      !isSearching &&
      isEmpty &&
      catalogs.every((results) => results.failed || !results.hasSearch);
}

/// What the catalogue does not tell about a book does not hide it: many know only
/// the title, and formats are often listed on the page of the book.
bool matchesFilters(OpdsEntry entry, SearchFilters filters) {
  final genre = filters.genre?.trim().toLowerCase() ?? '';
  final language = filters.language ?? '';
  final from = filters.dateFrom?.year;
  final to = filters.dateTo?.year;
  final year = entry.year;
  return (filters.format == null ||
          entry.downloads.isEmpty ||
          entry.downloads.containsKey(filters.format)) &&
      (entry.genres.isEmpty || entry.genres.any((g) => g.toLowerCase().contains(genre))) &&
      (entry.language?.startsWith(language) ?? true) &&
      (year == null || (from == null || year >= from) && (to == null || year <= to));
}
