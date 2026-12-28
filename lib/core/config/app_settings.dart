import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'app_settings.g.dart';
part 'app_settings.freezed.dart';

@freezed
abstract class AppSettings with _$AppSettings {
  const factory AppSettings({
    required String baseUrl,
    @Default([]) List<String> defaultMirrors,
    @Default([]) List<String> customMirrors,
    @Default(Duration(seconds: 30)) Duration requestTimeout,
    @Default(3) int maxConcurrentDownloads,
    @Default(false) bool enableLogging,
  }) = _AppSettings;
  const AppSettings._();

  factory AppSettings.fromEnv() {
    if (!dotenv.isEveryDefined(['BASE_URL'])) {
      throw StateError(
        'Required environment variable BASE_URL is not defined. '
        'Check your .env file.',
      );
    }
    final baseUrl = dotenv.get('BASE_URL', fallback: '');
    final mirrorsRaw = dotenv.get('MIRRORS', fallback: '');
    final mirrors = mirrorsRaw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final maxConcurrentDownloads = dotenv.getInt('CONCURRENT_DOWNLOADS', fallback: 3);

    return AppSettings(
      baseUrl: baseUrl,
      defaultMirrors: mirrors,
      maxConcurrentDownloads: maxConcurrentDownloads,
    );
  }

  List<String> get mirrors => [...defaultMirrors, ...customMirrors];
}

const _baseUrlKey = 'app_base_url';
const _mirrorsKey = 'app_custom_mirrors';
const _downloadsKey = 'app_max_concurrent_downloads';

/// Whether [value] is an address of a site: `https://example.com`.
bool isSiteAddress(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && uri.isScheme('http') | uri.isScheme('https') && uri.host.isNotEmpty;
}

@riverpod
class AppSettingsController extends _$AppSettingsController {
  @override
  AppSettings build() {
    unawaited(_load());
    return AppSettings.fromEnv();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    state = state.copyWith(
      baseUrl: prefs.getString(_baseUrlKey) ?? state.baseUrl,
      customMirrors: prefs.getStringList(_mirrorsKey) ?? state.customMirrors,
      maxConcurrentDownloads: prefs.getInt(_downloadsKey) ?? state.maxConcurrentDownloads,
    );
  }

  void _save(Future<void> Function(SharedPreferences prefs) write) =>
      unawaited(SharedPreferences.getInstance().then(write));

  /// An empty [baseUrl] returns the built-in address.
  void updateBaseUrl(String baseUrl) {
    if (baseUrl.isEmpty) {
      state = state.copyWith(baseUrl: AppSettings.fromEnv().baseUrl);
      return _save((prefs) => prefs.remove(_baseUrlKey));
    }
    _save((prefs) => prefs.setString(_baseUrlKey, baseUrl));
    state = state.copyWith(baseUrl: baseUrl);
  }

  void updateCustomMirrors(List<String> customMirrors) {
    _save((prefs) => prefs.setStringList(_mirrorsKey, customMirrors));
    state = state.copyWith(customMirrors: customMirrors);
  }

  void updateMaxConcurrentDownloads(int maxConcurrentDownloads) {
    _save((prefs) => prefs.setInt(_downloadsKey, maxConcurrentDownloads));
    state = state.copyWith(maxConcurrentDownloads: maxConcurrentDownloads);
  }

  void updateEnableLogging(bool enableLogging) {
    state = state.copyWith(enableLogging: enableLogging);
  }
}
