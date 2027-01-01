@Tags(['live'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io' show HttpOverrides, Platform;

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/auth/auth_repository.dart';
import 'package:glibusta/core/config/app_settings.dart';
import 'package:glibusta/core/http/app_interceptors.dart';
import 'package:glibusta/core/theme/app_duration.dart';

/// Needs FLIBUSTA_USER and FLIBUSTA_PASSWORD in the environment. They go to the
/// main site only and never into the output.
void main() {
  final name = Platform.environment['FLIBUSTA_USER'] ?? '';
  final password = Platform.environment['FLIBUSTA_PASSWORD'] ?? '';

  test(
    'signs in, is known by its session and signs out',
    skip: name.isEmpty || password.isEmpty ? 'no account in the environment' : false,
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await dotenv.load();
      // The test binding answers every request with 400 instead of the network.
      HttpOverrides.global = null;
      final baseUrl = AppSettings.fromEnv().baseUrl;
      expect(Uri.parse(baseUrl).scheme, 'https', reason: 'a password needs an encrypted site');
      final dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: AppDuration.httpConnect,
          receiveTimeout: AppDuration.httpReceive,
          responseType: ResponseType.plain,
          headers: {'User-Agent': 'Mozilla/5.0'},
        ),
      );
      final repository = AuthRepository(dio);

      final session = await repository.login(name: name, password: password);
      expect(session.cookies.isNotEmpty, isTrue);

      dio.options.headers['Cookie'] = sessionCookie(session, Uri.parse(baseUrl), baseUrl);
      final page = await dio.get<String>('/');
      expect(page.data!.contains('/user/logout'), isTrue, reason: 'the site knows the user');

      await repository.logout(session);
      final after = await dio.get<String>('/');
      expect(after.data!.contains('/user/logout'), isFalse, reason: 'the session is over');
    },
  );
}
