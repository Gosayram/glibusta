import 'dart:async';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';

const _page = '<html><div id="main">page</div></html>';

void main() {
  group('HttpException', () {
    test('toString includes statusCode, message, url', () {
      const e = HttpException(
        message: 'Not Found',
        statusCode: 404,
        url: 'https://example.com/book/1',
      );
      final str = e.toString();
      expect(str, contains('404'));
      expect(str, contains('Not Found'));
      expect(str, contains('https://example.com/book/1'));
    });

    test('statusCode and url are nullable', () {
      const e = HttpException(message: 'error');
      expect(e.statusCode, isNull);
      expect(e.url, isNull);
    });

    test('message is required', () {
      const e = HttpException(message: 'test');
      expect(e.message, 'test');
    });
  });

  test('the page of a server error is an error, not data', () async {
    await io.HttpOverrides.runZoned(() async {
      final server = await io.HttpServer.bind(io.InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) {
        request.response
          ..statusCode = 404
          ..write('<h1>Not found</h1>');
        unawaited(request.response.close());
      });
      final client = HttpClient(Dio(BaseOptions(baseUrl: 'http://127.0.0.1:${server.port}/')));

      await expectLater(
        client.getWithMirror('/b/1'),
        throwsA(isA<HttpException>().having((e) => e.statusCode, 'statusCode', 404)),
      );
    }, createHttpClient: (context) => _RealHttpClientFactory().create(context));
  });

  group('getWithMirror', () {
    test('a silent site does not hold back a working mirror, a repeat is instant', () async {
      final asked = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              asked.add(options.uri.host);
              if (options.uri.host == 'silent.test') return;
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: Uint8List.fromList(
                    _page.codeUnits,
                  ),
                ),
              );
            },
          ),
        );
      final client = HttpClient(dio, mirrors: ['https://silent.test/', 'https://works.test/']);

      expect(await client.getWithMirror('/a', cached: true), _page);
      expect(asked, ['silent.test', 'works.test']);

      await client.getWithMirror('/a', cached: true);
      expect(asked, hasLength(2));

      // The site that has answered is asked first now.
      await client.getWithMirror('/b');
      expect(asked.last, 'works.test');
      expect(asked, hasLength(3));
      expect(client.sites, ['https://works.test', 'https://silent.test']);
    });

    test('a page of a Wi-Fi portal does not win over a mirror and is not kept', () async {
      var portalOnly = true;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: Uint8List.fromList(
                  (portalOnly || options.uri.host == 'portal.test'
                          ? '<html>Pay for Wi-Fi</html>'
                          : _page)
                      .codeUnits,
                ),
              ),
            ),
          ),
        );
      final client = HttpClient(dio, mirrors: ['https://portal.test/', 'https://mirror.test/']);

      await expectLater(client.getWithMirror('/d', cached: true), throwsA(isA<HttpException>()));
      portalOnly = false;
      expect(await client.getWithMirror('/d', cached: true), _page);
      expect(client.sites.first, 'https://mirror.test');
    });

    test('cancelling stops the wait at once', () async {
      final dio = Dio()..interceptors.add(InterceptorsWrapper(onRequest: (_, _) {}));
      final token = CancelToken();
      final page = HttpClient(
        dio,
        mirrors: ['https://silent.test'],
      ).getWithMirror('/c', cancelToken: token);
      token.cancel();

      await expectLater(page, throwsA(predicate(isCancellation)));
    });
  });

  group('HttpClient.download', () {
    test('cancels while the response is waiting for its next chunk', () async {
      await io.HttpOverrides.runZoned(
        () async {
          final server = await io.HttpServer.bind(io.InternetAddress.loopbackIPv4, 0);
          final firstChunkSent = Completer<void>();
          final finishResponse = Completer<void>();
          final cancellation = Completer<void>();
          final tempDirectory = await io.Directory.systemTemp.createTemp(
            'glibusta_http_client_test',
          );
          final file = io.File('${tempDirectory.path}/book.fb2');

          final subscription = server.listen((request) async {
            try {
              request.response.contentLength = 2;
              request.response.add([0]);
              await request.response.flush();
              firstChunkSent.complete();
              await finishResponse.future;
              request.response.add([1]);
              await request.response.close();
            } on io.HttpException {
              // The client closes its socket immediately after cancellation.
            }
          });
          addTearDown(() async {
            if (!finishResponse.isCompleted) finishResponse.complete();
            await subscription.cancel();
            await server.close(force: true);
            await tempDirectory.delete(recursive: true);
          });

          final download = HttpClient(Dio()).download(
            'http://${server.address.host}:${server.port}/book.fb2',
            file.path,
            onCancel: cancellation.future,
          );

          await firstChunkSent.future;
          cancellation.complete();

          await expectLater(
            download,
            throwsA(
              isA<HttpException>().having((error) => error.message, 'message', 'Cancelled'),
            ),
          );
          expect(file.exists(), completion(isFalse));
        },
        createHttpClient: (context) => _RealHttpClientFactory().create(context),
      );
    });
  });
}

class _RealHttpClientFactory extends io.HttpOverrides {
  io.HttpClient create(io.SecurityContext? context) => super.createHttpClient(context);
}
