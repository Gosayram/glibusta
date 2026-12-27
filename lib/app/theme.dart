import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_radius.dart';

part 'theme.g.dart';

@Riverpod(keepAlive: true)
class ThemeModeNotifier extends _$ThemeModeNotifier {
  static const _key = 'theme_mode';
  bool _changed = false;

  @override
  ThemeMode build() {
    unawaited(_load());
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = ThemeMode.values.asNameMap()[prefs.getString(_key)];
    if (saved != null && ref.mounted && !_changed) state = saved;
  }

  void setMode(ThemeMode mode) {
    _changed = true;
    state = mode;
    unawaited(SharedPreferences.getInstance().then((prefs) => prefs.setString(_key, mode.name)));
  }
}

class AppTheme {
  AppTheme._();

  /// Used where the system offers no palette: Android 11 and older, macOS.
  static const _fallbackSeed = Color(0xFF2B5C6B);

  static ThemeData buildLightTheme({ColorScheme? dynamicScheme}) =>
      _build(Brightness.light, dynamicScheme);

  static ThemeData buildDarkTheme({ColorScheme? dynamicScheme}) =>
      _build(Brightness.dark, dynamicScheme);

  static ThemeData _build(Brightness brightness, ColorScheme? dynamicScheme) {
    // The system scheme lacks the surfaceContainer roles, so only its key
    // colour is used and the rest is generated.
    final scheme = ColorScheme.fromSeed(
      seedColor: dynamicScheme?.primary ?? _fallbackSeed,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, fontFamily: 'Inter');
    final text = base.textTheme;

    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
      ),
      chipTheme: const ChipThemeData(showCheckmark: false),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
