import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../app/theme.dart';
import '../../../core/logging/app_logger.dart';
import '../data/per_book_settings_service.dart';
import '../data/reader_settings_persistence.dart';
import '../domain/reader.dart';

part 'reader_providers.g.dart';

// NOTE: ReaderSettingsNotifier intentionally uses the unawaited(_loadFromPrefs())
// pattern instead of AsyncNotifier. Migration would require updating 18+ consumer
// sites and 25+ setters to handle AsyncValue. The default ReaderSettings() is a
// reasonable fallback — the flash is brief. Migrate if Riverpod adds auto-unwrapping.
@riverpod
class ReaderSettingsNotifier extends _$ReaderSettingsNotifier {
  Timer? _saveDebouncer;
  bool _isApplyingTransientProfile = false;
  Map<String, Object?> _unsaved = {};

  /// The open book and the store of its own settings.
  (String, PerBookSettingsService)? _book;

  // A field: the last save runs when ref cannot be read.
  bool _isLowVision = false;

  @override
  ReaderSettings build() {
    _loadFromPrefs();
    ref.listen(lowVisionProvider, (_, on) => _isLowVision = on, fireImmediately: true);
    listenSelf((prev, next) {
      // The first value is a stand-in until the saved settings are read.
      if (prev != null && prev != next) {
        if (_isApplyingTransientProfile) return;
        _unsaved.addAll(ReaderSettingsPersistence.changes(prev, next));
        _saveDebouncer?.cancel();
        _saveDebouncer = Timer(const Duration(milliseconds: 300), () => unawaited(_save()));
      }
    });
    ref.onDispose(() => unawaited(_save()));
    return const ReaderSettings();
  }

  Future<void> _save() async {
    _saveDebouncer?.cancel();
    if (_unsaved.isEmpty) return;
    var changes = _unsaved;
    _unsaved = {};
    try {
      if (_book case (final bookId, final service)?) {
        changes = await service.saveOwnChanges(bookId, changes, isLowVision: _isLowVision);
      }
    } on Object catch (e) {
      AppLogger().warning('Settings of a book are not saved: $e', name: 'Reader', error: e);
    }
    await ReaderSettingsPersistence.saveChanges(changes);
  }

  void _loadFromPrefs() {
    unawaited(
      ReaderSettingsPersistence.load().then((settings) {
        // Riverpod swallows state writes after disposal, but guard defensively.
        if (state != const ReaderSettings()) return;
        applyProfile(settings);
      }),
    );
  }

  void updateTheme(ReaderTheme theme) {
    state = state.copyWith(theme: theme, activeColorPresetId: '');
  }

  void updateUiTheme(ReaderTheme? uiTheme) {
    state = state.copyWith(uiTheme: uiTheme);
  }

  void updateFontSize(double fontSize) {
    state = state.copyWith(fontSize: fontSize);
  }

  void updateNoteFontSize(double? fontSize) {
    state = state.copyWith(noteFontSize: fontSize);
  }

  void updateMode(ReaderMode mode) {
    state = state.copyWith(mode: mode);
  }

  void updateTwoPageEnabled(bool enabled) {
    state = state.copyWith(twoPageEnabled: enabled);
  }

  /// Updates the current book's layout profile without overwriting the
  /// reader-wide default in SharedPreferences.
  void applyPerBookTwoPageEnabled(bool enabled) {
    _isApplyingTransientProfile = true;
    state = state.copyWith(twoPageEnabled: enabled);
    _isApplyingTransientProfile = false;
  }

  void updateFont(ReaderFont font) {
    state = state.copyWith(font: font);
  }

  void updateLineHeight(double lineHeight) {
    state = state.copyWith(lineHeight: lineHeight);
  }

  void updateMargin(double margin) {
    state = state.copyWith(margin: margin);
  }

  void updateSeparateMargins(bool enabled) {
    state = state.copyWith(separateMargins: enabled);
  }

  void updateMarginAsPercent(bool enabled) {
    if (enabled == state.marginAsPercent) return;
    // On a phone one percent is about 4 px: the page keeps its look.
    final scale = enabled ? 0.25 : 4.0;
    state = state.copyWith(
      marginAsPercent: enabled,
      margin: state.margin * scale,
      marginTop: state.marginTop * scale,
      marginBottom: state.marginBottom * scale,
      marginLeft: state.marginLeft * scale,
      marginRight: state.marginRight * scale,
    );
  }

  void updateMarginTop(double value) {
    state = state.copyWith(marginTop: value);
  }

  void updateMarginBottom(double value) {
    state = state.copyWith(marginBottom: value);
  }

  void updateMarginLeft(double value) {
    state = state.copyWith(marginLeft: value);
  }

  void updateMarginRight(double value) {
    state = state.copyWith(marginRight: value);
  }

  void updateParagraphSpacing(double spacing) {
    state = state.copyWith(paragraphSpacing: spacing);
  }

  void updateLetterSpacing(double spacing) {
    state = state.copyWith(letterSpacing: spacing);
  }

  void updateWordSpacing(double spacing) {
    state = state.copyWith(wordSpacing: spacing);
  }

  void updateFontWeightDelta(double delta) {
    state = state.copyWith(fontWeightDelta: delta);
  }

  void applyTypographyPreset({
    required ReaderFont font,
    required int fontSize,
    required double lineHeight,
    required double margin,
    required double paragraphSpacing,
    required double paragraphFirstLineIndent,
    required ReaderTextAlign textAlign,
    ReaderTheme? theme,
  }) {
    state = state.copyWith(
      font: font,
      fontSize: fontSize.toDouble(),
      lineHeight: lineHeight,
      margin: margin,
      paragraphSpacing: paragraphSpacing,
      paragraphFirstLineIndent: paragraphFirstLineIndent,
      textAlign: textAlign,
    );
    if (theme != null) {
      updateTheme(theme);
    }
  }

  /// Restores only the settings that affect text readability.
  ///
  /// Theme, reading mode, gestures, and language-specific hyphenation remain
  /// untouched so this is safe to use as a quick recovery from an unsuitable
  /// font or spacing configuration.
  void resetTypography() {
    const defaults = ReaderSettings();
    state = state.copyWith(
      fontSize: defaults.fontSize,
      noteFontSize: defaults.noteFontSize,
      lineHeight: defaults.lineHeight,
      margin: defaults.margin,
      marginTop: defaults.marginTop,
      marginBottom: defaults.marginBottom,
      marginLeft: defaults.marginLeft,
      marginRight: defaults.marginRight,
      separateMargins: defaults.separateMargins,
      font: defaults.font,
      paragraphSpacing: defaults.paragraphSpacing,
      letterSpacing: defaults.letterSpacing,
      wordSpacing: defaults.wordSpacing,
      fontWeightDelta: defaults.fontWeightDelta,
      textAlign: defaults.textAlign,
      paragraphFirstLineIndent: defaults.paragraphFirstLineIndent,
      paragraphIndentMode: defaults.paragraphIndentMode,
      oldStyleFigures: defaults.oldStyleFigures,
      smallCaps: defaults.smallCaps,
    );
  }

  /// Large print by GOST R 59587-2021: sans-serif, a little bolder, ragged right,
  /// strong contrast (the system theme has it in this mode). Spacing follows the W3C notes on adapting text.
  /// Turning it off brings back the look the reader had before.
  Future<void> setLowVision(bool on) async {
    await _save();
    const beforeKey = ReaderSettingsPersistence.beforeLowVisionKey;
    final global = await ReaderSettingsPersistence.load();
    if (on) await ReaderSettingsPersistence.save(global, key: beforeKey);
    final look = on
        ? const ReaderSettings().copyWith(
            font: ReaderFont.inter,
            fontSize: 26,
            noteFontSize: 22,
            lineHeight: 1.5,
            letterSpacing: 0.5,
            wordSpacing: 3,
            fontWeightDelta: 0.3,
            paragraphSpacing: 13,
            // Few words fit in a line: a gap tells paragraphs apart and costs no width.
            paragraphFirstLineIndent: 0,
            margin: 16,
            ignoreBookAlignment: true,
          )
        : await ReaderSettingsPersistence.load(key: beforeKey);
    // Only the look changes: gestures and the rest stay as the reader set them.
    ReaderSettings apply(ReaderSettings current) => current.copyWith(
      theme: look.theme,
      activeColorPresetId: look.activeColorPresetId,
      autoThemeMode: look.autoThemeMode,
      backgroundStyle: look.backgroundStyle,
      warmth: look.warmth,
      font: look.font,
      fontSize: look.fontSize,
      noteFontSize: look.noteFontSize,
      lineHeight: look.lineHeight,
      letterSpacing: look.letterSpacing,
      wordSpacing: look.wordSpacing,
      fontWeightDelta: look.fontWeightDelta,
      paragraphSpacing: look.paragraphSpacing,
      paragraphFirstLineIndent: look.paragraphFirstLineIndent,
      paragraphIndentMode: look.paragraphIndentMode,
      margin: look.margin,
      separateMargins: look.separateMargins,
      textAlign: look.textAlign,
      ignoreBookAlignment: look.ignoreBookAlignment,
      hyphenation: look.hyphenation,
      smallCaps: look.smallCaps,
      oldStyleFigures: look.oldStyleFigures,
      // This mode once turned the animation off: then it comes back with the old look.
      pageTurnAnimation: !on && current.pageTurnAnimation == PageTurnAnimation.none
          ? look.pageTurnAnimation
          : current.pageTurnAnimation,
    );
    await ReaderSettingsPersistence.save(apply(global));
    // An open book may have its own settings, they must not become the common ones.
    if (!ref.mounted) return;
    var shown = apply(state);
    if (_book case (final bookId, final service)?) {
      final own = await service.getEffectiveSettings(bookId, isLowVision: on);
      if (!ref.mounted) return;
      shown = mergeReaderSettings(shown, readingAppearanceOverrides(own));
    }
    applyProfile(shown);
  }

  void updateTextAlign(ReaderTextAlign align) {
    state = state.copyWith(textAlign: align);
  }

  void updateAutoThemeMode(AutoThemeMode mode) {
    state = state.copyWith(autoThemeMode: mode);
  }

  void updateNightTheme(ReaderTheme theme) {
    state = state.copyWith(nightTheme: theme);
  }

  void updateCustomDayHour(int hour) {
    state = state.copyWith(customDayHour: hour);
  }

  void updateCustomNightHour(int hour) {
    state = state.copyWith(customNightHour: hour);
  }

  void updateBrightness(double brightness) {
    state = state.copyWith(brightness: brightness);
  }

  void updateWarmth(double warmth) {
    state = state.copyWith(warmth: warmth);
  }

  void updateKeepScreenAwake(bool keepAwake) {
    state = state.copyWith(keepScreenAwake: keepAwake);
  }

  void updateAutoHideDelay(int seconds) {
    state = state.copyWith(autoHideDelay: seconds);
  }

  void updateProgressBarPosition(ProgressBarPosition position) {
    state = state.copyWith(progressBarPosition: position);
  }

  void updateBottomBarContent(BottomBarContent content) {
    state = state.copyWith(bottomBarContent: content);
  }

  void updateParagraphFirstLineIndent(double indent) {
    state = state.copyWith(paragraphFirstLineIndent: indent);
  }

  void updateParagraphIndentMode(ParagraphIndentMode mode) {
    state = state.copyWith(paragraphIndentMode: mode);
  }

  void updateHyphenation(bool hyphenation) {
    state = state.copyWith(hyphenation: hyphenation);
  }

  void updateOldStyleFigures(bool value) {
    state = state.copyWith(oldStyleFigures: value);
  }

  void updateSmallCaps(bool value) {
    state = state.copyWith(smallCaps: value);
  }

  void updateRsvpWpm(int value) {
    state = state.copyWith(rsvpWpm: value.clamp(100, 1000));
  }

  void updatePageTurnAnimation(PageTurnAnimation animation) {
    state = state.copyWith(pageTurnAnimation: animation);
  }

  void updateTextDirection(ReaderTextDirection direction) {
    state = state.copyWith(textDirection: direction);
  }

  void updateReaderWidth(double width) {
    state = state.copyWith(readerWidth: width);
  }

  void updateVerticalSwipeBrightness(bool enabled) {
    state = state.copyWith(verticalSwipeBrightness: enabled);
  }

  void updatePageTurnHaptic(bool enabled) {
    state = state.copyWith(pageTurnHaptic: enabled);
  }

  void updateTwoFingerChapterNavigation(bool enabled) {
    state = state.copyWith(twoFingerChapterNavigation: enabled);
  }

  void updateVolumeButtonsEnabled(bool enabled) {
    state = state.copyWith(volumeButtonsEnabled: enabled);
  }

  void updateDoubleTapAction(DoubleTapAction action) {
    state = state.copyWith(doubleTapAction: action);
  }

  void updateLongPressAction(LongPressAction action) {
    state = state.copyWith(longPressAction: action);
  }

  void updateCornerTapAction(ReaderCorner corner, CornerTapAction action) {
    state = switch (corner) {
      ReaderCorner.topLeft => state.copyWith(topLeftCornerTapAction: action),
      ReaderCorner.topRight => state.copyWith(topRightCornerTapAction: action),
      ReaderCorner.bottomLeft => state.copyWith(bottomLeftCornerTapAction: action),
      ReaderCorner.bottomRight => state.copyWith(bottomRightCornerTapAction: action),
    };
  }

  void resetCornerTapActions() {
    state = state.copyWith(
      topLeftCornerTapAction: CornerTapAction.inherit,
      topRightCornerTapAction: CornerTapAction.inherit,
      bottomLeftCornerTapAction: CornerTapAction.inherit,
      bottomRightCornerTapAction: CornerTapAction.inherit,
    );
  }

  void updateCornerLongPressAction(ReaderCorner corner, CornerLongPressAction action) {
    state = switch (corner) {
      ReaderCorner.topLeft => state.copyWith(topLeftCornerLongPressAction: action),
      ReaderCorner.topRight => state.copyWith(topRightCornerLongPressAction: action),
      ReaderCorner.bottomLeft => state.copyWith(bottomLeftCornerLongPressAction: action),
      ReaderCorner.bottomRight => state.copyWith(bottomRightCornerLongPressAction: action),
    };
  }

  void resetCornerLongPressActions() {
    state = state.copyWith(
      topLeftCornerLongPressAction: CornerLongPressAction.inherit,
      topRightCornerLongPressAction: CornerLongPressAction.inherit,
      bottomLeftCornerLongPressAction: CornerLongPressAction.inherit,
      bottomRightCornerLongPressAction: CornerLongPressAction.inherit,
    );
  }

  void updateRestoreLastPosition(bool restore) {
    state = state.copyWith(restoreLastPosition: restore);
  }

  void updateTapTurnsPages(bool enabled) {
    state = state.copyWith(tapTurnsPages: enabled);
  }

  void updateTapZoneWidth(double width) {
    state = state.copyWith(tapZoneWidth: width.clamp(0.1, 0.5));
  }

  void updateFullScreenMode(FullScreenMode mode) {
    state = state.copyWith(fullScreenMode: mode);
  }

  void updateCustomCss(String css) {
    state = state.copyWith(customCss: css);
  }

  void updateIgnoreBookAlignment(bool value) {
    state = state.copyWith(ignoreBookAlignment: value);
  }

  void updateIgnoreBookIndent(bool value) {
    state = state.copyWith(ignoreBookIndent: value);
  }

  void updateHorizontalGesture(HorizontalGesture gesture) {
    state = state.copyWith(horizontalGesture: gesture);
  }

  void updateHorizontalGestureScroll(HorizontalGestureScroll scroll) {
    state = state.copyWith(horizontalGestureScroll: scroll);
  }

  void updatePerceptionExpander(bool enabled) {
    state = state.copyWith(perceptionExpander: enabled);
  }

  void updateHideBarsOnFastScroll(bool enabled) {
    state = state.copyWith(hideBarsOnFastScroll: enabled);
  }

  void updateShowTopInfoBar(bool value) {
    state = state.copyWith(showTopInfoBar: value);
  }

  void updateShowTopToolbar(bool value) {
    state = state.copyWith(showTopToolbar: value);
  }

  void updateShowBottomBar(bool value) {
    state = state.copyWith(showBottomBar: value);
  }

  void updateOrientationLock(OrientationLock lock) {
    state = state.copyWith(orientationLock: lock);
  }

  void updateBionicReading(bool value) {
    state = state.copyWith(bionicReading: value);
  }

  void updateHorizontalLimiter(bool value) {
    state = state.copyWith(horizontalLimiter: value);
  }

  void updateHorizontalLimiterHeight(double value) {
    state = state.copyWith(horizontalLimiterHeight: value);
  }

  void updateHorizontalLimiterOffset(double value) {
    state = state.copyWith(horizontalLimiterOffset: value);
  }

  void updateHorizontalLimiterDimming(double value) {
    state = state.copyWith(horizontalLimiterDimming: value);
  }

  void updateHorizontalLimiterLines(bool value) {
    state = state.copyWith(horizontalLimiterLines: value);
  }

  void updateScrollbarIndicator(bool value) {
    state = state.copyWith(scrollbarIndicator: value);
  }

  void updateScrollSnap(bool value) {
    state = state.copyWith(scrollSnap: value);
  }

  void updateShowImages(bool value) {
    state = state.copyWith(showImages: value);
  }

  void updateImageCornerRadius(double value) {
    state = state.copyWith(imageCornerRadius: value);
  }

  void updateImageAlignment(ImageAlignment value) {
    state = state.copyWith(imageAlignment: value);
  }

  void updateImageWidth(double value) {
    state = state.copyWith(imageWidth: value);
  }

  void updateImageColorEffect(ImageColorEffect value) {
    state = state.copyWith(imageColorEffect: value);
  }

  void updateActiveColorPresetId(String value) {
    state = state.copyWith(activeColorPresetId: value);
  }

  void updateEink(bool value) {
    state = state.copyWith(eink: value);
    if (value) {
      state = state.copyWith(
        theme: ReaderTheme.light,
        activeColorPresetId: '',
        autoThemeMode: AutoThemeMode.off,
        hideBarsOnFastScroll: false,
        pageTurnAnimation: PageTurnAnimation.none,
      );
    }
  }

  void updateBackgroundStyle(BackgroundStyle value) {
    state = state.copyWith(backgroundStyle: value);
  }

  /// [bookId] is the book whose own settings are in [profile]: later changes of
  /// those go to the book.
  void applyProfile(ReaderSettings profile, {String? bookId}) {
    if (bookId != null) _book = (bookId, ref.read(perBookSettingsServiceProvider));
    // A per-book profile is the effective configuration for the current
    // session. It must not replace the reader's global defaults in
    // SharedPreferences.
    _isApplyingTransientProfile = true;
    state = profile;
    _isApplyingTransientProfile = false;
  }
}
