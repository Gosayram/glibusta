import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/auth/auth_repository.dart';
import 'package:glibusta/core/config/app_settings.dart';
import 'package:glibusta/core/http/dio_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthStateNotifier {
  _Auth({required this.canSignIn});

  final bool canSignIn;
  int signIns = 0;

  @override
  Future<AuthStateData> build() async => const AuthStateData();

  @override
  Future<bool> tryAutoLogin() async {
    signIns++;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return canSignIn;
  }
}

/// Answers 401 until somebody signs in.
class _Site implements HttpClientAdapter {
  _Site(this.auth);

  final _Auth auth;
  int requests = 0;
  bool alwaysRefuses = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    final isOpen = auth.canSignIn && auth.signIns > 0 && !alwaysRefuses;
    return ResponseBody.fromString(isOpen ? 'page' : '', isOpen ? 200 : 401);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'BASE_URL=https://lib.example');
    SharedPreferences.setMockInitialValues({});
  });

  (Dio, _Auth, _Site) create({required bool canSignIn}) {
    final auth = _Auth(canSignIn: canSignIn);
    final site = _Site(auth);
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(() => auth),
        dioProvider.overrideWith((ref) {
          final baseUrl = ref.watch(appSettingsControllerProvider).baseUrl;
          final dio = Dio(BaseOptions(baseUrl: baseUrl, responseType: ResponseType.plain))
            ..httpClientAdapter = site;
          return dio..interceptors.add(SessionRefreshInterceptor(ref, dio));
        }),
      ],
    );
    addTearDown(container.dispose);
    return (container.listen(dioProvider, (_, _) {}).read(), auth, site);
  }

  test('requests refused together sign in once and are all sent again', () async {
    final (dio, auth, site) = create(canSignIn: true);

    final answers = await Future.wait([for (var i = 0; i < 3; i++) dio.get<String>('/b/$i')]);

    expect(answers.map((a) => a.data), everyElement('page'));
    expect(auth.signIns, 1);
    expect(site.requests, 6);
  });

  test('without a saved password the refusal comes back', () async {
    final (dio, _, site) = create(canSignIn: false);

    await expectLater(dio.get<String>('/b/1'), throwsA(isA<DioException>()));
    expect(site.requests, 1);
  });

  test('a page closed even after the sign-in is not asked for forever', () async {
    final (dio, auth, site) = create(canSignIn: true);
    site.alwaysRefuses = true;

    await expectLater(dio.get<String>('/b/1'), throwsA(isA<DioException>()));
    expect((auth.signIns, site.requests), (1, 2));
  });
}
