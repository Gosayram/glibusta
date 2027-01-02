import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/features/search/data/flibusta_source.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:html/parser.dart' show parse;

void main() {
  group('Flibusta HTML Parser (fixture-based)', () {
    test('a page without author and files is not a book', () {
      final source = FlibustaHtmlSource(
        HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))),
      );

      expect(
        () => source.parseBookDetails('<div id="main"><h1>Книги</h1></div>', '1'),
        throwsFormatException,
      );
    });

    test('the page of a signed-in reader gives the formats and no review form', () {
      final source = FlibustaHtmlSource(
        HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))),
      );
      final details = source.parseBookDetails('''
<h1 class="title">Dracula (fb2)</h1><a href="/a/2">Брэм Стокер</a>
<a href="/b/1/read">(читать)</a> <a href="/b/1/download">(скачать)</a>
<select id="useropt"><option value="fb2" selected>fb2</option><option value="html">html</option>
<option value="epub">epub</option></select> <a href="/b/1/mail">(mail)</a>
<h2>Аннотация</h2><p>О вампире.</p><hr/>
<div id="newann"><table><tr><td><h2>Добавить впечатление</h2><script>function f(){}</script>
<form action="/polka/add/1" method="POST"><textarea name="text"></textarea></form></td></tr></table></div>
''', '1');

      expect(details.availableFormats, [BookFormat.fb2, BookFormat.epub]);
      expect(details.description, 'О вампире.');
    });

    test('the annotation may be bare text, a translator is not an author', () {
      final source = FlibustaHtmlSource(
        HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))),
      );
      BookDetails read(String annotation) => source.parseBookDetails('''
<h1 class="title">Копперфилд (fb2)</h1><a href="/a/1">Чарльз Диккенс</a> &nbsp;
(перевод: <a href="/a/2">Мария Лорие</a>, <a href="/a/3">Евгений Ланн</a>)
<h2>Аннотация</h2>$annotation<h2>Впечатления</h2><p>Чужой отзыв</p>''', '1');

      expect(read('').book.authorNames, ['Чарльз Диккенс']);
      expect(read('\nЖизнь <i>Дэвида</i>,\nим самим<br>').description, 'Жизнь Дэвида, им самим');
      expect(read('<p>Один.<br />\n Два.</p>\n<p>Три.</p>').description, 'Один.\nДва.\nТри.');
      expect(read(' отсутствует<br><hr/>Оценка:<form></form>').description, isNull);
      expect(read('<p>отсутствует</p>').description, isNull);
    });

    test('the cover comes from the mirror that gave the page', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://main.test'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) => options.uri.host == 'mirror.test'
                ? handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: utf8.encode(
                        '<div id="main"><h1>Dracula (fb2)</h1> <a href="/a/2">Bram Stoker</a> '
                        '<img src="/i/1/cover.jpg"></div>',
                      ),
                    ),
                  )
                : handler.reject(DioException(requestOptions: options)),
          ),
        );
      final client = HttpClient(dio, mirrors: const ['https://main.test', 'https://mirror.test']);
      final details = await FlibustaHtmlSource(client).getBookDetails('7001');
      expect(details.book.coverUrl, 'https://mirror.test/i/1/cover.jpg');
    });

    test('a book that the site keeps in one format can be downloaded', () {
      final source = FlibustaHtmlSource(
        HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))),
      );
      final details = source.parseBookDetails('''
<h1 class="title">Atlas (pdf)</h1><a href="/a/2">Автор</a>
<a href="/b/1/read">(читать)</a> <a href="/b/1/download">(скачать pdf)</a>''', '1');

      expect(details.book.title, 'Atlas');
      expect(details.availableFormats, [BookFormat.pdf]);
    });

    test('books in other languages are left out, the old Russian spelling is not', () {
      const russian = ['Исторія Россіи', 'Война и міръ', 'Александръ ІІ', 'Hamlet'];
      const other = ['Дзяцел і дупло', 'Ніякай літасьці', 'Їжак', 'Міф', 'Світ'];
      final page = [
        for (final (i, title) in [...russian, ...other].indexed)
          '<a href="/b/$i">$title</a><a href="/b/$i/read">(читать)</a>',
      ].join();

      expect(
        FlibustaHtmlSource.parseBookItems(parse('<div id="main">$page</div>')).map((b) => b.name),
        russian,
      );
    });

    test('books in no series are not put into the last one', () {
      final author = FlibustaHtmlSource.parseAuthorDetail(
        '''
<h1>Автор</h1><form method="POST">
<a href="/s/5"><span class="h8">Цикл</span></a> (<a href="/g/1">Роман</a>)<br>
<input type="checkbox"> - 2.  <a href="/b/1">Том</a> <a href="/b/1/fb2">(fb2)</a><br>
<p class="genre"><a href="/g/2">Повесть</a></p>
<input type="checkbox"> -  <a href="/b/2">Отдельная</a><br></form>
''',
        '7',
      );

      final book = author.seriesGroups.single.books.single;
      expect((book.name, book.index, book.formats.single), ('Том', 2, 'fb2'));
      expect(author.otherBooks.single.name, 'Отдельная');
      expect(author.books, hasLength(2));
    });

    test('books of every kind of list have their authors', () {
      Map<String, String> books(String html) => {
        for (final book in FlibustaHtmlSource.parseBookItems(parse('<div id="main">$html</div>')))
          book.name: book.authors.map((author) => author.name).join(', '),
      };

      expect(
        books(
          '<div class="g-sf"><a href="/b/1">Новая</a> <a href="/b/1/fb2">(fb2)</a> -'
          ' <a href="/a/1">Анна</a>, <a href="/a/2">Борис</a><br></div> '
          '<div class="g-sf"><a href="/b/2">Другая</a> - <a href="/a/3">Вера</a></div>',
        ),
        {'Новая': 'Анна, Борис', 'Другая': 'Вера'},
      );
      expect(
        books(
          '<ul><li><a href="/a/1">Анна</a> - <a href="/b/1">Частая</a> '
          '<li><a href="/a/2">Борис</a> - <a href="/b/2">Вторая</a></ul>',
        ),
        {'Частая': 'Анна', 'Вторая': 'Борис'},
      );
      expect(
        books(
          '<ol><h5><a href="/a/1">Анна</a></h5><a href="/b/1">Раз</a><br><a href="/b/2">Два</a><br> '
          '<h5><a href="/a/2">Борис</a></h5><a href="/b/3">Три</a><br></ol>',
        ),
        {'Раз': 'Анна', 'Два': 'Анна', 'Три': 'Борис'},
      );
      expect(books('<a href="/b/1">Без автора</a>'), {'Без автора': ''});
      expect(books('<a href="/b/1">Привітайте своїх</a>'), isEmpty);
    });

    test('authors of found books are not found authors', () {
      final source = FlibustaHtmlSource(
        HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))),
      );
      const books = '<ul><li><a href="/b/1">1984</a> - <a href="/a/7">Автор книги</a></li></ul>';
      const authors = '<ul><li><a href="/a/9">Найденный автор</a> (3 книги)</li></ul>';

      List<String> names(String lists) => source
          .parseAuthorSearchResults('<div id="main">$lists</div>')
          .authors
          .map((author) => author.name)
          .toList();

      expect(names(books), isEmpty);
      expect(names(books + authors), ['Найденный автор']);
    });

    group('Search results parsing', () {
      test('parses multiple search results from fixture', () async {
        final html = await File('test/fixtures/search/multiple_results.html').readAsString();
        final document = parse(html);
        final bookElements = document.querySelectorAll('table.series tr');

        expect(bookElements.length, 3);

        final firstBookLinks = bookElements[0].querySelectorAll('a[href*="/b/"]');
        expect(firstBookLinks.first.text, 'Мастер и Маргарита');

        final firstAuthors = bookElements[0].querySelectorAll('a[href*="/a/"]');
        expect(firstAuthors.first.text, 'Булгаков М.А.');

        final secondBookLinks = bookElements[1].querySelectorAll('a[href*="/b/"]');
        expect(secondBookLinks.first.text, 'Преступление и наказание');

        final thirdBookLinks = bookElements[2].querySelectorAll('a[href*="/b/"]');
        expect(thirdBookLinks.first.text, 'Война и мир. Том 1');
      });

      test('extracts book IDs from href', () async {
        final html = await File('test/fixtures/search/multiple_results.html').readAsString();
        final document = parse(html);
        final links = document.querySelectorAll('a[href*="/b/"]');

        final ids = links
            .map((a) => RegExp(r'/b/(\d+)').firstMatch(a.attributes['href'] ?? ''))
            .whereType<RegExpMatch>()
            .map((m) => m.group(1))
            .toSet();

        expect(ids, containsAll(['12345', '67890', '11111']));
      });

      test('extracts download formats', () async {
        final html = await File('test/fixtures/search/multiple_results.html').readAsString();
        final document = parse(html);
        final firstRow = document.querySelector('table.series tr');
        final downloadLinks = firstRow!.querySelectorAll('a[href*="/download/"]');

        final formats = downloadLinks
            .map((a) {
              final href = a.attributes['href'] ?? '';
              if (href.endsWith('.fb2')) return 'fb2';
              if (href.endsWith('.epub')) return 'epub';
              if (href.endsWith('.txt')) return 'txt';
              return null;
            })
            .whereType<String>()
            .toList();

        expect(formats, containsAll(['fb2', 'epub', 'txt']));
      });

      test('handles empty results', () async {
        final html = await File('test/fixtures/search/empty_results.html').readAsString();
        final document = parse(html);
        final bookElements = document.querySelectorAll('table.series tr');

        expect(bookElements, isEmpty);
      });

      test('handles single result', () async {
        final html = await File('test/fixtures/search/single_result.html').readAsString();
        final document = parse(html);
        final bookElements = document.querySelectorAll('table.series tr');

        expect(bookElements.length, 1);

        final link = bookElements[0].querySelector('a[href*="/b/"]');
        expect(link?.text, 'Единственная книга');
      });

      test('extracts pagination info', () async {
        final html = await File('test/fixtures/search/multiple_results.html').readAsString();
        final document = parse(html);
        final pagerLinks = document.querySelectorAll('.pager a');

        expect(pagerLinks.length, 2);

        final pages = pagerLinks.map((a) => a.text.trim()).toList();
        expect(pages, containsAll(['2', '3']));
      });
    });

    group('Book details parsing', () {
      test('parses full book details from fixture', () async {
        final html = await File('test/fixtures/book_details/sample_book.html').readAsString();
        final document = parse(html);

        final title = document.querySelector('h1')?.text.trim();
        expect(title, 'Мастер и Маргарита');

        final authors = document.querySelectorAll('a[href*="/a/"]');
        expect(authors.length, 1);
        expect(authors.first.text, 'Булгаков М.А.');

        final genres = document.querySelectorAll('a[href*="/g/"]');
        expect(genres.length, 2);
        expect(genres.map((g) => g.text), containsAll(['Классика', 'Роман']));

        final description = document.querySelector('.book_description')?.text;
        expect(description, isNotNull);
        expect(description, contains('Мастер и Маргарита'));
      });

      test('extracts download links with formats', () async {
        final html = await File('test/fixtures/book_details/sample_book.html').readAsString();
        final document = parse(html);

        final downloadLinks = document.querySelectorAll('a.dl');
        expect(downloadLinks.length, 4);

        final hrefs = downloadLinks.map((a) => a.attributes['href'] ?? '').toList();
        expect(hrefs.any((h) => h.endsWith('.fb2')), isTrue);
        expect(hrefs.any((h) => h.endsWith('.epub')), isTrue);
        expect(hrefs.any((h) => h.endsWith('.txt')), isTrue);
        expect(hrefs.any((h) => h.endsWith('.mobi')), isTrue);
      });

      test('extracts cover image URL', () async {
        final html = await File('test/fixtures/book_details/sample_book.html').readAsString();
        final document = parse(html);

        final coverImg = document.querySelector('.book_cover img');
        expect(coverImg, isNotNull);
        expect(coverImg!.attributes['src'], contains('12345.jpg'));
      });

      test('handles book without cover', () async {
        final html = await File('test/fixtures/book_details/no_cover.html').readAsString();
        final document = parse(html);

        final coverImg = document.querySelector('.book_cover img');
        expect(coverImg, isNull);

        final title = document.querySelector('h1')?.text.trim();
        expect(title, 'Преступление и наказание');
      });
    });
  });
}
