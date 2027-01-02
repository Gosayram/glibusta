import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/features/catalog/data/genre_providers.dart';
import 'package:glibusta/features/search/data/flibusta_source.dart';

void main() {
  late List<String> asked;
  late String Function(Uri uri) answer;

  String page(List<int> ids, {String more = ''}) =>
      '<div id="main"><h1>Жанр</h1>'
      '${[for (final id in ids) '<a href="/b/$id">Книга $id</a>'].join()}$more</div>';

  ProviderContainer open() {
    final dio = Dio(BaseOptions(baseUrl: 'https://lib.example'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            asked.add('${options.uri.path}?${options.uri.query}');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: utf8.encode(answer(options.uri)),
              ),
            );
          },
        ),
      );
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [flibustaSourceProvider.overrideWithValue(FlibustaHtmlSource(HttpClient(dio)))],
    );
    addTearDown(container.dispose);
    container.listen(genreBooksProvider('sf'), (_, _) {});
    return container;
  }

  setUp(() {
    asked = [];
    HttpClient.forgetPages();
  });

  test('the next page is added to the books of the genre', () async {
    answer = (uri) => uri.queryParameters['page'] == '0'
        ? page([1, 2], more: '<a href="/g/sf?page=1">2</a>')
        : page([2, 3]);
    final container = open();
    expect((await container.read(genreBooksProvider('sf').future)).hasMore, isTrue);

    expect(await container.read(genreBooksProvider('sf').notifier).loadMore(), isTrue);
    final all = container.read(genreBooksProvider('sf')).requireValue;
    expect(all.books.map((b) => b.id), ['1', '2', '3']);
    expect(all.hasMore, isFalse);
  });

  test('a page without books is asked again and is not shown as an empty genre', () async {
    answer = (uri) => page(uri.queryParameters.containsKey('order') ? [1] : []);
    final container = open();
    expect((await container.read(genreBooksProvider('sf').future)).books, hasLength(1));
    expect(asked, ['/g/sf?page=0', '/g/sf?page=0&order=t']);

    answer = (_) => page([]);
    expect(await container.read(genreBooksProvider('sf').notifier).loadMore(), isFalse);
    expect(container.read(genreBooksProvider('sf')).requireValue.books, hasLength(1));
  });
}
