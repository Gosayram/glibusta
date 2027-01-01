import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/app/theme.dart';
import 'package:glibusta/features/reader/data/reader_colors.dart';
import 'package:glibusta/features/reader/data/reader_settings_persistence.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('low vision look is saved, turning it off brings the old look back', () async {
    SharedPreferences.setMockInitialValues({});
    const mine = ReaderSettings(
      theme: ReaderTheme.sepia,
      fontSize: 20,
      textAlign: ReaderTextAlign.justify,
      volumeButtonsEnabled: true,
      pageTurnAnimation: PageTurnAnimation.stack,
      mode: ReaderMode.continuous,
    );
    await ReaderSettingsPersistence.save(mine);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(readerSettingsProvider, (_, _) {});
    final notifier = container.read(readerSettingsProvider.notifier);

    await notifier.setLowVision(true);
    final on = await ReaderSettingsPersistence.load();
    expect(on.theme, ReaderTheme.system);
    expect(on.fontSize, greaterThan(24));
    expect(on.textAlign, ReaderTextAlign.left);
    expect(on.volumeButtonsEnabled, isTrue);
    expect(on.pageTurnAnimation, mine.pageTurnAnimation);
    expect(on.mode, mine.mode);
    expect(container.read(readerSettingsProvider), on);

    // A setting changed meanwhile that is not a part of the look survives.
    notifier.updateVolumeButtonsEnabled(false);
    await notifier.setLowVision(false);
    expect(
      await ReaderSettingsPersistence.load(),
      mine.copyWith(volumeButtonsEnabled: false),
    );
  });

  test('high contrast colours reach 7:1', () {
    for (final theme in ReaderTheme.values.where((theme) => theme.isHighContrast)) {
      final preview = ReaderColors.forTheme(theme).preview;
      expect(preview.textContrast, greaterThan(15), reason: theme.name);
      expect(preview.linkContrast, greaterThan(7), reason: theme.name);
    }
    for (final theme in [
      AppTheme.buildLightTheme(highContrast: true),
      AppTheme.buildDarkTheme(highContrast: true),
    ]) {
      final scheme = theme.colorScheme;
      for (final (text, background) in [
        (scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
        (scheme.primary, scheme.surface),
        (scheme.error, scheme.surface),
        (scheme.onPrimary, scheme.primary),
        (scheme.onSecondaryContainer, scheme.secondaryContainer),
      ]) {
        expect(ReaderColorContrast.ratio(text, background), greaterThan(7));
      }
    }
  });

  test('a larger system font is kept', () {
    expect(AppTheme.lowVisionScaler(TextScaler.noScaling).scale(10), 13);
    expect(AppTheme.lowVisionScaler(const TextScaler.linear(2)).scale(10), 20);
    // Letters of a book are large already, both must not multiply.
    double page(double system) => AppTheme.lowVisionPageScaler(
      AppTheme.lowVisionScaler(TextScaler.linear(system)),
    ).scale(26);
    expect(page(1), 26);
    expect(page(1.5), 26);
    expect(page(2), closeTo(32, 0.01));
  });
}
