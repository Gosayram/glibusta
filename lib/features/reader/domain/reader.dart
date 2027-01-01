import 'dart:math';

import 'package:freezed_annotation/freezed_annotation.dart';

part 'reader.freezed.dart';

const minReaderFontSize = 10.0;
const maxReaderFontSize = 72.0;

enum ReaderTheme {
  system('Системная'),
  light('Светлая'),
  paper('Бумага'),
  sepia('Сепия'),
  dark('Тёмная'),
  oled('OLED'),
  bedtime('Перед сном'),
  blackOnWhite('Чёрным по белому'),
  whiteOnBlack('Белым по чёрному'),
  yellowOnBlack('Жёлтым по чёрному');

  const ReaderTheme(this.displayName);

  /// Localized name used by reader appearance controls.
  final String displayName;

  bool get isDark => switch (this) {
    dark || oled || bedtime || whiteOnBlack || yellowOnBlack => true,
    system || light || paper || sepia || blackOnWhite => false,
  };

  /// Pure colours for people with low vision: nothing may soften them.
  bool get isHighContrast => this == blackOnWhite || this == whiteOnBlack || this == yellowOnBlack;
}

enum ReaderMode { paginated, continuous, focus, rsvp }

/// Stable layout capability used to scope per-book layout preferences.
///
/// This deliberately describes the available reading layout instead of a
/// device model, orientation, or pixel size. A fold/unfold or window resize can
/// therefore select the appropriate profile without replacing the book's
/// semantic [ReaderPosition].
enum ReaderLayoutDeviceClass {
  compact('compact'),
  expanded('expanded');

  const ReaderLayoutDeviceClass(this.storageKey);

  /// Persisted key. Keep this stable when display breakpoints evolve.
  final String storageKey;
}

/// Maps the current reader layout capability to its persistent profile.
///
/// The capability, rather than a hardware model or raw screen width, is the
/// stable distinction that matters to a reading layout: a compact surface
/// always renders one page, while an expanded surface can render a spread.
ReaderLayoutDeviceClass readerLayoutDeviceClassFor({required bool canUseTwoPageMode}) =>
    canUseTwoPageMode ? ReaderLayoutDeviceClass.expanded : ReaderLayoutDeviceClass.compact;

enum ReaderLoadingStage {
  openingFile('Открытие файла...'),
  readingMetadata('Разбор книги...'),
  loadingChapters('Загрузка глав...'),
  restoringPosition('Восстановление позиции...');

  const ReaderLoadingStage(this.message);
  final String message;
}

enum AutoThemeMode {
  off('Выкл'),
  system('Системная'),
  sunset('Закат'),
  custom('По времени');

  const AutoThemeMode(this.displayName);
  final String displayName;
}

enum ReaderFont {
  literata('Literata'),
  inter('Inter'),
  serif('С засечками'),
  sans('Без засечек'),
  mono('Моноширинный'),
  system('Системный'),
  custom('Свой');

  const ReaderFont(this.displayName);
  final String displayName;

  static String? activeCustomFontFamily;

  String get fontFamily => switch (this) {
    ReaderFont.literata => 'Literata',
    ReaderFont.inter => 'Inter',
    ReaderFont.serif => 'serif',
    ReaderFont.sans => 'sans-serif',
    ReaderFont.mono => 'monospace',
    ReaderFont.system => '',
    ReaderFont.custom => activeCustomFontFamily ?? '',
  };
}

enum ReaderTextAlign {
  left('По левому краю'),
  justify('По ширине'),
  center('По центру'),
  right('По правому краю'),
  asInBook('Как в книге');

  const ReaderTextAlign(this.displayName);
  final String displayName;
}

enum ProgressBarPosition { top, bottom, hidden }

enum BottomBarContent { percent, page, chapter, time, none }

enum PageTurnAnimation { none, slide, fade, curl, stack }

enum ReaderTextDirection { ltr, rtl, auto }

enum DoubleTapAction { toggleUI, addBookmark, searchInBook, disabled }

enum LongPressAction { selectText, addBookmark, openMenu, disabled }

/// Physical corner whose tap action may be configured per reader settings.
///
/// This belongs to the domain model because both settings UI and the provider
/// persist it; the presentation helper only resolves a pointer position.
enum ReaderCorner { topLeft, topRight, bottomLeft, bottomRight }

/// Action assigned to a reader corner tap.
///
/// [inherit] keeps the regular edge-pagination or central UI-toggle behavior.
enum CornerTapAction {
  inherit('По умолчанию'),
  previousPage('Предыдущая страница'),
  nextPage('Следующая страница'),
  toggleUi('Показать/скрыть UI'),
  addBookmark('Добавить закладку'),
  disabled('Ничего не делать');

  const CornerTapAction(this.displayName);
  final String displayName;
}

/// Action assigned to a reader corner long press.
///
/// This is deliberately distinct from [CornerTapAction] so a persisted
/// long-press map cannot accidentally be interpreted as a tap preference.
enum CornerLongPressAction {
  inherit('По умолчанию'),
  previousPage('Предыдущая страница'),
  nextPage('Следующая страница'),
  toggleUi('Показать/скрыть UI'),
  addBookmark('Добавить закладку'),
  disabled('Ничего не делать');

  const CornerLongPressAction(this.displayName);
  final String displayName;
}

enum HorizontalGesture { off, on, inverse }

enum HorizontalGestureScroll { half, twoThirds, threeQuarters }

enum OrientationLock { none, portrait, landscape }

enum ImageAlignment { start, center, end }

enum ImageColorEffect { off, grayscale, fontColor, backgroundColor }

enum BackgroundStyle {
  solid('Плоский'),
  paper('Бумага'),
  parchment('Пергамент'),
  darkPaper('Тёмная бумага'),
  warmSepia('Тёплая сепия');

  const BackgroundStyle(this.displayName);
  final String displayName;
}

enum ParagraphIndentMode {
  asInBook('Как в книге'),
  firstLine('Первая строка'),
  emptyLine('Пустая строка'),
  custom('Свой отступ');

  const ParagraphIndentMode(this.displayName);
  final String displayName;
}

enum ScrollInertia {
  none('Без инерции'),
  light('Лёгкая'),
  medium('Средняя'),
  heavy('Тяжёлая');

  const ScrollInertia(this.displayName);
  final String displayName;
}

enum FullScreenMode {
  immersive('Полный экран'),
  keepPanels('С панелями'),
  followSystem('Как в системе');

  const FullScreenMode(this.displayName);
  final String displayName;
}

@freezed
abstract class ReaderSettings with _$ReaderSettings {
  const factory ReaderSettings({
    @Default(ReaderTheme.system) ReaderTheme theme,
    @Default(ReaderMode.paginated) ReaderMode mode,
    @Default(false) bool twoPageEnabled,
    @Default(16.0) double fontSize,
    double? noteFontSize,
    @Default(1.5) double lineHeight,
    @Default(20.0) double margin,
    @Default(20.0) double marginTop,
    @Default(20.0) double marginBottom,
    @Default(20.0) double marginLeft,
    @Default(20.0) double marginRight,
    @Default(false) bool separateMargins,
    @Default(false) bool marginAsPercent,
    @Default(ReaderFont.literata) ReaderFont font,
    @Default(0.0) double paragraphSpacing,
    @Default(0.0) double letterSpacing,
    @Default(0.0) double wordSpacing,
    @Default(0.0) double fontWeightDelta,
    @Default(ReaderTextAlign.left) ReaderTextAlign textAlign,
    @Default(AutoThemeMode.off) AutoThemeMode autoThemeMode,
    @Default(ReaderTheme.dark) ReaderTheme nightTheme,
    @Default(7) int customDayHour,
    @Default(20) int customNightHour,
    @Default(1.0) double brightness,
    @Default(0.0) double warmth,
    @Default(true) bool keepScreenAwake,
    @Default(3) int autoHideDelay,
    @Default(ProgressBarPosition.top) ProgressBarPosition progressBarPosition,
    @Default(BottomBarContent.percent) BottomBarContent bottomBarContent,
    @Default(24.0) double paragraphFirstLineIndent,
    @Default(ParagraphIndentMode.firstLine) ParagraphIndentMode paragraphIndentMode,
    @Default(false) bool hyphenation,
    @Default(PageTurnAnimation.slide) PageTurnAnimation pageTurnAnimation,
    @Default(ScrollInertia.medium) ScrollInertia scrollInertia,
    @Default(ReaderTextDirection.auto) ReaderTextDirection textDirection,
    @Default(820.0) double readerWidth,
    @Default(false) bool verticalSwipeBrightness,
    @Default(false) bool pageTurnHaptic,
    @Default(false) bool volumeButtonsEnabled,
    @Default(false) bool twoFingerChapterNavigation,
    @Default(DoubleTapAction.disabled) DoubleTapAction doubleTapAction,
    @Default(LongPressAction.selectText) LongPressAction longPressAction,
    @Default(CornerTapAction.inherit) CornerTapAction topLeftCornerTapAction,
    @Default(CornerTapAction.inherit) CornerTapAction topRightCornerTapAction,
    @Default(CornerTapAction.inherit) CornerTapAction bottomLeftCornerTapAction,
    @Default(CornerTapAction.inherit) CornerTapAction bottomRightCornerTapAction,
    @Default(CornerLongPressAction.inherit) CornerLongPressAction topLeftCornerLongPressAction,
    @Default(CornerLongPressAction.inherit) CornerLongPressAction topRightCornerLongPressAction,
    @Default(CornerLongPressAction.inherit) CornerLongPressAction bottomLeftCornerLongPressAction,
    @Default(CornerLongPressAction.inherit) CornerLongPressAction bottomRightCornerLongPressAction,
    @Default(true) bool restoreLastPosition,
    @Default(HorizontalGesture.on) HorizontalGesture horizontalGesture,
    @Default(HorizontalGestureScroll.half) HorizontalGestureScroll horizontalGestureScroll,

    /// Off: a tap anywhere shows and hides the panels, pages are turned by swipes.
    @Default(false) bool tapTurnsPages,
    @Default(0.3) double tapZoneWidth,
    @Default(FullScreenMode.immersive) FullScreenMode fullScreenMode,
    @Default('') String customCss,
    @Default(false) bool perceptionExpander,
    @Default(false) bool hideBarsOnFastScroll,
    @Default(true) bool showTopInfoBar,
    @Default(true) bool showTopToolbar,
    @Default(true) bool showBottomBar,
    @Default(OrientationLock.none) OrientationLock orientationLock,
    @Default(false) bool bionicReading,
    @Default(false) bool horizontalLimiter,
    @Default(0.5) double horizontalLimiterHeight,
    @Default(0.5) double horizontalLimiterOffset,
    @Default(0.15) double horizontalLimiterDimming,
    @Default(true) bool horizontalLimiterLines,
    @Default(true) bool scrollbarIndicator,
    @Default(true) bool showImages,
    @Default(0.0) double imageCornerRadius,
    @Default(ImageAlignment.center) ImageAlignment imageAlignment,
    @Default(1.0) double imageWidth,
    @Default(ImageColorEffect.off) ImageColorEffect imageColorEffect,

    /// Colour preset that replaces the colours of [theme]; empty means none.
    @Default('') String activeColorPresetId,
    @Default(false) bool oldStyleFigures,
    @Default(false) bool smallCaps,
    @Default(300) int rsvpWpm,
    @Default(false) bool ignoreBookAlignment,
    @Default(false) bool ignoreBookIndent,
    @Default(false) bool eink,
    @Default(false) bool scrollSnap,
    @Default(BackgroundStyle.solid) BackgroundStyle backgroundStyle,
    ReaderTheme? uiTheme,
  }) = _ReaderSettings;

  const ReaderSettings._();

  ReaderTheme get effectiveUiTheme => uiTheme ?? theme;

  /// Around headings, pictures and quotes: the paragraphs may follow one another
  /// without a gap, but these must not stick to the text.
  double get blockSpacing => max(paragraphSpacing, fontSize);

  /// Under a paragraph. Without an indent of its own it needs a gap to be seen.
  double get paragraphGap => switch (paragraphIndentMode) {
    ParagraphIndentMode.emptyLine => max(paragraphSpacing * 2, fontSize),
    ParagraphIndentMode.asInBook => max(paragraphSpacing, fontSize / 2),
    _ => paragraphSpacing,
  };
}

@freezed
abstract class ReaderPosition with _$ReaderPosition {
  const factory ReaderPosition({
    required String bookId,
    required int chapterIndex,
    required int paragraphIndex,
    @Default(0.0) double localOffset,
    @Default(0.0) double progressPercent,
    @Default('') String chapterId,
    @Default(0) int textOffset,
    @Default('') String contentHash,
    required DateTime updatedAt,
  }) = _ReaderPosition;
  const ReaderPosition._();

  static final initial = ReaderPosition(
    bookId: '',
    chapterIndex: 0,
    paragraphIndex: 0,
    updatedAt: DateTime(2000),
  );

  int get currentPosition => chapterIndex;

  ReaderPosition clamp({required int chapterCount}) {
    if (chapterCount <= 0) {
      return ReaderPosition(
        bookId: bookId,
        chapterIndex: 0,
        paragraphIndex: 0,
        contentHash: contentHash,
        updatedAt: updatedAt,
      );
    }
    final lastChapter = chapterCount <= 1 ? 0 : chapterCount - 1;
    return ReaderPosition(
      bookId: bookId,
      chapterIndex: chapterIndex.clamp(0, lastChapter),
      paragraphIndex: paragraphIndex < 0 ? 0 : paragraphIndex,
      localOffset: localOffset.clamp(0.0, 100.0),
      progressPercent: progressPercent.clamp(0.0, 1.0),
      chapterId: chapterId,
      textOffset: textOffset,
      contentHash: contentHash,
      updatedAt: updatedAt,
    );
  }
}

/// How much of the book lies before the chapter: the fourth of six starts at 50 %.
double progressAtChapter(int chapterIndex, int chapterCount) =>
    chapterCount <= 0 ? 0 : (chapterIndex / chapterCount).clamp(0.0, 1.0);

/// Per-book typography overrides. Null fields mean "use global default".
class ReaderTypography {
  const ReaderTypography({
    this.fontSize,
    this.lineHeight,
    this.marginHorizontal,
    this.fontFamily,
    this.darkMode,
  });

  final double? fontSize;
  final double? lineHeight;
  final double? marginHorizontal;
  final String? fontFamily;
  final bool? darkMode;

  ReaderTypography copyWith({
    double? fontSize,
    bool clearFontSize = false,
    double? lineHeight,
    bool clearLineHeight = false,
    double? marginHorizontal,
    bool clearMarginHorizontal = false,
    String? fontFamily,
    bool clearFontFamily = false,
    bool? darkMode,
    bool clearDarkMode = false,
  }) {
    return ReaderTypography(
      fontSize: clearFontSize ? null : (fontSize ?? this.fontSize),
      lineHeight: clearLineHeight ? null : (lineHeight ?? this.lineHeight),
      marginHorizontal: clearMarginHorizontal ? null : (marginHorizontal ?? this.marginHorizontal),
      fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
      darkMode: clearDarkMode ? null : (darkMode ?? this.darkMode),
    );
  }

  bool get isEmpty =>
      fontSize == null &&
      lineHeight == null &&
      marginHorizontal == null &&
      fontFamily == null &&
      darkMode == null;

  Map<String, dynamic> toJson() => {
    if (fontSize != null) 'fontSize': fontSize,
    if (lineHeight != null) 'lineHeight': lineHeight,
    if (marginHorizontal != null) 'marginHorizontal': marginHorizontal,
    if (fontFamily != null) 'fontFamily': fontFamily,
    if (darkMode != null) 'darkMode': darkMode,
  };

  factory ReaderTypography.fromJson(Map<String, dynamic> json) {
    return ReaderTypography(
      fontSize: (json['fontSize'] as num?)?.toDouble(),
      lineHeight: (json['lineHeight'] as num?)?.toDouble(),
      marginHorizontal: (json['marginHorizontal'] as num?)?.toDouble(),
      fontFamily: json['fontFamily'] as String?,
      darkMode: json['darkMode'] as bool?,
    );
  }

  static const empty = ReaderTypography();
}

class ReadingProgress {
  final ReaderPosition position;
  final int totalPages;
  final DateTime lastRead;

  const ReadingProgress({
    required this.position,
    required this.totalPages,
    required this.lastRead,
  });

  factory ReadingProgress.fromPosition(ReaderPosition position, {required int totalPages}) {
    return ReadingProgress(
      position: position,
      totalPages: totalPages,
      lastRead: position.updatedAt,
    );
  }
}
