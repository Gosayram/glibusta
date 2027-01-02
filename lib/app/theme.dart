import 'dart:async';
import 'dart:math' as math;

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

/// Larger and bolder interface with strong contrast for people with low vision.
@Riverpod(keepAlive: true)
class LowVision extends _$LowVision {
  static const _key = 'low_vision';
  bool _changed = false;

  @override
  bool build() {
    unawaited(_load());
    return false;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_key) ?? false;
    if (ref.mounted && !_changed) state = saved;
  }

  void set(bool on) {
    _changed = true;
    state = on;
    unawaited(SharedPreferences.getInstance().then((prefs) => prefs.setBool(_key, on)));
  }
}

class AppTheme {
  AppTheme._();

  /// Used where the system offers no palette: Android 11 and older, macOS.
  static const _fallbackSeed = Color(0xFF2B5C6B);

  static ThemeData buildLightTheme({ColorScheme? dynamicScheme, bool highContrast = false}) =>
      _build(Brightness.light, dynamicScheme, highContrast);

  static ThemeData buildDarkTheme({ColorScheme? dynamicScheme, bool highContrast = false}) =>
      _build(Brightness.dark, dynamicScheme, highContrast);

  /// At least 1.3 times larger; a bigger font chosen in the system stays.
  static TextScaler lowVisionScaler(TextScaler system) =>
      system.scale(14) < 14 * 1.3 ? const TextScaler.linear(1.3) : system;

  /// The look of books in this mode has large letters already, 26 instead of 16. They
  /// grow only when the system font would make the usual ones even larger.
  static TextScaler lowVisionPageScaler(TextScaler app) =>
      TextScaler.linear(math.max(1, app.scale(16) / 26));

  static ThemeData _build(Brightness brightness, ColorScheme? dynamicScheme, bool highContrast) {
    // The system scheme lacks the surfaceContainer roles, so only its key
    // colour is used and the rest is generated.
    var scheme = ColorScheme.fromSeed(
      seedColor: dynamicScheme?.primary ?? _fallbackSeed,
      brightness: brightness,
      contrastLevel: highContrast ? 1 : 0,
    );
    if (highContrast) {
      scheme = scheme.copyWith(
        surface: brightness == Brightness.light ? Colors.white : Colors.black,
        onSurfaceVariant: scheme.onSurface,
        outlineVariant: scheme.outline,
      );
    }
    final body = highContrast ? FontWeight.w500 : null;
    // The default spacing is made for Roboto, Inter is wide by itself.
    final spacing = highContrast ? null : 0.0;
    final base = ThemeData(colorScheme: scheme, fontFamily: 'Inter');
    final text = base.textTheme;

    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        bodyLarge: text.bodyLarge?.copyWith(fontWeight: body, letterSpacing: spacing),
        bodyMedium: text.bodyMedium?.copyWith(fontWeight: body, letterSpacing: spacing),
        bodySmall: text.bodySmall?.copyWith(fontWeight: body, letterSpacing: spacing),
        labelMedium: text.labelMedium?.copyWith(letterSpacing: spacing),
        labelSmall: text.labelSmall?.copyWith(letterSpacing: spacing),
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
      // The default track is the secondary container, in the low-vision mode nearly the colour
      // of the bar itself.
      progressIndicatorTheme: ProgressIndicatorThemeData(
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: UnderlineInputBorder(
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
