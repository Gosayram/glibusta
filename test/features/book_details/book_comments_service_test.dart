import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/features/book_details/data/book_comments_service.dart';

void main() {
  final requests = <RequestOptions>[];
  var isDown = false;
  var page = '';

  final dio = Dio(BaseOptions(baseUrl: 'https://main.example.org'))
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (isDown) {
            return handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 503),
              ),
            );
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: options.responseType == ResponseType.bytes ? utf8.encode(page) : page,
            ),
          );
        },
      ),
    );
  final service = BookCommentsService(
    HttpClient(dio, mirrors: ['https://main.example.org', 'https://mirror.example.org']),
  );

  setUp(() {
    requests.clear();
    isDown = false;
    page = '<form action="/polka/add/1" method="POST"><textarea name="text"></textarea></form>';
  });

  test('a failure is not shown as a book without comments', () async {
    isDown = true;
    await expectLater(service.getComments('1'), throwsA(isA<Object>()));
  });

  test('a book from a file has no comments and asks no site', () async {
    expect(await service.getComments('book_abc'), isEmpty);
    expect(requests, isEmpty);
  });

  test('the form and the comment go to the main site with the session', () async {
    final isSent = await service.postComment(bookId: '1', body: 'Text', cookies: {'S': 'x'});
    expect(isSent, isTrue);
    expect(requests.map((r) => (r.method, r.uri.host, r.headers['Cookie'])), [
      ('GET', 'main.example.org', 'S=x'),
      ('POST', 'main.example.org', 'S=x'),
    ]);
    // The bare address may be in the cache of a mirror as a guest sees it.
    expect(requests.first.uri.queryParameters, contains('t'));
    expect(requests.last.uri.path, '/polka/add/1');
    expect(requests.last.data, {'text': 'Text'});
  });

  test('a review is not called sent when the site has forgotten the session', () async {
    page = '<form id="user-login"><input name="form_build_id" value="form-1"></form>';
    expect(await service.postComment(bookId: '1', body: 'Text', cookies: {'S': 'x'}), isFalse);
    expect(requests.map((r) => r.method), ['GET']);
  });

  String pageWithReview(String note) =>
      '<div id="main"><form id="reviewformmain"><div class="myreview">My text</div> '
      '<i id="reviewi1">$note</i></form><form action="/polka/del/1"></form></div>';

  test('the own review is shown, changed and deleted', () async {
    page = pageWithReview('Отзыв виден всем');
    final mine = (await service.getComments('1')).single;
    expect((mine.text, mine.isMine), ('My text', true));

    expect(await service.postComment(bookId: '1', body: 'New', cookies: {'S': 'x'}), isTrue);
    expect(requests.last.uri.path, '/polka/update/1');
    expect(requests.last.data, {'text': 'New'});

    expect(await service.deleteComment(bookId: '1', cookies: {'S': 'x'}), isTrue);
    expect((requests.last.method, requests.last.uri.path), ('POST', '/polka/del/1'));
  });

  test('a changed review that was hidden on the site stays hidden', () async {
    page = pageWithReview('Отзыв виден только вам');
    await service.postComment(bookId: '1', body: 'New', cookies: {'S': 'x'});
    expect(requests.last.data, {'text': 'New', 'flag': 'on'});
  });

  test('an old copy of the page does not add a second review', () async {
    await service.postComment(bookId: '1', body: 'New', cookies: {'S': 'x'}, isChange: true);
    expect(requests.last.uri.path, '/polka/update/1');
  });

  test('the own review in the common list is not shown twice', () async {
    page =
        '${pageWithReview('Отзыв виден всем')}<span class="container_1"> '
        '<b><a href="/polka/show/7">Reader</a></b> в 10:17 / 02-01-2027<br>My text<hr></span>';
    final mine = (await service.getComments('1')).single;
    expect((mine.author, mine.isMine), ('Reader', true));
  });

  test('nothing is deleted when the site has forgotten the session', () async {
    page = '<form id="user-login"></form>';
    expect(await service.deleteComment(bookId: '1', cookies: {'S': 'x'}), isFalse);
    expect(requests.map((r) => r.method), ['GET']);
  });
}
