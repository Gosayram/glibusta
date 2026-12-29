import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/auth/auth_repository.dart';
import 'package:glibusta/core/http/app_interceptors.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _interceptorProvider = Provider(AuthInterceptor.new);

void main() {
  test('the session goes only to the site it belongs to', () async {
    SharedPreferences.setMockInitialValues({'auth_session_name': 'reader'});
    FlutterSecureStorage.setMockInitialValues({'auth_session_cookies': 'SESS=secret'});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(authStateProvider.future);
    // Nobody watches the session, it must be there for the next request all the same.
    await container.pump();

    Object? cookieFor(String url) {
      final options = RequestOptions(baseUrl: 'https://lib.example', path: url);
      container.read(_interceptorProvider).onRequest(options, RequestInterceptorHandler());
      return options.headers['Cookie'];
    }

    expect(cookieFor('/b/1'), 'SESS=secret');
    expect(cookieFor('https://example.org/font.ttf'), isNull);
    expect(cookieFor('http://lib.example/'), isNull);
  });
}
