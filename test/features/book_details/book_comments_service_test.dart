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
              data: page,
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
    expect(requests.last.uri.path, '/polka/add/1');
    expect(requests.last.data, {'text': 'Text'});
  });

  test('a review is not called sent when the site has forgotten the session', () async {
    page = '<form id="user-login"><input name="form_build_id" value="form-1"></form>';
    expect(await service.postComment(bookId: '1', body: 'Text', cookies: {'S': 'x'}), isFalse);
    expect(requests.map((r) => r.method), ['GET']);
  });
}
