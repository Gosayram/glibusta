import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:html/dom.dart' show Document, Element, Text;
import 'package:html/parser.dart' show parse;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/http/http_client.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/download_task.dart';
import '../../../shared/models/search_query.dart';
import '../domain/book_source.dart';
import 'flibusta_models.dart';

part 'flibusta_source.g.dart';

@riverpod
FlibustaHtmlSource flibustaSource(Ref ref) {
  final client = ref.watch(httpClientProvider);
  return FlibustaHtmlSource(client);
}

class FlibustaHtmlSource extends BookSource {
  final HttpClient client;
  final String sourceId;

  FlibustaHtmlSource(this.client) : sourceId = Uri.parse(client.dio.options.baseUrl).host;

  Dio get dio => client.dio;

  // ── BookSource interface ──────────────────────────────────────────────────

  @override
  Future<SearchResultPage> searchBooks(SearchQuery query, {CancelToken? cancelToken}) async {
    if (query.query.isEmpty) {
      return SearchResultPage(
        books: const [],
        totalCount: 0,
        currentPage: query.page,
        totalPages: 0,
        hasNextPage: false,
      );
    }
    final searchUrl = _buildSearchUrl(query);
    final html = await client.getWithMirror(searchUrl, cancelToken: cancelToken, cached: true);
    return _parseSearchResults(html, query);
  }

  @override
  Future<SearchAuthorsResultPage> searchAuthors(
    SearchQuery query, {
    CancelToken? cancelToken,
  }) async {
    if (query.query.isEmpty) {
      return const SearchAuthorsResultPage(authors: []);
    }
    final params = <String>[
      'ask=${Uri.encodeComponent(query.query)}',
      'page=${query.page}',
      'cha=on',
    ];
    final searchUrl = '/booksearch?${params.join('&')}';
    final html = await client.getWithMirror(searchUrl, cancelToken: cancelToken, cached: true);
    return parseAuthorSearchResults(html);
  }

  @override
  Future<BookDetails> getBookDetails(String bookId) async {
    final html = await client.getWithMirror('/b/$bookId', cached: true);
    return parseBookDetails(html, bookId);
  }

  @override
  Future<String> getDownloadUrl(String bookId, BookFormat format) async {
    return '${client.sites.first}/b/$bookId/${format.name}';
  }

  // ── Genre List ────────────────────────────────────────────────────────────

  Future<GenreListResponse> getGenreList({CancelToken? cancelToken}) async {
    final html = await client.getWithMirror('g', cancelToken: cancelToken, cached: true);
    return _parseGenreListResponse(html);
  }

  GenreListResponse _parseGenreListResponse(String html) {
    final doc = parse(html);
    final genres = <SearchGenreItem>[];
    final seen = <String>{};

    for (final a in doc.querySelectorAll('a[href^="/g/"]')) {
      final href = a.attributes['href'] ?? '';
      final id = href.replaceFirst('/g/', '');
      final name = a.text.trim();
      if (id.isNotEmpty && name.isNotEmpty && seen.add(id)) {
        genres.add(SearchGenreItem(id: id, name: name));
      }
    }

    return GenreListResponse(genres: genres);
  }

  // ── Genre Books ───────────────────────────────────────────────────────────

  Future<GenreBooksResponse> getGenreBooks(
    String genreId, {
    int page = 0,
    CancelToken? cancelToken,
  }) async {
    // A busy site gives a genre without books, and a mirror keeps that page for a while:
    // the other form of the address gets another copy.
    for (final address in ['g/$genreId?page=$page', 'g/$genreId?page=$page&order=t']) {
      final html = await client.getWithMirror(address, cancelToken: cancelToken, cached: true);
      final response = _parseGenreBooksResponse(html, genreId, page);
      if (response.books.isNotEmpty) return response;
    }
    HttpClient.forgetPages();
    throw HttpException(message: 'The site gave no books of the genre', url: 'g/$genreId');
  }

  GenreBooksResponse _parseGenreBooksResponse(String html, String genreId, int page) {
    final doc = parse(html);

    String name = '';
    final h1Tags = doc.querySelectorAll('h1');
    for (final h1 in h1Tags) {
      final text = h1.text.trim();
      if (text.isNotEmpty && text != 'Флибуста') {
        name = text;
        break;
      }
    }

    return GenreBooksResponse(
      id: genreId,
      name: name,
      books: parseBookItems(doc),
      hasMore: html.contains(RegExp('[?&;]page=${page + 1}\\b')),
    );
  }

  // ── Popular Books ─────────────────────────────────────────────────────────

  Future<OpdsBooksResponse> getPopularBooks({CancelToken? cancelToken}) async {
    final html = await client.getWithMirror('stat/b', cancelToken: cancelToken);
    final doc = parse(html);
    return OpdsBooksResponse(books: parseBookItems(doc));
  }

  // ── Recent Books ──────────────────────────────────────────────────────────

  Future<RecentBooksResponse> getRecentBooks({
    String? lang,
    String? type,
    CancelToken? cancelToken,
  }) async {
    final params = <String>[];
    if (lang != null) params.add('lang=$lang');
    if (type != null) params.add('type=$type');
    final url = 'new${params.isNotEmpty ? '?${params.join('&')}' : ''}';
    final html = await client.getWithMirror(url, cancelToken: cancelToken);
    return _parseRecentBooksResponse(html);
  }

  RecentBooksResponse _parseRecentBooksResponse(String html) =>
      RecentBooksResponse(books: parseBookItems(parse(html)));

  // ── Lists of books ────────────────────────────────────────────────────────

  /// The app is for Russian and English books; these letters are in neither. Books in
  /// the old Russian spelling have і too, but only before a vowel and in "міръ".
  static final _otherLanguage = RegExp(
    '[їєґўЇЄҐЎ]|(?<!м)і(?![аеёиіоуыэюяѣй])|мі(?![раеёиіоуыэюяѣй])',
  );

  @visibleForTesting
  static List<SearchBookItem> parseBookItems(Document doc) {
    final books = <SearchBookItem>[];
    final seen = <String>{};
    final main = doc.querySelector('#main') ?? doc.documentElement;

    for (final a in main?.querySelectorAll('a[href^="/b/"]') ?? const <Element>[]) {
      final id = _extractId(a.attributes['href'] ?? '', '/b/');
      final name = a.text.trim();
      // Only the first link is the title; the others are "read" and "download".
      if (id == null || name.isEmpty || !seen.add(id)) continue;
      if (_otherLanguage.hasMatch(name)) continue;
      books.add(SearchBookItem(id: id, name: name, authors: _authorsOf(a)));
    }
    return books;
  }

  /// The authors stand in the row of the book ("new", "popular") or in the heading
  /// above the books of one author (a genre).
  static List<SearchAuthorItem> _authorsOf(Element bookLink) {
    final row = bookLink.parent;
    Element? place;
    if (row != null && (row.localName == 'li' || row.className.startsWith('g-'))) {
      place = row;
    } else {
      place = bookLink.previousElementSibling;
      while (place != null && place.localName != 'h5') {
        place = place.previousElementSibling;
      }
    }
    return [
      for (final a in place?.querySelectorAll('a[href^="/a/"]') ?? const <Element>[])
        if (_extractId(a.attributes['href'] ?? '', '/a/') case final id?)
          if (a.text.trim() case final name when name.isNotEmpty)
            SearchAuthorItem(id: id, name: name),
    ];
  }

  // ── Author Detail ─────────────────────────────────────────────────────────

  Future<AuthorDetailResponse> getAuthorDetail(String authorId, {CancelToken? cancelToken}) async {
    final html = await client.getWithMirror('a/$authorId', cancelToken: cancelToken, cached: true);
    return parseAuthorDetail(html, authorId);
  }

  @visibleForTesting
  static AuthorDetailResponse parseAuthorDetail(String html, String authorId) {
    final doc = parse(html);

    String name = '';
    final h1Tags = doc.querySelectorAll('h1');
    for (final h1 in h1Tags) {
      final text = h1.text.trim();
      if (text.isNotEmpty && text != 'Флибуста') {
        name = text;
        break;
      }
    }

    String? avatarUrl;
    final divabio = doc.querySelector('#divabio');
    if (divabio != null) {
      for (final img in divabio.querySelectorAll('img')) {
        final src = img.attributes['src'] ?? '';
        if (src.contains('/ia/')) {
          avatarUrl = src;
          break;
        }
      }
    }

    String biography = '';
    if (divabio != null) {
      final parts = <String>[];
      for (final p in divabio.querySelectorAll('p')) {
        final text = p.text.trim();
        if (text.isNotEmpty && !text.startsWith('http')) {
          parts.add(text);
        }
      }
      biography = parts.join('\n\n');
    }

    Element? booksForm;
    for (final form in doc.querySelectorAll('form')) {
      final method = (form.attributes['method'] ?? '').toUpperCase();
      if (method == 'POST' && form.innerHtml.contains('/b/')) {
        booksForm = form;
        break;
      }
    }

    final seriesGroups = <AuthorSeriesGroup>[];
    final otherBooks = <AuthorBookItem>[];
    final allBooks = <SearchBookItem>[];
    final seenBookIds = <String>{};

    if (booksForm != null) {
      AuthorSeriesGroup? currentSeries;

      for (final child in booksForm.nodes) {
        if (child is! Element) continue;

        // The genres of a series are in the line of its name. A paragraph of
        // genres stands above books that are in no series.
        if (child.localName == 'p') currentSeries = null;

        if (child.localName == 'a') {
          final href = child.attributes['href'] ?? '';
          final seriesMatch = RegExp(r'^/s/(\d+)$').firstMatch(href);
          if (seriesMatch != null) {
            final seriesId = seriesMatch.group(1)!;
            final h8 = child.querySelector('span.h8');
            final seriesName = h8?.text.trim() ?? child.text.trim();

            final genres = <AuthorGenreItem>[];
            Element? sibling = child.nextElementSibling;
            while (sibling != null) {
              if (sibling.localName == 'br') break;
              if (sibling.localName == 'a') {
                final ghref = sibling.attributes['href'] ?? '';
                final gidMatch = RegExp(r'^/g/(\d+)$').firstMatch(ghref);
                if (gidMatch != null) {
                  genres.add(
                    AuthorGenreItem(
                      id: gidMatch.group(1)!,
                      name: sibling.text.trim(),
                    ),
                  );
                }
              }
              sibling = sibling.nextElementSibling;
            }

            currentSeries = AuthorSeriesGroup(
              id: seriesId,
              name: seriesName,
              genres: genres,
            );
            seriesGroups.add(currentSeries);
            continue;
          }

          final bookMatch = RegExp(r'^/b/(\d+)$').firstMatch(href);
          if (bookMatch != null) {
            final bookId = bookMatch.group(1)!;
            final bookName = child.text.trim();
            if (bookName.isEmpty) continue;

            double? rating;
            Element? prev = child.previousElementSibling;
            for (var k = 0; k < 10 && prev != null; k++) {
              if (prev.localName == 'svg') {
                final svgText = prev.text.trim();
                final r = double.tryParse(svgText);
                if (r != null && r > 0) rating = r;
                break;
              }
              prev = prev.previousElementSibling;
            }

            final formats = <String>[];
            Element? next = child.nextElementSibling;
            for (var k = 0; k < 15 && next != null; k++) {
              if (next.localName == 'br') break;
              if (next.localName == 'a') {
                final ahref = next.attributes['href'] ?? '';
                final fmtMatch = RegExp('^/b/$bookId/(\\w+)\$').firstMatch(ahref);
                if (fmtMatch != null) {
                  final fmt = fmtMatch.group(1)!;
                  if (fmt != 'read' && fmt != 'download' && fmt != 'mail' && fmt != 'complain') {
                    formats.add(fmt);
                  }
                }
              }
              next = next.nextElementSibling;
            }

            if (seenBookIds.add(bookId)) {
              final bookItem = SearchBookItem(id: bookId, name: bookName);
              allBooks.add(bookItem);
              (currentSeries?.books ?? otherBooks).add(
                AuthorBookItem(
                  id: bookId,
                  name: bookName,
                  index: currentSeries == null ? null : _numberBefore(child),
                  rating: rating,
                  formats: formats,
                ),
              );
            }
          }
        }
      }
    }

    if (allBooks.isEmpty) {
      final main = doc.querySelector('#main') ?? doc;
      for (final a in main.querySelectorAll('a[href^="/b/"]')) {
        final href = a.attributes['href'] ?? '';
        final id = _extractId(href, '/b/');
        final bookName = a.text.trim();
        if (id != null && bookName.isNotEmpty && seenBookIds.add(id)) {
          allBooks.add(SearchBookItem(id: id, name: bookName));
          otherBooks.add(AuthorBookItem(id: id, name: bookName));
        }
      }
    }

    return AuthorDetailResponse(
      id: authorId,
      name: name,
      avatarUrl: avatarUrl,
      biography: biography,
      seriesGroups: seriesGroups,
      otherBooks: otherBooks,
      books: allBooks,
    );
  }

  /// The place in the series: « - 2. » in the text before the link of the book.
  static int? _numberBefore(Element link) {
    final siblings = link.parentNode!.nodes;
    final at = siblings.indexOf(link);
    if (at < 1) return null;
    final match = RegExp(r'(\d{1,4})\.\s*$').firstMatch(siblings[at - 1].text ?? '');
    return match == null ? null : int.parse(match.group(1)!);
  }

  // ── Series Detail ─────────────────────────────────────────────────────────

  // ── Bookshelf (Polka) ─────────────────────────────────────────────────────

  // ── Messages ──────────────────────────────────────────────────────────────

  // ── User Profile ──────────────────────────────────────────────────────────

  // ── Recommendations ───────────────────────────────────────────────────────

  // ── Black/White List ──────────────────────────────────────────────────────

  // ── Tracker ───────────────────────────────────────────────────────────────

  // ── OPDS ──────────────────────────────────────────────────────────────────

  // ── Search Parsing Helpers ────────────────────────────────────────────────

  String _buildSearchUrl(SearchQuery query) {
    final params = <String>[];
    params.add('ask=${Uri.encodeComponent(query.query)}');
    params.add('page=${query.page}');
    params.add('chb=on');
    return '/booksearch?${params.join('&')}';
  }

  SearchResultPage _parseSearchResults(String html, SearchQuery query) {
    final document = parse(html);
    final books = <Book>[];

    final main = document.querySelector('#main');
    if (main == null) {
      return SearchResultPage(
        books: const [],
        totalCount: 0,
        currentPage: query.page,
        totalPages: 0,
        hasNextPage: false,
      );
    }

    Element? resultsUl;
    for (final ul in main.querySelectorAll('ul')) {
      final links = ul.querySelectorAll('a[href^="/b/"]');
      if (links.isNotEmpty) {
        resultsUl = ul;
        break;
      }
    }

    if (resultsUl != null) {
      final rawBase = client.dio.options.baseUrl;
      final base = rawBase.endsWith('/') ? rawBase.substring(0, rawBase.length - 1) : rawBase;

      for (final li in resultsUl.children) {
        if (li.localName != 'li') continue;
        final links = li.querySelectorAll('a');
        if (links.isEmpty) continue;

        final bookLink = links.first;
        final href = bookLink.attributes['href'] ?? '';
        final idMatch = RegExp(r'/b/(\d+)').firstMatch(href);
        if (idMatch == null) continue;

        final bookId = idMatch.group(1)!;
        final bookName = bookLink.text.trim();
        if (bookName.isEmpty) continue;

        final authorLinks = links.skip(1).where((a) {
          final h = a.attributes['href'] ?? '';
          return h.startsWith('/a/');
        });
        final authorNames = authorLinks
            .map((a) => a.text.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        final authorIds = authorLinks
            .map((a) {
              final h = a.attributes['href'] ?? '';
              final m = RegExp(r'/a/(\d+)').firstMatch(h);
              return m?.group(1) ?? '';
            })
            .where((id) => id.isNotEmpty)
            .toList();

        books.add(
          Book(
            id: bookId,
            title: bookName,
            authorIds: authorIds,
            authorNames: authorNames,
            genreIds: const [],
            description: null,
            coverUrl: null,
            publishDate: null,
            availableFormats: const [],
            source: BookSourceInfo(sourceId: sourceId, sourceUrl: '$base/b/$bookId'),
          ),
        );
      }
    }

    final pageInfo = _parsePagination(document);
    final totalCount = _parseTotalCount(document);
    final hasNextPage = pageInfo['has_next'] as bool? ?? false;

    return SearchResultPage(
      books: books,
      totalCount: totalCount ?? books.length,
      currentPage: query.page,
      totalPages: pageInfo['total_pages'] as int? ?? 1,
      hasNextPage: hasNextPage,
    );
  }

  @visibleForTesting
  SearchAuthorsResultPage parseAuthorSearchResults(String html) {
    final document = parse(html);
    final authors = <SearchAuthorResult>[];

    final main = document.querySelector('#main');
    if (main == null) {
      return const SearchAuthorsResultPage(authors: []);
    }

    Element? resultsUl;
    for (final ul in main.querySelectorAll('ul')) {
      // In the list of books every book has a link to its author.
      if (ul.querySelector('a[href^="/a/"]') != null &&
          ul.querySelector('a[href^="/b/"]') == null) {
        resultsUl = ul;
        break;
      }
    }

    if (resultsUl != null) {
      for (final li in resultsUl.children) {
        if (li.localName != 'li') continue;
        final link = li.querySelector('a[href^="/a/"]');
        if (link == null) continue;
        final href = link.attributes['href'] ?? '';
        final idMatch = RegExp(r'/a/(\d+)').firstMatch(href);
        if (idMatch == null) continue;
        final id = idMatch.group(1)!;
        final name = link.text.trim();
        if (name.isNotEmpty) {
          authors.add(SearchAuthorResult(id: id, name: name));
        }
      }
    }

    return SearchAuthorsResultPage(authors: authors);
  }

  Map<String, dynamic> _parsePagination(Document document) {
    final pager = document.querySelector('div.item-list .pager');
    if (pager == null) {
      return {'total_pages': 1, 'has_next': false, 'has_previous': false};
    }

    final pagerItems = pager.querySelectorAll('[class*="pager-current"], [class*="pager-item"]');
    final hasNext = pager.querySelector('.pager-next') != null;
    final hasPrevious = pager.querySelector('.pager-previous') != null;

    int totalPages = 1;
    for (final item in pagerItems) {
      final text = item.text.trim();
      final pageNum = int.tryParse(text);
      if (pageNum != null && pageNum > totalPages) {
        totalPages = pageNum;
      }
    }

    return {
      'total_pages': totalPages,
      'has_next': hasNext,
      'has_previous': hasPrevious,
    };
  }

  int? _parseTotalCount(Document document) {
    final h3 = document.querySelector('h3');
    if (h3 == null) return null;
    final text = h3.text;
    final match = RegExp(r'из\s+(\d+)').firstMatch(text);
    return match != null ? int.tryParse(match.group(1) ?? '') : null;
  }

  /// "Анна Каренина (fb2)"
  static final _fileTypeInTitle = RegExp(
    r'\s*\((fb2|epub|mobi|pdf|djvu|docx?|rtf|txt|html?|chm)\)$',
    caseSensitive: false,
  );

  /// Links to the authors of the book. They stand between its title and the next
  /// heading; the menu and the comments below link to authors and readers too.
  /// Translators stand in brackets: "Автор (перевод: Переводчик)".
  @visibleForTesting
  static List<Element> bookAuthorLinks(Document document) {
    final links = <Element>[];
    var inBook = false;
    for (final e in document.querySelectorAll('h1, h2, a')) {
      if (e.localName == 'h1') {
        inBook = e.text.trim().isNotEmpty && e.text.trim() != 'Флибуста';
      } else if (e.localName == 'h2') {
        if (inBook) break;
      } else if (inBook && RegExp(r'^/a/\d+$').hasMatch(e.attributes['href'] ?? '')) {
        links.add(e);
      }
    }
    final authors = links.where((link) => !_isInBrackets(link)).toList();
    return authors.isEmpty ? links : authors;
  }

  static bool _isInBrackets(Element link) {
    final before = link.parentNode!.nodes
        .takeWhile((node) => node != link)
        .whereType<Text>()
        .map((node) => node.text)
        .join();
    return before.lastIndexOf('(') > before.lastIndexOf(')');
  }

  /// The text up to the next heading: paragraphs, or bare text in older books.
  static String _annotationAfter(Element heading) {
    final text = StringBuffer();
    var isAfterRule = false;
    for (final node in heading.parentNode!.nodes.skipWhile((node) => node != heading).skip(1)) {
      if (node is Element) {
        if (node.localName == 'h2') break;
        if (node.localName == 'hr') isAfterRule = true;
        // A signed-in reader gets the review form in the same place.
        if (node.localName == 'script' || node.localName == 'form') continue;
        if (node.querySelector('form') != null) continue;
        final isBlock = node.localName == 'p' || node.localName == 'div';
        if (isAfterRule && !isBlock) continue;
        for (final br in node.querySelectorAll('br')) {
          br.replaceWith(Text('\u0001'));
        }
        text.write(isBlock || node.localName == 'br' ? '\u0001${node.text}\u0001' : node.text);
      } else if (node is Text && !isAfterRule) {
        text.write(node.text);
      }
    }
    final lines = [
      for (final line in '$text'.replaceAll(RegExp(r'\s+'), ' ').split('\u0001'))
        if (line.trim().isNotEmpty) line.trim(),
    ].join('\n');
    return lines.toLowerCase() == 'отсутствует' ? '' : lines;
  }

  @visibleForTesting
  BookDetails parseBookDetails(String html, String bookId) {
    final document = parse(html);

    String title = '';
    final h1Tags = document.querySelectorAll('h1');
    for (final h1 in h1Tags) {
      final text = h1.text.trim();
      if (text.isNotEmpty && text != 'Флибуста') {
        title = text.replaceFirst(_fileTypeInTitle, '');
        break;
      }
    }

    String description = '';
    for (final h2 in document.querySelectorAll('h2')) {
      if (h2.text.contains('Аннотация')) {
        description = _annotationAfter(h2);
        break;
      }
    }

    final coverImg = document.querySelector('img[src*="cover"]');
    final coverUrl = coverImg?.attributes['src'];

    final authorElements = bookAuthorLinks(document);
    final authors = authorElements.map((a) => a.text.trim()).where((t) => t.isNotEmpty).toList();
    final authorIds = authorElements
        .map((a) {
          final m = RegExp(r'/a/(\d+)').firstMatch(a.attributes['href'] ?? '');
          return m?.group(1) ?? '';
        })
        .where((id) => id.isNotEmpty)
        .toList();

    final genreElements = document.querySelectorAll('a[href^="/g/"]');
    final genreIds = genreElements
        .map((g) {
          final href = g.attributes['href'] ?? '';
          return href.replaceFirst('/g/', '');
        })
        .where((id) => id.isNotEmpty)
        .toList();

    final formats = <BookFormat>[];
    final downloadUrls = <String>[];
    final seenFormats = <String>{};
    final formatLinks = document.querySelectorAll('a[href^="/b/$bookId/"]');
    for (final link in formatLinks) {
      final href = link.attributes['href'] ?? '';
      final fmtMatch = RegExp(r'/b/\d+/(\w+)').firstMatch(href);
      if (fmtMatch != null) {
        final fmt = fmtMatch.group(1)!;
        if (fmt == 'read' || fmt == 'download' || fmt == 'mail' || fmt == 'complain') continue;
        final format = _parseFormat(fmt);
        if (format != null && seenFormats.add(fmt)) {
          formats.add(format);
        }
        if (!downloadUrls.contains(href)) {
          downloadUrls.add(href);
        }
      }
    }

    // A signed-in reader gets a list of formats instead of a link to each, and a book that
    // the site keeps in one format has only a link "(скачать pdf)".
    final download = document.querySelector('a[href="/b/$bookId/download"]');
    if (formats.isEmpty && download != null) {
      for (final name in [
        ?RegExp(r'скачать\s+(\w+)').firstMatch(download.text)?.group(1),
        for (final option in document.querySelectorAll('#useropt option'))
          option.attributes['value'] ?? '',
      ]) {
        final format = _parseFormat(name);
        if (format == null || !seenFormats.add(name)) continue;
        formats.add(format);
        downloadUrls.add('/b/$bookId/$name');
      }
    }

    // The site answers with its common page when it has no such book.
    if (authors.isEmpty && formats.isEmpty) {
      throw const FormatException('Нет такой книги');
    }

    final rawBase = client.dio.options.baseUrl;
    final base = rawBase.endsWith('/') ? rawBase.substring(0, rawBase.length - 1) : rawBase;

    final book = Book(
      id: bookId,
      title: title,
      authorIds: authorIds,
      authorNames: authors,
      genreIds: genreIds,
      description: description.isNotEmpty ? description : null,
      coverUrl: coverUrl != null && coverUrl.isNotEmpty
          ? (coverUrl.startsWith('http') ? coverUrl : '${client.sites.first}$coverUrl')
          : null,
      publishDate: null,
      availableFormats: formats,
      source: BookSourceInfo(sourceId: sourceId, sourceUrl: '$base/b/$bookId'),
    );

    return BookDetails(
      book: book,
      description: description.isNotEmpty ? description : null,
      availableFormats: formats,
      downloadUrls: downloadUrls.map((u) => u.startsWith('/') ? '$base$u' : u).toList(),
    );
  }

  BookFormat? _parseFormat(String fmt) {
    switch (fmt.toLowerCase()) {
      case 'fb2':
        return BookFormat.fb2;
      case 'epub':
        return BookFormat.epub;
      case 'txt':
        return BookFormat.txt;
      case 'pdf':
        return BookFormat.pdf;
      case 'mobi':
      case 'azw':
        return BookFormat.mobi;
      case 'azw3':
        return BookFormat.azw3;
      case 'prc':
        return BookFormat.prc;
      case 'djvu':
        return BookFormat.djvu;
      case 'rtf':
        return BookFormat.rtf;
      default:
        return null;
    }
  }

  // ── Common Helpers ────────────────────────────────────────────────────────

  static String? _extractId(String href, String prefix) {
    if (!href.startsWith(prefix)) return null;
    final remainder = href.substring(prefix.length);
    final match = RegExp(r'^(\d+)').firstMatch(remainder);
    return match?.group(1);
  }
}
