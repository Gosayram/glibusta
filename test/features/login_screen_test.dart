import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/auth/auth_repository.dart';
import 'package:glibusta/core/config/app_settings.dart';
import 'package:glibusta/features/auth/presentation/login_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends Mock implements AuthRepository {}

void main() {
  setUp(() => dotenv.loadFromString(envString: 'BASE_URL=https://site.test'));

  for (final (error, text) in [
    (const AuthException('refused'), 'Вход не выполнен: проверьте имя и пароль'),
    (
      const AuthException('no form', isRefusal: false),
      'Вход не выполнен: сайт не отвечает. Попробуйте ещё раз позже.',
    ),
  ]) {
    testWidgets('the reason of a failed login stays on the screen: $error', (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final repository = _Repository();
      when(
        () => repository.login(name: 'user', password: 'password', persistent: true),
      ).thenThrow(error);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(repository)],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'user');
      await tester.enterText(find.byType(TextFormField).last, 'password');
      await tester.tap(find.text('Войти'));
      await tester.pumpAndSettle(const Duration(seconds: 10));

      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('a silent site lets the reader sign in through a mirror', (tester) async {
    dotenv.loadFromString(
      envString: 'BASE_URL=https://site.test\nMIRRORS=https://mirror.test,http://open.test',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final repository = _Repository();
    when(
      () => repository.login(name: 'user', password: 'password', persistent: true),
    ).thenThrow(const AuthException('no form', isRefusal: false));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(LoginScreen)))
      ..listen(appSettingsControllerProvider, (_, _) {});
    expect(find.textContaining('Войти через'), findsNothing);

    await tester.enterText(find.byType(TextFormField).first, 'user');
    await tester.enterText(find.byType(TextFormField).last, 'password');
    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle(const Duration(seconds: 10));
    // A password does not go through an address without encryption.
    expect(find.text('Войти через open.test'), findsNothing);
    expect(container.read(appSettingsControllerProvider).baseUrl, 'https://site.test');

    await tester.ensureVisible(find.text('Войти через mirror.test'));
    await tester.tap(find.text('Войти через mirror.test'));
    await tester.pumpAndSettle(const Duration(seconds: 10));
    final settings = container.read(appSettingsControllerProvider);
    expect(settings.baseUrl, 'https://mirror.test');
    expect(settings.mirrors, contains('https://site.test'));
    verify(
      () => repository.login(name: 'user', password: 'password', persistent: true),
    ).called(2);
  });
}
