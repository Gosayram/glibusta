import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/auth_repository.dart';
import '../../../core/config/app_settings.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/whole_words_text.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _persistent = true;
  bool _obscurePassword = true;
  String? _error;
  bool _siteIsSilent = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedCredentials());
    ref.listenManual(authStateProvider, (prev, next) {
      final data = next.value;
      if (data != null && data.isAuthenticated && mounted) {
        Navigator.of(context).pop();
        unawaited(SmartDialog.showToast('Вход выполнен успешно'));
      }
      if (next.hasError && !next.isLoading && mounted) {
        final error = next.error;
        setState(() {
          _siteIsSilent = error is! AuthException || !error.isRefusal;
          _error = _siteIsSilent
              ? 'Вход не выполнен: сайт не отвечает. Попробуйте ещё раз позже.'
              : 'Вход не выполнен: проверьте имя и пароль';
        });
      }
    });
  }

  Future<void> _loadSavedCredentials() async {
    final secureStorage = ref.read(flutterSecureStorageProvider);
    final username = await secureStorage.read(key: 'auth_username');
    final password = await secureStorage.read(key: 'auth_password');
    if (username != null && mounted) {
      _nameController.text = username;
    }
    if (password != null && mounted) {
      _passwordController.text = password;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authAsync = ref.watch(authStateProvider);
    final mirrors = _error != null && _siteIsSilent ? _otherAddresses() : const <String>[];

    return Scaffold(
      appBar: const AdaptiveAppBar(
        title: Text('Вход'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding:
                const EdgeInsets.all(24) +
                EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.person_outline,
                    size: 64,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 32),
                  AutofillGroup(
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _nameController,
                          autofillHints: const [AutofillHints.username],
                          decoration: const InputDecoration(
                            labelText: 'Имя пользователя',
                            prefixIcon: Icon(Icons.person),
                          ),
                          textInputAction: TextInputAction.next,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Введите имя пользователя';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          autofillHints: const [AutofillHints.password],
                          obscureText: _obscurePassword,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'Пароль',
                            prefixIcon: const Icon(Icons.lock),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword ? 'Показать пароль' : 'Скрыть пароль',
                              icon: Icon(
                                _obscurePassword ? Icons.visibility : Icons.visibility_off,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                          ),
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _login(),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Введите пароль';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    value: _persistent,
                    onChanged: (value) {
                      setState(() {
                        _persistent = value ?? true;
                      });
                    },
                    title: const Text('Запомнить меня'),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  if (_error case final error?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                  if (mirrors.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Можно войти через зеркало. Оно получит имя и пароль '
                      'и станет основным адресом сайта.',
                    ),
                    for (final mirror in mirrors)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: OutlinedButton(
                          onPressed: authAsync.isLoading ? null : () => _loginThrough(mirror),
                          child: Text('Войти через ${Uri.parse(mirror).host}'),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: authAsync.isLoading ? null : _login,
                      child: authAsync.isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Войти'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () async {
                      final baseUrl = ref.read(appSettingsControllerProvider).baseUrl;
                      final base = baseUrl.endsWith('/')
                          ? baseUrl.substring(0, baseUrl.length - 1)
                          : baseUrl;
                      final uri = Uri.parse('$base/user/register');
                      // Not canLaunchUrl: Android 11 and newer hide the browsers from it.
                      var opened = false;
                      try {
                        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
                      } on Object {
                        // The message below says it.
                      }
                      if (!opened) unawaited(SmartDialog.showToast('Не удалось открыть ссылку'));
                    },
                    child: const WholeWordsText('Нет аккаунта? Зарегистрироваться'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Mirrors that may get a password: only with encryption.
  List<String> _otherAddresses() {
    final settings = ref.watch(appSettingsControllerProvider);
    final hosts = {Uri.parse(settings.baseUrl).host};
    return [
      for (final mirror in settings.mirrors)
        if (Uri.tryParse(mirror) case final uri?
            when uri.isScheme('https') && uri.host.isNotEmpty && hosts.add(uri.host))
          mirror,
    ];
  }

  /// A session belongs to one site, so the mirror takes the place of the main address,
  /// which stays in the list of mirrors.
  void _loginThrough(String mirror) {
    if (!_formKey.currentState!.validate()) return;
    final settings = ref.read(appSettingsControllerProvider);
    final controller = ref.read(appSettingsControllerProvider.notifier);
    if (!settings.mirrors.contains(settings.baseUrl)) {
      controller.updateCustomMirrors([...settings.customMirrors, settings.baseUrl]);
    }
    controller.updateBaseUrl(mirror);
    _login();
  }

  void _login() {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _error = null);

    unawaited(
      ref
          .read(authStateProvider.notifier)
          .login(
            _nameController.text.trim(),
            _passwordController.text,
            _persistent,
          ),
    );
  }
}
