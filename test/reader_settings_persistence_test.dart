import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/reader_settings_persistence.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ReaderSettingsPersistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    group('load', () {
      test('returns default settings when no saved data exists', () async {
        final settings = await ReaderSettingsPersistence.load();
        expect(settings.theme, ReaderTheme.system);
        expect(settings.mode, ReaderMode.paginated);
        expect(settings.fontSize, 16.0);
        expect(settings.lineHeight, 1.5);
        expect(settings.margin, 20.0);
        expect(settings.font, ReaderFont.literata);
        expect(settings.paragraphSpacing, 0.0);
        expect(settings.letterSpacing, 0.0);
        expect(settings.textAlign, ReaderTextAlign.left);
        expect(settings.autoThemeMode, AutoThemeMode.off);
        expect(settings.customDayHour, 7);
        expect(settings.customNightHour, 20);
      });

      test('loads saved settings correctly', () async {
        const savedSettings = ReaderSettings(
          theme: ReaderTheme.sepia,
          fontSize: 22.0,
          lineHeight: 1.7,
          margin: 24.0,
          letterSpacing: 0.5,
          autoThemeMode: AutoThemeMode.sunset,
          customDayHour: 8,
          customNightHour: 21,
        );
        await ReaderSettingsPersistence.save(savedSettings);

        final loaded = await ReaderSettingsPersistence.load();
        expect(loaded.theme, ReaderTheme.sepia);
        expect(loaded.mode, ReaderMode.paginated);
        expect(loaded.fontSize, 22.0);
        expect(loaded.lineHeight, 1.7);
        expect(loaded.margin, 24.0);
        expect(loaded.font, ReaderFont.literata);
        expect(loaded.paragraphSpacing, 0.0);
        expect(loaded.letterSpacing, 0.5);
        expect(loaded.textAlign, ReaderTextAlign.left);
        expect(loaded.autoThemeMode, AutoThemeMode.sunset);
        expect(loaded.customDayHour, 8);
        expect(loaded.customNightHour, 21);
      });

      test('drops the preset older versions stored for everyone, keeps a chosen one', () async {
        const chosen = ReaderSettings(activeColorPresetId: 'blue_light');
        await ReaderSettingsPersistence.save(chosen);
        expect((await ReaderSettingsPersistence.load()).activeColorPresetId, 'blue_light');

        final prefs = await SharedPreferences.getInstance();
        final key = prefs.getKeys().firstWhere(
          (k) => (prefs.get(k) is String) && prefs.getString(k)!.contains('activeColorPresetId'),
        );
        final old = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>
          ..remove('colorPresetChosen');
        await prefs.setString(key, jsonEncode(old));
        expect((await ReaderSettingsPersistence.load()).activeColorPresetId, isEmpty);
      });

      test('returns defaults for corrupted data', () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('reader_settings', 'not valid json {{{');

        final settings = await ReaderSettingsPersistence.load();
        expect(settings.theme, ReaderTheme.system);
        expect(settings.fontSize, 16.0);
      });

      test('returns defaults for missing fields in saved data', () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'reader_settings',
          jsonEncode({'theme': 'paper'}),
        );

        final settings = await ReaderSettingsPersistence.load();
        expect(settings.theme, ReaderTheme.paper);
        expect(settings.fontSize, 16.0); // default
        expect(settings.lineHeight, 1.5); // default
        expect(settings.scrollbarIndicator, isTrue); // default
      });

      test('handles unknown theme name gracefully', () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'reader_settings',
          jsonEncode({'theme': 'nonexistent'}),
        );

        final settings = await ReaderSettingsPersistence.load();
        expect(settings.theme, ReaderTheme.system); // fallback
      });

      test('handles unknown font name gracefully', () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'reader_settings',
          jsonEncode({'font': 'nonexistent'}),
        );

        final settings = await ReaderSettingsPersistence.load();
        expect(settings.font, ReaderFont.literata); // fallback
      });

      test('clamps persisted RSVP speed to a safe timer range', () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'reader_settings',
          jsonEncode({'rsvpWpm': 0}),
        );

        final settings = await ReaderSettingsPersistence.load();

        expect(settings.rsvpWpm, 100);
      });
    });

    group('save', () {
      test('persists settings to SharedPreferences', () async {
        const settings = ReaderSettings(
          theme: ReaderTheme.oled,
          fontSize: 20.0,
          font: ReaderFont.inter,
        );

        await ReaderSettingsPersistence.save(settings);
        final loaded = await ReaderSettingsPersistence.load();

        expect(loaded.theme, ReaderTheme.oled);
        expect(loaded.fontSize, 20.0);
        expect(loaded.font, ReaderFont.inter);
      });

      test('overwrites previous settings', () async {
        await ReaderSettingsPersistence.save(
          const ReaderSettings(theme: ReaderTheme.light),
        );
        await ReaderSettingsPersistence.save(
          const ReaderSettings(theme: ReaderTheme.bedtime),
        );

        final loaded = await ReaderSettingsPersistence.load();
        expect(loaded.theme, ReaderTheme.bedtime);
      });

      test('saves all fields correctly', () async {
        const settings = ReaderSettings(
          theme: ReaderTheme.sepia,
          twoPageEnabled: true,
          fontSize: 15.0,
          lineHeight: 1.3,
          margin: 8.0,
          paragraphSpacing: 4.0,
          letterSpacing: -0.3,
          textAlign: ReaderTextAlign.center,
          autoThemeMode: AutoThemeMode.custom,
          customDayHour: 6,
          customNightHour: 22,
        );

        await ReaderSettingsPersistence.save(settings);
        final loaded = await ReaderSettingsPersistence.load();

        expect(loaded.theme, ReaderTheme.sepia);
        expect(loaded.mode, ReaderMode.paginated);
        expect(loaded.twoPageEnabled, isTrue);
        expect(loaded.fontSize, 15.0);
        expect(loaded.lineHeight, 1.3);
        expect(loaded.margin, 8.0);
        expect(loaded.font, ReaderFont.literata);
        expect(loaded.paragraphSpacing, 4.0);
        expect(loaded.letterSpacing, -0.3);
        expect(loaded.textAlign, ReaderTextAlign.center);
        expect(loaded.autoThemeMode, AutoThemeMode.custom);
        expect(loaded.customDayHour, 6);
        expect(loaded.customNightHour, 22);
      });

      test('settings of an older version get the new gestures', () async {
        SharedPreferences.setMockInitialValues({
          'reader_settings':
              '{"verticalSwipeBrightness":true,"doubleTapAction":"toggleUI",'
              '"tapZoneWidth":0.33,"fontSize":24}',
        });
        expect(await ReaderSettingsPersistence.load(), const ReaderSettings(fontSize: 24));

        // What the reader chose after that stays.
        const chosen = ReaderSettings(
          verticalSwipeBrightness: true,
          doubleTapAction: DoubleTapAction.toggleUI,
          tapTurnsPages: true,
          tapZoneWidth: 0.33,
        );
        await ReaderSettingsPersistence.save(chosen);
        expect(await ReaderSettingsPersistence.load(), chosen);
      });

      test('the old look becomes closer, a chosen one stays', () async {
        Future<ReaderSettings> load(Map<String, Object> saved) async {
          SharedPreferences.setMockInitialValues({'reader_settings': jsonEncode(saved)});
          return ReaderSettingsPersistence.load();
        }

        const old = {
          'fontSize': 18.0,
          'lineHeight': 1.6,
          'paragraphSpacing': 20.0,
          'paragraphFirstLineIndent': 16.0,
          'paragraphIndentMode': 'firstLine',
        };
        expect(await load(old), const ReaderSettings());
        expect(await load({...old, 'fontSize': 24.0}), const ReaderSettings(fontSize: 24));

        // Paragraphs without an indent would run together without the gap.
        final plain = await load({...old, 'paragraphFirstLineIndent': 0.0});
        expect((plain.fontSize, plain.paragraphSpacing), (18, 20));

        const chosen = ReaderSettings(
          fontSize: 18,
          lineHeight: 1.6,
          paragraphSpacing: 20,
          paragraphFirstLineIndent: 16,
        );
        await ReaderSettingsPersistence.save(chosen);
        expect(await ReaderSettingsPersistence.load(), chosen);
      });

      test('round-trips every reader setting', () async {
        const settings = ReaderSettings(
          marginTop: 1,
          marginBottom: 2,
          marginLeft: 3,
          marginRight: 4,
          separateMargins: true,
          paragraphIndentMode: ParagraphIndentMode.emptyLine,
          scrollInertia: ScrollInertia.heavy,
          tapZoneWidth: 0.4,
          topLeftCornerTapAction: CornerTapAction.nextPage,
          topRightCornerTapAction: CornerTapAction.previousPage,
          bottomLeftCornerTapAction: CornerTapAction.addBookmark,
          bottomRightCornerTapAction: CornerTapAction.disabled,
          topLeftCornerLongPressAction: CornerLongPressAction.nextPage,
          topRightCornerLongPressAction: CornerLongPressAction.previousPage,
          bottomLeftCornerLongPressAction: CornerLongPressAction.addBookmark,
          bottomRightCornerLongPressAction: CornerLongPressAction.disabled,
          fullScreenMode: FullScreenMode.keepPanels,
          pageTurnHaptic: true,
          twoFingerChapterNavigation: true,
          customCss: 'p { color: red; }',
          scrollbarIndicator: false,
        );

        await ReaderSettingsPersistence.save(settings);

        expect(await ReaderSettingsPersistence.load(), settings);
      });
    });
  });
}
