// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/core/services/opds_service.dart';
import 'package:glibusta/shared/models/book.dart';

const _feed = '''
<feed xmlns="http://www.w3.org/2005/Atom">
  <link rel="search" type="application/atom+xml" href="/find?q={searchTerms}"/>
  <link rel="next" href="?page=2"/>
  <entry>
    <title>Жанры</title>
    <link type="application/atom+xml;profile=opds-catalog" href="http://lib.example/genres"/>
  </entry>
  <entry>
    <title>Книга</title>
    <author><name>Автор</name></author>
    <link rel="related" type="application/atom+xml" href="/author/1"/>
    <link rel="http://opds-spec.org/image" type="image/jpeg" href="//img.example/1.jpg"/>
    <link rel="http://opds-spec.org/acquisition" type="application/fb2+zip" href="/b/1/fb2"/>
    <link type="application/epub+zip" href="/b/1/epub"/>
    <link rel="http://opds-spec.org/acquisition" type="application/zip" href="/b/1/txt.zip"/>
    <link rel="http://opds-spec.org/acquisition/buy" type="application/pdf" href="/buy/1"/>
    <link rel="alternate" type="text/html" href="/b/1"/>
  </entry>
  <entry>
    <title>Без файла</title>
    <link rel="related" type="application/atom+xml" href="/author/2"/>
    <link rel="http://opds-spec.org/image" type="image/png" href="data:image/png;base64,AA"/>
  </entry>
</feed>''';

void main() {
  test('library links: name, address, search template; broken items are skipped', () {
    final links = parseLibraryLinks(
      'Первая|https://a.example/opds|https://a.example/s?q={searchTerms}, '
      'Вторая|http://www.b.example,без адреса,Плохая|file:///tmp/x,',
    );

    expect(links.map((link) => link.name), ['Первая', 'Вторая']);
    expect(links.first.searchTemplate, 'https://a.example/s?q={searchTerms}');
    expect(links.last.host, 'b.example');
    expect(parseLibraryLinks(''), isEmpty);
  });

  test('feed: sections, books, next page and search are resolved to https', () {
    final feed = parseOpdsFeed('$_feed<!-- 1 ms --><script>x</script>', 'https://lib.example/opds');

    expect(feed.nextUrl, 'https://lib.example/opds?page=2');
    expect(
      searchUrl(feed.searchTemplate!, 'мир & Co'),
      'https://lib.example/find?q=%D0%BC%D0%B8%D1%80+%26+Co',
    );

    final [section, book, noFile] = feed.entries;
    expect(section.sectionUrl, 'https://lib.example/genres');
    expect(book.author, 'Автор');
    expect(book.coverUrl, 'https://img.example/1.jpg');
    expect(book.sectionUrl, isNull);
    expect(book.downloads, {
      BookFormat.fb2: 'https://lib.example/b/1/fb2',
      BookFormat.epub: 'https://lib.example/b/1/epub',
    });
    expect(noFile.downloads, isEmpty);
    expect(noFile.sectionUrl, isNull);
    expect(noFile.coverUrl, isNull);
  });

  test('answer to a search: entries that do not match the query are dropped', () {
    const file = {BookFormat.fb2: 'https://lib.example/1'};
    const feed = OpdsFeed(
      nextUrl: 'https://lib.example/?page=2',
      entries: [
        OpdsEntry(title: 'Война и мир', author: 'Лев Толстой', downloads: file),
        OpdsEntry(title: 'Рассказы Толстого', downloads: file),
        OpdsEntry(title: 'Новинка недели', author: 'Другой Автор', downloads: file),
        OpdsEntry(title: 'Ничего не найдено'),
        OpdsEntry(
          title: 'Поиск авторов',
          sectionUrl: 'https://lib.example/authors?q=%D1%82%D0%BE%D0%BB%D1%81%D1%82%D0%BE%D0%B9',
        ),
      ],
    );

    final found = onlyMatching(feed, 'толстой');

    expect(found.entries.map((entry) => entry.title), [
      'Война и мир',
      'Рассказы Толстого',
      'Поиск авторов',
    ]);
    expect(found.nextUrl, feed.nextUrl);
  });

  test('books with broken links are left out, their good files stay', () {
    String entry(String title, List<String> links) =>
        '<entry><title>$title</title>${links.map((href) => '<link rel="http://opds-spec.org/acquisition" '
            'type="application/fb2+zip" href="$href"/>').join()}</entry>';
    final feed = parseOpdsFeed(
      '<feed xmlns="http://www.w3.org/2005/Atom">'
          '${entry('Битая', ['/get?f=fb2&amp;book_id=&amp;ref=1'])}'
          '${entry('Целая', ['/get?id=', '/get?id=7'])}</feed>',
      'https://lib.example/opds',
    );

    expect(feed.entries.single.title, 'Целая');
    expect(feed.entries.single.downloads, {BookFormat.fb2: 'https://lib.example/get?id=7'});
  });

  test('files of the same book: same title and author', () {
    OpdsEntry entry(String title, String? author, String host) => OpdsEntry(
      title: title,
      author: author,
      downloads: {
        BookFormat.epub: 'https://$host/epub',
        BookFormat.fb2: 'https://$host/fb2',
      },
    );
    final files = filesOfSameBook('Ёлка. Избранное', 'Дюма А.', [
      entry('Елка: избранное', 'Александр Дюма', 'a.example'),
      entry('Елка: избранное', 'Александр Блок', 'b.example'),
      entry('Елка: избранное', null, 'c.example'),
      entry('Елка', 'Александр Дюма', 'd.example'),
    ]);

    expect(files, [
      (format: BookFormat.epub, url: 'https://a.example/epub'),
      (format: BookFormat.fb2, url: 'https://a.example/fb2'),
    ]);
  });

  group('library site without OPDS', () {
    const menu =
        '<html><a href="/genre/7">Фантастика</a><a href="/genre/1">Триллер</a>'
        '<form action="/search" method="post"><input type="text" name="q"></form>';

    test('home page lists genres and gives a POST search', () {
      final feed = parseHtmlLibrary('$menu<a href="/book/1">Новинка</a>', 'https://lib.example/');

      expect(feed.entries.map((entry) => entry.title), ['Фантастика', 'Триллер']);
      expect(searchUrl(feed.searchTemplate!, 'a b'), 'https://lib.example/search#post:q=a+b');
    });

    test('list page gives books with author, cover and the next page', () {
      final feed = parseHtmlLibrary(
        '$menu<a href="/book/1" title="Первая"><img src="/1/cover.webp"></a>'
            '<a href="/book/1">«Первая»</a><a href="/author/5">Автор</a><a href="/read/1">читать</a>'
            '<div style="background: url(/2/cover.webp)"><a href="/book/2" title="Вторая"></a></div>'
            '<a href="/author/6">Другой</a><a href="/series/3">Серия</a>'
            '<a href="/genre/7">1</a><span class="pagebut_pr">2</span><a href="/genre/7/page2">3</a>',
        'https://lib.example/genre/7/page1',
      );

      expect(feed.entries.map((entry) => (entry.title, entry.author)), [
        ('Первая', 'Автор'),
        ('Вторая', 'Другой'),
        ('Серия', null),
      ]);
      expect(feed.entries[1].coverUrl, 'https://lib.example/2/cover.webp');
      expect(feed.entries.first.sectionUrl, 'https://lib.example/book/1');
      expect(feed.nextUrl, 'https://lib.example/genre/7/page2');
    });

    test('book page gives the files and ignores recommendations', () {
      final feed = parseHtmlLibrary(
        '$menu<img src="/1/cover.webp"><h2>Первая </h2><a href="/author/5">Автор</a>'
            '<a href="/download/9/1/fb2">FB2</a><a href="/download/9/1/exe">EXE</a>'
            '<a href="/book/2">Похожая</a>',
        'https://lib.example/book/1',
      );

      final book = feed.entries.single;
      expect((book.title, book.author), ('Первая', 'Автор'));
      expect(book.downloads, {BookFormat.fb2: 'https://lib.example/download/9/1/fb2'});
    });

    test('any other site is an error', () {
      expect(
        () => parseHtmlLibrary('<html><a href="/genre/1">x</a></html>', 'https://x.example/'),
        throwsFormatException,
      );
    });
  });

  test('the catalogue of the main source works through a mirror', () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => options.uri.host == 'main.example'
              ? handler.reject(DioException(requestOptions: options))
              : handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: utf8.encode(_feed)),
                ),
        ),
      );
    final source = HttpClient(dio, mirrors: ['https://main.example/', 'https://mirror.example']);

    final feed = await OpdsService(
      Dio(),
      mainSource: source,
    ).fetchFeed('https://main.example/opds?a=1');

    expect(feed.searchTemplate, 'https://mirror.example/find?q={searchTerms}');
  });

  test('a page that is not a feed is an error, not an empty catalogue', () {
    for (final body in ['<html><body/></html>', '<!doctype html><br>', '']) {
      expect(() => parseOpdsFeed(body, 'https://lib.example/'), throwsFormatException);
    }
  });
}
