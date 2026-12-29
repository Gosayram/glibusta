import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/services/opds_service.dart';
import 'package:glibusta/features/search/data/composite_source.dart';
import 'package:glibusta/features/search/domain/book_source.dart';
import 'package:glibusta/features/search/presentation/search_controller.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:glibusta/shared/models/search_query.dart';

void main() {
  test('clearing results prevents a late search failure from overwriting state', () async {
    final source = _DelayedFailingBookSource();
    final container = ProviderContainer(
      overrides: [
        bookSourceProvider.overrideWithValue(source),
        opdsCatalogsProvider.overrideWithValue(const []),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(searchControllerProvider.notifier);
    final pendingSearch = controller.search('stale query');
    controller.clearResults();
    source.completeWithError(StateError('network failed'));

    await pendingSearch;

    final state = container.read(searchControllerProvider);
    expect(state.lastQuery, isEmpty);
    expect(state.error, isNull);
    expect(state.isLoading, isFalse);
  });

  test('authors are shown while the books are still loading', () async {
    final source = _DelayedFailingBookSource(
      authors: const [SearchAuthorResult(id: '1', name: 'A')],
    );
    final container = ProviderContainer(
      overrides: [
        bookSourceProvider.overrideWithValue(source),
        opdsCatalogsProvider.overrideWithValue(const []),
      ],
    );
    addTearDown(container.dispose);
    container.listen(searchControllerProvider, (_, _) {});

    unawaited(container.read(searchControllerProvider.notifier).search('query'));
    await pumpEventQueue();

    final state = container.read(searchControllerProvider);
    expect(state.authors, hasLength(1));
    expect(state.isLoading, isTrue);
  });

  test('keeps distinct recent searches when one query is repeated', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final source = _SuccessfulBookSource();
    final container = ProviderContainer(
      overrides: [
        bookSourceProvider.overrideWithValue(source),
        databaseProvider.overrideWithValue(database),
        opdsCatalogsProvider.overrideWithValue(const []),
      ],
    );
    addTearDown(database.close);
    addTearDown(container.dispose);

    final controller = container.read(searchControllerProvider.notifier);
    await controller.search('other');
    for (var i = 0; i < 8; i++) {
      await controller.search('repeated');
    }

    final rows = await database.select(database.searchHistory).get();
    expect(rows, hasLength(2));
    await controller.loadHistory();

    expect(container.read(searchControllerProvider).history, ['repeated', 'other']);
  });

  test('keeps successful results when saving search history fails', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    await database.close();
    final container = ProviderContainer(
      overrides: [
        bookSourceProvider.overrideWithValue(_SuccessfulBookSource()),
        databaseProvider.overrideWithValue(database),
        opdsCatalogsProvider.overrideWithValue(const []),
      ],
    );
    addTearDown(container.dispose);

    await container.read(searchControllerProvider.notifier).search('query');

    final state = container.read(searchControllerProvider);
    expect(state.books, isNotEmpty);
    expect(state.error, isNull);
    expect(state.isLoading, isFalse);
  });

  group('catalogues', () {
    const main = LibraryLink(name: 'Main', url: 'https://main.example.org');
    const good = LibraryLink(name: 'Good', url: 'https://good.example.org');
    const silent = LibraryLink(name: 'Silent', url: 'https://silent.example.org');
    const broken = LibraryLink(name: 'Broken', url: 'https://broken.example.org');

    late AppDatabase database;
    setUp(() => database = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => database.close());

    ProviderContainer containerWith(List<LibraryLink> catalogs, _FakeOpdsService service) {
      final container = ProviderContainer(
        overrides: [
          bookSourceProvider.overrideWithValue(
            _DelayedFailingBookSource()..completeWithError(StateError('main source is down')),
          ),
          databaseProvider.overrideWithValue(database),
          opdsCatalogsProvider.overrideWithValue([main, ...catalogs]),
          opdsServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);
      container.listen(searchControllerProvider, (_, _) {});
      return container;
    }

    test('a catalogue answers when the main source is down and another one is silent', () async {
      final service = _FakeOpdsService();
      final container = containerWith([good, silent], service);

      unawaited(container.read(searchControllerProvider.notifier).search('one'));
      await pumpEventQueue();

      final state = container.read(searchControllerProvider);
      expect(state.catalogs.first.entries.single.title, 'Good: one');
      expect(state.catalogs.last.isLoading, isTrue);
      expect(state.allFailed, isFalse);
      expect(service.asked, isNot(contains('Main')));
    });

    test('filters ask the catalogue of the main source and then work without network', () async {
      final service = _FakeOpdsService();
      final container = containerWith([good], service);
      final controller = container.read(searchControllerProvider.notifier)
        ..setFilters(const SearchFilters(language: 'ru'));

      await controller.search('one');
      expect(service.asked, ['Main', 'Good']);

      controller.setFilters(const SearchFilters(genre: 'x'));
      expect(service.asked, hasLength(2));
      expect(container.read(searchControllerProvider).catalogs, hasLength(2));

      controller.setFilters(const SearchFilters());
      await pumpEventQueue();
      expect(service.asked, ['Main', 'Good', 'Good']);
    });

    test('a filter hides only what the catalogue tells about', () {
      final feed = parseOpdsFeed('''
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:dc="http://purl.org/dc/terms/">
<entry><title>A</title><category term="sf" label="Научная Фантастика"/>
<dc:language>ru</dc:language><dc:issued>1987</dc:issued>
<link rel="http://opds-spec.org/acquisition" type="application/epub+zip" href="/a"/></entry>
<entry><title>B</title>
<link rel="http://opds-spec.org/acquisition" type="application/fb2+zip" href="/b"/></entry>
</feed>''', 'https://example.org/opds');
      String shown(SearchFilters filters) =>
          feed.entries.where((e) => matchesFilters(e, filters)).map((e) => e.title).join();

      expect(shown(const SearchFilters()), 'AB');
      expect(shown(const SearchFilters(language: 'ru', genre: 'фантастика')), 'AB');
      expect(shown(const SearchFilters(language: 'en')), 'B');
      expect(shown(const SearchFilters(genre: 'детектив')), 'B');
      expect(shown(SearchFilters(dateFrom: DateTime(1987), dateTo: DateTime(1987))), 'AB');
      expect(shown(SearchFilters(dateFrom: DateTime(1988))), 'B');
      expect(shown(SearchFilters(dateTo: DateTime(1986))), 'B');
      expect(shown(const SearchFilters(format: BookFormat.epub)), 'A');
    });

    test('a new search cancels the previous one', () async {
      final service = _FakeOpdsService();
      final container = containerWith([good, silent], service);
      final controller = container.read(searchControllerProvider.notifier);

      final first = controller.search('one');
      await pumpEventQueue();
      unawaited(controller.search('two'));
      await first;
      await pumpEventQueue();

      expect(service.silentTokens.first.isCancelled, isTrue);
      expect(service.silentTokens.last.isCancelled, isFalse);
      final entries = container.read(searchControllerProvider).catalogs.first.entries;
      expect(entries.map((entry) => entry.title), ['Good: two']);
    });

    test('it is an error only when no source answered', () async {
      final container = containerWith([broken], _FakeOpdsService());

      await container.read(searchControllerProvider.notifier).search('one');

      final state = container.read(searchControllerProvider);
      expect(state.catalogs.single.failed, isTrue);
      expect(state.allFailed, isTrue);
    });
  });
}

class _FakeOpdsService extends OpdsService {
  _FakeOpdsService() : super(Dio());

  final asked = <String>[];
  final silentTokens = <CancelToken>[];

  @override
  Future<OpdsFeed?> search(LibraryLink catalog, String query, {CancelToken? cancelToken}) async {
    asked.add(catalog.name);
    switch (catalog.name) {
      case 'Silent':
        silentTokens.add(cancelToken!);
        return Completer<OpdsFeed>().future;
      case 'Broken':
        throw const FormatException('not a feed');
    }
    return OpdsFeed(entries: [OpdsEntry(title: '${catalog.name}: $query')]);
  }
}

class _DelayedFailingBookSource extends BookSource {
  _DelayedFailingBookSource({this.authors = const []});

  final List<SearchAuthorResult> authors;
  final _books = Completer<SearchResultPage>();

  // Ignored here: with filters nobody asks this source.
  void completeWithError(Object error) => (_books..future.ignore()).completeError(error);

  @override
  Future<SearchResultPage> searchBooks(SearchQuery query, {CancelToken? cancelToken}) =>
      _books.future;

  @override
  Future<SearchAuthorsResultPage> searchAuthors(
    SearchQuery query, {
    CancelToken? cancelToken,
  }) async => SearchAuthorsResultPage(authors: authors);

  @override
  Future<BookDetails> getBookDetails(String bookId) => Future.error(UnimplementedError());

  @override
  Future<List<BookFormat>> getAvailableFormats(String bookId) async => const [];

  @override
  Future<String> getDownloadUrl(String bookId, BookFormat format) =>
      Future.error(UnimplementedError());
}

class _SuccessfulBookSource extends BookSource {
  @override
  Future<SearchResultPage> searchBooks(SearchQuery query, {CancelToken? cancelToken}) async {
    return SearchResultPage(
      books: [
        const Book(
          id: 'book',
          title: 'Book',
          authorIds: [],
          genreIds: [],
          description: null,
          coverUrl: null,
          publishDate: null,
          availableFormats: [],
          source: BookSourceInfo(sourceId: 'test', sourceUrl: 'https://example.com'),
        ),
      ],
      totalCount: 1,
      currentPage: query.page,
      totalPages: 1,
      hasNextPage: false,
    );
  }

  @override
  Future<SearchAuthorsResultPage> searchAuthors(
    SearchQuery query, {
    CancelToken? cancelToken,
  }) async => const SearchAuthorsResultPage(authors: []);

  @override
  Future<BookDetails> getBookDetails(String bookId) => Future.error(UnimplementedError());

  @override
  Future<List<BookFormat>> getAvailableFormats(String bookId) async => const [];

  @override
  Future<String> getDownloadUrl(String bookId, BookFormat format) =>
      Future.error(UnimplementedError());
}
