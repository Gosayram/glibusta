import 'package:flutter_test/flutter_test.dart';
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

  test('a page that is not a feed is an error, not an empty catalogue', () {
    for (final body in ['<html><body/></html>', '<!doctype html><br>', '']) {
      expect(() => parseOpdsFeed(body, 'https://lib.example/'), throwsFormatException);
    }
  });
}
