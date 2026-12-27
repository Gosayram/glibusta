import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xml/xml.dart';

import '../../shared/models/book.dart';
import '../config/app_settings.dart';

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
  });

  final String title;
  final String? author;
  final String? coverUrl;

  /// Feed behind this entry, when it is a section and not a book.
  final String? sectionUrl;
  final Map<BookFormat, String> downloads;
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
    entries: [for (final entry in root.findElements('entry')) _parseEntry(entry, feedUrl)],
    nextUrl: nextUrl,
    searchTemplate: searchTemplate,
    searchDescriptionUrl: searchDescriptionUrl,
  );
}

OpdsEntry _parseEntry(XmlElement entry, String feedUrl) {
  String? cover;
  String? thumbnail;
  String? sectionUrl;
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
      final format = _formatForMime(type);
      if (format != null) downloads.putIfAbsent(format, () => url);
    }
  }

  String? text(XmlElement? parent, String name) {
    final value = parent?.getElement(name)?.innerText.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  return OpdsEntry(
    title: text(entry, 'title') ?? 'Без названия',
    author: text(entry.getElement('author'), 'name'),
    coverUrl: thumbnail ?? cover,
    sectionUrl: downloads.isEmpty ? sectionUrl : null,
    downloads: downloads,
  );
}

BookFormat? _formatForMime(String type) {
  const formats = {
    'fb2': BookFormat.fb2,
    'fictionbook': BookFormat.fb2,
    'epub': BookFormat.epub,
    'mobi': BookFormat.mobi,
    'azw3': BookFormat.azw3,
    'pdf': BookFormat.pdf,
    'djvu': BookFormat.djvu,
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

class OpdsService {
  OpdsService(this._dio);

  final Dio _dio;

  Future<OpdsFeed> fetchFeed(String url) async => parseOpdsFeed(await _get(url), url);

  /// The search address of [feed], or null when the catalogue has no search.
  Future<String?> searchTemplate(OpdsFeed feed) async {
    final description = feed.searchDescriptionUrl;
    if (feed.searchTemplate != null || description == null) return feed.searchTemplate;
    try {
      final document = XmlDocument.parse(await _get(description));
      for (final url in document.findAllElements('Url')) {
        final template = url.getAttribute('template') ?? '';
        if ((url.getAttribute('type') ?? '').contains('atom+xml') &&
            template.contains('{searchTerms}')) {
          return _resolveTemplate(description, template);
        }
      }
    } on Exception {
      // No usable description means no search; the catalogue itself still works.
    }
    return null;
  }

  Future<String> _get(String url) async {
    final response = await _dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        // One catalogue serves its feeds with 401; a page that is not a feed is
        // rejected by the parser.
        validateStatus: (status) => status != null && (status < 300 || status == 401),
      ),
    );
    return utf8.decode(response.data ?? const [], allowMalformed: true);
  }
}

/// The main source first, then `OPDS_CATALOGS` from the environment.
final opdsCatalogsProvider = Provider<List<LibraryLink>>((ref) {
  final baseUrl = ref.watch(appSettingsControllerProvider.select((s) => s.baseUrl));
  return [
    LibraryLink(name: 'Флибуста', url: Uri.parse(baseUrl).resolve('/opds').toString()),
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
  );
});
