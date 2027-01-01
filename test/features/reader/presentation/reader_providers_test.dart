import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/app/theme.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/daos/per_book_settings_dao.dart';
import 'package:glibusta/features/reader/data/per_book_settings_service.dart';
import 'package:glibusta/features/reader/data/reader_settings_persistence.dart';
import 'package:glibusta/features/reader/data/reader_typography_persistence.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('choosing a theme drops the colour preset that would override it', () {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(container.listen(readerSettingsProvider, (_, _) {}).close);

    container.read(readerSettingsProvider.notifier)
      ..updateActiveColorPresetId('sepia')
      ..updateTheme(ReaderTheme.dark);

    final settings = container.read(readerSettingsProvider);
    expect(settings.theme, ReaderTheme.dark);
    expect(settings.activeColorPresetId, isEmpty);
  });

  test('resetTypography restores readable defaults without changing reading preferences', () {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final subscription = container.listen(readerSettingsProvider, (_, _) {});
    addTearDown(subscription.close);

    container.read(readerSettingsProvider.notifier)
      ..updateTheme(ReaderTheme.bedtime)
      ..updateMode(ReaderMode.continuous)
      ..updateHyphenation(true)
      ..updateFontSize(32)
      ..updateLineHeight(1.9)
      ..updateMargin(8)
      ..updateSeparateMargins(true)
      ..updateMarginLeft(4)
      ..updateLetterSpacing(0.5)
      ..updateWordSpacing(2)
      ..updateFontWeightDelta(1)
      ..updateTextAlign(ReaderTextAlign.center)
      ..updateParagraphFirstLineIndent(48)
      ..updateParagraphIndentMode(ParagraphIndentMode.custom)
      ..updateOldStyleFigures(true)
      ..updateSmallCaps(true)
      ..resetTypography();

    expect(
      container.read(readerSettingsProvider),
      const ReaderSettings(
        theme: ReaderTheme.bedtime,
        mode: ReaderMode.continuous,
        hyphenation: true,
      ),
    );
  });

  test('applying a per-book profile does not replace global reader settings', () async {
    SharedPreferences.setMockInitialValues({});
    const global = ReaderSettings(theme: ReaderTheme.paper);
    const perBook = ReaderSettings(theme: ReaderTheme.bedtime, fontSize: 24);
    await ReaderSettingsPersistence.save(global);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final subscription = container.listen(readerSettingsProvider, (_, _) {});
    addTearDown(subscription.close);

    container.read(readerSettingsProvider);
    await Future<void>.delayed(Duration.zero);

    container.read(readerSettingsProvider.notifier).applyProfile(perBook);
    await Future<void>.delayed(const Duration(milliseconds: 350));

    expect(await ReaderSettingsPersistence.load(), global);
  });

  test('a change in a book with its own settings leaves the common ones alone', () async {
    SharedPreferences.setMockInitialValues({});
    const global = ReaderSettings(theme: ReaderTheme.paper);
    await ReaderSettingsPersistence.save(global);
    await ReaderTypographyPersistence.save('book', const ReaderTypography(lineHeight: 2));
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final service = PerBookSettingsService(PerBookSettingsDao(db));
    await service.saveBookSetting(bookId: 'book', key: 'fontSize', value: 26.0);

    final container = ProviderContainer(
      overrides: [perBookSettingsServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);
    container.listen(readerSettingsProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);

    container.read(readerSettingsProvider.notifier)
      ..applyProfile(global.copyWith(fontSize: 26, lineHeight: 2), bookId: 'book')
      ..updateBrightness(0.4)
      ..updateLineHeight(1.8)
      ..updateFontSize(28);
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(await ReaderSettingsPersistence.load(), global.copyWith(brightness: 0.4));
    expect((await service.getEffectiveSettings('book')).fontSize, 28);
    expect((await ReaderTypographyPersistence.load('book')).lineHeight, 1.8);
  });

  test('the small print of a book waits while low vision mode is on', () async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final service = PerBookSettingsService(PerBookSettingsDao(db));
    await service.saveBookSetting(bookId: 'book', key: 'fontSize', value: 14.0);
    await ReaderTypographyPersistence.save('book', const ReaderTypography(lineHeight: 1.1));
    final container = ProviderContainer(
      overrides: [perBookSettingsServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);
    container.listen(readerSettingsProvider, (_, _) {});
    final notifier = container.read(readerSettingsProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    notifier.applyProfile(await service.getEffectiveSettings('book'), bookId: 'book');
    expect(container.read(readerSettingsProvider).fontSize, 14);

    container.read(lowVisionProvider.notifier).set(true);
    await notifier.setLowVision(true);
    expect(container.read(readerSettingsProvider).fontSize, 26);
    expect((await service.getEffectiveSettings('book', isLowVision: true)).lineHeight, 1.5);

    // A size chosen in this mode is for all books and leaves the own one alone.
    notifier.updateFontSize(30);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect((await service.getEffectiveSettings('book', isLowVision: true)).fontSize, 30);

    container.read(lowVisionProvider.notifier).set(false);
    await notifier.setLowVision(false);
    expect(container.read(readerSettingsProvider).fontSize, 14);
    expect(container.read(readerSettingsProvider).lineHeight, 1.1);
  });
}
