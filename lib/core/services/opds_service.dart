import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';

import '../../shared/models/book.dart';
import '../config/app_settings.dart';
import '../encoding/encoding_detection.dart';
import '../http/http_client.dart';

/// A library from the environment: an OPDS catalogue or a site for the browser.
class LibraryLink {
  const LibraryLink({required this.name, required this.url, this.searchTemplate});

  final String name;
  final String url;

  /// Search address with `{searchTerms}`, for catalogues that do not announce one.
  final String? searchTemplate;

  String get host => Uri.parse(url).host.replaceFirst('www.', '');
}

/// Parses `Name|url|search template,Name|url`; broken items are skipped.
List<LibraryLink> parseLibraryLinks(String raw) {
  final links = <LibraryLink>[];
  for (final item in raw.split(',')) {
    final parts = item.split('|').map((part) => part.trim()).toList();
    if (parts.length < 2) continue;
    final uri = Uri.tryParse(parts[1]);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http')) || uri.host.isEmpty) {
      continue;
    }
    links.add(
      LibraryLink(
        name: parts[0].isEmpty ? uri.host : parts[0],
        url: parts[1],
        searchTemplate: parts.length > 2 && parts[2].isNotEmpty ? parts[2] : null,
      ),
    );
  }
  return links;
}

class OpdsEntry {
  const OpdsEntry({
    required this.title,
    this.author,
    this.coverUrl,
    this.sectionUrl,
    this.downloads = const {},
    this.language,
    this.year,
    this.genres = const [],
  });

  final String title;
  final String? author;
  final String? coverUrl;

  /// Feed behind this entry, when it is a section and not a book.
  final String? sectionUrl;
  final Map<BookFormat, String> downloads;

  /// Null or empty when the catalogue does not tell.
  final String? language;
  final int? year;
  final List<String> genres;
}

class OpdsFeed {
  const OpdsFeed({
    required this.entries,
    this.nextUrl,
    this.searchTemplate,
    this.searchDescriptionUrl,
  });

  final List<OpdsEntry> entries;
  final String? nextUrl;
  final String? searchTemplate;

  /// OpenSearch document that holds the template when the feed itself does not.
  final String? searchDescriptionUrl;
}

const _notFeed = FormatException('Это не OPDS-каталог');

/// Parses an OPDS feed; addresses in it are resolved against [feedUrl].
OpdsFeed parseOpdsFeed(String body, String feedUrl) {
  // One catalogue prints server output after the feed, which breaks the parser.
  const closing = '</feed>';
  final end = body.lastIndexOf(closing);
  final XmlElement root;
  try {
    root = XmlDocument.parse(end < 0 ? body : body.substring(0, end + closing.length)).rootElement;
  } on Exception {
    throw _notFeed;
  }
  if (root.name.local != 'feed') throw _notFeed;

  String? nextUrl;
  String? searchTemplate;
  String? searchDescriptionUrl;
  for (final link in root.findElements('link')) {
    final href = link.getAttribute('href') ?? '';
    switch (link.getAttribute('rel')) {
      case 'next':
        nextUrl = _resolve(feedUrl, href);
      case 'search' when href.contains('{searchTerms}'):
        searchTemplate ??= _resolveTemplate(feedUrl, href);
      case 'search':
        searchDescriptionUrl ??= _resolve(feedUrl, href);
    }
  }

  return OpdsFeed(
    entries: [for (final entry in root.findElements('entry')) ?_parseEntry(entry, feedUrl)],
    nextUrl: nextUrl,
    searchTemplate: searchTemplate,
    searchDescriptionUrl: searchDescriptionUrl,
  );
}

/// Reads a library site without OPDS that keeps its pages at `/genre/N`, `/book/N`,
/// `/author/N`, `/series/N` and its files at `/download/.../<format>`.
OpdsFeed parseHtmlLibrary(String body, String pageUrl) {
  final document = html.parse(body);
  final form = document.querySelector('form[method="post"][action]');
  final searchField = form?.querySelector('input[type="text"]')?.attributes['name'];
  if (form == null || searchField == null || document.querySelector('a[href*="/genre/"]') == null) {
    throw _notFeed;
  }
  final searchAction = _resolve(pageUrl, form.attributes['action']!);
  final searchTemplate = searchAction == null
      ? null
      : '$searchAction$_postMarker$searchField={searchTerms}';

  final downloads = <BookFormat, String>{};
  for (final link in document.querySelectorAll('a[href*="/download/"]')) {
    final url = _resolve(pageUrl, link.attributes['href']!);
    final format = BookFormat.values.asNameMap()[url?.split('/').last];
    if (url != null && format != null && format != BookFormat.pdf) {
      downloads.putIfAbsent(format, () => url);
    }
  }
  if (downloads.isNotEmpty) {
    final cover = document.querySelector('img[src*="/cover."]')?.attributes['src'];
    return OpdsFeed(
      searchTemplate: searchTemplate,
      entries: [
        OpdsEntry(
          title: document.querySelector('h2')?.text.trim() ?? 'Без названия',
          author: document.querySelector('a[href*="/author/"]')?.text.trim(),
          coverUrl: cover == null ? null : _resolve(pageUrl, cover),
          downloads: downloads,
        ),
      ],
    );
  }

  // The genre menu comes before the search form on every page: it is the content
  // of the home page and noise on the others.
  final isHome = Uri.parse(pageUrl).path.length < 2;
  final kinds = RegExp(isHome ? r'/(genre)/\d+$' : r'/(book|author|series)/\d+$');
  final entries = <String, OpdsEntry>{};
  String? bookUrl;
  var isContent = isHome;
  for (final element in document.querySelectorAll('form, a[href]')) {
    if (element == form) isContent = true;
    if (!isContent || element == form) continue;
    final url = _resolve(pageUrl, element.attributes['href'] ?? '');
    final kind = url == null ? null : kinds.firstMatch(url)?.group(1);
    if (url == null || kind == null) continue;
    final text = element.text.trim();

    final book = entries[bookUrl];
    if (kind == 'author' && book != null && book.author == null) {
      entries[bookUrl!] = OpdsEntry(
        title: book.title,
        author: text,
        coverUrl: book.coverUrl,
        sectionUrl: bookUrl,
      );
      continue;
    }
    if (kind == 'book') bookUrl = url;
    final title = element.attributes['title'] ?? text;
    if (title.isEmpty || entries.containsKey(url)) continue;
    final cover =
        element.querySelector('img')?.attributes['src'] ??
        RegExp(r'url\(([^)]+)\)').firstMatch(element.parent?.attributes['style'] ?? '')?.group(1);
    entries[url] = OpdsEntry(
      title: title,
      coverUrl: cover == null ? null : _resolve(pageUrl, cover),
      sectionUrl: url,
    );
  }

  final next = document.querySelector('.pagebut_pr')?.nextElementSibling?.attributes['href'];
  return OpdsFeed(
    entries: entries.values.toList(),
    nextUrl: next == null ? null : _resolve(pageUrl, next),
    searchTemplate: searchTemplate,
  );
}

/// Separates the address from the form data when a search only accepts POST.
const _postMarker = '#post:';

/// `?book_id=&format=fb2`: the catalogue has lost the number of the book.
final _emptyId = RegExp(r'[?&][^=&]*id=(&|$)', caseSensitive: false);

final _downloadCount = RegExp(r'\s+[-–—]\s+\d+\s+(скачивани\S*|downloads?)$', caseSensitive: false);

/// Null for a book that has only broken links.
OpdsEntry? _parseEntry(XmlElement entry, String feedUrl) {
  String? cover;
  String? thumbnail;
  String? sectionUrl;
  var hasBrokenLink = false;
  final downloads = <BookFormat, String>{};

  for (final link in entry.findElements('link')) {
    final rel = link.getAttribute('rel') ?? '';
    final type = (link.getAttribute('type') ?? '').toLowerCase();
    final url = _resolve(feedUrl, link.getAttribute('href') ?? '');
    if (url == null) continue;

    if (type.startsWith('image/')) {
      if (rel.contains('thumbnail')) {
        thumbnail ??= url;
      } else {
        cover ??= url;
      }
    } else if (type.contains('atom+xml')) {
      if (!const {'related', 'self', 'alternate'}.contains(rel)) sectionUrl ??= url;
    } else if (rel.isEmpty || rel.contains('acquisition')) {
      // Buying, borrowing and samples do not give the book itself.
      if (RegExp(r'/(buy|borrow|subscribe|sample)$').hasMatch(rel)) continue;
      if (_emptyId.hasMatch(url)) {
        hasBrokenLink = true;
        continue;
      }
      final format = _formatForMime(type);
      if (format != null) downloads.putIfAbsent(format, () => url);
    }
  }

  if (hasBrokenLink && downloads.isEmpty && sectionUrl == null) return null;

  String? text(XmlElement? parent, String name) {
    final value = parent?.getElement(name)?.innerText.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  String? named(String name) => entry.childElements
      .where((element) => element.name.local == name)
      .map((element) => element.innerText.trim())
      .where((value) => value.isNotEmpty)
      .firstOrNull;
  final year = RegExp(r'\b\d{4}\b').stringMatch(named('issued') ?? '');

  return OpdsEntry(
    // Some catalogues add their download count to the title.
    title: text(entry, 'title')?.replaceFirst(_downloadCount, '') ?? 'Без названия',
    author: text(entry.getElement('author'), 'name'),
    coverUrl: thumbnail ?? cover,
    sectionUrl: downloads.isEmpty ? sectionUrl : null,
    downloads: downloads,
    language: named('language')?.toLowerCase(),
    year: year == null ? null : int.parse(year),
    genres: [
      for (final category in entry.findElements('category'))
        ?category.getAttribute('label') ?? category.getAttribute('term'),
    ],
  );
}

BookFormat? _formatForMime(String type) {
  const formats = {
    'fb2': BookFormat.fb2,
    'fictionbook': BookFormat.fb2,
    'epub': BookFormat.epub,
    'mobi': BookFormat.mobi,
    'azw3': BookFormat.azw3,
    'djvu': BookFormat.djvu,
    'pdf': BookFormat.pdf,
    'rtf': BookFormat.rtf,
    'text/plain': BookFormat.txt,
    'wordprocessingml': BookFormat.docx,
    'comicbook+zip': BookFormat.cbz,
    'x-cbz': BookFormat.cbz,
    'x-cbr': BookFormat.cbr,
  };
  for (final MapEntry(:key, :value) in formats.entries) {
    if (type.contains(key)) return value;
  }
  return null;
}

/// Web address for [href], or null when it is not one (`data:`, `file:`).
String? _resolve(String feedUrl, String href) {
  if (href.trim().isEmpty) return null;
  final base = Uri.parse(feedUrl);
  final Uri uri;
  try {
    uri = base.resolve(href.trim());
  } on FormatException {
    return null;
  }
  if (uri.host.isEmpty) return null;
  if (uri.isScheme('https')) return uri.toString();
  if (!uri.isScheme('http')) return null;
  // Some catalogues print http links on their https pages; Android blocks http.
  return base.isScheme('https') && uri.host == base.host
      ? uri.replace(scheme: 'https').toString()
      : uri.toString();
}

/// Resolves a template without escaping its `{searchTerms}`.
String? _resolveTemplate(String feedUrl, String href) => _resolve(
  feedUrl,
  href.replaceAll('{searchTerms}', 'SEARCHTERMS').replaceAll(RegExp(r'\{[^}]*\}'), ''),
)?.replaceAll('SEARCHTERMS', '{searchTerms}');

String searchUrl(String template, String query) =>
    template.replaceAll('{searchTerms}', Uri.encodeQueryComponent(query));

List<String> _words(String text) => text
    .toLowerCase()
    .replaceAll('ё', 'е')
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((word) => word.isNotEmpty)
    .toList();

typedef BookFile = ({BookFormat format, String url});

/// Files of the same book in [entries]. The title must be the same, and one author
/// name must contain the other: «Дюма А.» is «Александр Дюма», but not
/// «Александр Блок».
List<BookFile> filesOfSameBook(String title, String? author, Iterable<OpdsEntry> entries) {
  Set<String> name(String? author) => _words(author ?? '').where((word) => word.length > 2).toSet();
  final titleWords = _words(title).join(' ');
  final names = name(author);

  bool isSame(OpdsEntry entry) {
    final other = name(entry.author);
    return names.isNotEmpty &&
        other.isNotEmpty &&
        (names.containsAll(other) || other.containsAll(names)) &&
        _words(entry.title).join(' ') == titleWords;
  }

  return [
    for (final entry in entries.where(isSame))
      for (final MapEntry(:key, :value) in entry.downloads.entries) (format: key, url: value),
  ];
}

/// The answer to [query] without entries that have nothing to do with it: some
/// catalogues give their newest books when they find nothing or ignore the query.
OpdsFeed onlyMatching(OpdsFeed feed, String query) {
  final all = _words(query);
  final long = all.where((word) => word.length > 2).toList();
  // Without the last letters, so that other word endings match too.
  final stems = [
    for (final word in long.isEmpty ? all : long)
      if (word.length > 5) word.substring(0, word.length - 2) else word,
  ];
  final encoded = Uri.encodeQueryComponent(query);

  bool matches(OpdsEntry entry) {
    final section = entry.sectionUrl;
    if (entry.downloads.isEmpty && section == null) return false;
    // «Authors», «Books»: the same search in one section of the catalogue.
    if (section != null && (section.contains(encoded) || section.contains(Uri.encodeFull(query)))) {
      return true;
    }
    final found = _words('${entry.title} ${entry.author ?? ''}');
    return stems.any((stem) => found.any((word) => word.startsWith(stem)));
  }

  return OpdsFeed(entries: feed.entries.where(matches).toList(), nextUrl: feed.nextUrl);
}

class OpdsService {
  OpdsService(this._dio, {this.mainSource});

  final Dio _dio;

  /// Its catalogue is on every mirror: a feed comes from the one that answers.
  final HttpClient? mainSource;
  final _templates = <String, Future<String?>>{};

  Future<OpdsFeed> fetchFeed(String url, {CancelToken? cancelToken}) async {
    final (address, body) = await _get(url, cancelToken);
    final isHtml = RegExp(r'^\s*<(!doctype html|html)', caseSensitive: false).hasMatch(body);
    return isHtml ? parseHtmlLibrary(body, address) : parseOpdsFeed(body, address);
  }

  /// Searches [catalog]; null when it has no search. Its search address is looked
  /// up once, and a cancelled search does not stop the lookup.
  Future<OpdsFeed?> search(LibraryLink catalog, String query, {CancelToken? cancelToken}) async {
    final Future<String?> lookup = _templates[catalog.url] ??= catalog.searchTemplate != null
        ? Future.syncValue(catalog.searchTemplate)
        : fetchFeed(catalog.url).then(searchTemplate);
    final String? template;
    try {
      template = await lookup;
    } on Object {
      if (identical(_templates[catalog.url], lookup)) _templates.remove(catalog.url)?.ignore();
      rethrow;
    }
    if (template == null || (cancelToken?.isCancelled ?? false)) return null;
    final feed = onlyMatching(
      await fetchFeed(searchUrl(template, query), cancelToken: cancelToken),
      query,
    );
    // Some catalogues answer with «Authors» and «Books» instead of the books.
    final books = feed.entries.length > 3
        ? null
        : feed.entries
              .where(
                (entry) =>
                    entry.sectionUrl != null &&
                    RegExp('книг|book', caseSensitive: false).hasMatch(entry.title),
              )
              .firstOrNull;
    if (books == null || feed.entries.any((entry) => entry.downloads.isNotEmpty)) return feed;
    final found = onlyMatching(
      await fetchFeed(books.sectionUrl!, cancelToken: cancelToken),
      query,
    );
    return OpdsFeed(
      entries: [...found.entries, ...feed.entries.where((entry) => entry != books)],
      nextUrl: found.nextUrl,
    );
  }

  /// The search address of [feed], or null when the catalogue has no search.
  Future<String?> searchTemplate(OpdsFeed feed) async {
    final description = feed.searchDescriptionUrl;
    if (feed.searchTemplate != null || description == null) return feed.searchTemplate;
    try {
      final (address, body) = await _get(description);
      final document = XmlDocument.parse(body);
      for (final url in document.findAllElements('Url')) {
        final template = url.getAttribute('template') ?? '';
        if ((url.getAttribute('type') ?? '').contains('atom+xml') &&
            template.contains('{searchTerms}')) {
          return _resolveTemplate(address, template);
        }
      }
    } on Exception {
      // No usable description means no search; the catalogue itself still works.
    }
    return null;
  }

  /// The body and the address it came from.
  Future<(String, String)> _get(String url, [CancelToken? cancelToken]) async {
    final [address, ...form] = url.split(_postMarker);
    final uri = Uri.parse(address);
    if (mainSource case final source?
        when form.isEmpty && source.sites.any((site) => Uri.parse(site).host == uri.host)) {
      final path = address.substring(address.indexOf(uri.authority) + uri.authority.length);
      final text = await source.getWithMirror(path, cancelToken: cancelToken);
      return ('${source.sites.first}$path', text);
    }
    final response = await _dio.request<List<int>>(
      address,
      data: form.firstOrNull,
      cancelToken: cancelToken,
      options: Options(
        method: form.isEmpty ? 'GET' : 'POST',
        contentType: form.isEmpty ? null : Headers.formUrlEncodedContentType,
        responseType: ResponseType.bytes,
        // One catalogue serves its feeds with 401; a page that is not a feed is
        // rejected by the parser.
        validateStatus: (status) => status != null && (status < 300 || status == 401),
      ),
    );
    final bytes = Uint8List.fromList(response.data ?? const []);
    return (address, bytes.isEmpty ? '' : (await BookEncodingDetector().detect(bytes)).text);
  }
}

/// The main source first, then `OPDS_CATALOGS` from the environment.
final opdsCatalogsProvider = Provider<List<LibraryLink>>((ref) {
  final baseUrl = ref.watch(appSettingsControllerProvider.select((s) => s.baseUrl));
  return [
    LibraryLink(
      name: 'Флибуста',
      url: Uri.parse(baseUrl).resolve('/opds').toString(),
      // The site reads `searchTerm`; its mirror announces that too, but reads `q`.
      searchTemplate:
          '${Uri.parse(baseUrl).resolve('/opds/search')}'
          '?searchType=books&searchTerm={searchTerms}&q={searchTerms}',
    ),
    ...parseLibraryLinks(dotenv.get('OPDS_CATALOGS', fallback: '')),
  ];
});

/// Libraries without OPDS: `WEB_LIBRARIES` from the environment.
final webLibrariesProvider = Provider<List<LibraryLink>>(
  (ref) => parseLibraryLinks(dotenv.get('WEB_LIBRARIES', fallback: '')),
);

final opdsServiceProvider = Provider<OpdsService>((ref) {
  return OpdsService(
    Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 10),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14; Pixel 8) '
              'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.6778.81 Mobile Safari/537.36',
          'Accept': 'application/atom+xml, application/xml, text/xml, */*',
        },
      ),
    ),
    mainSource: ref.watch(httpClientProvider),
  );
});
