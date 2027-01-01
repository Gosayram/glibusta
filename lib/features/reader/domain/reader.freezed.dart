// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'reader.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ReaderSettings {

 ReaderTheme get theme; ReaderMode get mode; bool get twoPageEnabled; double get fontSize; double? get noteFontSize; double get lineHeight; double get margin; double get marginTop; double get marginBottom; double get marginLeft; double get marginRight; bool get separateMargins; bool get marginAsPercent; ReaderFont get font; double get paragraphSpacing; double get letterSpacing; double get wordSpacing; double get fontWeightDelta; ReaderTextAlign get textAlign; AutoThemeMode get autoThemeMode; ReaderTheme get nightTheme; int get customDayHour; int get customNightHour; double get brightness; double get warmth; bool get keepScreenAwake; int get autoHideDelay; ProgressBarPosition get progressBarPosition; BottomBarContent get bottomBarContent; double get paragraphFirstLineIndent; ParagraphIndentMode get paragraphIndentMode; bool get hyphenation; PageTurnAnimation get pageTurnAnimation; ScrollInertia get scrollInertia; ReaderTextDirection get textDirection; double get readerWidth; bool get verticalSwipeBrightness; bool get pageTurnHaptic; bool get volumeButtonsEnabled; bool get twoFingerChapterNavigation; DoubleTapAction get doubleTapAction; LongPressAction get longPressAction; CornerTapAction get topLeftCornerTapAction; CornerTapAction get topRightCornerTapAction; CornerTapAction get bottomLeftCornerTapAction; CornerTapAction get bottomRightCornerTapAction; CornerLongPressAction get topLeftCornerLongPressAction; CornerLongPressAction get topRightCornerLongPressAction; CornerLongPressAction get bottomLeftCornerLongPressAction; CornerLongPressAction get bottomRightCornerLongPressAction; bool get restoreLastPosition; HorizontalGesture get horizontalGesture; HorizontalGestureScroll get horizontalGestureScroll;/// Off: a tap anywhere shows and hides the panels, pages are turned by swipes.
 bool get tapTurnsPages; double get tapZoneWidth; FullScreenMode get fullScreenMode; String get customCss; bool get perceptionExpander; bool get hideBarsOnFastScroll; bool get showTopInfoBar; bool get showTopToolbar; bool get showBottomBar; OrientationLock get orientationLock; bool get bionicReading; bool get horizontalLimiter; double get horizontalLimiterHeight; double get horizontalLimiterOffset; double get horizontalLimiterDimming; bool get horizontalLimiterLines; bool get scrollbarIndicator; bool get showImages; double get imageCornerRadius; ImageAlignment get imageAlignment; double get imageWidth; ImageColorEffect get imageColorEffect;/// Colour preset that replaces the colours of [theme]; empty means none.
 String get activeColorPresetId; bool get oldStyleFigures; bool get smallCaps; int get rsvpWpm; bool get ignoreBookAlignment; bool get ignoreBookIndent; bool get eink; bool get scrollSnap; BackgroundStyle get backgroundStyle; ReaderTheme? get uiTheme;
/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReaderSettingsCopyWith<ReaderSettings> get copyWith => _$ReaderSettingsCopyWithImpl<ReaderSettings>(this as ReaderSettings, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ReaderSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReaderSettings&&(identical(other.theme, _this.theme) || other.theme == _this.theme)&&(identical(other.mode, _this.mode) || other.mode == _this.mode)&&(identical(other.twoPageEnabled, _this.twoPageEnabled) || other.twoPageEnabled == _this.twoPageEnabled)&&(identical(other.fontSize, _this.fontSize) || other.fontSize == _this.fontSize)&&(identical(other.noteFontSize, _this.noteFontSize) || other.noteFontSize == _this.noteFontSize)&&(identical(other.lineHeight, _this.lineHeight) || other.lineHeight == _this.lineHeight)&&(identical(other.margin, _this.margin) || other.margin == _this.margin)&&(identical(other.marginTop, _this.marginTop) || other.marginTop == _this.marginTop)&&(identical(other.marginBottom, _this.marginBottom) || other.marginBottom == _this.marginBottom)&&(identical(other.marginLeft, _this.marginLeft) || other.marginLeft == _this.marginLeft)&&(identical(other.marginRight, _this.marginRight) || other.marginRight == _this.marginRight)&&(identical(other.separateMargins, _this.separateMargins) || other.separateMargins == _this.separateMargins)&&(identical(other.marginAsPercent, _this.marginAsPercent) || other.marginAsPercent == _this.marginAsPercent)&&(identical(other.font, _this.font) || other.font == _this.font)&&(identical(other.paragraphSpacing, _this.paragraphSpacing) || other.paragraphSpacing == _this.paragraphSpacing)&&(identical(other.letterSpacing, _this.letterSpacing) || other.letterSpacing == _this.letterSpacing)&&(identical(other.wordSpacing, _this.wordSpacing) || other.wordSpacing == _this.wordSpacing)&&(identical(other.fontWeightDelta, _this.fontWeightDelta) || other.fontWeightDelta == _this.fontWeightDelta)&&(identical(other.textAlign, _this.textAlign) || other.textAlign == _this.textAlign)&&(identical(other.autoThemeMode, _this.autoThemeMode) || other.autoThemeMode == _this.autoThemeMode)&&(identical(other.nightTheme, _this.nightTheme) || other.nightTheme == _this.nightTheme)&&(identical(other.customDayHour, _this.customDayHour) || other.customDayHour == _this.customDayHour)&&(identical(other.customNightHour, _this.customNightHour) || other.customNightHour == _this.customNightHour)&&(identical(other.brightness, _this.brightness) || other.brightness == _this.brightness)&&(identical(other.warmth, _this.warmth) || other.warmth == _this.warmth)&&(identical(other.keepScreenAwake, _this.keepScreenAwake) || other.keepScreenAwake == _this.keepScreenAwake)&&(identical(other.autoHideDelay, _this.autoHideDelay) || other.autoHideDelay == _this.autoHideDelay)&&(identical(other.progressBarPosition, _this.progressBarPosition) || other.progressBarPosition == _this.progressBarPosition)&&(identical(other.bottomBarContent, _this.bottomBarContent) || other.bottomBarContent == _this.bottomBarContent)&&(identical(other.paragraphFirstLineIndent, _this.paragraphFirstLineIndent) || other.paragraphFirstLineIndent == _this.paragraphFirstLineIndent)&&(identical(other.paragraphIndentMode, _this.paragraphIndentMode) || other.paragraphIndentMode == _this.paragraphIndentMode)&&(identical(other.hyphenation, _this.hyphenation) || other.hyphenation == _this.hyphenation)&&(identical(other.pageTurnAnimation, _this.pageTurnAnimation) || other.pageTurnAnimation == _this.pageTurnAnimation)&&(identical(other.scrollInertia, _this.scrollInertia) || other.scrollInertia == _this.scrollInertia)&&(identical(other.textDirection, _this.textDirection) || other.textDirection == _this.textDirection)&&(identical(other.readerWidth, _this.readerWidth) || other.readerWidth == _this.readerWidth)&&(identical(other.verticalSwipeBrightness, _this.verticalSwipeBrightness) || other.verticalSwipeBrightness == _this.verticalSwipeBrightness)&&(identical(other.pageTurnHaptic, _this.pageTurnHaptic) || other.pageTurnHaptic == _this.pageTurnHaptic)&&(identical(other.volumeButtonsEnabled, _this.volumeButtonsEnabled) || other.volumeButtonsEnabled == _this.volumeButtonsEnabled)&&(identical(other.twoFingerChapterNavigation, _this.twoFingerChapterNavigation) || other.twoFingerChapterNavigation == _this.twoFingerChapterNavigation)&&(identical(other.doubleTapAction, _this.doubleTapAction) || other.doubleTapAction == _this.doubleTapAction)&&(identical(other.longPressAction, _this.longPressAction) || other.longPressAction == _this.longPressAction)&&(identical(other.topLeftCornerTapAction, _this.topLeftCornerTapAction) || other.topLeftCornerTapAction == _this.topLeftCornerTapAction)&&(identical(other.topRightCornerTapAction, _this.topRightCornerTapAction) || other.topRightCornerTapAction == _this.topRightCornerTapAction)&&(identical(other.bottomLeftCornerTapAction, _this.bottomLeftCornerTapAction) || other.bottomLeftCornerTapAction == _this.bottomLeftCornerTapAction)&&(identical(other.bottomRightCornerTapAction, _this.bottomRightCornerTapAction) || other.bottomRightCornerTapAction == _this.bottomRightCornerTapAction)&&(identical(other.topLeftCornerLongPressAction, _this.topLeftCornerLongPressAction) || other.topLeftCornerLongPressAction == _this.topLeftCornerLongPressAction)&&(identical(other.topRightCornerLongPressAction, _this.topRightCornerLongPressAction) || other.topRightCornerLongPressAction == _this.topRightCornerLongPressAction)&&(identical(other.bottomLeftCornerLongPressAction, _this.bottomLeftCornerLongPressAction) || other.bottomLeftCornerLongPressAction == _this.bottomLeftCornerLongPressAction)&&(identical(other.bottomRightCornerLongPressAction, _this.bottomRightCornerLongPressAction) || other.bottomRightCornerLongPressAction == _this.bottomRightCornerLongPressAction)&&(identical(other.restoreLastPosition, _this.restoreLastPosition) || other.restoreLastPosition == _this.restoreLastPosition)&&(identical(other.horizontalGesture, _this.horizontalGesture) || other.horizontalGesture == _this.horizontalGesture)&&(identical(other.horizontalGestureScroll, _this.horizontalGestureScroll) || other.horizontalGestureScroll == _this.horizontalGestureScroll)&&(identical(other.tapTurnsPages, _this.tapTurnsPages) || other.tapTurnsPages == _this.tapTurnsPages)&&(identical(other.tapZoneWidth, _this.tapZoneWidth) || other.tapZoneWidth == _this.tapZoneWidth)&&(identical(other.fullScreenMode, _this.fullScreenMode) || other.fullScreenMode == _this.fullScreenMode)&&(identical(other.customCss, _this.customCss) || other.customCss == _this.customCss)&&(identical(other.perceptionExpander, _this.perceptionExpander) || other.perceptionExpander == _this.perceptionExpander)&&(identical(other.hideBarsOnFastScroll, _this.hideBarsOnFastScroll) || other.hideBarsOnFastScroll == _this.hideBarsOnFastScroll)&&(identical(other.showTopInfoBar, _this.showTopInfoBar) || other.showTopInfoBar == _this.showTopInfoBar)&&(identical(other.showTopToolbar, _this.showTopToolbar) || other.showTopToolbar == _this.showTopToolbar)&&(identical(other.showBottomBar, _this.showBottomBar) || other.showBottomBar == _this.showBottomBar)&&(identical(other.orientationLock, _this.orientationLock) || other.orientationLock == _this.orientationLock)&&(identical(other.bionicReading, _this.bionicReading) || other.bionicReading == _this.bionicReading)&&(identical(other.horizontalLimiter, _this.horizontalLimiter) || other.horizontalLimiter == _this.horizontalLimiter)&&(identical(other.horizontalLimiterHeight, _this.horizontalLimiterHeight) || other.horizontalLimiterHeight == _this.horizontalLimiterHeight)&&(identical(other.horizontalLimiterOffset, _this.horizontalLimiterOffset) || other.horizontalLimiterOffset == _this.horizontalLimiterOffset)&&(identical(other.horizontalLimiterDimming, _this.horizontalLimiterDimming) || other.horizontalLimiterDimming == _this.horizontalLimiterDimming)&&(identical(other.horizontalLimiterLines, _this.horizontalLimiterLines) || other.horizontalLimiterLines == _this.horizontalLimiterLines)&&(identical(other.scrollbarIndicator, _this.scrollbarIndicator) || other.scrollbarIndicator == _this.scrollbarIndicator)&&(identical(other.showImages, _this.showImages) || other.showImages == _this.showImages)&&(identical(other.imageCornerRadius, _this.imageCornerRadius) || other.imageCornerRadius == _this.imageCornerRadius)&&(identical(other.imageAlignment, _this.imageAlignment) || other.imageAlignment == _this.imageAlignment)&&(identical(other.imageWidth, _this.imageWidth) || other.imageWidth == _this.imageWidth)&&(identical(other.imageColorEffect, _this.imageColorEffect) || other.imageColorEffect == _this.imageColorEffect)&&(identical(other.activeColorPresetId, _this.activeColorPresetId) || other.activeColorPresetId == _this.activeColorPresetId)&&(identical(other.oldStyleFigures, _this.oldStyleFigures) || other.oldStyleFigures == _this.oldStyleFigures)&&(identical(other.smallCaps, _this.smallCaps) || other.smallCaps == _this.smallCaps)&&(identical(other.rsvpWpm, _this.rsvpWpm) || other.rsvpWpm == _this.rsvpWpm)&&(identical(other.ignoreBookAlignment, _this.ignoreBookAlignment) || other.ignoreBookAlignment == _this.ignoreBookAlignment)&&(identical(other.ignoreBookIndent, _this.ignoreBookIndent) || other.ignoreBookIndent == _this.ignoreBookIndent)&&(identical(other.eink, _this.eink) || other.eink == _this.eink)&&(identical(other.scrollSnap, _this.scrollSnap) || other.scrollSnap == _this.scrollSnap)&&(identical(other.backgroundStyle, _this.backgroundStyle) || other.backgroundStyle == _this.backgroundStyle)&&(identical(other.uiTheme, _this.uiTheme) || other.uiTheme == _this.uiTheme));
}


@override
int get hashCode {
  final _this = this as ReaderSettings;
  return Object.hashAll([runtimeType,_this.theme,_this.mode,_this.twoPageEnabled,_this.fontSize,_this.noteFontSize,_this.lineHeight,_this.margin,_this.marginTop,_this.marginBottom,_this.marginLeft,_this.marginRight,_this.separateMargins,_this.marginAsPercent,_this.font,_this.paragraphSpacing,_this.letterSpacing,_this.wordSpacing,_this.fontWeightDelta,_this.textAlign,_this.autoThemeMode,_this.nightTheme,_this.customDayHour,_this.customNightHour,_this.brightness,_this.warmth,_this.keepScreenAwake,_this.autoHideDelay,_this.progressBarPosition,_this.bottomBarContent,_this.paragraphFirstLineIndent,_this.paragraphIndentMode,_this.hyphenation,_this.pageTurnAnimation,_this.scrollInertia,_this.textDirection,_this.readerWidth,_this.verticalSwipeBrightness,_this.pageTurnHaptic,_this.volumeButtonsEnabled,_this.twoFingerChapterNavigation,_this.doubleTapAction,_this.longPressAction,_this.topLeftCornerTapAction,_this.topRightCornerTapAction,_this.bottomLeftCornerTapAction,_this.bottomRightCornerTapAction,_this.topLeftCornerLongPressAction,_this.topRightCornerLongPressAction,_this.bottomLeftCornerLongPressAction,_this.bottomRightCornerLongPressAction,_this.restoreLastPosition,_this.horizontalGesture,_this.horizontalGestureScroll,_this.tapTurnsPages,_this.tapZoneWidth,_this.fullScreenMode,_this.customCss,_this.perceptionExpander,_this.hideBarsOnFastScroll,_this.showTopInfoBar,_this.showTopToolbar,_this.showBottomBar,_this.orientationLock,_this.bionicReading,_this.horizontalLimiter,_this.horizontalLimiterHeight,_this.horizontalLimiterOffset,_this.horizontalLimiterDimming,_this.horizontalLimiterLines,_this.scrollbarIndicator,_this.showImages,_this.imageCornerRadius,_this.imageAlignment,_this.imageWidth,_this.imageColorEffect,_this.activeColorPresetId,_this.oldStyleFigures,_this.smallCaps,_this.rsvpWpm,_this.ignoreBookAlignment,_this.ignoreBookIndent,_this.eink,_this.scrollSnap,_this.backgroundStyle,_this.uiTheme]);
}

@override
String toString() {
  final _this = this as ReaderSettings;
  return 'ReaderSettings(theme: ${_this.theme}, mode: ${_this.mode}, twoPageEnabled: ${_this.twoPageEnabled}, fontSize: ${_this.fontSize}, noteFontSize: ${_this.noteFontSize}, lineHeight: ${_this.lineHeight}, margin: ${_this.margin}, marginTop: ${_this.marginTop}, marginBottom: ${_this.marginBottom}, marginLeft: ${_this.marginLeft}, marginRight: ${_this.marginRight}, separateMargins: ${_this.separateMargins}, marginAsPercent: ${_this.marginAsPercent}, font: ${_this.font}, paragraphSpacing: ${_this.paragraphSpacing}, letterSpacing: ${_this.letterSpacing}, wordSpacing: ${_this.wordSpacing}, fontWeightDelta: ${_this.fontWeightDelta}, textAlign: ${_this.textAlign}, autoThemeMode: ${_this.autoThemeMode}, nightTheme: ${_this.nightTheme}, customDayHour: ${_this.customDayHour}, customNightHour: ${_this.customNightHour}, brightness: ${_this.brightness}, warmth: ${_this.warmth}, keepScreenAwake: ${_this.keepScreenAwake}, autoHideDelay: ${_this.autoHideDelay}, progressBarPosition: ${_this.progressBarPosition}, bottomBarContent: ${_this.bottomBarContent}, paragraphFirstLineIndent: ${_this.paragraphFirstLineIndent}, paragraphIndentMode: ${_this.paragraphIndentMode}, hyphenation: ${_this.hyphenation}, pageTurnAnimation: ${_this.pageTurnAnimation}, scrollInertia: ${_this.scrollInertia}, textDirection: ${_this.textDirection}, readerWidth: ${_this.readerWidth}, verticalSwipeBrightness: ${_this.verticalSwipeBrightness}, pageTurnHaptic: ${_this.pageTurnHaptic}, volumeButtonsEnabled: ${_this.volumeButtonsEnabled}, twoFingerChapterNavigation: ${_this.twoFingerChapterNavigation}, doubleTapAction: ${_this.doubleTapAction}, longPressAction: ${_this.longPressAction}, topLeftCornerTapAction: ${_this.topLeftCornerTapAction}, topRightCornerTapAction: ${_this.topRightCornerTapAction}, bottomLeftCornerTapAction: ${_this.bottomLeftCornerTapAction}, bottomRightCornerTapAction: ${_this.bottomRightCornerTapAction}, topLeftCornerLongPressAction: ${_this.topLeftCornerLongPressAction}, topRightCornerLongPressAction: ${_this.topRightCornerLongPressAction}, bottomLeftCornerLongPressAction: ${_this.bottomLeftCornerLongPressAction}, bottomRightCornerLongPressAction: ${_this.bottomRightCornerLongPressAction}, restoreLastPosition: ${_this.restoreLastPosition}, horizontalGesture: ${_this.horizontalGesture}, horizontalGestureScroll: ${_this.horizontalGestureScroll}, tapTurnsPages: ${_this.tapTurnsPages}, tapZoneWidth: ${_this.tapZoneWidth}, fullScreenMode: ${_this.fullScreenMode}, customCss: ${_this.customCss}, perceptionExpander: ${_this.perceptionExpander}, hideBarsOnFastScroll: ${_this.hideBarsOnFastScroll}, showTopInfoBar: ${_this.showTopInfoBar}, showTopToolbar: ${_this.showTopToolbar}, showBottomBar: ${_this.showBottomBar}, orientationLock: ${_this.orientationLock}, bionicReading: ${_this.bionicReading}, horizontalLimiter: ${_this.horizontalLimiter}, horizontalLimiterHeight: ${_this.horizontalLimiterHeight}, horizontalLimiterOffset: ${_this.horizontalLimiterOffset}, horizontalLimiterDimming: ${_this.horizontalLimiterDimming}, horizontalLimiterLines: ${_this.horizontalLimiterLines}, scrollbarIndicator: ${_this.scrollbarIndicator}, showImages: ${_this.showImages}, imageCornerRadius: ${_this.imageCornerRadius}, imageAlignment: ${_this.imageAlignment}, imageWidth: ${_this.imageWidth}, imageColorEffect: ${_this.imageColorEffect}, activeColorPresetId: ${_this.activeColorPresetId}, oldStyleFigures: ${_this.oldStyleFigures}, smallCaps: ${_this.smallCaps}, rsvpWpm: ${_this.rsvpWpm}, ignoreBookAlignment: ${_this.ignoreBookAlignment}, ignoreBookIndent: ${_this.ignoreBookIndent}, eink: ${_this.eink}, scrollSnap: ${_this.scrollSnap}, backgroundStyle: ${_this.backgroundStyle}, uiTheme: ${_this.uiTheme})';
}


}

/// @nodoc
abstract mixin class $ReaderSettingsCopyWith<$Res>  {
  factory $ReaderSettingsCopyWith(ReaderSettings value, $Res Function(ReaderSettings) _then) = _$ReaderSettingsCopyWithImpl;
@useResult
$Res call({
 ReaderTheme theme, ReaderMode mode, bool twoPageEnabled, double fontSize, double? noteFontSize, double lineHeight, double margin, double marginTop, double marginBottom, double marginLeft, double marginRight, bool separateMargins, bool marginAsPercent, ReaderFont font, double paragraphSpacing, double letterSpacing, double wordSpacing, double fontWeightDelta, ReaderTextAlign textAlign, AutoThemeMode autoThemeMode, ReaderTheme nightTheme, int customDayHour, int customNightHour, double brightness, double warmth, bool keepScreenAwake, int autoHideDelay, ProgressBarPosition progressBarPosition, BottomBarContent bottomBarContent, double paragraphFirstLineIndent, ParagraphIndentMode paragraphIndentMode, bool hyphenation, PageTurnAnimation pageTurnAnimation, ScrollInertia scrollInertia, ReaderTextDirection textDirection, double readerWidth, bool verticalSwipeBrightness, bool pageTurnHaptic, bool volumeButtonsEnabled, bool twoFingerChapterNavigation, DoubleTapAction doubleTapAction, LongPressAction longPressAction, CornerTapAction topLeftCornerTapAction, CornerTapAction topRightCornerTapAction, CornerTapAction bottomLeftCornerTapAction, CornerTapAction bottomRightCornerTapAction, CornerLongPressAction topLeftCornerLongPressAction, CornerLongPressAction topRightCornerLongPressAction, CornerLongPressAction bottomLeftCornerLongPressAction, CornerLongPressAction bottomRightCornerLongPressAction, bool restoreLastPosition, HorizontalGesture horizontalGesture, HorizontalGestureScroll horizontalGestureScroll, bool tapTurnsPages, double tapZoneWidth, FullScreenMode fullScreenMode, String customCss, bool perceptionExpander, bool hideBarsOnFastScroll, bool showTopInfoBar, bool showTopToolbar, bool showBottomBar, OrientationLock orientationLock, bool bionicReading, bool horizontalLimiter, double horizontalLimiterHeight, double horizontalLimiterOffset, double horizontalLimiterDimming, bool horizontalLimiterLines, bool scrollbarIndicator, bool showImages, double imageCornerRadius, ImageAlignment imageAlignment, double imageWidth, ImageColorEffect imageColorEffect, String activeColorPresetId, bool oldStyleFigures, bool smallCaps, int rsvpWpm, bool ignoreBookAlignment, bool ignoreBookIndent, bool eink, bool scrollSnap, BackgroundStyle backgroundStyle, ReaderTheme? uiTheme
});




}
/// @nodoc
class _$ReaderSettingsCopyWithImpl<$Res>
    implements $ReaderSettingsCopyWith<$Res> {
  _$ReaderSettingsCopyWithImpl(this._self, this._then);

  final ReaderSettings _self;
  final $Res Function(ReaderSettings) _then;

/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? theme = null,Object? mode = null,Object? twoPageEnabled = null,Object? fontSize = null,Object? noteFontSize = freezed,Object? lineHeight = null,Object? margin = null,Object? marginTop = null,Object? marginBottom = null,Object? marginLeft = null,Object? marginRight = null,Object? separateMargins = null,Object? marginAsPercent = null,Object? font = null,Object? paragraphSpacing = null,Object? letterSpacing = null,Object? wordSpacing = null,Object? fontWeightDelta = null,Object? textAlign = null,Object? autoThemeMode = null,Object? nightTheme = null,Object? customDayHour = null,Object? customNightHour = null,Object? brightness = null,Object? warmth = null,Object? keepScreenAwake = null,Object? autoHideDelay = null,Object? progressBarPosition = null,Object? bottomBarContent = null,Object? paragraphFirstLineIndent = null,Object? paragraphIndentMode = null,Object? hyphenation = null,Object? pageTurnAnimation = null,Object? scrollInertia = null,Object? textDirection = null,Object? readerWidth = null,Object? verticalSwipeBrightness = null,Object? pageTurnHaptic = null,Object? volumeButtonsEnabled = null,Object? twoFingerChapterNavigation = null,Object? doubleTapAction = null,Object? longPressAction = null,Object? topLeftCornerTapAction = null,Object? topRightCornerTapAction = null,Object? bottomLeftCornerTapAction = null,Object? bottomRightCornerTapAction = null,Object? topLeftCornerLongPressAction = null,Object? topRightCornerLongPressAction = null,Object? bottomLeftCornerLongPressAction = null,Object? bottomRightCornerLongPressAction = null,Object? restoreLastPosition = null,Object? horizontalGesture = null,Object? horizontalGestureScroll = null,Object? tapTurnsPages = null,Object? tapZoneWidth = null,Object? fullScreenMode = null,Object? customCss = null,Object? perceptionExpander = null,Object? hideBarsOnFastScroll = null,Object? showTopInfoBar = null,Object? showTopToolbar = null,Object? showBottomBar = null,Object? orientationLock = null,Object? bionicReading = null,Object? horizontalLimiter = null,Object? horizontalLimiterHeight = null,Object? horizontalLimiterOffset = null,Object? horizontalLimiterDimming = null,Object? horizontalLimiterLines = null,Object? scrollbarIndicator = null,Object? showImages = null,Object? imageCornerRadius = null,Object? imageAlignment = null,Object? imageWidth = null,Object? imageColorEffect = null,Object? activeColorPresetId = null,Object? oldStyleFigures = null,Object? smallCaps = null,Object? rsvpWpm = null,Object? ignoreBookAlignment = null,Object? ignoreBookIndent = null,Object? eink = null,Object? scrollSnap = null,Object? backgroundStyle = null,Object? uiTheme = freezed,}) {
  return _then(ReaderSettings(
theme: null == theme ? _self.theme : theme // ignore: cast_nullable_to_non_nullable
as ReaderTheme,mode: null == mode ? _self.mode : mode // ignore: cast_nullable_to_non_nullable
as ReaderMode,twoPageEnabled: null == twoPageEnabled ? _self.twoPageEnabled : twoPageEnabled // ignore: cast_nullable_to_non_nullable
as bool,fontSize: null == fontSize ? _self.fontSize : fontSize // ignore: cast_nullable_to_non_nullable
as double,noteFontSize: freezed == noteFontSize ? _self.noteFontSize : noteFontSize // ignore: cast_nullable_to_non_nullable
as double?,lineHeight: null == lineHeight ? _self.lineHeight : lineHeight // ignore: cast_nullable_to_non_nullable
as double,margin: null == margin ? _self.margin : margin // ignore: cast_nullable_to_non_nullable
as double,marginTop: null == marginTop ? _self.marginTop : marginTop // ignore: cast_nullable_to_non_nullable
as double,marginBottom: null == marginBottom ? _self.marginBottom : marginBottom // ignore: cast_nullable_to_non_nullable
as double,marginLeft: null == marginLeft ? _self.marginLeft : marginLeft // ignore: cast_nullable_to_non_nullable
as double,marginRight: null == marginRight ? _self.marginRight : marginRight // ignore: cast_nullable_to_non_nullable
as double,separateMargins: null == separateMargins ? _self.separateMargins : separateMargins // ignore: cast_nullable_to_non_nullable
as bool,marginAsPercent: null == marginAsPercent ? _self.marginAsPercent : marginAsPercent // ignore: cast_nullable_to_non_nullable
as bool,font: null == font ? _self.font : font // ignore: cast_nullable_to_non_nullable
as ReaderFont,paragraphSpacing: null == paragraphSpacing ? _self.paragraphSpacing : paragraphSpacing // ignore: cast_nullable_to_non_nullable
as double,letterSpacing: null == letterSpacing ? _self.letterSpacing : letterSpacing // ignore: cast_nullable_to_non_nullable
as double,wordSpacing: null == wordSpacing ? _self.wordSpacing : wordSpacing // ignore: cast_nullable_to_non_nullable
as double,fontWeightDelta: null == fontWeightDelta ? _self.fontWeightDelta : fontWeightDelta // ignore: cast_nullable_to_non_nullable
as double,textAlign: null == textAlign ? _self.textAlign : textAlign // ignore: cast_nullable_to_non_nullable
as ReaderTextAlign,autoThemeMode: null == autoThemeMode ? _self.autoThemeMode : autoThemeMode // ignore: cast_nullable_to_non_nullable
as AutoThemeMode,nightTheme: null == nightTheme ? _self.nightTheme : nightTheme // ignore: cast_nullable_to_non_nullable
as ReaderTheme,customDayHour: null == customDayHour ? _self.customDayHour : customDayHour // ignore: cast_nullable_to_non_nullable
as int,customNightHour: null == customNightHour ? _self.customNightHour : customNightHour // ignore: cast_nullable_to_non_nullable
as int,brightness: null == brightness ? _self.brightness : brightness // ignore: cast_nullable_to_non_nullable
as double,warmth: null == warmth ? _self.warmth : warmth // ignore: cast_nullable_to_non_nullable
as double,keepScreenAwake: null == keepScreenAwake ? _self.keepScreenAwake : keepScreenAwake // ignore: cast_nullable_to_non_nullable
as bool,autoHideDelay: null == autoHideDelay ? _self.autoHideDelay : autoHideDelay // ignore: cast_nullable_to_non_nullable
as int,progressBarPosition: null == progressBarPosition ? _self.progressBarPosition : progressBarPosition // ignore: cast_nullable_to_non_nullable
as ProgressBarPosition,bottomBarContent: null == bottomBarContent ? _self.bottomBarContent : bottomBarContent // ignore: cast_nullable_to_non_nullable
as BottomBarContent,paragraphFirstLineIndent: null == paragraphFirstLineIndent ? _self.paragraphFirstLineIndent : paragraphFirstLineIndent // ignore: cast_nullable_to_non_nullable
as double,paragraphIndentMode: null == paragraphIndentMode ? _self.paragraphIndentMode : paragraphIndentMode // ignore: cast_nullable_to_non_nullable
as ParagraphIndentMode,hyphenation: null == hyphenation ? _self.hyphenation : hyphenation // ignore: cast_nullable_to_non_nullable
as bool,pageTurnAnimation: null == pageTurnAnimation ? _self.pageTurnAnimation : pageTurnAnimation // ignore: cast_nullable_to_non_nullable
as PageTurnAnimation,scrollInertia: null == scrollInertia ? _self.scrollInertia : scrollInertia // ignore: cast_nullable_to_non_nullable
as ScrollInertia,textDirection: null == textDirection ? _self.textDirection : textDirection // ignore: cast_nullable_to_non_nullable
as ReaderTextDirection,readerWidth: null == readerWidth ? _self.readerWidth : readerWidth // ignore: cast_nullable_to_non_nullable
as double,verticalSwipeBrightness: null == verticalSwipeBrightness ? _self.verticalSwipeBrightness : verticalSwipeBrightness // ignore: cast_nullable_to_non_nullable
as bool,pageTurnHaptic: null == pageTurnHaptic ? _self.pageTurnHaptic : pageTurnHaptic // ignore: cast_nullable_to_non_nullable
as bool,volumeButtonsEnabled: null == volumeButtonsEnabled ? _self.volumeButtonsEnabled : volumeButtonsEnabled // ignore: cast_nullable_to_non_nullable
as bool,twoFingerChapterNavigation: null == twoFingerChapterNavigation ? _self.twoFingerChapterNavigation : twoFingerChapterNavigation // ignore: cast_nullable_to_non_nullable
as bool,doubleTapAction: null == doubleTapAction ? _self.doubleTapAction : doubleTapAction // ignore: cast_nullable_to_non_nullable
as DoubleTapAction,longPressAction: null == longPressAction ? _self.longPressAction : longPressAction // ignore: cast_nullable_to_non_nullable
as LongPressAction,topLeftCornerTapAction: null == topLeftCornerTapAction ? _self.topLeftCornerTapAction : topLeftCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,topRightCornerTapAction: null == topRightCornerTapAction ? _self.topRightCornerTapAction : topRightCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,bottomLeftCornerTapAction: null == bottomLeftCornerTapAction ? _self.bottomLeftCornerTapAction : bottomLeftCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,bottomRightCornerTapAction: null == bottomRightCornerTapAction ? _self.bottomRightCornerTapAction : bottomRightCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,topLeftCornerLongPressAction: null == topLeftCornerLongPressAction ? _self.topLeftCornerLongPressAction : topLeftCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,topRightCornerLongPressAction: null == topRightCornerLongPressAction ? _self.topRightCornerLongPressAction : topRightCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,bottomLeftCornerLongPressAction: null == bottomLeftCornerLongPressAction ? _self.bottomLeftCornerLongPressAction : bottomLeftCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,bottomRightCornerLongPressAction: null == bottomRightCornerLongPressAction ? _self.bottomRightCornerLongPressAction : bottomRightCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,restoreLastPosition: null == restoreLastPosition ? _self.restoreLastPosition : restoreLastPosition // ignore: cast_nullable_to_non_nullable
as bool,horizontalGesture: null == horizontalGesture ? _self.horizontalGesture : horizontalGesture // ignore: cast_nullable_to_non_nullable
as HorizontalGesture,horizontalGestureScroll: null == horizontalGestureScroll ? _self.horizontalGestureScroll : horizontalGestureScroll // ignore: cast_nullable_to_non_nullable
as HorizontalGestureScroll,tapTurnsPages: null == tapTurnsPages ? _self.tapTurnsPages : tapTurnsPages // ignore: cast_nullable_to_non_nullable
as bool,tapZoneWidth: null == tapZoneWidth ? _self.tapZoneWidth : tapZoneWidth // ignore: cast_nullable_to_non_nullable
as double,fullScreenMode: null == fullScreenMode ? _self.fullScreenMode : fullScreenMode // ignore: cast_nullable_to_non_nullable
as FullScreenMode,customCss: null == customCss ? _self.customCss : customCss // ignore: cast_nullable_to_non_nullable
as String,perceptionExpander: null == perceptionExpander ? _self.perceptionExpander : perceptionExpander // ignore: cast_nullable_to_non_nullable
as bool,hideBarsOnFastScroll: null == hideBarsOnFastScroll ? _self.hideBarsOnFastScroll : hideBarsOnFastScroll // ignore: cast_nullable_to_non_nullable
as bool,showTopInfoBar: null == showTopInfoBar ? _self.showTopInfoBar : showTopInfoBar // ignore: cast_nullable_to_non_nullable
as bool,showTopToolbar: null == showTopToolbar ? _self.showTopToolbar : showTopToolbar // ignore: cast_nullable_to_non_nullable
as bool,showBottomBar: null == showBottomBar ? _self.showBottomBar : showBottomBar // ignore: cast_nullable_to_non_nullable
as bool,orientationLock: null == orientationLock ? _self.orientationLock : orientationLock // ignore: cast_nullable_to_non_nullable
as OrientationLock,bionicReading: null == bionicReading ? _self.bionicReading : bionicReading // ignore: cast_nullable_to_non_nullable
as bool,horizontalLimiter: null == horizontalLimiter ? _self.horizontalLimiter : horizontalLimiter // ignore: cast_nullable_to_non_nullable
as bool,horizontalLimiterHeight: null == horizontalLimiterHeight ? _self.horizontalLimiterHeight : horizontalLimiterHeight // ignore: cast_nullable_to_non_nullable
as double,horizontalLimiterOffset: null == horizontalLimiterOffset ? _self.horizontalLimiterOffset : horizontalLimiterOffset // ignore: cast_nullable_to_non_nullable
as double,horizontalLimiterDimming: null == horizontalLimiterDimming ? _self.horizontalLimiterDimming : horizontalLimiterDimming // ignore: cast_nullable_to_non_nullable
as double,horizontalLimiterLines: null == horizontalLimiterLines ? _self.horizontalLimiterLines : horizontalLimiterLines // ignore: cast_nullable_to_non_nullable
as bool,scrollbarIndicator: null == scrollbarIndicator ? _self.scrollbarIndicator : scrollbarIndicator // ignore: cast_nullable_to_non_nullable
as bool,showImages: null == showImages ? _self.showImages : showImages // ignore: cast_nullable_to_non_nullable
as bool,imageCornerRadius: null == imageCornerRadius ? _self.imageCornerRadius : imageCornerRadius // ignore: cast_nullable_to_non_nullable
as double,imageAlignment: null == imageAlignment ? _self.imageAlignment : imageAlignment // ignore: cast_nullable_to_non_nullable
as ImageAlignment,imageWidth: null == imageWidth ? _self.imageWidth : imageWidth // ignore: cast_nullable_to_non_nullable
as double,imageColorEffect: null == imageColorEffect ? _self.imageColorEffect : imageColorEffect // ignore: cast_nullable_to_non_nullable
as ImageColorEffect,activeColorPresetId: null == activeColorPresetId ? _self.activeColorPresetId : activeColorPresetId // ignore: cast_nullable_to_non_nullable
as String,oldStyleFigures: null == oldStyleFigures ? _self.oldStyleFigures : oldStyleFigures // ignore: cast_nullable_to_non_nullable
as bool,smallCaps: null == smallCaps ? _self.smallCaps : smallCaps // ignore: cast_nullable_to_non_nullable
as bool,rsvpWpm: null == rsvpWpm ? _self.rsvpWpm : rsvpWpm // ignore: cast_nullable_to_non_nullable
as int,ignoreBookAlignment: null == ignoreBookAlignment ? _self.ignoreBookAlignment : ignoreBookAlignment // ignore: cast_nullable_to_non_nullable
as bool,ignoreBookIndent: null == ignoreBookIndent ? _self.ignoreBookIndent : ignoreBookIndent // ignore: cast_nullable_to_non_nullable
as bool,eink: null == eink ? _self.eink : eink // ignore: cast_nullable_to_non_nullable
as bool,scrollSnap: null == scrollSnap ? _self.scrollSnap : scrollSnap // ignore: cast_nullable_to_non_nullable
as bool,backgroundStyle: null == backgroundStyle ? _self.backgroundStyle : backgroundStyle // ignore: cast_nullable_to_non_nullable
as BackgroundStyle,uiTheme: freezed == uiTheme ? _self.uiTheme : uiTheme // ignore: cast_nullable_to_non_nullable
as ReaderTheme?,
  ));
}

}


/// Adds pattern-matching-related methods to [ReaderSettings].
extension ReaderSettingsPatterns on ReaderSettings {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReaderSettings value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReaderSettings value)  $default,){
final _that = this;
switch (_that) {
case _ReaderSettings():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReaderSettings value)?  $default,){
final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ReaderTheme theme,  ReaderMode mode,  bool twoPageEnabled,  double fontSize,  double? noteFontSize,  double lineHeight,  double margin,  double marginTop,  double marginBottom,  double marginLeft,  double marginRight,  bool separateMargins,  bool marginAsPercent,  ReaderFont font,  double paragraphSpacing,  double letterSpacing,  double wordSpacing,  double fontWeightDelta,  ReaderTextAlign textAlign,  AutoThemeMode autoThemeMode,  ReaderTheme nightTheme,  int customDayHour,  int customNightHour,  double brightness,  double warmth,  bool keepScreenAwake,  int autoHideDelay,  ProgressBarPosition progressBarPosition,  BottomBarContent bottomBarContent,  double paragraphFirstLineIndent,  ParagraphIndentMode paragraphIndentMode,  bool hyphenation,  PageTurnAnimation pageTurnAnimation,  ScrollInertia scrollInertia,  ReaderTextDirection textDirection,  double readerWidth,  bool verticalSwipeBrightness,  bool pageTurnHaptic,  bool volumeButtonsEnabled,  bool twoFingerChapterNavigation,  DoubleTapAction doubleTapAction,  LongPressAction longPressAction,  CornerTapAction topLeftCornerTapAction,  CornerTapAction topRightCornerTapAction,  CornerTapAction bottomLeftCornerTapAction,  CornerTapAction bottomRightCornerTapAction,  CornerLongPressAction topLeftCornerLongPressAction,  CornerLongPressAction topRightCornerLongPressAction,  CornerLongPressAction bottomLeftCornerLongPressAction,  CornerLongPressAction bottomRightCornerLongPressAction,  bool restoreLastPosition,  HorizontalGesture horizontalGesture,  HorizontalGestureScroll horizontalGestureScroll,  bool tapTurnsPages,  double tapZoneWidth,  FullScreenMode fullScreenMode,  String customCss,  bool perceptionExpander,  bool hideBarsOnFastScroll,  bool showTopInfoBar,  bool showTopToolbar,  bool showBottomBar,  OrientationLock orientationLock,  bool bionicReading,  bool horizontalLimiter,  double horizontalLimiterHeight,  double horizontalLimiterOffset,  double horizontalLimiterDimming,  bool horizontalLimiterLines,  bool scrollbarIndicator,  bool showImages,  double imageCornerRadius,  ImageAlignment imageAlignment,  double imageWidth,  ImageColorEffect imageColorEffect,  String activeColorPresetId,  bool oldStyleFigures,  bool smallCaps,  int rsvpWpm,  bool ignoreBookAlignment,  bool ignoreBookIndent,  bool eink,  bool scrollSnap,  BackgroundStyle backgroundStyle,  ReaderTheme? uiTheme)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
return $default(_that.theme,_that.mode,_that.twoPageEnabled,_that.fontSize,_that.noteFontSize,_that.lineHeight,_that.margin,_that.marginTop,_that.marginBottom,_that.marginLeft,_that.marginRight,_that.separateMargins,_that.marginAsPercent,_that.font,_that.paragraphSpacing,_that.letterSpacing,_that.wordSpacing,_that.fontWeightDelta,_that.textAlign,_that.autoThemeMode,_that.nightTheme,_that.customDayHour,_that.customNightHour,_that.brightness,_that.warmth,_that.keepScreenAwake,_that.autoHideDelay,_that.progressBarPosition,_that.bottomBarContent,_that.paragraphFirstLineIndent,_that.paragraphIndentMode,_that.hyphenation,_that.pageTurnAnimation,_that.scrollInertia,_that.textDirection,_that.readerWidth,_that.verticalSwipeBrightness,_that.pageTurnHaptic,_that.volumeButtonsEnabled,_that.twoFingerChapterNavigation,_that.doubleTapAction,_that.longPressAction,_that.topLeftCornerTapAction,_that.topRightCornerTapAction,_that.bottomLeftCornerTapAction,_that.bottomRightCornerTapAction,_that.topLeftCornerLongPressAction,_that.topRightCornerLongPressAction,_that.bottomLeftCornerLongPressAction,_that.bottomRightCornerLongPressAction,_that.restoreLastPosition,_that.horizontalGesture,_that.horizontalGestureScroll,_that.tapTurnsPages,_that.tapZoneWidth,_that.fullScreenMode,_that.customCss,_that.perceptionExpander,_that.hideBarsOnFastScroll,_that.showTopInfoBar,_that.showTopToolbar,_that.showBottomBar,_that.orientationLock,_that.bionicReading,_that.horizontalLimiter,_that.horizontalLimiterHeight,_that.horizontalLimiterOffset,_that.horizontalLimiterDimming,_that.horizontalLimiterLines,_that.scrollbarIndicator,_that.showImages,_that.imageCornerRadius,_that.imageAlignment,_that.imageWidth,_that.imageColorEffect,_that.activeColorPresetId,_that.oldStyleFigures,_that.smallCaps,_that.rsvpWpm,_that.ignoreBookAlignment,_that.ignoreBookIndent,_that.eink,_that.scrollSnap,_that.backgroundStyle,_that.uiTheme);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ReaderTheme theme,  ReaderMode mode,  bool twoPageEnabled,  double fontSize,  double? noteFontSize,  double lineHeight,  double margin,  double marginTop,  double marginBottom,  double marginLeft,  double marginRight,  bool separateMargins,  bool marginAsPercent,  ReaderFont font,  double paragraphSpacing,  double letterSpacing,  double wordSpacing,  double fontWeightDelta,  ReaderTextAlign textAlign,  AutoThemeMode autoThemeMode,  ReaderTheme nightTheme,  int customDayHour,  int customNightHour,  double brightness,  double warmth,  bool keepScreenAwake,  int autoHideDelay,  ProgressBarPosition progressBarPosition,  BottomBarContent bottomBarContent,  double paragraphFirstLineIndent,  ParagraphIndentMode paragraphIndentMode,  bool hyphenation,  PageTurnAnimation pageTurnAnimation,  ScrollInertia scrollInertia,  ReaderTextDirection textDirection,  double readerWidth,  bool verticalSwipeBrightness,  bool pageTurnHaptic,  bool volumeButtonsEnabled,  bool twoFingerChapterNavigation,  DoubleTapAction doubleTapAction,  LongPressAction longPressAction,  CornerTapAction topLeftCornerTapAction,  CornerTapAction topRightCornerTapAction,  CornerTapAction bottomLeftCornerTapAction,  CornerTapAction bottomRightCornerTapAction,  CornerLongPressAction topLeftCornerLongPressAction,  CornerLongPressAction topRightCornerLongPressAction,  CornerLongPressAction bottomLeftCornerLongPressAction,  CornerLongPressAction bottomRightCornerLongPressAction,  bool restoreLastPosition,  HorizontalGesture horizontalGesture,  HorizontalGestureScroll horizontalGestureScroll,  bool tapTurnsPages,  double tapZoneWidth,  FullScreenMode fullScreenMode,  String customCss,  bool perceptionExpander,  bool hideBarsOnFastScroll,  bool showTopInfoBar,  bool showTopToolbar,  bool showBottomBar,  OrientationLock orientationLock,  bool bionicReading,  bool horizontalLimiter,  double horizontalLimiterHeight,  double horizontalLimiterOffset,  double horizontalLimiterDimming,  bool horizontalLimiterLines,  bool scrollbarIndicator,  bool showImages,  double imageCornerRadius,  ImageAlignment imageAlignment,  double imageWidth,  ImageColorEffect imageColorEffect,  String activeColorPresetId,  bool oldStyleFigures,  bool smallCaps,  int rsvpWpm,  bool ignoreBookAlignment,  bool ignoreBookIndent,  bool eink,  bool scrollSnap,  BackgroundStyle backgroundStyle,  ReaderTheme? uiTheme)  $default,) {final _that = this;
switch (_that) {
case _ReaderSettings():
return $default(_that.theme,_that.mode,_that.twoPageEnabled,_that.fontSize,_that.noteFontSize,_that.lineHeight,_that.margin,_that.marginTop,_that.marginBottom,_that.marginLeft,_that.marginRight,_that.separateMargins,_that.marginAsPercent,_that.font,_that.paragraphSpacing,_that.letterSpacing,_that.wordSpacing,_that.fontWeightDelta,_that.textAlign,_that.autoThemeMode,_that.nightTheme,_that.customDayHour,_that.customNightHour,_that.brightness,_that.warmth,_that.keepScreenAwake,_that.autoHideDelay,_that.progressBarPosition,_that.bottomBarContent,_that.paragraphFirstLineIndent,_that.paragraphIndentMode,_that.hyphenation,_that.pageTurnAnimation,_that.scrollInertia,_that.textDirection,_that.readerWidth,_that.verticalSwipeBrightness,_that.pageTurnHaptic,_that.volumeButtonsEnabled,_that.twoFingerChapterNavigation,_that.doubleTapAction,_that.longPressAction,_that.topLeftCornerTapAction,_that.topRightCornerTapAction,_that.bottomLeftCornerTapAction,_that.bottomRightCornerTapAction,_that.topLeftCornerLongPressAction,_that.topRightCornerLongPressAction,_that.bottomLeftCornerLongPressAction,_that.bottomRightCornerLongPressAction,_that.restoreLastPosition,_that.horizontalGesture,_that.horizontalGestureScroll,_that.tapTurnsPages,_that.tapZoneWidth,_that.fullScreenMode,_that.customCss,_that.perceptionExpander,_that.hideBarsOnFastScroll,_that.showTopInfoBar,_that.showTopToolbar,_that.showBottomBar,_that.orientationLock,_that.bionicReading,_that.horizontalLimiter,_that.horizontalLimiterHeight,_that.horizontalLimiterOffset,_that.horizontalLimiterDimming,_that.horizontalLimiterLines,_that.scrollbarIndicator,_that.showImages,_that.imageCornerRadius,_that.imageAlignment,_that.imageWidth,_that.imageColorEffect,_that.activeColorPresetId,_that.oldStyleFigures,_that.smallCaps,_that.rsvpWpm,_that.ignoreBookAlignment,_that.ignoreBookIndent,_that.eink,_that.scrollSnap,_that.backgroundStyle,_that.uiTheme);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ReaderTheme theme,  ReaderMode mode,  bool twoPageEnabled,  double fontSize,  double? noteFontSize,  double lineHeight,  double margin,  double marginTop,  double marginBottom,  double marginLeft,  double marginRight,  bool separateMargins,  bool marginAsPercent,  ReaderFont font,  double paragraphSpacing,  double letterSpacing,  double wordSpacing,  double fontWeightDelta,  ReaderTextAlign textAlign,  AutoThemeMode autoThemeMode,  ReaderTheme nightTheme,  int customDayHour,  int customNightHour,  double brightness,  double warmth,  bool keepScreenAwake,  int autoHideDelay,  ProgressBarPosition progressBarPosition,  BottomBarContent bottomBarContent,  double paragraphFirstLineIndent,  ParagraphIndentMode paragraphIndentMode,  bool hyphenation,  PageTurnAnimation pageTurnAnimation,  ScrollInertia scrollInertia,  ReaderTextDirection textDirection,  double readerWidth,  bool verticalSwipeBrightness,  bool pageTurnHaptic,  bool volumeButtonsEnabled,  bool twoFingerChapterNavigation,  DoubleTapAction doubleTapAction,  LongPressAction longPressAction,  CornerTapAction topLeftCornerTapAction,  CornerTapAction topRightCornerTapAction,  CornerTapAction bottomLeftCornerTapAction,  CornerTapAction bottomRightCornerTapAction,  CornerLongPressAction topLeftCornerLongPressAction,  CornerLongPressAction topRightCornerLongPressAction,  CornerLongPressAction bottomLeftCornerLongPressAction,  CornerLongPressAction bottomRightCornerLongPressAction,  bool restoreLastPosition,  HorizontalGesture horizontalGesture,  HorizontalGestureScroll horizontalGestureScroll,  bool tapTurnsPages,  double tapZoneWidth,  FullScreenMode fullScreenMode,  String customCss,  bool perceptionExpander,  bool hideBarsOnFastScroll,  bool showTopInfoBar,  bool showTopToolbar,  bool showBottomBar,  OrientationLock orientationLock,  bool bionicReading,  bool horizontalLimiter,  double horizontalLimiterHeight,  double horizontalLimiterOffset,  double horizontalLimiterDimming,  bool horizontalLimiterLines,  bool scrollbarIndicator,  bool showImages,  double imageCornerRadius,  ImageAlignment imageAlignment,  double imageWidth,  ImageColorEffect imageColorEffect,  String activeColorPresetId,  bool oldStyleFigures,  bool smallCaps,  int rsvpWpm,  bool ignoreBookAlignment,  bool ignoreBookIndent,  bool eink,  bool scrollSnap,  BackgroundStyle backgroundStyle,  ReaderTheme? uiTheme)?  $default,) {final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
return $default(_that.theme,_that.mode,_that.twoPageEnabled,_that.fontSize,_that.noteFontSize,_that.lineHeight,_that.margin,_that.marginTop,_that.marginBottom,_that.marginLeft,_that.marginRight,_that.separateMargins,_that.marginAsPercent,_that.font,_that.paragraphSpacing,_that.letterSpacing,_that.wordSpacing,_that.fontWeightDelta,_that.textAlign,_that.autoThemeMode,_that.nightTheme,_that.customDayHour,_that.customNightHour,_that.brightness,_that.warmth,_that.keepScreenAwake,_that.autoHideDelay,_that.progressBarPosition,_that.bottomBarContent,_that.paragraphFirstLineIndent,_that.paragraphIndentMode,_that.hyphenation,_that.pageTurnAnimation,_that.scrollInertia,_that.textDirection,_that.readerWidth,_that.verticalSwipeBrightness,_that.pageTurnHaptic,_that.volumeButtonsEnabled,_that.twoFingerChapterNavigation,_that.doubleTapAction,_that.longPressAction,_that.topLeftCornerTapAction,_that.topRightCornerTapAction,_that.bottomLeftCornerTapAction,_that.bottomRightCornerTapAction,_that.topLeftCornerLongPressAction,_that.topRightCornerLongPressAction,_that.bottomLeftCornerLongPressAction,_that.bottomRightCornerLongPressAction,_that.restoreLastPosition,_that.horizontalGesture,_that.horizontalGestureScroll,_that.tapTurnsPages,_that.tapZoneWidth,_that.fullScreenMode,_that.customCss,_that.perceptionExpander,_that.hideBarsOnFastScroll,_that.showTopInfoBar,_that.showTopToolbar,_that.showBottomBar,_that.orientationLock,_that.bionicReading,_that.horizontalLimiter,_that.horizontalLimiterHeight,_that.horizontalLimiterOffset,_that.horizontalLimiterDimming,_that.horizontalLimiterLines,_that.scrollbarIndicator,_that.showImages,_that.imageCornerRadius,_that.imageAlignment,_that.imageWidth,_that.imageColorEffect,_that.activeColorPresetId,_that.oldStyleFigures,_that.smallCaps,_that.rsvpWpm,_that.ignoreBookAlignment,_that.ignoreBookIndent,_that.eink,_that.scrollSnap,_that.backgroundStyle,_that.uiTheme);case _:
  return null;

}
}

}

/// @nodoc


class _ReaderSettings extends ReaderSettings {
  const _ReaderSettings({this.theme = ReaderTheme.system, this.mode = ReaderMode.paginated, this.twoPageEnabled = false, this.fontSize = 18.0, this.noteFontSize, this.lineHeight = 1.6, this.margin = 20.0, this.marginTop = 20.0, this.marginBottom = 20.0, this.marginLeft = 20.0, this.marginRight = 20.0, this.separateMargins = false, this.marginAsPercent = false, this.font = ReaderFont.literata, this.paragraphSpacing = 20.0, this.letterSpacing = 0.0, this.wordSpacing = 0.0, this.fontWeightDelta = 0.0, this.textAlign = ReaderTextAlign.left, this.autoThemeMode = AutoThemeMode.off, this.nightTheme = ReaderTheme.dark, this.customDayHour = 7, this.customNightHour = 20, this.brightness = 1.0, this.warmth = 0.0, this.keepScreenAwake = true, this.autoHideDelay = 3, this.progressBarPosition = ProgressBarPosition.top, this.bottomBarContent = BottomBarContent.percent, this.paragraphFirstLineIndent = 16.0, this.paragraphIndentMode = ParagraphIndentMode.firstLine, this.hyphenation = false, this.pageTurnAnimation = PageTurnAnimation.slide, this.scrollInertia = ScrollInertia.medium, this.textDirection = ReaderTextDirection.auto, this.readerWidth = 820.0, this.verticalSwipeBrightness = false, this.pageTurnHaptic = false, this.volumeButtonsEnabled = false, this.twoFingerChapterNavigation = false, this.doubleTapAction = DoubleTapAction.disabled, this.longPressAction = LongPressAction.selectText, this.topLeftCornerTapAction = CornerTapAction.inherit, this.topRightCornerTapAction = CornerTapAction.inherit, this.bottomLeftCornerTapAction = CornerTapAction.inherit, this.bottomRightCornerTapAction = CornerTapAction.inherit, this.topLeftCornerLongPressAction = CornerLongPressAction.inherit, this.topRightCornerLongPressAction = CornerLongPressAction.inherit, this.bottomLeftCornerLongPressAction = CornerLongPressAction.inherit, this.bottomRightCornerLongPressAction = CornerLongPressAction.inherit, this.restoreLastPosition = true, this.horizontalGesture = HorizontalGesture.on, this.horizontalGestureScroll = HorizontalGestureScroll.half, this.tapTurnsPages = false, this.tapZoneWidth = 0.3, this.fullScreenMode = FullScreenMode.immersive, this.customCss = '', this.perceptionExpander = false, this.hideBarsOnFastScroll = false, this.showTopInfoBar = true, this.showTopToolbar = true, this.showBottomBar = true, this.orientationLock = OrientationLock.none, this.bionicReading = false, this.horizontalLimiter = false, this.horizontalLimiterHeight = 0.5, this.horizontalLimiterOffset = 0.5, this.horizontalLimiterDimming = 0.15, this.horizontalLimiterLines = true, this.scrollbarIndicator = true, this.showImages = true, this.imageCornerRadius = 0.0, this.imageAlignment = ImageAlignment.center, this.imageWidth = 1.0, this.imageColorEffect = ImageColorEffect.off, this.activeColorPresetId = '', this.oldStyleFigures = false, this.smallCaps = false, this.rsvpWpm = 300, this.ignoreBookAlignment = false, this.ignoreBookIndent = false, this.eink = false, this.scrollSnap = false, this.backgroundStyle = BackgroundStyle.solid, this.uiTheme}): super._();
  

@override@JsonKey() final  ReaderTheme theme;
@override@JsonKey() final  ReaderMode mode;
@override@JsonKey() final  bool twoPageEnabled;
@override@JsonKey() final  double fontSize;
@override final  double? noteFontSize;
@override@JsonKey() final  double lineHeight;
@override@JsonKey() final  double margin;
@override@JsonKey() final  double marginTop;
@override@JsonKey() final  double marginBottom;
@override@JsonKey() final  double marginLeft;
@override@JsonKey() final  double marginRight;
@override@JsonKey() final  bool separateMargins;
@override@JsonKey() final  bool marginAsPercent;
@override@JsonKey() final  ReaderFont font;
@override@JsonKey() final  double paragraphSpacing;
@override@JsonKey() final  double letterSpacing;
@override@JsonKey() final  double wordSpacing;
@override@JsonKey() final  double fontWeightDelta;
@override@JsonKey() final  ReaderTextAlign textAlign;
@override@JsonKey() final  AutoThemeMode autoThemeMode;
@override@JsonKey() final  ReaderTheme nightTheme;
@override@JsonKey() final  int customDayHour;
@override@JsonKey() final  int customNightHour;
@override@JsonKey() final  double brightness;
@override@JsonKey() final  double warmth;
@override@JsonKey() final  bool keepScreenAwake;
@override@JsonKey() final  int autoHideDelay;
@override@JsonKey() final  ProgressBarPosition progressBarPosition;
@override@JsonKey() final  BottomBarContent bottomBarContent;
@override@JsonKey() final  double paragraphFirstLineIndent;
@override@JsonKey() final  ParagraphIndentMode paragraphIndentMode;
@override@JsonKey() final  bool hyphenation;
@override@JsonKey() final  PageTurnAnimation pageTurnAnimation;
@override@JsonKey() final  ScrollInertia scrollInertia;
@override@JsonKey() final  ReaderTextDirection textDirection;
@override@JsonKey() final  double readerWidth;
@override@JsonKey() final  bool verticalSwipeBrightness;
@override@JsonKey() final  bool pageTurnHaptic;
@override@JsonKey() final  bool volumeButtonsEnabled;
@override@JsonKey() final  bool twoFingerChapterNavigation;
@override@JsonKey() final  DoubleTapAction doubleTapAction;
@override@JsonKey() final  LongPressAction longPressAction;
@override@JsonKey() final  CornerTapAction topLeftCornerTapAction;
@override@JsonKey() final  CornerTapAction topRightCornerTapAction;
@override@JsonKey() final  CornerTapAction bottomLeftCornerTapAction;
@override@JsonKey() final  CornerTapAction bottomRightCornerTapAction;
@override@JsonKey() final  CornerLongPressAction topLeftCornerLongPressAction;
@override@JsonKey() final  CornerLongPressAction topRightCornerLongPressAction;
@override@JsonKey() final  CornerLongPressAction bottomLeftCornerLongPressAction;
@override@JsonKey() final  CornerLongPressAction bottomRightCornerLongPressAction;
@override@JsonKey() final  bool restoreLastPosition;
@override@JsonKey() final  HorizontalGesture horizontalGesture;
@override@JsonKey() final  HorizontalGestureScroll horizontalGestureScroll;
/// Off: a tap anywhere shows and hides the panels, pages are turned by swipes.
@override@JsonKey() final  bool tapTurnsPages;
@override@JsonKey() final  double tapZoneWidth;
@override@JsonKey() final  FullScreenMode fullScreenMode;
@override@JsonKey() final  String customCss;
@override@JsonKey() final  bool perceptionExpander;
@override@JsonKey() final  bool hideBarsOnFastScroll;
@override@JsonKey() final  bool showTopInfoBar;
@override@JsonKey() final  bool showTopToolbar;
@override@JsonKey() final  bool showBottomBar;
@override@JsonKey() final  OrientationLock orientationLock;
@override@JsonKey() final  bool bionicReading;
@override@JsonKey() final  bool horizontalLimiter;
@override@JsonKey() final  double horizontalLimiterHeight;
@override@JsonKey() final  double horizontalLimiterOffset;
@override@JsonKey() final  double horizontalLimiterDimming;
@override@JsonKey() final  bool horizontalLimiterLines;
@override@JsonKey() final  bool scrollbarIndicator;
@override@JsonKey() final  bool showImages;
@override@JsonKey() final  double imageCornerRadius;
@override@JsonKey() final  ImageAlignment imageAlignment;
@override@JsonKey() final  double imageWidth;
@override@JsonKey() final  ImageColorEffect imageColorEffect;
/// Colour preset that replaces the colours of [theme]; empty means none.
@override@JsonKey() final  String activeColorPresetId;
@override@JsonKey() final  bool oldStyleFigures;
@override@JsonKey() final  bool smallCaps;
@override@JsonKey() final  int rsvpWpm;
@override@JsonKey() final  bool ignoreBookAlignment;
@override@JsonKey() final  bool ignoreBookIndent;
@override@JsonKey() final  bool eink;
@override@JsonKey() final  bool scrollSnap;
@override@JsonKey() final  BackgroundStyle backgroundStyle;
@override final  ReaderTheme? uiTheme;

/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReaderSettingsCopyWith<_ReaderSettings> get copyWith => __$ReaderSettingsCopyWithImpl<_ReaderSettings>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReaderSettings&&(identical(other.theme, theme) || other.theme == theme)&&(identical(other.mode, mode) || other.mode == mode)&&(identical(other.twoPageEnabled, twoPageEnabled) || other.twoPageEnabled == twoPageEnabled)&&(identical(other.fontSize, fontSize) || other.fontSize == fontSize)&&(identical(other.noteFontSize, noteFontSize) || other.noteFontSize == noteFontSize)&&(identical(other.lineHeight, lineHeight) || other.lineHeight == lineHeight)&&(identical(other.margin, margin) || other.margin == margin)&&(identical(other.marginTop, marginTop) || other.marginTop == marginTop)&&(identical(other.marginBottom, marginBottom) || other.marginBottom == marginBottom)&&(identical(other.marginLeft, marginLeft) || other.marginLeft == marginLeft)&&(identical(other.marginRight, marginRight) || other.marginRight == marginRight)&&(identical(other.separateMargins, separateMargins) || other.separateMargins == separateMargins)&&(identical(other.marginAsPercent, marginAsPercent) || other.marginAsPercent == marginAsPercent)&&(identical(other.font, font) || other.font == font)&&(identical(other.paragraphSpacing, paragraphSpacing) || other.paragraphSpacing == paragraphSpacing)&&(identical(other.letterSpacing, letterSpacing) || other.letterSpacing == letterSpacing)&&(identical(other.wordSpacing, wordSpacing) || other.wordSpacing == wordSpacing)&&(identical(other.fontWeightDelta, fontWeightDelta) || other.fontWeightDelta == fontWeightDelta)&&(identical(other.textAlign, textAlign) || other.textAlign == textAlign)&&(identical(other.autoThemeMode, autoThemeMode) || other.autoThemeMode == autoThemeMode)&&(identical(other.nightTheme, nightTheme) || other.nightTheme == nightTheme)&&(identical(other.customDayHour, customDayHour) || other.customDayHour == customDayHour)&&(identical(other.customNightHour, customNightHour) || other.customNightHour == customNightHour)&&(identical(other.brightness, brightness) || other.brightness == brightness)&&(identical(other.warmth, warmth) || other.warmth == warmth)&&(identical(other.keepScreenAwake, keepScreenAwake) || other.keepScreenAwake == keepScreenAwake)&&(identical(other.autoHideDelay, autoHideDelay) || other.autoHideDelay == autoHideDelay)&&(identical(other.progressBarPosition, progressBarPosition) || other.progressBarPosition == progressBarPosition)&&(identical(other.bottomBarContent, bottomBarContent) || other.bottomBarContent == bottomBarContent)&&(identical(other.paragraphFirstLineIndent, paragraphFirstLineIndent) || other.paragraphFirstLineIndent == paragraphFirstLineIndent)&&(identical(other.paragraphIndentMode, paragraphIndentMode) || other.paragraphIndentMode == paragraphIndentMode)&&(identical(other.hyphenation, hyphenation) || other.hyphenation == hyphenation)&&(identical(other.pageTurnAnimation, pageTurnAnimation) || other.pageTurnAnimation == pageTurnAnimation)&&(identical(other.scrollInertia, scrollInertia) || other.scrollInertia == scrollInertia)&&(identical(other.textDirection, textDirection) || other.textDirection == textDirection)&&(identical(other.readerWidth, readerWidth) || other.readerWidth == readerWidth)&&(identical(other.verticalSwipeBrightness, verticalSwipeBrightness) || other.verticalSwipeBrightness == verticalSwipeBrightness)&&(identical(other.pageTurnHaptic, pageTurnHaptic) || other.pageTurnHaptic == pageTurnHaptic)&&(identical(other.volumeButtonsEnabled, volumeButtonsEnabled) || other.volumeButtonsEnabled == volumeButtonsEnabled)&&(identical(other.twoFingerChapterNavigation, twoFingerChapterNavigation) || other.twoFingerChapterNavigation == twoFingerChapterNavigation)&&(identical(other.doubleTapAction, doubleTapAction) || other.doubleTapAction == doubleTapAction)&&(identical(other.longPressAction, longPressAction) || other.longPressAction == longPressAction)&&(identical(other.topLeftCornerTapAction, topLeftCornerTapAction) || other.topLeftCornerTapAction == topLeftCornerTapAction)&&(identical(other.topRightCornerTapAction, topRightCornerTapAction) || other.topRightCornerTapAction == topRightCornerTapAction)&&(identical(other.bottomLeftCornerTapAction, bottomLeftCornerTapAction) || other.bottomLeftCornerTapAction == bottomLeftCornerTapAction)&&(identical(other.bottomRightCornerTapAction, bottomRightCornerTapAction) || other.bottomRightCornerTapAction == bottomRightCornerTapAction)&&(identical(other.topLeftCornerLongPressAction, topLeftCornerLongPressAction) || other.topLeftCornerLongPressAction == topLeftCornerLongPressAction)&&(identical(other.topRightCornerLongPressAction, topRightCornerLongPressAction) || other.topRightCornerLongPressAction == topRightCornerLongPressAction)&&(identical(other.bottomLeftCornerLongPressAction, bottomLeftCornerLongPressAction) || other.bottomLeftCornerLongPressAction == bottomLeftCornerLongPressAction)&&(identical(other.bottomRightCornerLongPressAction, bottomRightCornerLongPressAction) || other.bottomRightCornerLongPressAction == bottomRightCornerLongPressAction)&&(identical(other.restoreLastPosition, restoreLastPosition) || other.restoreLastPosition == restoreLastPosition)&&(identical(other.horizontalGesture, horizontalGesture) || other.horizontalGesture == horizontalGesture)&&(identical(other.horizontalGestureScroll, horizontalGestureScroll) || other.horizontalGestureScroll == horizontalGestureScroll)&&(identical(other.tapTurnsPages, tapTurnsPages) || other.tapTurnsPages == tapTurnsPages)&&(identical(other.tapZoneWidth, tapZoneWidth) || other.tapZoneWidth == tapZoneWidth)&&(identical(other.fullScreenMode, fullScreenMode) || other.fullScreenMode == fullScreenMode)&&(identical(other.customCss, customCss) || other.customCss == customCss)&&(identical(other.perceptionExpander, perceptionExpander) || other.perceptionExpander == perceptionExpander)&&(identical(other.hideBarsOnFastScroll, hideBarsOnFastScroll) || other.hideBarsOnFastScroll == hideBarsOnFastScroll)&&(identical(other.showTopInfoBar, showTopInfoBar) || other.showTopInfoBar == showTopInfoBar)&&(identical(other.showTopToolbar, showTopToolbar) || other.showTopToolbar == showTopToolbar)&&(identical(other.showBottomBar, showBottomBar) || other.showBottomBar == showBottomBar)&&(identical(other.orientationLock, orientationLock) || other.orientationLock == orientationLock)&&(identical(other.bionicReading, bionicReading) || other.bionicReading == bionicReading)&&(identical(other.horizontalLimiter, horizontalLimiter) || other.horizontalLimiter == horizontalLimiter)&&(identical(other.horizontalLimiterHeight, horizontalLimiterHeight) || other.horizontalLimiterHeight == horizontalLimiterHeight)&&(identical(other.horizontalLimiterOffset, horizontalLimiterOffset) || other.horizontalLimiterOffset == horizontalLimiterOffset)&&(identical(other.horizontalLimiterDimming, horizontalLimiterDimming) || other.horizontalLimiterDimming == horizontalLimiterDimming)&&(identical(other.horizontalLimiterLines, horizontalLimiterLines) || other.horizontalLimiterLines == horizontalLimiterLines)&&(identical(other.scrollbarIndicator, scrollbarIndicator) || other.scrollbarIndicator == scrollbarIndicator)&&(identical(other.showImages, showImages) || other.showImages == showImages)&&(identical(other.imageCornerRadius, imageCornerRadius) || other.imageCornerRadius == imageCornerRadius)&&(identical(other.imageAlignment, imageAlignment) || other.imageAlignment == imageAlignment)&&(identical(other.imageWidth, imageWidth) || other.imageWidth == imageWidth)&&(identical(other.imageColorEffect, imageColorEffect) || other.imageColorEffect == imageColorEffect)&&(identical(other.activeColorPresetId, activeColorPresetId) || other.activeColorPresetId == activeColorPresetId)&&(identical(other.oldStyleFigures, oldStyleFigures) || other.oldStyleFigures == oldStyleFigures)&&(identical(other.smallCaps, smallCaps) || other.smallCaps == smallCaps)&&(identical(other.rsvpWpm, rsvpWpm) || other.rsvpWpm == rsvpWpm)&&(identical(other.ignoreBookAlignment, ignoreBookAlignment) || other.ignoreBookAlignment == ignoreBookAlignment)&&(identical(other.ignoreBookIndent, ignoreBookIndent) || other.ignoreBookIndent == ignoreBookIndent)&&(identical(other.eink, eink) || other.eink == eink)&&(identical(other.scrollSnap, scrollSnap) || other.scrollSnap == scrollSnap)&&(identical(other.backgroundStyle, backgroundStyle) || other.backgroundStyle == backgroundStyle)&&(identical(other.uiTheme, uiTheme) || other.uiTheme == uiTheme));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,theme,mode,twoPageEnabled,fontSize,noteFontSize,lineHeight,margin,marginTop,marginBottom,marginLeft,marginRight,separateMargins,marginAsPercent,font,paragraphSpacing,letterSpacing,wordSpacing,fontWeightDelta,textAlign,autoThemeMode,nightTheme,customDayHour,customNightHour,brightness,warmth,keepScreenAwake,autoHideDelay,progressBarPosition,bottomBarContent,paragraphFirstLineIndent,paragraphIndentMode,hyphenation,pageTurnAnimation,scrollInertia,textDirection,readerWidth,verticalSwipeBrightness,pageTurnHaptic,volumeButtonsEnabled,twoFingerChapterNavigation,doubleTapAction,longPressAction,topLeftCornerTapAction,topRightCornerTapAction,bottomLeftCornerTapAction,bottomRightCornerTapAction,topLeftCornerLongPressAction,topRightCornerLongPressAction,bottomLeftCornerLongPressAction,bottomRightCornerLongPressAction,restoreLastPosition,horizontalGesture,horizontalGestureScroll,tapTurnsPages,tapZoneWidth,fullScreenMode,customCss,perceptionExpander,hideBarsOnFastScroll,showTopInfoBar,showTopToolbar,showBottomBar,orientationLock,bionicReading,horizontalLimiter,horizontalLimiterHeight,horizontalLimiterOffset,horizontalLimiterDimming,horizontalLimiterLines,scrollbarIndicator,showImages,imageCornerRadius,imageAlignment,imageWidth,imageColorEffect,activeColorPresetId,oldStyleFigures,smallCaps,rsvpWpm,ignoreBookAlignment,ignoreBookIndent,eink,scrollSnap,backgroundStyle,uiTheme]);
}

@override
String toString() {
    return 'ReaderSettings(theme: $theme, mode: $mode, twoPageEnabled: $twoPageEnabled, fontSize: $fontSize, noteFontSize: $noteFontSize, lineHeight: $lineHeight, margin: $margin, marginTop: $marginTop, marginBottom: $marginBottom, marginLeft: $marginLeft, marginRight: $marginRight, separateMargins: $separateMargins, marginAsPercent: $marginAsPercent, font: $font, paragraphSpacing: $paragraphSpacing, letterSpacing: $letterSpacing, wordSpacing: $wordSpacing, fontWeightDelta: $fontWeightDelta, textAlign: $textAlign, autoThemeMode: $autoThemeMode, nightTheme: $nightTheme, customDayHour: $customDayHour, customNightHour: $customNightHour, brightness: $brightness, warmth: $warmth, keepScreenAwake: $keepScreenAwake, autoHideDelay: $autoHideDelay, progressBarPosition: $progressBarPosition, bottomBarContent: $bottomBarContent, paragraphFirstLineIndent: $paragraphFirstLineIndent, paragraphIndentMode: $paragraphIndentMode, hyphenation: $hyphenation, pageTurnAnimation: $pageTurnAnimation, scrollInertia: $scrollInertia, textDirection: $textDirection, readerWidth: $readerWidth, verticalSwipeBrightness: $verticalSwipeBrightness, pageTurnHaptic: $pageTurnHaptic, volumeButtonsEnabled: $volumeButtonsEnabled, twoFingerChapterNavigation: $twoFingerChapterNavigation, doubleTapAction: $doubleTapAction, longPressAction: $longPressAction, topLeftCornerTapAction: $topLeftCornerTapAction, topRightCornerTapAction: $topRightCornerTapAction, bottomLeftCornerTapAction: $bottomLeftCornerTapAction, bottomRightCornerTapAction: $bottomRightCornerTapAction, topLeftCornerLongPressAction: $topLeftCornerLongPressAction, topRightCornerLongPressAction: $topRightCornerLongPressAction, bottomLeftCornerLongPressAction: $bottomLeftCornerLongPressAction, bottomRightCornerLongPressAction: $bottomRightCornerLongPressAction, restoreLastPosition: $restoreLastPosition, horizontalGesture: $horizontalGesture, horizontalGestureScroll: $horizontalGestureScroll, tapTurnsPages: $tapTurnsPages, tapZoneWidth: $tapZoneWidth, fullScreenMode: $fullScreenMode, customCss: $customCss, perceptionExpander: $perceptionExpander, hideBarsOnFastScroll: $hideBarsOnFastScroll, showTopInfoBar: $showTopInfoBar, showTopToolbar: $showTopToolbar, showBottomBar: $showBottomBar, orientationLock: $orientationLock, bionicReading: $bionicReading, horizontalLimiter: $horizontalLimiter, horizontalLimiterHeight: $horizontalLimiterHeight, horizontalLimiterOffset: $horizontalLimiterOffset, horizontalLimiterDimming: $horizontalLimiterDimming, horizontalLimiterLines: $horizontalLimiterLines, scrollbarIndicator: $scrollbarIndicator, showImages: $showImages, imageCornerRadius: $imageCornerRadius, imageAlignment: $imageAlignment, imageWidth: $imageWidth, imageColorEffect: $imageColorEffect, activeColorPresetId: $activeColorPresetId, oldStyleFigures: $oldStyleFigures, smallCaps: $smallCaps, rsvpWpm: $rsvpWpm, ignoreBookAlignment: $ignoreBookAlignment, ignoreBookIndent: $ignoreBookIndent, eink: $eink, scrollSnap: $scrollSnap, backgroundStyle: $backgroundStyle, uiTheme: $uiTheme)';
}


}

/// @nodoc
abstract mixin class _$ReaderSettingsCopyWith<$Res> implements $ReaderSettingsCopyWith<$Res> {
  factory _$ReaderSettingsCopyWith(_ReaderSettings value, $Res Function(_ReaderSettings) _then) = __$ReaderSettingsCopyWithImpl;
@override @useResult
$Res call({
 ReaderTheme theme, ReaderMode mode, bool twoPageEnabled, double fontSize, double? noteFontSize, double lineHeight, double margin, double marginTop, double marginBottom, double marginLeft, double marginRight, bool separateMargins, bool marginAsPercent, ReaderFont font, double paragraphSpacing, double letterSpacing, double wordSpacing, double fontWeightDelta, ReaderTextAlign textAlign, AutoThemeMode autoThemeMode, ReaderTheme nightTheme, int customDayHour, int customNightHour, double brightness, double warmth, bool keepScreenAwake, int autoHideDelay, ProgressBarPosition progressBarPosition, BottomBarContent bottomBarContent, double paragraphFirstLineIndent, ParagraphIndentMode paragraphIndentMode, bool hyphenation, PageTurnAnimation pageTurnAnimation, ScrollInertia scrollInertia, ReaderTextDirection textDirection, double readerWidth, bool verticalSwipeBrightness, bool pageTurnHaptic, bool volumeButtonsEnabled, bool twoFingerChapterNavigation, DoubleTapAction doubleTapAction, LongPressAction longPressAction, CornerTapAction topLeftCornerTapAction, CornerTapAction topRightCornerTapAction, CornerTapAction bottomLeftCornerTapAction, CornerTapAction bottomRightCornerTapAction, CornerLongPressAction topLeftCornerLongPressAction, CornerLongPressAction topRightCornerLongPressAction, CornerLongPressAction bottomLeftCornerLongPressAction, CornerLongPressAction bottomRightCornerLongPressAction, bool restoreLastPosition, HorizontalGesture horizontalGesture, HorizontalGestureScroll horizontalGestureScroll, bool tapTurnsPages, double tapZoneWidth, FullScreenMode fullScreenMode, String customCss, bool perceptionExpander, bool hideBarsOnFastScroll, bool showTopInfoBar, bool showTopToolbar, bool showBottomBar, OrientationLock orientationLock, bool bionicReading, bool horizontalLimiter, double horizontalLimiterHeight, double horizontalLimiterOffset, double horizontalLimiterDimming, bool horizontalLimiterLines, bool scrollbarIndicator, bool showImages, double imageCornerRadius, ImageAlignment imageAlignment, double imageWidth, ImageColorEffect imageColorEffect, String activeColorPresetId, bool oldStyleFigures, bool smallCaps, int rsvpWpm, bool ignoreBookAlignment, bool ignoreBookIndent, bool eink, bool scrollSnap, BackgroundStyle backgroundStyle, ReaderTheme? uiTheme
});




}
/// @nodoc
class __$ReaderSettingsCopyWithImpl<$Res>
    implements _$ReaderSettingsCopyWith<$Res> {
  __$ReaderSettingsCopyWithImpl(this._self, this._then);

  final _ReaderSettings _self;
  final $Res Function(_ReaderSettings) _then;

/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? theme = null,Object? mode = null,Object? twoPageEnabled = null,Object? fontSize = null,Object? noteFontSize = freezed,Object? lineHeight = null,Object? margin = null,Object? marginTop = null,Object? marginBottom = null,Object? marginLeft = null,Object? marginRight = null,Object? separateMargins = null,Object? marginAsPercent = null,Object? font = null,Object? paragraphSpacing = null,Object? letterSpacing = null,Object? wordSpacing = null,Object? fontWeightDelta = null,Object? textAlign = null,Object? autoThemeMode = null,Object? nightTheme = null,Object? customDayHour = null,Object? customNightHour = null,Object? brightness = null,Object? warmth = null,Object? keepScreenAwake = null,Object? autoHideDelay = null,Object? progressBarPosition = null,Object? bottomBarContent = null,Object? paragraphFirstLineIndent = null,Object? paragraphIndentMode = null,Object? hyphenation = null,Object? pageTurnAnimation = null,Object? scrollInertia = null,Object? textDirection = null,Object? readerWidth = null,Object? verticalSwipeBrightness = null,Object? pageTurnHaptic = null,Object? volumeButtonsEnabled = null,Object? twoFingerChapterNavigation = null,Object? doubleTapAction = null,Object? longPressAction = null,Object? topLeftCornerTapAction = null,Object? topRightCornerTapAction = null,Object? bottomLeftCornerTapAction = null,Object? bottomRightCornerTapAction = null,Object? topLeftCornerLongPressAction = null,Object? topRightCornerLongPressAction = null,Object? bottomLeftCornerLongPressAction = null,Object? bottomRightCornerLongPressAction = null,Object? restoreLastPosition = null,Object? horizontalGesture = null,Object? horizontalGestureScroll = null,Object? tapTurnsPages = null,Object? tapZoneWidth = null,Object? fullScreenMode = null,Object? customCss = null,Object? perceptionExpander = null,Object? hideBarsOnFastScroll = null,Object? showTopInfoBar = null,Object? showTopToolbar = null,Object? showBottomBar = null,Object? orientationLock = null,Object? bionicReading = null,Object? horizontalLimiter = null,Object? horizontalLimiterHeight = null,Object? horizontalLimiterOffset = null,Object? horizontalLimiterDimming = null,Object? horizontalLimiterLines = null,Object? scrollbarIndicator = null,Object? showImages = null,Object? imageCornerRadius = null,Object? imageAlignment = null,Object? imageWidth = null,Object? imageColorEffect = null,Object? activeColorPresetId = null,Object? oldStyleFigures = null,Object? smallCaps = null,Object? rsvpWpm = null,Object? ignoreBookAlignment = null,Object? ignoreBookIndent = null,Object? eink = null,Object? scrollSnap = null,Object? backgroundStyle = null,Object? uiTheme = freezed,}) {
  return _then(_ReaderSettings(
theme: null == theme ? _self.theme : theme // ignore: cast_nullable_to_non_nullable
as ReaderTheme,mode: null == mode ? _self.mode : mode // ignore: cast_nullable_to_non_nullable
as ReaderMode,twoPageEnabled: null == twoPageEnabled ? _self.twoPageEnabled : twoPageEnabled // ignore: cast_nullable_to_non_nullable
as bool,fontSize: null == fontSize ? _self.fontSize : fontSize // ignore: cast_nullable_to_non_nullable
as double,noteFontSize: freezed == noteFontSize ? _self.noteFontSize : noteFontSize // ignore: cast_nullable_to_non_nullable
as double?,lineHeight: null == lineHeight ? _self.lineHeight : lineHeight // ignore: cast_nullable_to_non_nullable
as double,margin: null == margin ? _self.margin : margin // ignore: cast_nullable_to_non_nullable
as double,marginTop: null == marginTop ? _self.marginTop : marginTop // ignore: cast_nullable_to_non_nullable
as double,marginBottom: null == marginBottom ? _self.marginBottom : marginBottom // ignore: cast_nullable_to_non_nullable
as double,marginLeft: null == marginLeft ? _self.marginLeft : marginLeft // ignore: cast_nullable_to_non_nullable
as double,marginRight: null == marginRight ? _self.marginRight : marginRight // ignore: cast_nullable_to_non_nullable
as double,separateMargins: null == separateMargins ? _self.separateMargins : separateMargins // ignore: cast_nullable_to_non_nullable
as bool,marginAsPercent: null == marginAsPercent ? _self.marginAsPercent : marginAsPercent // ignore: cast_nullable_to_non_nullable
as bool,font: null == font ? _self.font : font // ignore: cast_nullable_to_non_nullable
as ReaderFont,paragraphSpacing: null == paragraphSpacing ? _self.paragraphSpacing : paragraphSpacing // ignore: cast_nullable_to_non_nullable
as double,letterSpacing: null == letterSpacing ? _self.letterSpacing : letterSpacing // ignore: cast_nullable_to_non_nullable
as double,wordSpacing: null == wordSpacing ? _self.wordSpacing : wordSpacing // ignore: cast_nullable_to_non_nullable
as double,fontWeightDelta: null == fontWeightDelta ? _self.fontWeightDelta : fontWeightDelta // ignore: cast_nullable_to_non_nullable
as double,textAlign: null == textAlign ? _self.textAlign : textAlign // ignore: cast_nullable_to_non_nullable
as ReaderTextAlign,autoThemeMode: null == autoThemeMode ? _self.autoThemeMode : autoThemeMode // ignore: cast_nullable_to_non_nullable
as AutoThemeMode,nightTheme: null == nightTheme ? _self.nightTheme : nightTheme // ignore: cast_nullable_to_non_nullable
as ReaderTheme,customDayHour: null == customDayHour ? _self.customDayHour : customDayHour // ignore: cast_nullable_to_non_nullable
as int,customNightHour: null == customNightHour ? _self.customNightHour : customNightHour // ignore: cast_nullable_to_non_nullable
as int,brightness: null == brightness ? _self.brightness : brightness // ignore: cast_nullable_to_non_nullable
as double,warmth: null == warmth ? _self.warmth : warmth // ignore: cast_nullable_to_non_nullable
as double,keepScreenAwake: null == keepScreenAwake ? _self.keepScreenAwake : keepScreenAwake // ignore: cast_nullable_to_non_nullable
as bool,autoHideDelay: null == autoHideDelay ? _self.autoHideDelay : autoHideDelay // ignore: cast_nullable_to_non_nullable
as int,progressBarPosition: null == progressBarPosition ? _self.progressBarPosition : progressBarPosition // ignore: cast_nullable_to_non_nullable
as ProgressBarPosition,bottomBarContent: null == bottomBarContent ? _self.bottomBarContent : bottomBarContent // ignore: cast_nullable_to_non_nullable
as BottomBarContent,paragraphFirstLineIndent: null == paragraphFirstLineIndent ? _self.paragraphFirstLineIndent : paragraphFirstLineIndent // ignore: cast_nullable_to_non_nullable
as double,paragraphIndentMode: null == paragraphIndentMode ? _self.paragraphIndentMode : paragraphIndentMode // ignore: cast_nullable_to_non_nullable
as ParagraphIndentMode,hyphenation: null == hyphenation ? _self.hyphenation : hyphenation // ignore: cast_nullable_to_non_nullable
as bool,pageTurnAnimation: null == pageTurnAnimation ? _self.pageTurnAnimation : pageTurnAnimation // ignore: cast_nullable_to_non_nullable
as PageTurnAnimation,scrollInertia: null == scrollInertia ? _self.scrollInertia : scrollInertia // ignore: cast_nullable_to_non_nullable
as ScrollInertia,textDirection: null == textDirection ? _self.textDirection : textDirection // ignore: cast_nullable_to_non_nullable
as ReaderTextDirection,readerWidth: null == readerWidth ? _self.readerWidth : readerWidth // ignore: cast_nullable_to_non_nullable
as double,verticalSwipeBrightness: null == verticalSwipeBrightness ? _self.verticalSwipeBrightness : verticalSwipeBrightness // ignore: cast_nullable_to_non_nullable
as bool,pageTurnHaptic: null == pageTurnHaptic ? _self.pageTurnHaptic : pageTurnHaptic // ignore: cast_nullable_to_non_nullable
as bool,volumeButtonsEnabled: null == volumeButtonsEnabled ? _self.volumeButtonsEnabled : volumeButtonsEnabled // ignore: cast_nullable_to_non_nullable
as bool,twoFingerChapterNavigation: null == twoFingerChapterNavigation ? _self.twoFingerChapterNavigation : twoFingerChapterNavigation // ignore: cast_nullable_to_non_nullable
as bool,doubleTapAction: null == doubleTapAction ? _self.doubleTapAction : doubleTapAction // ignore: cast_nullable_to_non_nullable
as DoubleTapAction,longPressAction: null == longPressAction ? _self.longPressAction : longPressAction // ignore: cast_nullable_to_non_nullable
as LongPressAction,topLeftCornerTapAction: null == topLeftCornerTapAction ? _self.topLeftCornerTapAction : topLeftCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,topRightCornerTapAction: null == topRightCornerTapAction ? _self.topRightCornerTapAction : topRightCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,bottomLeftCornerTapAction: null == bottomLeftCornerTapAction ? _self.bottomLeftCornerTapAction : bottomLeftCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,bottomRightCornerTapAction: null == bottomRightCornerTapAction ? _self.bottomRightCornerTapAction : bottomRightCornerTapAction // ignore: cast_nullable_to_non_nullable
as CornerTapAction,topLeftCornerLongPressAction: null == topLeftCornerLongPressAction ? _self.topLeftCornerLongPressAction : topLeftCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,topRightCornerLongPressAction: null == topRightCornerLongPressAction ? _self.topRightCornerLongPressAction : topRightCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,bottomLeftCornerLongPressAction: null == bottomLeftCornerLongPressAction ? _self.bottomLeftCornerLongPressAction : bottomLeftCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,bottomRightCornerLongPressAction: null == bottomRightCornerLongPressAction ? _self.bottomRightCornerLongPressAction : bottomRightCornerLongPressAction // ignore: cast_nullable_to_non_nullable
as CornerLongPressAction,restoreLastPosition: null == restoreLastPosition ? _self.restoreLastPosition : restoreLastPosition // ignore: cast_nullable_to_non_nullable
as bool,horizontalGesture: null == horizontalGesture ? _self.horizontalGesture : horizontalGesture // ignore: cast_nullable_to_non_nullable
as HorizontalGesture,horizontalGestureScroll: null == horizontalGestureScroll ? _self.horizontalGestureScroll : horizontalGestureScroll // ignore: cast_nullable_to_non_nullable
as HorizontalGestureScroll,tapTurnsPages: null == tapTurnsPages ? _self.tapTurnsPages : tapTurnsPages // ignore: cast_nullable_to_non_nullable
as bool,tapZoneWidth: null == tapZoneWidth ? _self.tapZoneWidth : tapZoneWidth // ignore: cast_nullable_to_non_nullable
as double,fullScreenMode: null == fullScreenMode ? _self.fullScreenMode : fullScreenMode // ignore: cast_nullable_to_non_nullable
as FullScreenMode,customCss: null == customCss ? _self.customCss : customCss // ignore: cast_nullable_to_non_nullable
as String,perceptionExpander: null == perceptionExpander ? _self.perceptionExpander : perceptionExpander // ignore: cast_nullable_to_non_nullable
as bool,hideBarsOnFastScroll: null == hideBarsOnFastScroll ? _self.hideBarsOnFastScroll : hideBarsOnFastScroll // ignore: cast_nullable_to_non_nullable
as bool,showTopInfoBar: null == showTopInfoBar ? _self.showTopInfoBar : showTopInfoBar // ignore: cast_nullable_to_non_nullable
as bool,showTopToolbar: null == showTopToolbar ? _self.showTopToolbar : showTopToolbar // ignore: cast_nullable_to_non_nullable
as bool,showBottomBar: null == showBottomBar ? _self.showBottomBar : showBottomBar // ignore: cast_nullable_to_non_nullable
as bool,orientationLock: null == orientationLock ? _self.orientationLock : orientationLock // ignore: cast_nullable_to_non_nullable
as OrientationLock,bionicReading: null == bionicReading ? _self.bionicReading : bionicReading // ignore: cast_nullable_to_non_nullable
as bool,horizontalLimiter: null == horizontalLimiter ? _self.horizontalLimiter : horizontalLimiter // ignore: cast_nullable_to_non_nullable
as bool,horizontalLimiterHeight: null == horizontalLimiterHeight ? _self.horizontalLimiterHeight : horizontalLimiterHeight // ignore: cast_nullable_to_non_nullable
as double,horizontalLimiterOffset: null == horizontalLimiterOffset ? _self.horizontalLimiterOffset : horizontalLimiterOffset // ignore: cast_nullable_to_non_nullable
as double,horizontalLimiterDimming: null == horizontalLimiterDimming ? _self.horizontalLimiterDimming : horizontalLimiterDimming // ignore: cast_nullable_to_non_nullable
as double,horizontalLimiterLines: null == horizontalLimiterLines ? _self.horizontalLimiterLines : horizontalLimiterLines // ignore: cast_nullable_to_non_nullable
as bool,scrollbarIndicator: null == scrollbarIndicator ? _self.scrollbarIndicator : scrollbarIndicator // ignore: cast_nullable_to_non_nullable
as bool,showImages: null == showImages ? _self.showImages : showImages // ignore: cast_nullable_to_non_nullable
as bool,imageCornerRadius: null == imageCornerRadius ? _self.imageCornerRadius : imageCornerRadius // ignore: cast_nullable_to_non_nullable
as double,imageAlignment: null == imageAlignment ? _self.imageAlignment : imageAlignment // ignore: cast_nullable_to_non_nullable
as ImageAlignment,imageWidth: null == imageWidth ? _self.imageWidth : imageWidth // ignore: cast_nullable_to_non_nullable
as double,imageColorEffect: null == imageColorEffect ? _self.imageColorEffect : imageColorEffect // ignore: cast_nullable_to_non_nullable
as ImageColorEffect,activeColorPresetId: null == activeColorPresetId ? _self.activeColorPresetId : activeColorPresetId // ignore: cast_nullable_to_non_nullable
as String,oldStyleFigures: null == oldStyleFigures ? _self.oldStyleFigures : oldStyleFigures // ignore: cast_nullable_to_non_nullable
as bool,smallCaps: null == smallCaps ? _self.smallCaps : smallCaps // ignore: cast_nullable_to_non_nullable
as bool,rsvpWpm: null == rsvpWpm ? _self.rsvpWpm : rsvpWpm // ignore: cast_nullable_to_non_nullable
as int,ignoreBookAlignment: null == ignoreBookAlignment ? _self.ignoreBookAlignment : ignoreBookAlignment // ignore: cast_nullable_to_non_nullable
as bool,ignoreBookIndent: null == ignoreBookIndent ? _self.ignoreBookIndent : ignoreBookIndent // ignore: cast_nullable_to_non_nullable
as bool,eink: null == eink ? _self.eink : eink // ignore: cast_nullable_to_non_nullable
as bool,scrollSnap: null == scrollSnap ? _self.scrollSnap : scrollSnap // ignore: cast_nullable_to_non_nullable
as bool,backgroundStyle: null == backgroundStyle ? _self.backgroundStyle : backgroundStyle // ignore: cast_nullable_to_non_nullable
as BackgroundStyle,uiTheme: freezed == uiTheme ? _self.uiTheme : uiTheme // ignore: cast_nullable_to_non_nullable
as ReaderTheme?,
  ));
}


}

/// @nodoc
mixin _$ReaderPosition {

 String get bookId; int get chapterIndex; int get paragraphIndex; double get localOffset; double get progressPercent; String get chapterId; int get textOffset; String get contentHash; DateTime get updatedAt;
/// Create a copy of ReaderPosition
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReaderPositionCopyWith<ReaderPosition> get copyWith => _$ReaderPositionCopyWithImpl<ReaderPosition>(this as ReaderPosition, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ReaderPosition;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReaderPosition&&(identical(other.bookId, _this.bookId) || other.bookId == _this.bookId)&&(identical(other.chapterIndex, _this.chapterIndex) || other.chapterIndex == _this.chapterIndex)&&(identical(other.paragraphIndex, _this.paragraphIndex) || other.paragraphIndex == _this.paragraphIndex)&&(identical(other.localOffset, _this.localOffset) || other.localOffset == _this.localOffset)&&(identical(other.progressPercent, _this.progressPercent) || other.progressPercent == _this.progressPercent)&&(identical(other.chapterId, _this.chapterId) || other.chapterId == _this.chapterId)&&(identical(other.textOffset, _this.textOffset) || other.textOffset == _this.textOffset)&&(identical(other.contentHash, _this.contentHash) || other.contentHash == _this.contentHash)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}


@override
int get hashCode {
  final _this = this as ReaderPosition;
  return Object.hash(runtimeType,_this.bookId,_this.chapterIndex,_this.paragraphIndex,_this.localOffset,_this.progressPercent,_this.chapterId,_this.textOffset,_this.contentHash,_this.updatedAt);
}

@override
String toString() {
  final _this = this as ReaderPosition;
  return 'ReaderPosition(bookId: ${_this.bookId}, chapterIndex: ${_this.chapterIndex}, paragraphIndex: ${_this.paragraphIndex}, localOffset: ${_this.localOffset}, progressPercent: ${_this.progressPercent}, chapterId: ${_this.chapterId}, textOffset: ${_this.textOffset}, contentHash: ${_this.contentHash}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $ReaderPositionCopyWith<$Res>  {
  factory $ReaderPositionCopyWith(ReaderPosition value, $Res Function(ReaderPosition) _then) = _$ReaderPositionCopyWithImpl;
@useResult
$Res call({
 String bookId, int chapterIndex, int paragraphIndex, double localOffset, double progressPercent, String chapterId, int textOffset, String contentHash, DateTime updatedAt
});




}
/// @nodoc
class _$ReaderPositionCopyWithImpl<$Res>
    implements $ReaderPositionCopyWith<$Res> {
  _$ReaderPositionCopyWithImpl(this._self, this._then);

  final ReaderPosition _self;
  final $Res Function(ReaderPosition) _then;

/// Create a copy of ReaderPosition
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? bookId = null,Object? chapterIndex = null,Object? paragraphIndex = null,Object? localOffset = null,Object? progressPercent = null,Object? chapterId = null,Object? textOffset = null,Object? contentHash = null,Object? updatedAt = null,}) {
  return _then(ReaderPosition(
bookId: null == bookId ? _self.bookId : bookId // ignore: cast_nullable_to_non_nullable
as String,chapterIndex: null == chapterIndex ? _self.chapterIndex : chapterIndex // ignore: cast_nullable_to_non_nullable
as int,paragraphIndex: null == paragraphIndex ? _self.paragraphIndex : paragraphIndex // ignore: cast_nullable_to_non_nullable
as int,localOffset: null == localOffset ? _self.localOffset : localOffset // ignore: cast_nullable_to_non_nullable
as double,progressPercent: null == progressPercent ? _self.progressPercent : progressPercent // ignore: cast_nullable_to_non_nullable
as double,chapterId: null == chapterId ? _self.chapterId : chapterId // ignore: cast_nullable_to_non_nullable
as String,textOffset: null == textOffset ? _self.textOffset : textOffset // ignore: cast_nullable_to_non_nullable
as int,contentHash: null == contentHash ? _self.contentHash : contentHash // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [ReaderPosition].
extension ReaderPositionPatterns on ReaderPosition {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReaderPosition value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReaderPosition() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReaderPosition value)  $default,){
final _that = this;
switch (_that) {
case _ReaderPosition():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReaderPosition value)?  $default,){
final _that = this;
switch (_that) {
case _ReaderPosition() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String bookId,  int chapterIndex,  int paragraphIndex,  double localOffset,  double progressPercent,  String chapterId,  int textOffset,  String contentHash,  DateTime updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReaderPosition() when $default != null:
return $default(_that.bookId,_that.chapterIndex,_that.paragraphIndex,_that.localOffset,_that.progressPercent,_that.chapterId,_that.textOffset,_that.contentHash,_that.updatedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String bookId,  int chapterIndex,  int paragraphIndex,  double localOffset,  double progressPercent,  String chapterId,  int textOffset,  String contentHash,  DateTime updatedAt)  $default,) {final _that = this;
switch (_that) {
case _ReaderPosition():
return $default(_that.bookId,_that.chapterIndex,_that.paragraphIndex,_that.localOffset,_that.progressPercent,_that.chapterId,_that.textOffset,_that.contentHash,_that.updatedAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String bookId,  int chapterIndex,  int paragraphIndex,  double localOffset,  double progressPercent,  String chapterId,  int textOffset,  String contentHash,  DateTime updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _ReaderPosition() when $default != null:
return $default(_that.bookId,_that.chapterIndex,_that.paragraphIndex,_that.localOffset,_that.progressPercent,_that.chapterId,_that.textOffset,_that.contentHash,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc


class _ReaderPosition extends ReaderPosition {
  const _ReaderPosition({required this.bookId, required this.chapterIndex, required this.paragraphIndex, this.localOffset = 0.0, this.progressPercent = 0.0, this.chapterId = '', this.textOffset = 0, this.contentHash = '', required this.updatedAt}): super._();
  

@override final  String bookId;
@override final  int chapterIndex;
@override final  int paragraphIndex;
@override@JsonKey() final  double localOffset;
@override@JsonKey() final  double progressPercent;
@override@JsonKey() final  String chapterId;
@override@JsonKey() final  int textOffset;
@override@JsonKey() final  String contentHash;
@override final  DateTime updatedAt;

/// Create a copy of ReaderPosition
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReaderPositionCopyWith<_ReaderPosition> get copyWith => __$ReaderPositionCopyWithImpl<_ReaderPosition>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReaderPosition&&(identical(other.bookId, bookId) || other.bookId == bookId)&&(identical(other.chapterIndex, chapterIndex) || other.chapterIndex == chapterIndex)&&(identical(other.paragraphIndex, paragraphIndex) || other.paragraphIndex == paragraphIndex)&&(identical(other.localOffset, localOffset) || other.localOffset == localOffset)&&(identical(other.progressPercent, progressPercent) || other.progressPercent == progressPercent)&&(identical(other.chapterId, chapterId) || other.chapterId == chapterId)&&(identical(other.textOffset, textOffset) || other.textOffset == textOffset)&&(identical(other.contentHash, contentHash) || other.contentHash == contentHash)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}


@override
int get hashCode {
    return Object.hash(runtimeType,bookId,chapterIndex,paragraphIndex,localOffset,progressPercent,chapterId,textOffset,contentHash,updatedAt);
}

@override
String toString() {
    return 'ReaderPosition(bookId: $bookId, chapterIndex: $chapterIndex, paragraphIndex: $paragraphIndex, localOffset: $localOffset, progressPercent: $progressPercent, chapterId: $chapterId, textOffset: $textOffset, contentHash: $contentHash, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$ReaderPositionCopyWith<$Res> implements $ReaderPositionCopyWith<$Res> {
  factory _$ReaderPositionCopyWith(_ReaderPosition value, $Res Function(_ReaderPosition) _then) = __$ReaderPositionCopyWithImpl;
@override @useResult
$Res call({
 String bookId, int chapterIndex, int paragraphIndex, double localOffset, double progressPercent, String chapterId, int textOffset, String contentHash, DateTime updatedAt
});




}
/// @nodoc
class __$ReaderPositionCopyWithImpl<$Res>
    implements _$ReaderPositionCopyWith<$Res> {
  __$ReaderPositionCopyWithImpl(this._self, this._then);

  final _ReaderPosition _self;
  final $Res Function(_ReaderPosition) _then;

/// Create a copy of ReaderPosition
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? bookId = null,Object? chapterIndex = null,Object? paragraphIndex = null,Object? localOffset = null,Object? progressPercent = null,Object? chapterId = null,Object? textOffset = null,Object? contentHash = null,Object? updatedAt = null,}) {
  return _then(_ReaderPosition(
bookId: null == bookId ? _self.bookId : bookId // ignore: cast_nullable_to_non_nullable
as String,chapterIndex: null == chapterIndex ? _self.chapterIndex : chapterIndex // ignore: cast_nullable_to_non_nullable
as int,paragraphIndex: null == paragraphIndex ? _self.paragraphIndex : paragraphIndex // ignore: cast_nullable_to_non_nullable
as int,localOffset: null == localOffset ? _self.localOffset : localOffset // ignore: cast_nullable_to_non_nullable
as double,progressPercent: null == progressPercent ? _self.progressPercent : progressPercent // ignore: cast_nullable_to_non_nullable
as double,chapterId: null == chapterId ? _self.chapterId : chapterId // ignore: cast_nullable_to_non_nullable
as String,textOffset: null == textOffset ? _self.textOffset : textOffset // ignore: cast_nullable_to_non_nullable
as int,contentHash: null == contentHash ? _self.contentHash : contentHash // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}

// dart format on
