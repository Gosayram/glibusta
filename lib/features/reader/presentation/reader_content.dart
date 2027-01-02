import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/router.dart';
import '../../../core/database/app_database.dart';
import '../../../core/platform/adaptive_context.dart';
import '../../../core/platform/file_picker_service.dart';
import '../../../shared/widgets/whole_words_text.dart';
import '../data/link_explanation.dart';
import '../data/parsers/normalized_book.dart';
import '../data/parsers/quiz_parser.dart';
import '../data/reader_colors.dart';
import '../domain/reader.dart';
import 'block_selection.dart';
import 'highlighted_text.dart';
import 'image_size.dart';
import 'quiz_widget.dart';
import 'reader_spread_layout.dart';

List<InlineSpan> _bionicReadingSpans(String text, TextStyle style) {
  final spans = <InlineSpan>[];
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == ' ' || ch == '\n' || ch == '\t') {
      if (buffer.isNotEmpty) {
        _appendBionicWord(spans, buffer.toString(), style);
        buffer.clear();
      }
      spans.add(TextSpan(text: ch, style: style));
    } else {
      buffer.write(ch);
    }
  }
  if (buffer.isNotEmpty) {
    _appendBionicWord(spans, buffer.toString(), style);
  }
  return spans;
}

void _appendBionicWord(List<InlineSpan> spans, String word, TextStyle style) {
  // Skip leading digits (e.g. "1.2" — digits are not part of the reading word)
  var start = 0;
  while (start < word.length &&
      word[start].codeUnitAt(0) >= 0x30 &&
      word[start].codeUnitAt(0) <= 0x39) {
    start++;
  }
  if (start > 0) {
    spans.add(TextSpan(text: word.substring(0, start), style: style));
  }
  final wordPart = word.substring(start);
  if (wordPart.isEmpty) return;
  final boldLen = (wordPart.length * 0.4).ceil().clamp(1, wordPart.length);
  spans.add(
    TextSpan(
      text: wordPart.substring(0, boldLen),
      style: style.copyWith(fontWeight: FontWeight.w700),
    ),
  );
  if (boldLen < wordPart.length) {
    spans.add(TextSpan(text: wordPart.substring(boldLen), style: style));
  }
}

/// Limiter vertical helpers
double _limiterTopOffset(ReaderSettings s) {
  final dimFraction = (1.0 - s.horizontalLimiterHeight).clamp(0.0, 1.0);
  final topFraction = (1.0 - s.horizontalLimiterOffset).clamp(0.0, 1.0);
  return dimFraction * topFraction;
}

double _limiterBottomOffset(ReaderSettings s) {
  final dimFraction = (1.0 - s.horizontalLimiterHeight).clamp(0.0, 1.0);
  final bottomFraction = s.horizontalLimiterOffset.clamp(0.0, 1.0);
  return dimFraction * bottomFraction;
}

ColorFilter? _imageColorFilter(ReaderSettings? s) {
  if (s == null) return null;
  return switch (s.imageColorEffect) {
    ImageColorEffect.off => null,
    ImageColorEffect.grayscale => const ColorFilter.matrix([
      0.2126,
      0.7152,
      0.0722,
      0,
      0,
      0.2126,
      0.7152,
      0.0722,
      0,
      0,
      0.2126,
      0.7152,
      0.0722,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]),
    ImageColorEffect.fontColor => ColorFilter.mode(
      ReaderColors.forTheme(s.theme).text,
      BlendMode.color,
    ),
    ImageColorEffect.backgroundColor => ColorFilter.mode(
      ReaderColors.forTheme(s.theme).scaffold,
      BlendMode.color,
    ),
  };
}

// --- Shared reader block rendering (used by both continuous and paginated modes) ---

TextAlign _resolveTextAlign(ReaderTextAlign a, {TextAlign? blockAlign}) {
  return switch (a) {
    ReaderTextAlign.left => TextAlign.left,
    ReaderTextAlign.justify => TextAlign.justify,
    ReaderTextAlign.center => TextAlign.center,
    ReaderTextAlign.right => TextAlign.right,
    ReaderTextAlign.asInBook => blockAlign ?? TextAlign.justify,
  };
}

double _headingScale(int level) => switch (level) {
  1 => 1.8,
  2 => 1.5,
  3 => 1.25,
  _ => 1.1,
};

double _headingSpacing(double ps, int level) => switch (level) {
  1 => ps * 3,
  2 => ps * 2,
  _ => ps * 1.5,
};

/// Converts a stored margin value to px. When [marginAsPercent] is true,
/// the value is interpreted as a percentage of [screenWidth].
double _resolveMargin(double value, bool marginAsPercent, double screenWidth) {
  if (marginAsPercent && screenWidth > 0) return screenWidth * (value / 100);
  return value;
}

EdgeInsets _effectiveMargin(ReaderSettings s, ReaderMode mode, {double screenWidth = 0}) {
  final pct = s.marginAsPercent;
  if (s.separateMargins) {
    return EdgeInsets.only(
      top: _resolveMargin(s.marginTop, pct, screenWidth),
      bottom: _resolveMargin(s.marginBottom, pct, screenWidth),
      left: _resolveMargin(s.marginLeft, pct, screenWidth),
      right: _resolveMargin(s.marginRight, pct, screenWidth),
    );
  }
  // Lines need air at the sides; above and below there is the edge of the screen.
  final margin = _resolveMargin(s.margin, pct, screenWidth);
  return EdgeInsets.symmetric(horizontal: margin, vertical: margin * 0.4);
}

class ReaderCtx {
  final ReaderSettings settings;
  final ReaderColors? customColors;
  final String? highlightQuery;
  final Brightness brightness;
  final ValueChanged<String>? onLinkTap;
  final Locale? hyphenationLocale;
  final String? embeddedFontFamily;

  const ReaderCtx({
    required this.settings,
    this.customColors,
    this.highlightQuery,
    required this.brightness,
    this.onLinkTap,
    this.hyphenationLocale,
    this.embeddedFontFamily,
  });

  ReaderColors get colors =>
      customColors ?? ReaderColors.forThemeWithContext(settings.theme, brightness);
  TextStyle get style => _readerTextStyle(
    settings,
    colors,
    embeddedFontFamily: embeddedFontFamily,
  );
}

// HG-1.2: hanging punctuation — returns negative offset for paragraphs starting with quotes/brackets
double _hangingPunctuationOffset(String text, double fontSize) {
  if (text.isEmpty) return 0;
  final first = text.trimLeft();
  if (first.isEmpty) return 0;
  final ch = first[0];
  // ponytail: approximate width of hanging characters as 0.4× font size
  if (ch == '\u00AB' ||
      ch == '\u00BB' ||
      ch == '\u201C' ||
      ch == '\u201D' ||
      ch == '\u201E' ||
      ch == '\u201F' ||
      ch == '\u2018' ||
      ch == '\u2019' ||
      ch == '\u0022' ||
      ch == "\u0027" ||
      ch == '\u0060' ||
      ch == '(' ||
      ch == '[' ||
      ch == '{' ||
      ch == '\u2039' ||
      ch == '\u203A') {
    return fontSize * 0.4;
  }
  return 0;
}

// LW-10.2: current chapter for per-chapter CSS override
int? _currentChapterForCss;

String? _embeddedFontFamily(NormalizedBookMetadata metadata) {
  final fonts = metadata.metadata?['fonts'];
  if (fonts is Map && fonts.isNotEmpty) return fonts.keys.first.toString();
  return null;
}

TextStyle _readerTextStyle(
  ReaderSettings s,
  ReaderColors colors, {
  String? embeddedFontFamily,
}) {
  final fw = (s.fontWeightDelta > 0.33)
      ? FontWeight.w600
      : (s.fontWeightDelta > 0)
      ? FontWeight.w500
      : (s.fontWeightDelta < -0.33)
      ? FontWeight.w300
      : FontWeight.w400;
  final css = _parseCustomCss(s.customCss, chapterIndex: _currentChapterForCss);
  final userFont = s.font.fontFamily;
  final isDefaultFont = s.font == ReaderFont.literata && userFont == 'Literata';
  final fontFamily = (embeddedFontFamily != null && isDefaultFont) ? embeddedFontFamily : userFont;
  return TextStyle(
    fontFamily: fontFamily,
    fontSize: css['font-size'] ?? s.fontSize,
    height: css['line-height'] ?? s.lineHeight,
    // As in the theme: pages are measured outside of it, and letters of two sizes
    // would give a line of another height.
    leadingDistribution: TextLeadingDistribution.even,
    color: colors.text,
    letterSpacing: css['letter-spacing'] ?? s.letterSpacing,
    fontWeight: fw,
    wordSpacing: css['word-spacing'] ?? s.wordSpacing,
    fontFeatures: [
      const FontFeature.enable('liga'),
      const FontFeature.enable('kern'),
      if (s.oldStyleFigures) const FontFeature.enable('onum'),
      if (s.smallCaps) const FontFeature.enable('smcp'),
    ],
  );
}

final Map<String, Map<String, double>> _cssCache = {};
const int _cssCacheMaxSize = 50;

@visibleForTesting
void clearCssCache() => _cssCache.clear();

@visibleForTesting
Map<String, double> parseCustomCssForTest(String css, {int? chapterIndex}) =>
    _parseCustomCss(css, chapterIndex: chapterIndex);

final Map<int, List<String>> _chapterImagesCache = {};

void evictChapterImages(Iterable<int> chapterIndices) {
  for (final index in chapterIndices) {
    _chapterImagesCache.remove(index);
  }
}

void disposeChapterImagesCache() {
  _chapterImagesCache.clear();
  clearCssCache();
}

@visibleForTesting
void clearChapterImagesCache() => _chapterImagesCache.clear();

final RegExp _wordSplitRegex = RegExp(r'\s+');

final Map<int, (int, List<_ChapterRenderItem>)> _renderItemsCache = {};

void evictChapterRenderItems(Iterable<int> chapterIndices) {
  for (final index in chapterIndices) {
    _renderItemsCache.remove(index);
  }
}

void disposeRenderItemsCache() => _renderItemsCache.clear();

@visibleForTesting
void clearRenderItemsCache() => _renderItemsCache.clear();

@visibleForTesting
// ignore: library_private_types_in_public_api — @visibleForTesting only
List<_ChapterRenderItem>? renderItemsForTest(int chapterIndex) =>
    _renderItemsCache[chapterIndex]?.$2;

@visibleForTesting
int? renderItemsHashForTest(int chapterIndex) => _renderItemsCache[chapterIndex]?.$1;

@visibleForTesting
int? renderItemsCountForTest(int chapterIndex) => _renderItemsCache[chapterIndex]?.$2.length;

@visibleForTesting
void putRenderItemsForTest(
  int chapterIndex,
  ReaderChapter chapter,
  List<BlockTransformer>? blockTransformers,
) {
  final cacheHash = Object.hash(chapter, blockTransformers?.length ?? 0);
  final cached = _renderItemsCache[chapterIndex];
  if (cached != null && cached.$1 == cacheHash) return;
  final items = _computeChapterRenderItems(chapter, blockTransformers);
  _renderItemsCache[chapterIndex] = (cacheHash, items);
}

const int _base64CacheMaxSize = 20;

/// The cache outlives the book, so big pictures must not pile up in it.
const int _base64CacheMaxBytes = 24 << 20;
final LinkedHashMap<String, Uint8List> _base64Cache = LinkedHashMap<String, Uint8List>();

@visibleForTesting
void clearBase64Cache() => _base64Cache.clear();

@visibleForTesting
int get base64CacheSize => _base64Cache.length;

bool _isDataUri(String url) => url.startsWith(RegExp('data:', caseSensitive: false));

/// Decodes a data link or only its base64 part. The whole link is the key: the
/// same string is found at once, a part cut out of it is hashed every time.
Uint8List cachedBase64Decode(String url) {
  final cached = _base64Cache.remove(url);
  if (cached != null) {
    _base64Cache[url] = cached;
    return cached;
  }
  final bytes = base64Decode(url.substring(url.indexOf(',') + 1));
  _base64Cache[url] = bytes;
  while (_base64Cache.length > _base64CacheMaxSize ||
      _base64Cache.length > 1 &&
          _base64Cache.values.fold(0, (sum, b) => sum + b.length) > _base64CacheMaxBytes) {
    _base64Cache.remove(_base64Cache.keys.first);
  }
  return bytes;
}

@visibleForTesting
List<String>? chapterImagesForTest(int chapterIndex) => _chapterImagesCache[chapterIndex];

@visibleForTesting
List<String> putIfAbsentChapterImages(int chapterIndex, List<String> Function() ifAbsent) =>
    _chapterImagesCache.putIfAbsent(chapterIndex, ifAbsent);

/// LW-10.1/10.2: parse basic CSS properties from user's customCss text.
/// Supports `/* chapter:N */` markers for per-chapter overrides.
Map<String, double> _parseCustomCss(String css, {int? chapterIndex}) {
  if (css.isEmpty) return {};

  final cacheKey = chapterIndex != null ? '$css||$chapterIndex' : css;
  final cached = _cssCache[cacheKey];
  if (cached != null) return cached;

  // LW-10.2: split CSS into global + chapter-specific blocks
  final result = <String, double>{};
  final chapterPattern = RegExp(r'/\*\s*chapter:(\d+)\s*\*/');
  final sections = css.split(chapterPattern);

  // First section (before any chapter marker) = global rules
  _extractCssProperties(sections[0], result);

  // Chapter-specific sections: pattern gives [_, chapterNum, cssText, chapterNum, cssText, ...]
  if (chapterIndex != null) {
    for (var i = 1; i < sections.length - 1; i += 2) {
      final chNum = int.tryParse(sections[i]);
      final chCss = sections[i + 1];
      if (chNum == chapterIndex && chCss.isNotEmpty) {
        _extractCssProperties(chCss, result);
      }
    }
  }

  _cssCache[cacheKey] = result;
  if (_cssCache.length > _cssCacheMaxSize) {
    _cssCache.remove(_cssCache.keys.first);
  }
  return result;
}

void _extractCssProperties(String cssBlock, Map<String, double> result) {
  final pBlock = RegExp(r'p\s*\{([^}]*)\}').firstMatch(cssBlock);
  if (pBlock == null) return;
  final body = pBlock.group(1) ?? '';
  for (final prop in body.split(';')) {
    final colon = prop.indexOf(':');
    if (colon < 0) continue;
    final name = prop.substring(0, colon).trim();
    final value = prop.substring(colon + 1).trim();
    final numMatch = RegExp(r'([\d.]+)').firstMatch(value);
    if (numMatch == null) continue;
    final num = double.tryParse(numMatch.group(1)!);
    if (num == null) continue;
    if (name == 'font-size') result['font-size'] = num;
    if (name == 'line-height') result['line-height'] = num;
    if (name == 'letter-spacing') result['letter-spacing'] = num;
    if (name == 'word-spacing') result['word-spacing'] = num;
  }
}

double _firstLineIndent(ReaderBlock block, ReaderSettings s) {
  if (_hasInitial(block, s)) return 0;
  const apart = {TextAlign.center, TextAlign.right, TextAlign.end};
  if (!s.ignoreBookAlignment && apart.contains(block.textAlign)) return 0;
  final indent = switch (s.paragraphIndentMode) {
    ParagraphIndentMode.asInBook => s.ignoreBookIndent ? 0.0 : block.textIndent ?? 0.0,
    ParagraphIndentMode.emptyLine => 0.0,
    ParagraphIndentMode.firstLine || ParagraphIndentMode.custom => s.paragraphFirstLineIndent,
  };
  // HG-1.2: a quote mark or a bracket hangs out of the indent.
  return math.max(0, indent - _hangingPunctuationOffset(block.text, s.fontSize));
}

/// Bionic reading has its own marks at the start of words.
bool _hasInitial(ReaderBlock block, ReaderSettings s) =>
    block.hasDropCap && block.type == BlockType.paragraph && !s.bionicReading;

const _initialStyle = 'initial';

/// The styled parts of a paragraph, its first letter apart when it is a big one.
/// The letter stays in the text: selection, highlights and screen readers see a whole word.
List<RichSpan>? _spansWithInitial(ReaderBlock block, ReaderSettings s) {
  final own = block.richSpans;
  if (!_hasInitial(block, s)) return own;
  final spans = own == null || own.isEmpty ? [RichSpan(text: block.text)] : own;
  final match = initialPattern.firstMatch(spans.map((span) => span.text).join());
  if (match == null) return own;
  final at = match[1]!.length;
  var offset = 0;
  for (final (i, span) in spans.indexed) {
    final start = at - offset;
    offset += span.text.length;
    if (at >= offset) continue;
    final end = start + match[2]!.length;
    if (end > span.text.length) return own;
    return [
      ...spans.take(i),
      if (start > 0) span.withText(span.text.substring(0, start)),
      RichSpan(
        text: span.text.substring(start, end),
        bold: span.bold,
        italic: span.italic,
        styleName: _initialStyle,
      ),
      if (end < span.text.length) span.withText(span.text.substring(end)),
      ...spans.skip(i + 1),
    ];
  }
  return own;
}

/// The space above a block besides the one it has inside.
double _gapAbove(List<ReaderBlock> blocks, int index, ReaderSettings s) {
  final next = blocks[index];
  final prev = index == 0 ? null : blocks[index - 1];
  if (next.type == BlockType.heading) {
    // The author and the name of a book are one title.
    if (prev?.type == BlockType.heading) return 0;
    return _headingSpacing(s.blockSpacing, next.headingLevel ?? 2);
  }
  if (prev == null) return 0;
  final emptyLine = next.hasEmptyLine && next.type != BlockType.separator ? s.blockSpacing : 0.0;
  const setApart = {BlockType.epigraph, BlockType.poem, BlockType.cite, BlockType.quote};
  final isPrevApart = setApart.contains(prev.type);
  final isNextApart = setApart.contains(next.type);
  // The lines of a poem and the paragraphs of a quote stay together.
  if (prev.type == next.type && isPrevApart) return math.max(s.paragraphGap, emptyLine);
  if (next.type == BlockType.textAuthor && isPrevApart) return 0;
  // These have their own space.
  const spaced = {BlockType.heading, BlockType.subtitle, BlockType.separator};
  if (spaced.contains(next.type)) return 0;
  if (spaced.contains(prev.type)) return prev.type == BlockType.separator ? 0 : emptyLine;
  if (isPrevApart || isNextApart || prev.type == BlockType.textAuthor) return s.blockSpacing;
  if (prev.type == BlockType.paragraph && next.type == BlockType.paragraph) return emptyLine;
  return math.max(s.blockSpacing * 0.5, emptyLine);
}

Widget _buildReaderBlock(
  BuildContext context,
  ReaderCtx ctx,
  ReaderBlock block,
  TextAlign textAlign, {
  List<TextHighlight>? blockHighlights,
  List<String> chapterImages = const [],
}) {
  final s = ctx.settings;
  final style = ctx.style;
  final highlights = blockHighlights ?? const <TextHighlight>[];

  /// The text of the block with what the reader has marked in it.
  Widget text(
    TextStyle style,
    TextAlign align, {
    List<RichSpan>? richSpans,
  }) => highlights.isEmpty
      ? _readerHighlightedText(
          ctx,
          block.text,
          style,
          align,
          richSpans: richSpans,
        )
      : HighlightedText(
          text: block.text,
          style: style,
          textAlign: align,
          highlights: highlights,
          spans: _highlightableSpans(ctx, block, block.richSpans, style),
        );

  switch (block.type) {
    case BlockType.heading:
      final level = block.headingLevel ?? 2;
      final scale = _headingScale(level);
      return Padding(
        padding: EdgeInsets.only(bottom: s.blockSpacing),
        child: Semantics(
          header: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final heading = style.copyWith(
                fontSize: s.fontSize * scale,
                fontWeight: FontWeight.bold,
              );
              return text(
                heading.copyWith(
                  fontSize: fittingFontSize(
                    block.text,
                    heading,
                    constraints.maxWidth,
                    MediaQuery.textScalerOf(context),
                  ),
                ),
                block.textAlign ?? TextAlign.start,
                richSpans: block.richSpans,
              );
            },
          ),
        ),
      );
    case BlockType.subtitle:
      return Padding(
        padding: EdgeInsets.only(top: s.blockSpacing * 2, bottom: s.blockSpacing),
        child: text(
          style.copyWith(fontStyle: FontStyle.italic, fontSize: s.fontSize * 1.1),
          block.textAlign ?? TextAlign.center,
        ),
      );
    case BlockType.epigraph:
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: s.margin * 0.5),
        child: text(
          style.copyWith(fontStyle: FontStyle.italic, fontSize: s.fontSize * 0.95),
          block.textAlign ?? TextAlign.end,
        ),
      );
    // HG-16.3: poems preserve line structure; a line longer than the screen wraps
    case BlockType.poem:
      return Container(
        width: double.infinity,
        padding: EdgeInsetsDirectional.only(start: s.margin, end: s.margin * 0.5),
        child: text(
          style.copyWith(fontStyle: FontStyle.italic),
          block.textAlign ?? TextAlign.start,
          richSpans: block.richSpans,
        ),
      );
    case BlockType.cite:
      return Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.only(start: 24, end: 12),
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(
              color: (style.color ?? Colors.black).withValues(alpha: 0.3),
              width: 3,
            ),
          ),
        ),
        child: text(
          style.copyWith(fontStyle: FontStyle.italic),
          TextAlign.start,
        ),
      );
    case BlockType.textAuthor:
      return Padding(
        padding: EdgeInsetsDirectional.only(top: s.blockSpacing * 0.25, start: s.margin),
        child: _readerPartText(
          ctx,
          block.text,
          style.copyWith(
            fontSize: s.fontSize * 0.9,
            fontStyle: FontStyle.italic,
            color: ctx.colors.muted,
          ),
          TextAlign.end,
          highlights,
          prefix: '— ',
          richSpans: block.richSpans,
        ),
      );
    case BlockType.quote:
      return Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.only(start: 16, end: 12),
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(
              color: (style.color ?? Colors.black).withValues(alpha: 0.3),
              width: 3,
            ),
          ),
        ),
        child: text(
          style.copyWith(fontStyle: FontStyle.italic),
          textAlign,
        ),
      );
    case BlockType.separator:
      if (block.hasEmptyLine) return SizedBox(height: s.blockSpacing);
      return Padding(
        padding: EdgeInsets.symmetric(vertical: s.blockSpacing * 2),
        child: Center(child: Text('* * *', style: style)),
      );
    case BlockType.image:
      if (!s.showImages) return const SizedBox.shrink();
      if (block.imageUrl != null && block.imageUrl!.isNotEmpty) {
        final caption = block.imageCaption;
        final viewportSize = MediaQuery.sizeOf(context);
        final imgWidget = Padding(
          padding: EdgeInsets.symmetric(vertical: s.blockSpacing),
          child: Align(
            alignment: switch (s.imageAlignment) {
              ImageAlignment.start => AlignmentDirectional.centerStart,
              ImageAlignment.center => Alignment.center,
              ImageAlignment.end => AlignmentDirectional.centerEnd,
            },
            child: ClipRect(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: viewportSize.width * s.imageWidth,
                  maxHeight: viewportSize.height * 0.7 * s.imageWidth,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(s.imageCornerRadius),
                  child: _readerImageWidget(
                    block.imageUrl!,
                    style.color,
                    s,
                    allImages: chapterImages,
                    semanticLabel: block.imageAlt ?? block.imageCaption,
                  ),
                ),
              ),
            ),
          ),
        );
        if (caption != null && caption.isNotEmpty) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              imgWidget,
              Padding(
                padding: EdgeInsets.symmetric(horizontal: s.margin * 0.5),
                child: Text(
                  caption,
                  style: style.copyWith(
                    fontSize: s.fontSize * 0.8,
                    fontStyle: FontStyle.italic,
                    color: ctx.colors.muted,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          );
        }
        return imgWidget;
      }
      // RCE-7.4: broken image placeholder
      return Padding(
        padding: EdgeInsets.symmetric(vertical: s.blockSpacing),
        child: Center(
          child: Text(
            '[ ${block.imageAlt ?? 'image'} ]',
            style: style.copyWith(
              fontSize: s.fontSize * 0.85,
              fontStyle: FontStyle.italic,
              color: (style.color ?? Colors.black).withValues(alpha: 0.4),
            ),
          ),
        ),
      );
    case BlockType.footnote:
      final noteFontSize = s.noteFontSize ?? s.fontSize;
      return Padding(
        padding: EdgeInsets.symmetric(vertical: s.blockSpacing / 2),
        child: text(
          style.copyWith(
            fontSize: noteFontSize * 0.85,
            color: ctx.colors.note,
          ),
          textAlign,
        ),
      );
    case BlockType.table:
      return _readerTableBlock(block, s, style, highlights);
    case BlockType.list:
      return _readerListBlock(ctx, block, textAlign, highlights);
    case BlockType.listItem:
      return Padding(
        padding: EdgeInsetsDirectional.only(start: s.margin, bottom: s.blockSpacing * 0.5),
        child: _readerPartText(ctx, block.text, style, textAlign, highlights, prefix: '• '),
      );
    case BlockType.preformatted:
      return Padding(
        padding: EdgeInsets.symmetric(vertical: s.blockSpacing),
        child: text(
          style.copyWith(
            fontFamily: 'monospace',
            fontSize: s.fontSize * 0.9,
          ),
          TextAlign.left,
          richSpans: block.richSpans,
        ),
      );
    case BlockType.paragraph:
      final effectiveIndent = _firstLineIndent(block, s);
      final bottomPadding = s.paragraphGap;
      // MD-1.7: white-space detection — ws:pre uses monospace, ws:nowrap prevents wrapping
      final wsMode = block.whiteSpaceMode;
      var effectiveStyle = wsMode == 'pre' ? style.copyWith(fontFamily: 'monospace') : style;
      if (block.fontSize != null) {
        effectiveStyle = effectiveStyle.copyWith(fontSize: block.fontSize);
      }
      final effectiveAlign = wsMode != null
          ? textAlign
          : (s.ignoreBookAlignment ? textAlign : (block.textAlign ?? textAlign));
      final spans = _spansWithInitial(block, s);
      return Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: highlights.isNotEmpty
            ? HighlightedText(
                text: block.text,
                style: effectiveStyle,
                textAlign: effectiveAlign,
                highlights: highlights,
                spans: _highlightableSpans(ctx, block, spans, effectiveStyle),
                firstLineIndent: effectiveIndent,
              )
            : _readerHighlightedText(
                ctx,
                block.text,
                effectiveStyle,
                effectiveAlign,
                richSpans: spans,
                firstLineIndent: effectiveIndent,
              ),
      );
  }
}

/// False when the text itself starts with a heading that repeats the title.
bool _needsChapterTitle(ReaderChapter chapter) {
  String plain(String text) => text
      .replaceAll(RegExp('[\u00AD\u2060]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
  final title = plain(chapter.title);
  if (title.isEmpty) return false;
  final first = chapter.blocks.firstOrNull;
  return first == null || first.type != BlockType.heading || plain(first.text) != title;
}

/// A name longer than a line or two is set smaller, or it fills the page.
TextStyle _chapterTitleStyle(TextStyle base, String title) => base.copyWith(
  fontSize: (base.fontSize ?? 14.0) * (title.length > 60 ? 1.15 : 1.4),
  height: 1.3,
  fontWeight: FontWeight.bold,
);

/// A chapter title set apart by space, with a short rule below.
Widget _buildChapterTitle(
  ReaderCtx ctx,
  String title,
  TextStyle baseStyle,
  TextAlign align,
  double paragraphSpacing,
) {
  // From the text color, so that it fits every page color.
  final ink = baseStyle.color ?? Colors.black;
  return Container(
    width: double.infinity,
    margin: EdgeInsets.only(bottom: paragraphSpacing * 2),
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
    child: Column(
      children: [
        Semantics(
          header: true,
          child: _readerHighlightedText(
            ctx,
            title,
            _chapterTitleStyle(baseStyle, title),
            TextAlign.center,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(width: 48, height: 2, child: ColoredBox(color: ink.withValues(alpha: 0.3))),
      ],
    ),
  );
}

/// Many books begin with the picture of the cover: it is not shown twice.
bool _hasCoverPage(NormalizedBookMetadata metadata, ReaderChapter? first) {
  if (metadata.coverUrl?.isNotEmpty != true) return false;
  return first?.blocks.firstOrNull?.type != BlockType.image;
}

Widget _buildCoverPage(
  String coverUrl,
  ReaderSettings settings,
  TextStyle baseStyle,
  BuildContext context,
) {
  // Fills a page; in the endless scroll, where no height is given, it takes its own.
  return Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: _readerImageWidget(
        coverUrl,
        baseStyle.color,
        settings,
        semanticLabel: 'Обложка книги',
        context: context,
      ),
    ),
  );
}

Widget _readerHighlightedText(
  ReaderCtx ctx,
  String text,
  TextStyle style,
  TextAlign textAlign, {
  List<RichSpan>? richSpans,
  double firstLineIndent = 0,
}) {
  final locale = ctx.hyphenationLocale ?? _hyphenationLocale(ctx.settings.hyphenation, null);
  final query = ctx.highlightQuery?.trim() ?? '';
  final found = query.isEmpty ? null : _foundPattern(query);
  final isRich = richSpans != null && richSpans.isNotEmpty;
  if (!isRich &&
      !ctx.settings.bionicReading &&
      firstLineIndent == 0 &&
      (found == null || !found.hasMatch(text))) {
    return Text(
      text,
      semanticsLabel: spokenText(text),
      style: style,
      textAlign: textAlign,
      locale: locale,
    );
  }
  final spans = [
    if (firstLineIndent > 0) WidgetSpan(child: SizedBox(width: firstLineIndent)),
    if (isRich)
      ..._readerRichTextSpans(
        richSpans,
        style,
        ctx.colors,
        onLinkTap: ctx.onLinkTap,
        applyBookColors: _applyBookColors(ctx.settings, ctx.brightness),
      )
    else if (ctx.settings.bionicReading)
      ..._bionicReadingSpans(text, style)
    else
      TextSpan(text: text, style: style, semanticsLabel: spokenText(text)),
  ];
  return Text.rich(
    TextSpan(
      children: found == null ? spans : _markFound(spans, found, ctx.colors.highlight),
    ),
    textAlign: textAlign,
    locale: locale,
  );
}

/// HG-17.2: convert CSS color string to Flutter Color.
/// Supports hex (#fff, #ffffff), named colors (red, blue), rgb(r,g,b).
Color? _cssColorFromString(String raw) {
  final css = raw.trim();
  if (css.startsWith('#')) {
    final hex = css.substring(1);
    final fullHex = hex.length == 3 ? hex.split('').map((c) => '$c$c').join() : hex;
    final v = int.tryParse(fullHex, radix: 16);
    if (v == null) return null;
    return Color(0xFF000000 | v);
  }
  if (css.startsWith('rgb(') && css.endsWith(')')) {
    final parts = css.substring(4, css.length - 1).split(',');
    if (parts.length < 3) return null;
    final r = int.tryParse(parts[0].trim());
    final g = int.tryParse(parts[1].trim());
    final b = int.tryParse(parts[2].trim());
    if (r == null || g == null || b == null) return null;
    return Color.fromARGB(255, r, g, b);
  }
  // ponytail: basic named colors
  return switch (css.toLowerCase()) {
    'red' => Colors.red,
    'blue' => Colors.blue,
    'green' => Colors.green,
    'black' => Colors.black,
    'white' => Colors.white,
    'gray' || 'grey' => Colors.grey,
    'yellow' => Colors.yellow,
    'orange' => Colors.orange,
    'purple' => Colors.purple,
    'pink' => Colors.pink,
    'brown' => Colors.brown,
    'navy' => const Color(0xFF000080),
    'darkred' => const Color(0xFF8B0000),
    'darkblue' => const Color(0xFF00008B),
    'darkgreen' => const Color(0xFF006400),
    'maroon' => const Color(0xFF800000),
    'teal' => const Color(0xFF008080),
    'olive' => const Color(0xFF808000),
    _ => null,
  };
}

/// The number or the star of a note.
final _noteMark = RegExp(r'^\s*[\[({]?\s*(\d{1,4}|\*+)\s*[\])}]?\s*$');

List<InlineSpan> _readerRichTextSpans(
  List<RichSpan> richSpans,
  TextStyle baseStyle,
  ReaderColors colors, {
  ValueChanged<String>? onLinkTap,
  bool forMeasurement = false,
  bool applyBookColors = true,
}) {
  final spans = <InlineSpan>[];
  final linkLine = isLinkLine(richSpans);
  for (final span in richSpans) {
    if (span.lineBreak) {
      spans.add(const TextSpan(text: '\n'));
      continue;
    }
    var spanStyle = baseStyle;
    if (span.bold) spanStyle = spanStyle.copyWith(fontWeight: FontWeight.bold);
    if (span.italic) spanStyle = spanStyle.copyWith(fontStyle: FontStyle.italic);
    if (span.code) spanStyle = spanStyle.copyWith(fontFamily: 'monospace');
    switch (span.styleName?.trim().toLowerCase()) {
      case 'strong':
      case 'bold':
        spanStyle = spanStyle.copyWith(fontWeight: FontWeight.bold);
        break;
      case 'emphasis':
      case 'italic':
        spanStyle = spanStyle.copyWith(fontStyle: FontStyle.italic);
        break;
      case 'code':
        spanStyle = spanStyle.copyWith(fontFamily: 'monospace');
        break;
      case 'strikethrough':
      case 'strike':
        spanStyle = spanStyle.copyWith(
          decoration: TextDecoration.combine([
            if (spanStyle.decoration != null) spanStyle.decoration!,
            TextDecoration.lineThrough,
          ]),
        );
        break;
      case _initialStyle:
        // Stands on the first line; the low line height keeps the second one near.
        // Large print has few letters in a line: the big one grows less there.
        final size = baseStyle.fontSize ?? 16;
        spanStyle = spanStyle.copyWith(
          fontSize: size * (52 / size).clamp(1.6, 2.6),
          height: 0.9,
          letterSpacing: size * -0.1,
          color: colors.initial,
        );
        break;
      case null:
      case '':
      default:
        break;
    }
    if (span.strikethrough) {
      spanStyle = spanStyle.copyWith(
        decoration: TextDecoration.combine([
          if (spanStyle.decoration != null) spanStyle.decoration!,
          TextDecoration.lineThrough,
        ]),
      );
    }
    if (applyBookColors && span.color != null) {
      final cssColor = _cssColorFromString(span.color!);
      if (cssColor != null) spanStyle = spanStyle.copyWith(color: cssColor);
    }
    if (span.href != null) {
      // Links do not stand out from the text: a page full of them is hard to read.
      if (span.superscript || span.subscript || _noteMark.hasMatch(span.text)) {
        spanStyle = spanStyle.copyWith(color: colors.muted);
      } else if (!linkLine) {
        spanStyle = spanStyle.copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: colors.link.withValues(alpha: 0.6),
        );
      }
    }
    if (span.superscript || span.subscript) {
      final supFontSize = baseStyle.fontSize != null ? baseStyle.fontSize! * 0.7 : 12.0;
      final supStyle = spanStyle.copyWith(fontSize: supFontSize);
      // TextPainter cannot lay out WidgetSpan without placeholder dimensions.
      // Pagination only needs the text metrics, so retain the smaller glyphs
      // while omitting the visual baseline translation used by the renderer.
      if (forMeasurement) {
        spans.add(
          TextSpan(
            text: span.text,
            style: supStyle,
            recognizer: span.href == null || onLinkTap == null
                ? null
                : (TapGestureRecognizer()..onTap = () => onLinkTap(span.href!)),
          ),
        );
        continue;
      }
      if (span.href != null && onLinkTap != null) {
        final href = span.href!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Transform.translate(
              offset: Offset(
                0,
                (span.superscript ? -1 : 1) * (baseStyle.fontSize ?? 16) * 0.3,
              ),
              child: GestureDetector(
                onTap: () => onLinkTap(href),
                child: Text(span.text, style: supStyle),
              ),
            ),
          ),
        );
      } else {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Transform.translate(
              offset: Offset(
                0,
                (span.superscript ? -1 : 1) * (baseStyle.fontSize ?? 16) * 0.3,
              ),
              child: Text(span.text, style: supStyle),
            ),
          ),
        );
      }
      continue;
    }
    if (span.href != null && onLinkTap != null) {
      final href = span.href!;
      spans.add(
        TextSpan(
          text: span.text,
          semanticsLabel: spokenText(span.text),
          style: spanStyle,
          recognizer: TapGestureRecognizer()..onTap = () => onLinkTap(href),
        ),
      );
    } else {
      spans.add(
        TextSpan(text: span.text, semanticsLabel: spokenText(span.text), style: spanStyle),
      );
    }
  }
  return spans;
}

/// Styled parts of a paragraph with highlights. Highlights count letters, so
/// superscripts stay text here: smaller, but not raised.
List<TextSpan>? _highlightableSpans(
  ReaderCtx ctx,
  ReaderBlock block,
  List<RichSpan>? richSpans,
  TextStyle style,
) {
  if (richSpans == null || richSpans.isEmpty) return null;
  final spans = _readerRichTextSpans(
    richSpans,
    style,
    ctx.colors,
    onLinkTap: ctx.onLinkTap,
    forMeasurement: true,
    applyBookColors: _applyBookColors(ctx.settings, ctx.brightness),
  ).cast<TextSpan>();
  return spans.map((span) => span.text).join() == block.text ? spans : null;
}

bool _applyBookColors(ReaderSettings settings, Brightness brightness) {
  if (settings.theme == ReaderTheme.system) return brightness != Brightness.dark;
  return !settings.theme.isDark && !settings.theme.isHighContrast;
}

/// The page text has invisible marks inside words, the query has none.
RegExp _foundPattern(String query) => RegExp(
  query
      .split(RegExp(r'\s+'))
      .map(
        (word) => word
            .split('')
            .map((letter) => letter == '-' ? '[-\u2011]' : RegExp.escape(letter))
            .join('[\u00AD\u2060]*'),
      )
      .join(r'\s+'),
  caseSensitive: false,
);

/// [spans] with a background under the matches; their own look and links stay.
List<InlineSpan> _markFound(List<InlineSpan> spans, RegExp pattern, Color color) {
  final text = TextSpan(children: spans).toPlainText(includeSemanticsLabels: false);
  final matches = pattern.allMatches(text).where((m) => m.end > m.start).toList();
  if (matches.isEmpty) return spans;
  var position = 0;
  InlineSpan mark(InlineSpan span) {
    if (span is! TextSpan) {
      position++; // A widget is one letter of the plain text.
      return span;
    }
    final own = span.text ?? '';
    final start = position;
    position += own.length;
    TextSpan piece(int from, int to, {bool isFound = false}) => TextSpan(
      text: own.substring(from, to),
      style: isFound ? TextStyle(backgroundColor: color) : null,
      recognizer: span.recognizer,
      mouseCursor: span.mouseCursor,
      semanticsLabel: spokenText(own.substring(from, to)),
    );
    final pieces = <InlineSpan>[];
    var done = 0;
    for (final match in matches) {
      final from = math.max(match.start - start, done);
      final to = math.min(match.end - start, own.length);
      if (from >= to) continue;
      if (from > done) pieces.add(piece(done, from));
      pieces.add(piece(from, to, isFound: true));
      done = to;
    }
    if (done < own.length) pieces.add(piece(done, own.length));
    return TextSpan(style: span.style, children: [...pieces, ...?span.children?.map(mark)]);
  }

  return [for (final span in spans) mark(span)];
}

Widget _readerImageWidget(
  String imageUrl,
  Color? errorColor,
  ReaderSettings settings, {
  List<String> allImages = const [],
  String? semanticLabel,
  BuildContext? context,
}) {
  final colorFilter = _imageColorFilter(settings);
  // An embedded picture is megabytes of text: do not parse it as a link.
  final isDataUri = _isDataUri(imageUrl);
  final uri = isDataUri ? null : Uri.tryParse(imageUrl);
  final isFileUri = uri != null && uri.scheme == 'file';
  final isPlainPath = !isDataUri && (uri == null || !uri.isAbsolute);

  int? cacheDimension(double maxDisplaySize) {
    final ctx = context;
    if (ctx == null) return null;
    return (maxDisplaySize * MediaQuery.devicePixelRatioOf(ctx)).round();
  }

  Widget wrap(Widget img) {
    final filtered = colorFilter != null
        ? ColorFiltered(colorFilter: colorFilter, child: img)
        : img;
    final label = semanticLabel?.trim();
    final imageDescription = label == null || label.isEmpty ? 'изображение' : label;
    void openFullscreen() => _showFullscreenImage(imageUrl, allImages: allImages);
    void showActions() => _showImageActions(imageUrl, imageDescription);
    return Semantics(
      button: true,
      label: 'Открыть $imageDescription в полноэкранном режиме',
      hint: 'Двойное касание для увеличения; удерживайте для действий с изображением',
      onTap: openFullscreen,
      onLongPress: showActions,
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: openFullscreen,
        onLongPress: showActions,
        child: filtered,
      ),
    );
  }

  if (isDataUri) {
    final comma = imageUrl.indexOf(',');
    if (comma > 0 && imageUrl.substring(0, comma).toLowerCase().contains(';base64')) {
      Uint8List bytes;
      try {
        bytes = cachedBase64Decode(imageUrl);
      } on FormatException {
        return Icon(Icons.broken_image, size: 64, color: errorColor);
      }
      return wrap(
        InteractiveViewer(
          maxScale: 4.0,
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            cacheWidth: cacheDimension(600),
            errorBuilder: (ctx, e, s) => Icon(Icons.broken_image, size: 64, color: errorColor),
          ),
        ),
      );
    }
  }
  if (isFileUri || isPlainPath) {
    final path = isFileUri ? uri.path : imageUrl;
    final isSvg = path.toLowerCase().endsWith('.svg');
    return wrap(
      InteractiveViewer(
        maxScale: 4.0,
        child: isSvg
            ? SvgPicture.file(
                File(path),
                placeholderBuilder: (_) => const SizedBox(
                  width: 100,
                  height: 100,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
                errorBuilder: (_, _, _) => Icon(
                  Icons.broken_image,
                  size: 64,
                  color: errorColor,
                ),
              )
            : Image.file(
                File(path),
                fit: BoxFit.contain,
                cacheWidth: cacheDimension(600),
                errorBuilder: (ctx, e, s) => Icon(Icons.broken_image, size: 64, color: errorColor),
              ),
      ),
    );
  }
  return Icon(Icons.broken_image, size: 64, color: errorColor);
}

void _showFullscreenImage(String imageUrl, {List<String> allImages = const []}) {
  final context = rootNavigatorKey.currentContext;
  if (context == null) return;
  final images = allImages.isNotEmpty ? allImages : [imageUrl];
  final initialIndex = images.indexOf(imageUrl).clamp(0, images.length - 1);
  Navigator.of(context).push<void>(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, a, b) => _FullscreenImageViewer(
        images: images,
        initialIndex: initialIndex,
      ),
    ),
  );
}

void _showImageActions(String imageUrl, String imageDescription) {
  final context = rootNavigatorKey.currentContext;
  if (context == null) return;
  showModalBottomSheet<void>(
    context: context,
    builder: (context) => _ImageActionsSheet(
      imageUrl: imageUrl,
      imageDescription: imageDescription,
    ),
  );
}

@visibleForTesting
void showImageActions(BuildContext context, String imageUrl, String imageDescription) {
  showModalBottomSheet<void>(
    context: context,
    builder: (context) => _ImageActionsSheet(
      imageUrl: imageUrl,
      imageDescription: imageDescription,
    ),
  );
}

@visibleForTesting
void showFullscreenImage(
  BuildContext context,
  String imageUrl, {
  List<String> allImages = const [],
}) {
  final images = allImages.isNotEmpty ? allImages : [imageUrl];
  final initialIndex = images.indexOf(imageUrl).clamp(0, images.length - 1);
  Navigator.of(context).push<void>(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, a, b) => _FullscreenImageViewer(
        images: images,
        initialIndex: initialIndex,
      ),
    ),
  );
}

class _ImageActionsSheet extends StatelessWidget {
  const _ImageActionsSheet({required this.imageUrl, required this.imageDescription});

  final String imageUrl;
  final String imageDescription;

  Future<void> _share(BuildContext context) async {
    File? temporaryFile;
    try {
      final file = await _shareableImageFile(imageUrl);
      if (file == null) return;
      temporaryFile = file.$2 ? file.$1 : null;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.$1.path)], text: imageDescription),
      );
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось подготовить изображение для отправки')),
        );
      }
    } finally {
      if (temporaryFile != null) {
        try {
          await temporaryFile.delete();
        } on FileSystemException {
          // The share target may still be reading the cache file.
        }
      }
    }
  }

  Future<void> _saveToDevice(ScaffoldMessengerState messenger) async {
    var message = 'Изображение сохранено';
    try {
      final image = await _shareableImageFile(imageUrl);
      if (image == null) {
        message = 'Сохранение доступно только для локальных изображений';
      } else {
        final (file, isTemporary) = image;
        final extension = file.path.split('.').last.toLowerCase();
        final isSaved = await BookFilePicker().saveBytes(
          'glibusta-${DateTime.now().millisecondsSinceEpoch}.$extension',
          await file.readAsBytes(),
          'image/${extension == 'jpg' ? 'jpeg' : extension}',
        );
        if (isTemporary) await file.delete();
        if (!isSaved) return;
      }
    } on Object {
      message = 'Не удалось сохранить изображение';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyUrl(ScaffoldMessengerState messenger) async {
    await Clipboard.setData(ClipboardData(text: imageUrl));
    messenger.showSnackBar(
      const SnackBar(content: Text('URL скопирован')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: 'Действия с изображением',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('Поделиться изображением'),
              subtitle: Text(imageDescription, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () async {
                Navigator.of(context).pop();
                await _share(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Сохранить'),
              subtitle: const Text('Сохранить изображение на устройство'),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(context).pop();
                await _saveToDevice(messenger);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Копировать URL'),
              subtitle: const Text('Скопировать ссылку на изображение'),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(context).pop();
                await _copyUrl(messenger);
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<(File, bool)?> _shareableImageFile(String imageUrl) async {
  final uri = Uri.tryParse(imageUrl);
  final isDataUri = imageUrl.toLowerCase().startsWith('data:');
  if (!isDataUri) {
    if (uri?.scheme == 'file') return (File(uri!.path), false);
    if (uri == null || !uri.isAbsolute) return (File(imageUrl), false);
    return null;
  }

  final data = imageUrl.split(',');
  if (data.length != 2) return null;
  try {
    final bytes = cachedBase64Decode(imageUrl);
    final mime = RegExp(r'^data:image/([^;,]+)', caseSensitive: false).firstMatch(data.first);
    final extension = mime?.group(1)?.toLowerCase() ?? 'img';
    final file = File(
      '${Directory.systemTemp.path}/glibusta-image-${DateTime.now().microsecondsSinceEpoch}.$extension',
    );
    await file.writeAsBytes(bytes, flush: true);
    return (file, true);
  } on FormatException {
    return null;
  }
}

class _FullscreenImageViewer extends StatefulWidget {
  const _FullscreenImageViewer({required this.images, this.initialIndex = 0});
  final List<String> images;
  final int initialIndex;

  @override
  State<_FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<_FullscreenImageViewer> {
  late final PageController _pageController;
  late final ScrollController _thumbController;
  late int _currentIndex;
  bool _fillMode = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    _thumbController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollThumbToIndex(widget.initialIndex);
    });
  }

  @override
  void dispose() {
    _thumbController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _scrollThumbToIndex(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_thumbController.hasClients) return;
      const thumbWidth = 64.0;
      const spacing = 8.0;
      final offset =
          index * (thumbWidth + spacing) -
          (_thumbController.position.viewportDimension / 2) +
          thumbWidth / 2;
      _thumbController.animateTo(
        offset.clamp(0.0, _thumbController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    // On a low screen the picture needs the place more than the thumbnails do.
    final thumbnailsHeight = widget.images.length > 1 && MediaQuery.sizeOf(context).height >= 600
        ? 136.0
        : 0.0;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Полноэкранный просмотр изображения',
      child: Stack(
        alignment: Alignment.center,
        children: [
          GestureDetector(
            onTap: close,
            onDoubleTap: () => setState(() => _fillMode = !_fillMode),
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.images.length,
              onPageChanged: (index) {
                setState(() => _currentIndex = index);
                _scrollThumbToIndex(index);
              },
              itemBuilder: (context, index) => InteractiveViewer(
                maxScale: 5.0,
                minScale: 0.5,
                child: Padding(
                  padding: EdgeInsets.only(bottom: thumbnailsHeight),
                  // Without a size of its own the picture stays as small as its file is.
                  child: SizedBox.expand(
                    child: _buildImage(
                      widget.images[index],
                      fit: _fillMode ? BoxFit.cover : BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              bottom: 64,
              left: 0,
              right: 0,
              child: Center(
                child: SizedBox(
                  height: 64,
                  child: ListView.builder(
                    controller: _thumbController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: widget.images.length,
                    itemBuilder: (context, index) {
                      final selected = index == _currentIndex;
                      return GestureDetector(
                        onTap: () {
                          _pageController.animateToPage(
                            index,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                          );
                        },
                        child: Container(
                          width: 56,
                          height: 56,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: selected ? Colors.white : Colors.transparent,
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Opacity(
                            opacity: selected ? 1.0 : 0.5,
                            child: _buildThumbnail(
                              widget.images[index],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          if (widget.images.length > 1)
            Positioned(
              bottom: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_currentIndex + 1} / ${widget.images.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ),
          PositionedDirectional(
            top: 16,
            end: 16,
            child: Semantics(
              button: true,
              excludeSemantics: true,
              label: 'Закрыть полноэкранный просмотр изображения',
              onTap: close,
              child: IconButton(
                icon: const Icon(Icons.close),
                color: Colors.white,
                tooltip: 'Закрыть просмотр изображения',
                onPressed: close,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(String imageUrl) {
    final isDataUri = _isDataUri(imageUrl);
    final uri = isDataUri ? null : Uri.tryParse(imageUrl);
    final isFileUri = uri != null && uri.scheme == 'file';
    final isPlainPath = !isDataUri && (uri == null || !uri.isAbsolute);
    final thumbSize = (56 * MediaQuery.devicePixelRatioOf(context)).round();

    if (isDataUri) {
      final data = imageUrl.split(',');
      if (data.length == 2) {
        try {
          return Image.memory(
            cachedBase64Decode(imageUrl),
            fit: BoxFit.cover,
            cacheWidth: thumbSize,
            errorBuilder: (_, _, _) =>
                const Icon(Icons.broken_image, size: 24, color: Colors.white),
          );
        } on FormatException {
          return const Icon(Icons.broken_image, size: 24, color: Colors.white);
        }
      }
    }
    if (isFileUri || isPlainPath) {
      return Image.file(
        File(isFileUri ? uri.path : imageUrl),
        fit: BoxFit.cover,
        cacheWidth: thumbSize,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image, size: 24, color: Colors.white),
      );
    }
    return const Icon(Icons.broken_image, size: 24, color: Colors.white);
  }

  Widget _buildImage(String imageUrl, {BoxFit fit = BoxFit.contain}) {
    final isDataUri = _isDataUri(imageUrl);
    final uri = isDataUri ? null : Uri.tryParse(imageUrl);
    final isFileUri = uri != null && uri.scheme == 'file';
    final isPlainPath = !isDataUri && (uri == null || !uri.isAbsolute);

    if (isDataUri) {
      final data = imageUrl.split(',');
      if (data.length == 2) {
        try {
          return Image.memory(
            cachedBase64Decode(imageUrl),
            fit: fit,
            cacheWidth: (600 * MediaQuery.devicePixelRatioOf(context)).round(),
            errorBuilder: (_, _, _) => const Icon(
              Icons.broken_image,
              size: 64,
              color: Colors.white,
            ),
          );
        } on FormatException {
          return const Icon(Icons.broken_image, size: 64, color: Colors.white);
        }
      }
    }
    if (isFileUri || isPlainPath) {
      return Image.file(
        File(isFileUri ? uri.path : imageUrl),
        fit: fit,
        cacheWidth: (600 * MediaQuery.devicePixelRatioOf(context)).round(),
        errorBuilder: (_, _, _) => const Icon(
          Icons.broken_image,
          size: 64,
          color: Colors.white,
        ),
      );
    }
    return const Icon(Icons.broken_image, size: 64, color: Colors.white);
  }
}

/// The highlights of a block that touch its part from [start], counted from there.
List<TextHighlight> _highlightsOfPart(List<TextHighlight> highlights, int start, int length) => [
  for (final h in highlights)
    if (start >= 0 && h.endOffset > start && h.startOffset < start + length)
      h.copyWith(
        startOffset: math.max(h.startOffset - start, 0),
        endOffset: math.min(h.endOffset - start, length),
      ),
];

/// A text with [prefix], which is not a part of the text of the book.
Widget _readerPartText(
  ReaderCtx ctx,
  String text,
  TextStyle style,
  TextAlign align,
  List<TextHighlight> highlights, {
  String prefix = '',
  List<RichSpan>? richSpans,
}) => highlights.isEmpty
    ? _readerHighlightedText(ctx, '$prefix$text', style, align, richSpans: richSpans)
    : HighlightedText(
        text: '$prefix$text',
        style: style,
        textAlign: align,
        highlights: [
          for (final h in highlights)
            h.copyWith(
              startOffset: h.startOffset + prefix.length,
              endOffset: h.endOffset + prefix.length,
            ),
        ],
      );

/// A cell cannot be a [HighlightedText]: the table asks for its width first.
Widget _tableCellText(String text, TextStyle style, List<TextHighlight> highlights) {
  if (highlights.isEmpty) return Text(text, style: style);
  final sorted = [...highlights]..sort((a, b) => a.startOffset.compareTo(b.startOffset));
  final spans = <TextSpan>[];
  var current = 0;
  for (final h in sorted) {
    final start = math.max(h.startOffset, current);
    if (h.endOffset <= start) continue;
    spans
      ..add(TextSpan(text: text.substring(current, start)))
      ..add(
        TextSpan(
          text: text.substring(start, h.endOffset),
          style: TextStyle(backgroundColor: HighlightedText.colorOf(h.color)),
        ),
      );
    current = h.endOffset;
  }
  return Text.rich(
    TextSpan(
      children: [
        ...spans,
        TextSpan(text: text.substring(current)),
      ],
    ),
    style: style,
  );
}

Widget _readerTableBlock(
  ReaderBlock block,
  ReaderSettings settings,
  TextStyle baseStyle,
  List<TextHighlight> highlights,
) {
  final rows = block.tableRows;
  if (rows == null || rows.isEmpty) return const SizedBox.shrink();
  final columnCount = rows.fold(
    0,
    (maxColumns, row) => row.length > maxColumns ? row.length : maxColumns,
  );
  if (columnCount == 0) return const SizedBox.shrink();
  final cellStyle = baseStyle.copyWith(fontSize: settings.fontSize * 0.9);
  final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.bold);
  var searchFrom = 0;
  Widget cellText(String cell, TextStyle style) {
    if (highlights.isEmpty || cell.isEmpty) return Text(cell, style: style);
    final start = block.text.indexOf(cell, searchFrom);
    if (start >= 0) searchFrom = start + cell.length;
    return _tableCellText(cell, style, _highlightsOfPart(highlights, start, cell.length));
  }

  return Padding(
    padding: EdgeInsets.symmetric(vertical: settings.blockSpacing),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: (baseStyle.color ?? Colors.black).withValues(alpha: 0.15)),
        children: rows.asMap().entries.map((entry) {
          final isHeader = entry.key == 0;
          return TableRow(
            children: List.generate(
              columnCount,
              (columnIndex) {
                final cell = columnIndex < entry.value.length ? entry.value[columnIndex] : '';
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: cellText(cell, isHeader ? headerStyle : cellStyle),
                );
              },
            ),
          );
        }).toList(),
      ),
    ),
  );
}

Widget _readerListBlock(
  ReaderCtx ctx,
  ReaderBlock block,
  TextAlign textAlign,
  List<TextHighlight> highlights,
) {
  final items = block.listItems;
  if (items == null || items.isEmpty) return const SizedBox.shrink();
  final isOrdered = block.ordered ?? false;
  final style = ctx.style;
  final starts = <int>[];
  if (highlights.isNotEmpty) {
    var searchFrom = 0;
    for (final item in items) {
      final start = block.text.indexOf(item.text, searchFrom);
      if (start >= 0) searchFrom = start + item.text.length;
      starts.add(start);
    }
  }
  return Padding(
    padding: EdgeInsets.symmetric(vertical: ctx.settings.blockSpacing),
    child: ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final bullet = isOrdered ? '${index + 1}.' : '\u2022';
        return Padding(
          padding: const EdgeInsetsDirectional.only(start: 24, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$bullet ', style: style),
              Expanded(
                child: _readerPartText(
                  ctx,
                  item.text,
                  style,
                  textAlign,
                  highlights.isEmpty
                      ? const []
                      : _highlightsOfPart(highlights, starts[index], item.text.length),
                  richSpans: item.richSpans,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

String? _bookTextDirection(NormalizedBookMetadata metadata) {
  final value = metadata.metadata?['textDirection'];
  return value is String && (value == 'ltr' || value == 'rtl') ? value : null;
}

/// Returns the hyphenation [Locale] for the book's declared language, or null
/// if hyphenation is disabled.
///
/// Falls back to Russian when the book language is unknown, since the primary
/// audience reads Russian-language books.
Locale? _hyphenationLocale(bool hyphenation, NormalizedBookMetadata? metadata) {
  if (!hyphenation) return null;
  final lang = metadata?.metadata?['language'];
  if (lang is String && lang.isNotEmpty) {
    final code = lang.split('-').first.split('_').first.toLowerCase();
    if (code.length == 2 || code.length == 3) return Locale(code);
  }
  return const Locale('ru');
}

TextDirection _readerTextDirection(
  ReaderTextDirection td,
  BuildContext context, {
  String? bookTextDirection,
}) {
  return switch (td) {
    ReaderTextDirection.ltr => TextDirection.ltr,
    ReaderTextDirection.rtl => TextDirection.rtl,
    ReaderTextDirection.auto when bookTextDirection == 'rtl' => TextDirection.rtl,
    ReaderTextDirection.auto when bookTextDirection == 'ltr' => TextDirection.ltr,
    ReaderTextDirection.auto => Directionality.of(context),
  };
}

Widget _readerLoadingPlaceholder(
  ReaderSettings settings,
  int index,
  List<String> chapterTitles,
  TextStyle style,
) {
  final title = index < chapterTitles.length ? chapterTitles[index] : 'Глава ${index + 1}';
  return Padding(
    padding: EdgeInsets.symmetric(vertical: settings.blockSpacing * 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: style.copyWith(fontSize: settings.fontSize * 1.4, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: settings.blockSpacing * 3),
        Center(
          child: SizedBox(
            width: settings.fontSize * 1.5,
            height: settings.fontSize * 1.5,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: style.color?.withValues(alpha: 0.3),
            ),
          ),
        ),
        SizedBox(height: settings.blockSpacing * 2),
        ...List.generate(
          3,
          (i) => Padding(
            padding: EdgeInsets.only(bottom: settings.blockSpacing),
            child: Container(
              height: settings.fontSize * settings.lineHeight,
              decoration: BoxDecoration(
                color: style.color?.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

List<Widget> _readerOverlays(ReaderSettings s, Color textColor, double availableHeight) {
  return [
    if (s.perceptionExpander) ...[
      Positioned(
        left: s.margin - 1,
        top: 0,
        bottom: 0,
        child: Container(width: 1, color: textColor.withValues(alpha: 0.15)),
      ),
      Positioned(
        right: s.margin - 1,
        top: 0,
        bottom: 0,
        child: Container(width: 1, color: textColor.withValues(alpha: 0.15)),
      ),
    ],
    if (s.horizontalLimiter) ...[
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: _limiterTopOffset(s) * availableHeight,
        child: ColoredBox(color: textColor.withValues(alpha: s.horizontalLimiterDimming)),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: _limiterBottomOffset(s) * availableHeight,
        child: ColoredBox(color: textColor.withValues(alpha: s.horizontalLimiterDimming)),
      ),
      if (s.horizontalLimiterLines) ...[
        Positioned(
          left: s.margin,
          right: s.margin,
          top: _limiterTopOffset(s) * availableHeight,
          child: Container(height: 1, color: textColor.withValues(alpha: 0.2)),
        ),
        Positioned(
          left: s.margin,
          right: s.margin,
          bottom: _limiterBottomOffset(s) * availableHeight,
          child: Container(height: 1, color: textColor.withValues(alpha: 0.2)),
        ),
      ],
    ],
  ];
}

/// [part] is how much of the paragraph lies before the shown page, from 0 to 1.
typedef ReadingPlaceChanged = void Function(int chapterIndex, int paragraphIndex, {double part});

class ReaderContentBody extends StatefulWidget {
  const ReaderContentBody({
    super.key,
    required this.metadata,
    required this.loadedChapters,
    required this.settings,
    required this.scrollController,
    required this.onTap,
    this.initialPage = 0,
    this.initialParagraph = 0,
    this.initialPart = 0,
    this.highlightQuery,
    this.chapterHighlights = const <int, List<TextHighlight>>{},
    this.blockTransformers,
    this.customColors,
    this.onLinkTap,
    this.onPageChanged,
    this.onEndReached,
    this.onFocusPositionChanged,
    this.pageTurns,
  });

  final NormalizedBookMetadata metadata;
  final Map<int, ReaderChapter> loadedChapters;
  final ReaderSettings settings;
  final ScrollController scrollController;
  final GestureTapUpCallback onTap;
  final int initialPage;
  final int initialParagraph;

  /// How much of the paragraph was read, from 0 to 1.
  final double initialPart;
  final String? highlightQuery;
  final Map<int, List<TextHighlight>> chapterHighlights;
  final List<BlockTransformer>? blockTransformers;
  final ReaderColors? customColors;
  final ValueChanged<String>? onLinkTap;
  final ValueChanged<int>? onPageChanged;

  /// The last page of the book is on screen.
  final VoidCallback? onEndReached;
  final ReadingPlaceChanged? onFocusPositionChanged;

  /// Requests to turn the page by +1 or -1; used by the paged layouts.
  final Stream<int>? pageTurns;

  @override
  State<ReaderContentBody> createState() => _ReaderContentBodyState();
}

sealed class _ChapterRenderItem {}

/// One row of the scroll mode. Without an item it is the title of a chapter, the
/// line between two chapters, a chapter that is loading, or the cover (chapter -1).
typedef _ScrollRow = ({int chapter, int block, _ChapterRenderItem? item});

/// Everything that changes the height of a paragraph.
String _textLayoutKey(ReaderSettings s, double width, TextScaler textScaler) =>
    '${s.fontSize}_${s.lineHeight}_${s.paragraphSpacing}_'
    '${s.letterSpacing}_${s.paragraphFirstLineIndent}_${s.font}_'
    '${s.hyphenation}_${s.textAlign.name}_${s.paragraphIndentMode.name}_'
    '${s.ignoreBookIndent}_${s.wordSpacing}_${s.fontWeightDelta}_${s.textDirection.name}_'
    '${s.customCss}_${s.showImages}_${s.imageWidth}_${s.bionicReading}_'
    '${width.toStringAsFixed(1)}_$textScaler';

class _BlockRenderItem extends _ChapterRenderItem {
  _BlockRenderItem(this.blockIndex, this.block);
  final int blockIndex;
  final ReaderBlock block;
}

class _QuizRenderItem extends _ChapterRenderItem {
  _QuizRenderItem(this.blocks, this.startIndex);
  final List<QuizBlock> blocks;
  final int startIndex;
}

List<_ChapterRenderItem> _computeChapterRenderItems(
  ReaderChapter chapter,
  List<BlockTransformer>? blockTransformers,
) {
  final items = <_ChapterRenderItem>[];
  var skipUntil = -1;
  for (var i = 0; i < chapter.blocks.length; i++) {
    if (i <= skipUntil) continue;
    var block = chapter.blocks[i];
    var blockSkipped = false;
    if (blockTransformers != null) {
      for (final t in blockTransformers) {
        final transformed = t(block);
        if (transformed == null) {
          blockSkipped = true;
          break;
        }
        block = transformed;
      }
    }
    if (blockSkipped) continue;
    if (block.text.length > 10 && block.text.contains('?')) {
      final endIdx = (i + 8).clamp(0, chapter.blocks.length);
      final texts = chapter.blocks.sublist(i, endIdx).map((b) => b.text).toList();
      final length = QuizParser.testLength(texts);
      final quiz = length == 0 ? null : QuizParser.tryParse(texts.sublist(0, length));
      if (quiz != null && quiz.isNotEmpty) {
        items.add(_QuizRenderItem(quiz, i));
        skipUntil = i + length - 1;
        continue;
      }
    }
    items.add(_BlockRenderItem(i, block));
  }
  return items;
}

class _ReaderContentBodyState extends State<ReaderContentBody> {
  // Rebuilt only for new chapters: a new map makes the reader paginate again.
  static final _unhyphenated = Expando<(int, ReaderChapter)>();
  int _lettersPerLine = 0;
  Map<int, ReaderChapter>? _hyphenatedChapters;
  Map<int, ReaderChapter> _unhyphenatedChapters = const {};

  Map<int, ReaderChapter> get _chapters {
    if (widget.settings.hyphenation) return widget.loadedChapters;
    final letters = _estimateLettersPerLine();
    if (letters != _lettersPerLine || !identical(_hyphenatedChapters, widget.loadedChapters)) {
      _lettersPerLine = letters;
      _hyphenatedChapters = widget.loadedChapters;
      _unhyphenatedChapters = widget.loadedChapters.map(
        (index, chapter) {
          final known = _unhyphenated[chapter];
          if (known != null && known.$1 == letters) return MapEntry(index, known.$2);
          final joined = chapter.withoutHyphenation(lettersPerLine: letters);
          _unhyphenated[chapter] = (letters, joined);
          return MapEntry(index, joined);
        },
      );
    }
    return _unhyphenatedChapters;
  }

  /// Above 30 letters the exact number does not matter: such words are rare.
  int _estimateLettersPerLine() {
    // Without a dependency: the first call may come before the first build.
    final media = context.getInheritedWidgetOfExactType<MediaQuery>()?.data;
    if (media == null) return 30;
    final s = widget.settings;
    final page = math.min(media.size.width, s.readerWidth) / (s.twoPageEnabled ? 2 : 1);
    final margin = _effectiveMargin(s, s.mode, screenWidth: media.size.width);
    final letter = media.textScaler.scale(s.fontSize) * 0.6 + s.letterSpacing;
    return ((page - margin.horizontal) / letter).floor().clamp(1, 30);
  }

  // Scroll mode is a lazy list that grows up and down from the row [_anchor]: its
  // offset 0 is the top of that row. So opening a book, a new font size and chapters
  // that come and go never depend on the heights of rows that were not laid out yet.
  // A row is found by its chapter and block; the title of a chapter is block -1.
  (int, int) _anchor = (0, 0);
  int _anchorRow = 0;
  GlobalKey _aboveKey = GlobalKey();
  GlobalKey _belowKey = GlobalKey();
  List<_ScrollRow> _rows = const [];
  Map<int, ReaderChapter> _rowChapters = const {};

  // The row at the top of the screen and how much of it is above the screen.
  (int, int) _top = (0, 0);
  double _topOffset = 0;
  double _topHeight = 0;
  // The place inside the anchor to scroll to, until its chapter is loaded and laid out.
  ({double part, bool isFoundText})? _wanted;
  (int, int) _reported = (0, 0);
  double _reportedPart = 0;
  Timer? _partTimer;
  final _sinceReport = Stopwatch()..start();
  bool _isScrollHandled = false;
  bool _hasScrollEnded = false;
  bool _hasReachedEnd = false;
  bool _snaps = false;
  String? _scrollLayout;

  @override
  void initState() {
    super.initState();
    _openAt(widget.initialPage, widget.initialParagraph, widget.initialPart);
  }

  @override
  void didUpdateWidget(covariant ReaderContentBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final place = (widget.initialPage, widget.initialParagraph);
    final isJump =
        (place != (oldWidget.initialPage, oldWidget.initialParagraph) ||
            widget.initialPart != oldWidget.initialPart) &&
        (place != _reported || (widget.initialPart - _reportedPart).abs() > 0.001);
    if (isJump || oldWidget.settings.mode != widget.settings.mode) {
      _openAt(place.$1, place.$2, widget.initialPart);
    }
  }

  @override
  void dispose() {
    _partTimer?.cancel();
    super.dispose();
  }

  void _openAt(int chapter, int paragraph, double part) {
    _reported = (chapter, paragraph);
    _reportedPart = part;
    _anchorTo(
      paragraph > 0 || part > 0 ? (chapter, paragraph) : (chapter == 0 ? -1 : chapter, -1),
      0,
    );
    _wanted = null;
    final isFoundText = widget.highlightQuery != null;
    if (part > 0 || isFoundText) _showPartOfAnchor(part, isFoundText: isFoundText);
  }

  /// The height of the row is known only after its layout. Found text stands lower
  /// than the top edge: the search bar covers the first lines.
  void _showPartOfAnchor(double part, {bool isFoundText = false}) {
    _wanted = (part: part, isFoundText: isFoundText);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.scrollController.hasClients) return;
      if (_wanted != (part: part, isFoundText: isFoundText)) return;
      if (_anchor.$1 >= 0 && _rowChapters[_anchor.$1] == null) return;
      _wanted = null;
      for (final (:row, :top, :box) in _laidOutRows()) {
        if (top == 0 && (row.chapter, row.block) == _anchor) {
          final position = widget.scrollController.position;
          final offset = isFoundText
              ? (_foundTextTop(box) ?? part * box.size.height) - position.viewportDimension * 0.3
              : part * box.size.height;
          position.jumpTo(offset.clamp(position.minScrollExtent, position.maxScrollExtent));
          return;
        }
      }
    });
  }

  /// Where the first match of the search is in the row [box].
  double? _foundTextTop(RenderBox box) {
    final query = widget.highlightQuery?.trim() ?? '';
    if (query.isEmpty) return null;
    final pattern = _foundPattern(query);
    double? top;
    void visit(RenderObject child) {
      if (top != null) return;
      if (child is RenderParagraph) {
        final match = pattern.firstMatch(
          child.text.toPlainText(includeSemanticsLabels: false),
        );
        if (match != null) {
          final place = child.getOffsetForCaret(TextPosition(offset: match.start), Rect.zero);
          top = child.localToGlobal(place, ancestor: box).dy;
          return;
        }
      }
      child.visitChildren(visit);
    }

    visit(box);
    return top;
  }

  void _anchorTo((int, int) row, double offset) {
    _anchor = _top = row;
    _topOffset = offset;
    _anchorRow = _rowAt(row);
    _aboveKey = GlobalKey();
    _belowKey = GlobalKey();
    if (!widget.scrollController.hasClients) return;
    final position = widget.scrollController.position..correctPixels(offset);
    if (!position.isScrollingNotifier.value) return;
    // A running fling counts from the old anchor.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.scrollController.hasClients) {
        widget.scrollController.jumpTo(offset);
      }
    });
  }

  int _rowAt((int, int) place) {
    var found = -1;
    for (var i = 0; i < _rows.length; i++) {
      if (_rows[i].chapter != place.$1) continue;
      if (found < 0 || _rows[i].block <= place.$2) found = i;
    }
    return math.max(found, 0);
  }

  void _updateRows(Map<int, ReaderChapter> chapters, {required bool hasCover}) {
    final controller = widget.scrollController;
    final isScrolling = controller.hasClients && controller.position.isScrollingNotifier.value;
    var shown = chapters;
    if (isScrolling && _rows.isNotEmpty) {
      // New rows between the anchor and the screen would move the text under the
      // finger: these chapters wait for the end of scrolling.
      final first = math.min(_anchor.$1, _top.$1);
      final last = math.max(_anchor.$1, _top.$1);
      bool waits(int chapter) =>
          chapter >= first &&
          chapter <= last &&
          (chapter != _top.$1 || _rowChapters[chapter] != null);
      shown = {
        for (final entry in chapters.entries)
          if (!waits(entry.key)) entry.key: entry.value,
        for (final entry in _rowChapters.entries)
          if (waits(entry.key)) entry.key: entry.value,
      };
    }
    if (_rows.isNotEmpty && mapEquals(shown, _rowChapters)) return;
    _rowChapters = Map.of(shown);
    final count = widget.metadata.chapterCount;
    _rows = [
      if (hasCover) (chapter: -1, block: -1, item: null),
      for (var i = 0; i < count; i++)
        if (shown[i] case final chapter?) ...[
          if (_needsChapterTitle(chapter)) (chapter: i, block: -1, item: null),
          for (final item in _renderItems(chapter, i))
            (
              chapter: i,
              block: switch (item) {
                _BlockRenderItem(:final blockIndex) => blockIndex,
                _QuizRenderItem(:final startIndex) => startIndex,
              },
              item: item,
            ),
          if (i < count - 1) (chapter: i, block: chapter.blocks.length, item: null),
        ] else
          (chapter: i, block: -1, item: null),
    ];
    if (isScrolling) {
      _anchorRow = _rowAt(_anchor);
    } else {
      _anchorTo(_top, _topOffset);
      if (_wanted case final wanted?) {
        _showPartOfAnchor(wanted.part, isFoundText: wanted.isFoundText);
      }
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final movedDown = switch (notification) {
      ScrollUpdateNotification(:final scrollDelta) => (scrollDelta ?? 0) > 0,
      OverscrollNotification(:final overscroll) => overscroll > 0,
      _ => false,
    };
    if (movedDown && notification.metrics.extentAfter < 1) _hasReachedEnd = true;
    if (notification is ScrollEndNotification) _hasScrollEnded = true;
    if (notification is UserScrollNotification) {
      if (notification.direction != ScrollDirection.idle) _wanted = null;
      _snaps = widget.settings.scrollSnap && notification.direction == ScrollDirection.idle;
    }
    if (_isScrollHandled) return false;
    _isScrollHandled = true;
    // The rows for the new offset exist only after the layout.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _isScrollHandled = false;
        if (mounted && widget.scrollController.hasClients) _handleScrolled();
      })
      ..ensureVisualUpdate();
    return false;
  }

  void _handleScrolled() {
    _updateTop();
    final hasEnded = _hasScrollEnded;
    final hasReachedEnd =
        _hasReachedEnd && _rowChapters.containsKey(widget.metadata.chapterCount - 1);
    _hasScrollEnded = _hasReachedEnd = false;
    if (hasEnded || hasReachedEnd || _sinceReport.elapsedMilliseconds >= 150) {
      _sinceReport.reset();
      final chapter = math.max(_top.$1, 0);
      final last = (_rowChapters[chapter]?.blocks.length ?? 1) - 1;
      final place = (chapter, math.max(math.min(_top.$2, last), 0));
      if (place != _reported) {
        final isNewChapter = place.$1 != _reported.$1;
        _reportPlace(place);
        if (isNewChapter) widget.onPageChanged?.call(place.$1);
      }
      if (hasReachedEnd) widget.onEndReached?.call();
    }
    // A long paragraph is read for minutes; not on every frame of auto scrolling.
    if (_reported == _top && _partOf(_top) != _reportedPart) {
      _partTimer ??= Timer(const Duration(milliseconds: 500), () {
        _partTimer = null;
        if (_reported == _top) _reportPlace(_top);
      });
    }
    if (!hasEnded) return;
    if (_snaps) _snapToChapter();
    _snaps = false;
    // Chapters may have waited for the end of scrolling.
    if (!mapEquals(_chapters, _rowChapters)) setState(() {});
  }

  void _reportPlace((int, int) place) {
    _reported = place;
    _reportedPart = _partOf(place);
    widget.onFocusPositionChanged?.call(place.$1, place.$2, part: _reportedPart);
  }

  double _partOf((int, int) place) =>
      place == _top && _topHeight > 0 ? (_topOffset / _topHeight).clamp(0.0, 1.0) : 0.0;

  /// The rows on screen with their places: the list above the anchor counts upwards.
  Iterable<({_ScrollRow row, double top, RenderBox box})> _laidOutRows() sync* {
    for (final (key, isAbove) in [(_aboveKey, true), (_belowKey, false)]) {
      final padding = key.currentContext?.findRenderObject() as RenderSliverPadding?;
      final list = padding?.child as RenderSliverMultiBoxAdaptor?;
      if (list == null) continue;
      for (var box = list.firstChild; box != null; box = list.childAfter(box)) {
        final index = list.indexOf(box);
        final start = list.childScrollOffset(box) ?? 0;
        final height = box.size.height;
        yield (
          row: _rows[isAbove ? _anchorRow - 1 - index : _anchorRow + index],
          top: isAbove ? -start - height : start,
          box: box,
        );
      }
    }
  }

  void _updateTop() {
    final pixels = widget.scrollController.position.pixels;
    for (final (:row, :top, :box) in _laidOutRows()) {
      final height = box.size.height;
      if (pixels < top || pixels >= top + height) continue;
      // The place in a chapter that is still loading must not get lost.
      if (row.chapter == _anchor.$1 && _rowChapters[row.chapter] == null && row.chapter >= 0) {
        _top = _anchor;
      } else {
        _top = (row.chapter, row.block);
      }
      _topOffset = pixels - top;
      _topHeight = height;
      return;
    }
  }

  void _snapToChapter() {
    final position = widget.scrollController.position;
    double? nearest;
    for (final (:row, :top, box: _) in _laidOutRows()) {
      final index = _rows.indexOf(row);
      if (index > 0 && _rows[index - 1].chapter == row.chapter) continue;
      final distance = (top - position.pixels).abs();
      if (distance > position.viewportDimension / 4) continue;
      if (nearest == null || distance < (nearest - position.pixels).abs()) nearest = top;
    }
    final target = nearest?.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target == null || (target - position.pixels).abs() < 1) return;
    unawaited(
      position.animateTo(
        target,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      ),
    );
  }

  /// A new font size or screen width keeps the paragraph at the top of the screen.
  void _keepTopRow(String layout, double viewportHeight) {
    final isNew = _scrollLayout != null && _scrollLayout != layout;
    _scrollLayout = layout;
    if (!isNew) return;
    final part = _topHeight > viewportHeight ? _topOffset / _topHeight : 0.0;
    _anchorTo(_top, 0);
    if (part == 0) return;
    // Inside a paragraph longer than the screen its start is too far away.
    _showPartOfAnchor(part);
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    // LW-8.1: fixed-layout override — each spine item is a full page
    if (widget.metadata.isFixedLayout) {
      return _FixedLayoutBody(
        metadata: widget.metadata,
        loadedChapters: _chapters,
        settings: settings,
        initialPage: widget.initialPage,
        onTap: widget.onTap,
        onPageChanged: widget.onPageChanged,
        onEndReached: widget.onEndReached,
        pageTurns: widget.pageTurns,
      );
    }
    if (settings.mode == ReaderMode.paginated) {
      return _PaginatedContentBody(
        metadata: widget.metadata,
        loadedChapters: _chapters,
        settings: settings,
        onTap: widget.onTap,
        initialPage: widget.initialPage,
        initialParagraph: widget.initialParagraph,
        initialPart: widget.initialPart,
        highlightQuery: widget.highlightQuery,
        chapterHighlights: widget.chapterHighlights,
        blockTransformers: widget.blockTransformers,
        customColors: widget.customColors,
        onLinkTap: widget.onLinkTap,
        onPageChanged: widget.onPageChanged,
        onPositionChanged: widget.onFocusPositionChanged,
        onEndReached: widget.onEndReached,
        pageTurns: widget.pageTurns,
      );
    }

    if (settings.mode == ReaderMode.focus) {
      return _FocusModeBody(
        onTap: widget.onTap,
        metadata: widget.metadata,
        loadedChapters: _chapters,
        settings: settings,
        initialChapterIndex: widget.initialPage,
        initialParagraphIndex: widget.initialParagraph,
        highlightQuery: widget.highlightQuery,
        chapterHighlights: widget.chapterHighlights,
        blockTransformers: widget.blockTransformers,
        customColors: widget.customColors,
        onLinkTap: widget.onLinkTap,
        onPageChanged: widget.onPageChanged,
        onFocusPositionChanged: widget.onFocusPositionChanged,
      );
    }

    if (settings.mode == ReaderMode.rsvp) {
      return _RsvpModeBody(
        onTap: widget.onTap,
        metadata: widget.metadata,
        loadedChapters: _chapters,
        settings: settings,
        initialChapterIndex: widget.initialPage,
        initialParagraphIndex: widget.initialParagraph,
        customColors: widget.customColors,
        onPageChanged: widget.onPageChanged,
        onPositionChanged: widget.onFocusPositionChanged,
      );
    }

    final effectiveMargin = _effectiveMargin(
      settings,
      settings.mode,
      screenWidth: MediaQuery.sizeOf(context).width,
    );
    final textDirection = _readerTextDirection(
      settings.textDirection,
      context,
      bookTextDirection: _bookTextDirection(widget.metadata),
    );
    final hasCover = _hasCoverPage(widget.metadata, _chapters[0]);

    final readerStyle = _getReaderStyle(settings);
    final readerCtx = _ctx(settings);
    _updateRows(_chapters, hasCover: hasCover);

    return SafeArea(
      top: false,
      bottom: false,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: widget.onTap,
        child: Directionality(
          textDirection: textDirection,
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: ScrollConfiguration(
                  behavior: _SmoothScrollBehavior(inertia: settings.scrollInertia),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final height = constraints.maxHeight;
                      final width = constraints.maxWidth - effectiveMargin.horizontal;
                      _keepTopRow(
                        _textLayoutKey(settings, width, MediaQuery.textScalerOf(context)),
                        height,
                      );
                      final sides = effectiveMargin.copyWith(top: 0, bottom: 0);
                      return CustomScrollView(
                        controller: widget.scrollController,
                        center: _belowKey,
                        anchor: (effectiveMargin.top / height).clamp(0.0, 1.0),
                        // ignore: deprecated_member_use
                        cacheExtent: 500,
                        slivers: [
                          SliverPadding(
                            key: _aboveKey,
                            padding: sides.copyWith(top: effectiveMargin.top),
                            sliver: SliverList.builder(
                              addAutomaticKeepAlives: false,
                              itemCount: _anchorRow,
                              itemBuilder: (context, index) => _buildRow(
                                context,
                                _rows[_anchorRow - 1 - index],
                                readerCtx,
                                readerStyle,
                              ),
                            ),
                          ),
                          SliverPadding(
                            key: _belowKey,
                            padding: sides.copyWith(bottom: effectiveMargin.bottom),
                            sliver: SliverList.builder(
                              addAutomaticKeepAlives: false,
                              itemCount: _rows.length - _anchorRow,
                              itemBuilder: (context, index) => _buildRow(
                                context,
                                _rows[_anchorRow + index],
                                readerCtx,
                                readerStyle,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              ..._readerOverlays(
                settings,
                _getReaderStyle(settings).color ?? Colors.black,
                MediaQuery.sizeOf(context).height,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_ChapterRenderItem> _renderItems(ReaderChapter chapter, int chapterIndex) {
    final cacheHash = Object.hash(chapter, widget.blockTransformers?.length ?? 0);
    final cached = _renderItemsCache[chapterIndex];
    if (cached != null && cached.$1 == cacheHash) return cached.$2;
    final items = _computeChapterRenderItems(chapter, widget.blockTransformers);
    _renderItemsCache[chapterIndex] = (cacheHash, items);
    return items;
  }

  Widget _buildRow(BuildContext context, _ScrollRow row, ReaderCtx ctx, TextStyle style) {
    final settings = widget.settings;
    final chapterIndex = row.chapter;
    if (chapterIndex < 0) {
      return _buildCoverPage(widget.metadata.coverUrl!, settings, style, context);
    }
    final titles = widget.metadata.chapterTitles;
    final chapter = _rowChapters[chapterIndex];
    if (chapter == null) {
      return _readerLoadingPlaceholder(settings, chapterIndex, titles, style);
    }
    _currentChapterForCss = chapterIndex;
    final baseAlign = _resolveTextAlign(settings.textAlign);
    switch (row.item) {
      case _BlockRenderItem(:final blockIndex, :final block):
        return BlockPlace(
          chapter: chapterIndex,
          block: blockIndex,
          child: Padding(
            padding: EdgeInsets.only(top: _gapAbove(chapter.blocks, blockIndex, settings)),
            child: _buildReaderBlock(
              context,
              ctx,
              block,
              settings.textAlign == ReaderTextAlign.asInBook
                  ? _resolveTextAlign(settings.textAlign, blockAlign: block.textAlign)
                  : baseAlign,
              blockHighlights: widget.chapterHighlights[chapterIndex]
                  ?.where((h) => h.blockIndex == blockIndex)
                  .toList(),
              chapterImages: _chapterImagesCache.putIfAbsent(
                chapterIndex,
                () => [
                  for (final b in chapter.blocks)
                    if (b.type == BlockType.image && b.imageUrl != null && b.imageUrl!.isNotEmpty)
                      b.imageUrl!,
                ],
              ),
            ),
          ),
        );
      case _QuizRenderItem(:final blocks, :final startIndex):
        return QuizWidget(blocks: blocks, key: ValueKey('quiz-$chapterIndex-$startIndex'));
      case null when row.block < 0:
        return _buildChapterTitle(
          ctx,
          chapter.title,
          style,
          baseAlign,
          settings.blockSpacing,
        );
      case null:
        // The next chapter starts with its own title, so its name is not repeated here.
        if (widget.loadedChapters.containsKey(chapterIndex + 1)) {
          return SizedBox(height: settings.blockSpacing * 3);
        }
        return Padding(
          padding: EdgeInsets.symmetric(vertical: settings.blockSpacing * 2),
          child: Center(
            child: SizedBox.square(
              dimension: settings.fontSize * 1.2,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: style.color?.withValues(alpha: 0.3),
              ),
            ),
          ),
        );
    }
  }

  ReaderCtx _ctx(ReaderSettings settings) {
    return ReaderCtx(
      settings: settings,
      customColors: widget.customColors,
      highlightQuery: widget.highlightQuery,
      brightness: MediaQuery.platformBrightnessOf(context),
      onLinkTap: widget.onLinkTap,
      hyphenationLocale: _hyphenationLocale(settings.hyphenation, widget.metadata),
      embeddedFontFamily: _embeddedFontFamily(widget.metadata),
    );
  }

  TextStyle _getReaderStyle(ReaderSettings settings) {
    return _readerTextStyle(
      settings,
      widget.customColors ??
          ReaderColors.forThemeWithContext(
            settings.theme,
            MediaQuery.platformBrightnessOf(context),
          ),
      embeddedFontFamily: _embeddedFontFamily(widget.metadata),
    );
  }
}

class _FocusModeBody extends StatefulWidget {
  const _FocusModeBody({
    required this.onTap,
    required this.metadata,
    required this.loadedChapters,
    required this.settings,
    required this.initialChapterIndex,
    required this.initialParagraphIndex,
    this.highlightQuery,
    this.chapterHighlights,
    this.blockTransformers,
    this.customColors,
    this.onLinkTap,
    this.onPageChanged,
    this.onFocusPositionChanged,
  });

  final void Function(TapUpDetails) onTap;
  final NormalizedBookMetadata metadata;
  final Map<int, ReaderChapter> loadedChapters;
  final ReaderSettings settings;
  final int initialChapterIndex;
  final int initialParagraphIndex;
  final String? highlightQuery;
  final Map<int, List<TextHighlight>>? chapterHighlights;
  final List<BlockTransformer>? blockTransformers;
  final ReaderColors? customColors;
  final ValueChanged<String>? onLinkTap;
  final ValueChanged<int>? onPageChanged;
  final ReadingPlaceChanged? onFocusPositionChanged;

  @override
  State<_FocusModeBody> createState() => _FocusModeBodyState();
}

class _FocusModeBodyState extends State<_FocusModeBody> {
  late List<(int, int)> _blocks = _buildBlocks();
  late (int, int) _place = (widget.initialChapterIndex, widget.initialParagraphIndex);
  late int _page = _pageOf(_place);
  late PageController _controller = PageController(initialPage: _page, keepPage: false);

  @override
  void didUpdateWidget(_FocusModeBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final place = (widget.initialChapterIndex, widget.initialParagraphIndex);
    if (place != (oldWidget.initialChapterIndex, oldWidget.initialParagraphIndex)) _place = place;
    if (oldWidget.loadedChapters != widget.loadedChapters) _blocks = _buildBlocks();
    final page = _pageOf(_place);
    if (page == _page) return;
    // Chapters that load or go away above move the paragraph to another page.
    _page = page;
    final old = _controller;
    _controller = PageController(initialPage: _page, keepPage: false);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // How far a paragraph taller than the screen is pulled past its edge.
  double _pulled = 0;

  /// Such a paragraph takes every swipe, so at its edge it turns the page itself.
  bool _onParagraphScroll(ScrollNotification notification) {
    if (notification is ScrollStartNotification) _pulled = 0;
    if (notification is! OverscrollNotification || notification.dragDetails == null) return false;
    final before = _pulled.abs();
    _pulled += notification.overscroll;
    if (before < 40 && _pulled.abs() >= 40) {
      _controller.animateToPage(
        (_page + _pulled.sign.toInt()).clamp(0, _blocks.length - 1),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    return true;
  }

  List<(int, int)> _buildBlocks() => [
    for (var ch = 0; ch < widget.metadata.chapterCount; ch++)
      for (var i = 0; i < (widget.loadedChapters[ch]?.blocks.length ?? 0); i++) (ch, i),
  ];

  int _pageOf((int, int) place) => math.max(
    _blocks.lastIndexWhere((b) => b.$1 < place.$1 || b.$1 == place.$1 && b.$2 <= place.$2),
    0,
  );

  @override
  Widget build(BuildContext context) {
    if (!widget.loadedChapters.containsKey(_place.$1)) {
      return const Center(child: CircularProgressIndicator());
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: widget.onTap,
      child: PageView.builder(
        key: ObjectKey(_controller),
        controller: _controller,
        scrollDirection: Axis.vertical,
        itemCount: _blocks.length,
        onPageChanged: (index) {
          if (index >= _blocks.length) return;
          _page = index;
          _place = _blocks[index];
          widget.onFocusPositionChanged?.call(_place.$1, _place.$2);
          widget.onPageChanged?.call(_place.$1);
        },
        itemBuilder: (context, index) {
          final (chapterIndex, blockIndex) = _blocks[index];
          final block = widget.loadedChapters[chapterIndex]!.blocks[blockIndex];
          final s = widget.settings;
          final margin = s.separateMargins
              ? EdgeInsets.only(
                  top: s.marginTop,
                  bottom: s.marginBottom,
                  left: s.marginLeft,
                  right: s.marginRight,
                )
              : EdgeInsets.all(s.margin);

          final readerCtx = ReaderCtx(
            settings: s,
            customColors: widget.customColors,
            highlightQuery: widget.highlightQuery,
            brightness: MediaQuery.platformBrightnessOf(context),
            onLinkTap: widget.onLinkTap,
            embeddedFontFamily: _embeddedFontFamily(widget.metadata),
          );

          return Padding(
            padding: margin,
            child: Center(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onParagraphScroll,
                child: SingleChildScrollView(
                  // The others give no notice of a pull past the edge.
                  physics: const ClampingScrollPhysics(),
                  child: BlockPlace(
                    chapter: chapterIndex,
                    block: blockIndex,
                    child: _buildReaderBlock(
                      context,
                      readerCtx,
                      block,
                      block.textAlign ?? TextAlign.center,
                      blockHighlights: widget.chapterHighlights?[chapterIndex]
                          ?.where((h) => h.blockIndex == blockIndex)
                          .toList(),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

int _hashListItems(List<ReaderBlock>? items) {
  if (items == null || items.isEmpty) return 0;
  return Object.hashAll(items.map((item) => Object.hash(item.text, item.type)));
}

@visibleForTesting
int hashListItemsForTest(List<ReaderBlock>? items) => _hashListItems(items);

class _PaginatedContentBody extends StatefulWidget {
  const _PaginatedContentBody({
    required this.metadata,
    required this.loadedChapters,
    required this.settings,
    required this.onTap,
    required this.initialPage,
    required this.initialParagraph,
    required this.initialPart,
    this.highlightQuery,
    this.chapterHighlights = const <int, List<TextHighlight>>{},
    this.blockTransformers,
    this.customColors,
    this.onLinkTap,
    this.onPageChanged,
    this.onPositionChanged,
    this.onEndReached,
    this.pageTurns,
  });

  final NormalizedBookMetadata metadata;
  final Map<int, ReaderChapter> loadedChapters;
  final ReaderSettings settings;
  final GestureTapUpCallback onTap;
  final int initialPage;
  final int initialParagraph;

  /// How much of the paragraph was read, from 0 to 1.
  final double initialPart;
  final String? highlightQuery;
  final Map<int, List<TextHighlight>> chapterHighlights;
  final List<BlockTransformer>? blockTransformers;
  final ReaderColors? customColors;
  final ValueChanged<String>? onLinkTap;
  final ValueChanged<int>? onPageChanged;
  final ReadingPlaceChanged? onPositionChanged;
  final VoidCallback? onEndReached;
  final Stream<int>? pageTurns;

  @override
  State<_PaginatedContentBody> createState() => _PaginatedContentBodyState();
}

class _PageContent {
  final int chapterIndex;
  final int blockStart;
  final int blockEnd;
  final bool showChapterTitle;
  final bool isCover;

  /// A paragraph can go on over several pages: how much of [blockStart] was shown
  /// before, and where this page ends (null: at the end of its last block).
  final double top;
  final double? height;

  /// [top] as a part of the height of [blockStart], from 0 to 1.
  final double topPart;

  const _PageContent({
    required this.chapterIndex,
    required this.blockStart,
    required this.blockEnd,
    this.top = 0,
    this.topPart = 0,
    this.height,
    this.showChapterTitle = false,
    this.isCover = false,
  });

  bool contains(int blockIndex) => !isCover && blockIndex >= blockStart && blockIndex < blockEnd;
}

class _PaginatedContentBodyState extends State<_PaginatedContentBody> {
  late PageController _pageController;
  late final TextPainter _reusablePainter;
  List<_PageContent>? _positionedPages;
  bool _disposed = false;
  bool? _usesTwoPageLayout;
  List<_PageContent> _pages = const [];
  // HG-6.1: layout cache — avoid recomputing pages when settings haven't changed
  String? _cacheKey;
  List<_PageContent> _cachedPages = const [];
  // MD-2.3: per-chapter pagination cache — survives chapter eviction+reload
  final Map<String, List<_PageContent>> _chapterPageCache = {};
  static const int _maxCachedChapters = 30;
  // ARC-11.2: block height cache — avoid recomputing _measureTextHeight
  final Map<int, double> _heightCache = {};

  // Loaded chapters that can be split into pages without freezing the screen.
  // The others count as still loading until their paragraphs are measured.
  Map<int, ReaderChapter> _readyChapters = const {};
  var _isMeasured = Expando<bool>();
  bool _isMeasuring = false;

  // Line heights of paragraphs that may have to be cut between two pages.
  final Map<int, List<double>> _lineCache = {};

  // What the measured heights depend on: they are measured again when it changes.
  String? _measuredFor;

  /// About 10 ms of text layout on a phone.
  static const int _lettersMeasuredAtOnce = 10000;
  StreamSubscription<int>? _pageTurnsSub;

  // What the reader sees now. Page numbers shift when chapters get loaded, so
  // the page is always found again from this position.
  late int _shownChapter = widget.initialPage;
  late int _shownParagraph = widget.initialParagraph;
  static const int _coverParagraph = -1;

  // How much of the shown paragraph lies before the shown page, by height. Not a
  // number of pages: another font or screen splits the paragraph anew.
  late double _shownPart = widget.initialPart;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _pageTurnsSub = widget.pageTurns?.listen(_turnPage);
    _reusablePainter = TextPainter(textDirection: TextDirection.ltr);
  }

  @override
  void didUpdateWidget(covariant _PaginatedContentBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loadedChapters != oldWidget.loadedChapters) {
      _cacheKey = null;
      _cachedPages = const [];
    }
    if (widget.initialPage != oldWidget.initialPage ||
        widget.initialParagraph != oldWidget.initialParagraph ||
        widget.initialPart != oldWidget.initialPart) {
      final isShown = _isShown(
        widget.initialPage,
        widget.initialParagraph,
        widget.initialPart,
      );
      if (!isShown) {
        _shownChapter = widget.initialPage;
        _shownParagraph = widget.initialParagraph;
        _shownPart = widget.initialPart;
        _showPositionAfterFrame();
      }
    }
  }

  int get _currentPage =>
      _pageController.hasClients ? _pageController.page?.round() ?? 0 : _pageController.initialPage;

  bool get _twoPageLayout =>
      _usesTwoPageLayout ?? (widget.settings.twoPageEnabled && context.canUseTwoPageMode);

  bool _isShown(int chapterIndex, int paragraphIndex, double part) {
    if (_pages.isEmpty || !_pageController.hasClients) return false;
    // The position this page has just reported.
    if (chapterIndex == _shownChapter && paragraphIndex == _shownParagraph) {
      return (part - _shownPart).abs() < 0.001;
    }
    // Further on in the paragraph may be the next page.
    if (part > 0) return false;
    return _currentPage ==
        _pageForSemanticPosition(
          chapterIndex: chapterIndex,
          paragraphIndex: paragraphIndex,
          useTwoPageLayout: _twoPageLayout,
        );
  }

  int _shownPage() {
    var page = _pageForSemanticPosition(
      chapterIndex: _shownChapter,
      paragraphIndex: _shownParagraph,
      useTwoPageLayout: false,
    );
    // The paragraph may go on over the next pages.
    while (page + 1 < _pages.length &&
        _pages[page + 1].chapterIndex == _shownChapter &&
        _pages[page + 1].blockStart == _shownParagraph &&
        _pages[page + 1].topPart > 0 &&
        _pages[page + 1].topPart <= _shownPart + 0.001) {
      page++;
    }
    return _twoPageLayout ? page ~/ 2 : page;
  }

  void _showPositionAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !_pageController.hasClients || _pages.isEmpty) return;
      final target = _shownPage();
      // No animation: it would report every page on the way as the current one.
      if (target != _currentPage) _pageController.jumpToPage(target);
    });
  }

  /// Keeps the text on the screen when the pages were split anew: a jump after the
  /// frame would show another page for a moment.
  void _keepPosition() {
    if (!_pageController.hasClients || _pageController.position.isScrollingNotifier.value) {
      _showPositionAfterFrame();
      return;
    }
    final target = _shownPage();
    if (target == _currentPage) return;
    // A new PageView: the old one keeps the length of the old pages until its next
    // layout and would cut the offset down to it.
    final old = _pageController;
    _pageController = PageController(initialPage: target);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _turnPage(int step) {
    if (!_pageController.hasClients || _pages.isEmpty) return;
    if (_isPreview) {
      // The pages of the chapter are not split yet, but the text goes on.
      final next = _pages[_twoPageLayout ? _currentPage * 2 : _currentPage].blockEnd;
      if (step < 0 || next >= widget.loadedChapters[_shownChapter]!.blocks.length) return;
      setState(() {
        _shownParagraph = next;
        _shownPart = 0;
        _cacheKey = null;
      });
      widget.onPositionChanged?.call(_shownChapter, _shownParagraph);
      return;
    }
    final pageCount = _twoPageLayout ? (_pages.length + 1) ~/ 2 : _pages.length;
    final target = (_currentPage + step).clamp(0, pageCount - 1);
    if (widget.settings.pageTurnAnimation == PageTurnAnimation.none ||
        MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(target);
      return;
    }
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
    );
  }

  void _handlePageChanged(int index, {required bool useTwoPageLayout}) {
    final pageIndex = useTwoPageLayout ? index * 2 : index;
    if (pageIndex >= _pages.length) return;
    final page = _pages[pageIndex];
    final isLoaded = _readyChapters[page.chapterIndex] != null;
    // A page of a chapter that is still loading must not reset the target.
    // A paragraph that goes on over the next page is on this one too: after a turn
    // back the place is the top of this page, not that paragraph.
    final isPlaceHere = page.contains(_shownParagraph) && _shownPage() == index;
    if (page.chapterIndex != _shownChapter || (isLoaded && !isPlaceHere)) {
      _shownChapter = page.chapterIndex;
      _shownParagraph = page.isCover ? _coverParagraph : page.blockStart;
    }
    if (isLoaded) {
      _shownPart = page.blockStart == _shownParagraph ? page.topPart : 0;
    }
    widget.onPageChanged?.call(_shownChapter);
    widget.onPositionChanged?.call(_shownChapter, _shownParagraph, part: _shownPart);
    final lastShown = useTwoPageLayout ? pageIndex + 1 : pageIndex;
    // The placeholder of a chapter that is still loading is not the end of the book.
    if (isLoaded &&
        page.chapterIndex == widget.metadata.chapterCount - 1 &&
        lastShown >= _pages.length - 1) {
      widget.onEndReached?.call();
    }
  }

  int _pageForSemanticPosition({
    required int chapterIndex,
    required int paragraphIndex,
    required bool useTwoPageLayout,
  }) {
    if (paragraphIndex == _coverParagraph && _pages.first.isCover) return 0;
    var targetPage = _pages.length - 1;
    for (var i = 0; i < _pages.length; i++) {
      final page = _pages[i];
      if (page.isCover || page.chapterIndex != chapterIndex) continue;
      targetPage = i;
      if (paragraphIndex >= page.blockStart && paragraphIndex < page.blockEnd) break;
    }
    return useTwoPageLayout ? targetPage ~/ 2 : targetPage;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_pageTurnsSub?.cancel());
    _reusablePainter.dispose();
    _pageController.dispose();
    _heightCache.clear();
    _chapterPageCache.clear();
    super.dispose();
  }

  void _updateReadyChapters(
    double availableHeight,
    double contentWidth,
    TextScaler textScaler,
    String layoutKey,
  ) {
    if (layoutKey != _measuredFor) {
      _measuredFor = layoutKey;
      _isMeasured = Expando<bool>();
      _heightCache.clear();
      _lineCache.clear();
      _chapterPageCache.clear();
    }
    // The chapter on the screen first, then its neighbours.
    final waiting = [
      for (final index in widget.loadedChapters.keys)
        if (_isMeasured[widget.loadedChapters[index]!] != true) index,
    ]..sort((a, b) => (a - _shownChapter).abs().compareTo((b - _shownChapter).abs()));
    var letters = 0;
    while (waiting.isNotEmpty) {
      final chapter = widget.loadedChapters[waiting.first]!;
      letters += chapter.blocks.fold(0, (sum, block) => sum + block.text.length);
      if (letters > _lettersMeasuredAtOnce) break;
      _isMeasured[chapter] = true;
      waiting.removeAt(0);
    }
    if (waiting.isEmpty) {
      _readyChapters = widget.loadedChapters;
      return;
    }
    _readyChapters = {...widget.loadedChapters}..removeWhere((index, _) => waiting.contains(index));
    if (!_isMeasuring) {
      final chapters = [for (final index in waiting) widget.loadedChapters[index]!];
      unawaited(_measureChapters(chapters, availableHeight, contentWidth, textScaler));
    }
  }

  /// Splits chapters into pages in short steps, so that frames are drawn in between.
  Future<void> _measureChapters(
    List<ReaderChapter> chapters,
    double availableHeight,
    double contentWidth,
    TextScaler textScaler,
  ) async {
    _isMeasuring = true;
    try {
      await _measureStepByStep(chapters, availableHeight, contentWidth, textScaler);
    } finally {
      _isMeasuring = false;
    }
    if (mounted) setState(() {});
  }

  Future<void> _measureStepByStep(
    List<ReaderChapter> chapters,
    double availableHeight,
    double contentWidth,
    TextScaler textScaler,
  ) async {
    final settings = widget.settings;
    final measuredFor = _measuredFor;
    final step = Stopwatch();
    measuring:
    for (final chapter in chapters) {
      for (final block in chapter.blocks) {
        if (!step.isRunning || step.elapsedMilliseconds >= 8) {
          await Future<void>.delayed(Duration.zero);
          if (_disposed) return;
          // Heights for the old layout are of no use.
          if (measuredFor != _measuredFor) break measuring;
          step
            ..reset()
            ..start();
        }
        _currentChapterForCss = chapter.index;
        final key = _blockHeightCacheKey(block, settings, contentWidth, textScaler);
        if (_heightCache.containsKey(key)) continue;
        final height = _estimateBlockHeight(block, settings, contentWidth, textScaler);
        _heightCache[key] = height;
        // Any paragraph may turn out to be the one between two pages.
        if (_hasPlainLines(block)) _lineCache[key] = _measuredLines();
      }
      _paginateSingleChapter(
        chapter.index,
        availableHeight,
        contentWidth,
        textScaler,
        measured: chapter,
      );
      _isMeasured[chapter] = true;
      // The neighbours are added together: each time all pages are put in a new order.
      if (chapter.index == _shownChapter && mounted) setState(() {});
    }
  }

  /// MD-2.3: paginate a single chapter, with per-chapter caching.
  List<_PageContent> _paginateSingleChapter(
    int chIdx,
    double availableHeight,
    double contentWidth,
    TextScaler textScaler, {
    ReaderChapter? measured,
  }) {
    _currentChapterForCss = chIdx;
    // The cache is emptied when anything but the height changes.
    final cacheKey = '${chIdx}_${availableHeight.toStringAsFixed(1)}';
    final cached = _chapterPageCache[cacheKey];
    if (cached != null) return cached;

    final settings = widget.settings;
    final chapter = measured ?? _readyChapters[chIdx];

    if (chapter == null && chIdx == _shownChapter && _shownParagraph >= 0) {
      final loaded = widget.loadedChapters[chIdx];
      if (loaded != null && _shownParagraph < loaded.blocks.length) {
        return [_previewPage(loaded, availableHeight, contentWidth, textScaler)];
      }
    }
    if (chapter == null || chapter.blocks.isEmpty) {
      // Not cached: the chapter may still be loading.
      return [_PageContent(chapterIndex: chIdx, blockStart: 0, blockEnd: 0)];
    }

    final titleHeight = _needsChapterTitle(chapter)
        ? _measureTitleHeight(chapter.title, settings, contentWidth, textScaler)
        : 0.0;
    final blockCount = chapter.blocks.length;
    final heights = [
      for (final block in chapter.blocks)
        _heightCache.putIfAbsent(
          _blockHeightCacheKey(block, settings, contentWidth, textScaler),
          () => _estimateBlockHeight(block, settings, contentWidth, textScaler),
        ),
    ];

    final parts = <_PageContent>[];
    var start = 0;
    for (var i = 1; i <= blockCount; i++) {
      if (i < blockCount && !chapter.blocks[i].pageBreakBefore) continue;
      parts.addAll(
        _cutIntoPages(
          chapter,
          start,
          i,
          heights,
          availableHeight,
          contentWidth,
          textScaler,
          startY: start == 0 ? titleHeight : 0,
        ),
      );
      start = i;
    }
    _chapterPageCache[cacheKey] = parts;
    _trimChapterCache();
    return parts;
  }

  /// The text from the shown paragraph on, while its chapter is being measured.
  _PageContent _previewPage(
    ReaderChapter chapter,
    double availableHeight,
    double contentWidth,
    TextScaler textScaler,
  ) {
    var end = _shownParagraph;
    var height = 0.0;
    while (end < chapter.blocks.length) {
      final block = chapter.blocks[end];
      height += _heightCache.putIfAbsent(
        _blockHeightCacheKey(block, widget.settings, contentWidth, textScaler),
        () => _estimateBlockHeight(block, widget.settings, contentWidth, textScaler),
      );
      if (height > availableHeight && end > _shownParagraph) break;
      end++;
    }
    return _PageContent(chapterIndex: chapter.index, blockStart: _shownParagraph, blockEnd: end);
  }

  /// The next page is not known yet: turning would skip the rest of the chapter.
  bool get _isPreview =>
      !_readyChapters.containsKey(_shownChapter) &&
      widget.loadedChapters.containsKey(_shownChapter);

  double _measureTitleHeight(String title, ReaderSettings s, double width, TextScaler textScaler) {
    _reusablePainter
      ..text = TextSpan(text: title, style: _chapterTitleStyle(_getReaderStyle(s), title))
      ..textScaler = textScaler
      ..layout(maxWidth: (width - 32).clamp(1.0, double.infinity));
    // The padding, rule and margin of _buildChapterTitle.
    return _reusablePainter.height + 42 + s.blockSpacing * 2;
  }

  bool _hasPlainLines(ReaderBlock block) => block.type == BlockType.paragraph;

  /// The painter still holds the lines of the paragraph that was measured last.
  List<double> _measuredLines() => [
    for (final line in _reusablePainter.computeLineMetrics()) line.height,
  ];

  /// Fills pages with the blocks from [start] to [end]. A paragraph that does not
  /// fit is cut between its lines, with at least two of them on either page.
  List<_PageContent> _cutIntoPages(
    ReaderChapter chapter,
    int start,
    int end,
    List<double> heights,
    double availableHeight,
    double contentWidth,
    TextScaler textScaler, {
    required double startY,
  }) {
    final settings = widget.settings;
    final blocks = chapter.blocks;
    // From the first block on; the title of the chapter is above it.
    final tops = <double>[];
    var y = startY;
    for (var i = start; i < end; i++) {
      if (i > start || i == 0) y += _gapAbove(blocks, i, settings);
      tops.add(y);
      y += heights[i];
    }
    double topOf(int i) => tops[i - start];
    // Spacing under the last paragraph may stay below the screen.
    double textEndOf(int i) => topOf(i) + math.max(0, heights[i] - settings.paragraphSpacing);

    final pages = <_PageContent>[];
    var first = start;
    var top = 0.0;
    while (true) {
      final limit = top + availableHeight;
      var over = first;
      while (over < end && textEndOf(over) <= limit) {
        over++;
      }

      double? cut; // Between two lines of the block [over].
      double? lastLine;
      if (over < end) {
        final block = blocks[over];
        final isTooTall = heights[over] - settings.paragraphSpacing > availableHeight;
        final canCut = isTooTall || !block.pageBreakInsideAvoid;
        // The page ends exactly at the cut: the blocks above must be as tall as measured.
        final isExact = !blocks.getRange(first, over).any((b) => !_isMeasuredExactly(b));
        if (canCut && _hasPlainLines(block) && (over == first || isExact)) {
          final lines = _lineCache.putIfAbsent(
            _blockHeightCacheKey(block, settings, contentWidth, textScaler),
            () {
              _estimateBlockHeight(block, settings, contentWidth, textScaler);
              return _measuredLines();
            },
          );
          var lineY = topOf(over);
          for (var line = 1; line < lines.length; line++) {
            lineY += lines[line - 1];
            if (lineY > limit) break;
            if (lineY <= top + 1) continue;
            lastLine = lineY;
            final isAlone = lines.length - line < 2 || (line < 2 && topOf(over) >= top);
            if (!isAlone) cut = lineY;
          }
        }
      }

      var next = over;
      if (cut == null && over < end) {
        // A heading stays with the text under it.
        while (next - 1 > first && _isHeading(blocks[next - 1])) {
          next--;
        }
        // Nothing else is on the page but the title of the chapter: that stays alone, or
        // a block taller than the page is cut where the page ends.
        if (next == first) {
          final isUnderTitle = topOf(first) > top + 1 && heights[first] <= availableHeight;
          cut = lastLine ?? (isUnderTitle ? topOf(first) : limit);
        }
      }
      pages.add(
        _PageContent(
          chapterIndex: chapter.index,
          blockStart: first,
          blockEnd: cut == null ? next : over + 1,
          top: first == start && top == 0 ? 0 : top - topOf(first),
          topPart: top > topOf(first) ? (top - topOf(first)) / heights[first] : 0,
          height: cut == null ? null : cut - top,
        ),
      );
      if (cut == null && next >= end) return pages;
      first = cut == null ? next : over;
      top = cut ?? topOf(next);
    }
  }

  bool _isHeading(ReaderBlock block) =>
      block.type == BlockType.heading || block.type == BlockType.subtitle;

  static const _italicBlocks = {
    BlockType.subtitle,
    BlockType.epigraph,
    BlockType.poem,
    BlockType.cite,
    BlockType.quote,
    BlockType.textAuthor,
  };

  bool _isMeasuredExactly(ReaderBlock block) =>
      _hasPlainLines(block) ||
      _isHeading(block) ||
      _italicBlocks.contains(block.type) ||
      block.type == BlockType.separator;

  int _blockHeightCacheKey(
    ReaderBlock block,
    ReaderSettings settings,
    double contentWidth,
    TextScaler textScaler,
  ) {
    return Object.hashAll([
      block.text,
      block.type,
      block.headingLevel,
      block.textIndent,
      block.textAlign,
      block.hasEmptyLine,
      block.fontSize,
      block.richSpans,
      _hashListItems(block.listItems),
      block.tableRows,
      block.imageCaption,
      block.imageUrl,
      _hasInitial(block, settings),
      settings.fontSize,
      settings.lineHeight,
      settings.noteFontSize,
      settings.font,
      settings.fontWeightDelta,
      settings.letterSpacing,
      settings.wordSpacing,
      settings.textDirection,
      settings.hyphenation,
      settings.paragraphIndentMode,
      settings.paragraphFirstLineIndent,
      settings.ignoreBookIndent,
      settings.customCss,
      settings.paragraphSpacing,
      settings.showImages,
      settings.imageWidth,
      contentWidth,
      textScaler,
    ]);
  }

  /// Evict oldest entries when cache exceeds limit.
  void _trimChapterCache() {
    while (_chapterPageCache.length > _maxCachedChapters) {
      _chapterPageCache.remove(_chapterPageCache.keys.first);
    }
  }

  List<_PageContent> _paginateContent(
    double availableHeight,
    double contentWidth,
    TextScaler textScaler,
  ) {
    final pages = <_PageContent>[];
    final hasCover = _hasCoverPage(widget.metadata, widget.loadedChapters[0]);
    if (hasCover) {
      pages.add(const _PageContent(chapterIndex: 0, blockStart: 0, blockEnd: 0, isCover: true));
    }

    // MD-2.3: use per-chapter cache for each chapter
    for (int chIdx = 0; chIdx < widget.metadata.chapterCount; chIdx++) {
      final chapterPages = _paginateSingleChapter(
        chIdx,
        availableHeight,
        contentWidth,
        textScaler,
      );
      for (final p in chapterPages) {
        pages.add(
          _PageContent(
            chapterIndex: p.chapterIndex,
            blockStart: p.blockStart,
            blockEnd: p.blockEnd,
            isCover: p.isCover,
            top: p.top,
            topPart: p.topPart,
            height: p.height,
            showChapterTitle: p.blockStart == 0 && identical(p, chapterPages.first),
          ),
        );
      }
    }
    return pages;
  }

  /// MD-2.1: Estimate block height using layout-engine measurement.
  /// Now delegates to [_measureBlockHeight] for accurate rich-text + hyphenation.
  double _estimateBlockHeight(
    ReaderBlock block,
    ReaderSettings settings,
    double width,
    TextScaler textScaler,
  ) {
    final ps = settings.blockSpacing;
    final colors =
        widget.customColors ??
        ReaderColors.forThemeWithContext(
          settings.theme,
          MediaQuery.platformBrightnessOf(context),
        );

    switch (block.type) {
      case BlockType.heading:
        final level = block.headingLevel ?? 2;
        final heading =
            _readerTextStyle(
              settings,
              colors,
              embeddedFontFamily: _embeddedFontFamily(widget.metadata),
            ).copyWith(
              fontSize: settings.fontSize * _headingScale(level),
              fontWeight: FontWeight.bold,
            );
        final size = fittingFontSize(block.text, heading, width, textScaler);
        final h = _measureBlockHeight(
          block,
          settings,
          colors,
          width,
          textScaler,
          fontScale: size / settings.fontSize,
        );
        return h + ps;
      case BlockType.subtitle:
        return _measureBlockHeight(block, settings, colors, width, textScaler) + ps * 3;
      case BlockType.epigraph:
        return _measureBlockHeight(block, settings, colors, width - settings.margin, textScaler);
      case BlockType.poem:
        return _measureBlockHeight(
          block,
          settings,
          colors,
          width - settings.margin * 1.5,
          textScaler,
        );
      case BlockType.cite:
        return _measureBlockHeight(block, settings, colors, width - 39, textScaler);
      case BlockType.textAuthor:
        return _measureBlockHeight(
              ReaderBlock(index: block.index, text: '— ${block.text}', type: block.type),
              settings,
              colors,
              width - settings.margin,
              textScaler,
              fontScale: 0.9,
            ) +
            ps * 0.25;
      case BlockType.quote:
        return _measureBlockHeight(block, settings, colors, width - 31, textScaler);
      case BlockType.separator:
        if (block.hasEmptyLine) return ps;
        return ps * 4 + textScaler.scale(settings.fontSize) * settings.lineHeight;
      case BlockType.image:
        if (!settings.showImages) return 0;
        if (block.imageUrl == null || block.imageUrl!.isEmpty) {
          return _measureBlockHeight(block, settings, colors, width, textScaler, fontScale: 0.85) +
              ps;
        }
        final natural = imageSizeOf(block.imageUrl!);
        final viewport = MediaQuery.sizeOf(context);
        final imgWidth = (width * settings.imageWidth).clamp(math.min(50.0, width), width);
        final double imgHeight;
        if (natural == null || natural.isEmpty) {
          imgHeight = (imgWidth / 1.4).clamp(math.min(80.0, width * 0.7), width * 0.7) + ps * 2;
        } else {
          // The limits of _buildReaderBlock.
          final fit = [
            1.0,
            math.min(width, viewport.width * settings.imageWidth) / natural.width,
            viewport.height * 0.7 * settings.imageWidth / natural.height,
          ].reduce(math.min);
          imgHeight = natural.height * fit + ps * 2;
        }
        if (block.imageCaption != null && block.imageCaption!.isNotEmpty) {
          final capBlock = ReaderBlock(
            text: block.imageCaption!,
            index: block.index,
          );
          return imgHeight +
              _measureBlockHeight(
                capBlock,
                settings,
                colors,
                width - settings.margin,
                textScaler,
                fontScale: 0.8,
              ) +
              ps;
        }
        return imgHeight;
      case BlockType.footnote:
        final noteFs = settings.noteFontSize ?? settings.fontSize;
        return _measureBlockHeight(
              block,
              settings,
              colors,
              width,
              textScaler,
              fontScale: noteFs / settings.fontSize,
            ) +
            ps;
      case BlockType.table:
        final rows = block.tableRows?.length ?? 0;
        return (rows * settings.fontSize * settings.lineHeight * 1.3) + ps * 2 + 16;
      case BlockType.list:
        var totalHeight = ps + 8.0;
        for (final item in block.listItems ?? <ReaderBlock>[]) {
          totalHeight += _measureBlockHeight(item, settings, colors, width - 32, textScaler) + 4;
        }
        return totalHeight;
      case BlockType.listItem:
        return _measureBlockHeight(block, settings, colors, width - settings.margin, textScaler) +
            ps * 0.5;
      case BlockType.preformatted:
        return _measureBlockHeight(block, settings, colors, width, textScaler) + ps;
      case BlockType.paragraph:
        return _measureBlockHeight(
              block,
              settings,
              colors,
              width,
              textScaler,
              firstLineIndent: _firstLineIndent(block, settings),
            ) +
            settings.paragraphGap;
    }
  }

  /// MD-2.1: Measure block height matching actual render output.
  /// Uses richSpans, locale (hyphenation), and text direction so pagination
  /// matches what the Text widget produces.
  double _measureBlockHeight(
    ReaderBlock block,
    ReaderSettings s,
    ReaderColors colors,
    double maxWidth,
    TextScaler textScaler, {
    double firstLineIndent = 0,
    double? fontScale,
  }) {
    final locale = _hyphenationLocale(s.hyphenation, widget.metadata);
    final dir = switch (s.textDirection) {
      ReaderTextDirection.rtl => TextDirection.rtl,
      ReaderTextDirection.auto when _bookTextDirection(widget.metadata) == 'rtl' =>
        TextDirection.rtl,
      _ => TextDirection.ltr,
    };
    TextSpan textSpan;

    final effectiveFontScale = fontScale ?? _blockFontScale(block);
    final embFont = _embeddedFontFamily(widget.metadata);
    // As the block is drawn: plain paragraphs take the size of the reader's CSS.
    final base = _readerTextStyle(s, colors, embeddedFontFamily: embFont);
    final textStyle = base.copyWith(
      fontSize:
          block.fontSize ?? (effectiveFontScale == 1 ? null : s.fontSize * effectiveFontScale),
      fontWeight: block.type == BlockType.heading ? FontWeight.bold : null,
      fontStyle: _italicBlocks.contains(block.type) ? FontStyle.italic : null,
    );
    final richSpans = _spansWithInitial(block, s);
    if (richSpans != null && richSpans.isNotEmpty) {
      final spans = _readerRichTextSpans(
        richSpans,
        textStyle,
        colors,
        forMeasurement: true,
        applyBookColors: _applyBookColors(s, MediaQuery.platformBrightnessOf(context)),
      );
      textSpan = TextSpan(children: spans);
    } else if (s.bionicReading) {
      textSpan = TextSpan(children: _bionicReadingSpans(block.text, textStyle));
    } else {
      textSpan = TextSpan(text: block.text, style: textStyle);
    }

    if (firstLineIndent > 0) {
      textSpan = TextSpan(
        children: [
          WidgetSpan(child: SizedBox(width: firstLineIndent)),
          textSpan,
        ],
      );
    }
    _reusablePainter
      ..text = textSpan
      ..textDirection = dir
      ..locale = locale
      ..textScaler = textScaler;
    if (firstLineIndent > 0) {
      _reusablePainter.setPlaceholderDimensions([
        PlaceholderDimensions(
          size: Size(firstLineIndent, 0),
          alignment: PlaceholderAlignment.bottom,
        ),
      ]);
    }
    _reusablePainter.layout(maxWidth: maxWidth);
    return _reusablePainter.height;
  }

  double _blockFontScale(ReaderBlock block) {
    if (block.type == BlockType.heading) {
      final level = block.headingLevel ?? 2;
      return _headingScale(level);
    }
    if (block.type == BlockType.subtitle) {
      return 1.1;
    }
    if (block.type == BlockType.epigraph) {
      return 0.95;
    }
    if (block.type == BlockType.footnote) return 0.85;

    if (block.type == BlockType.textAuthor) return 0.9;
    if (block.type == BlockType.preformatted) {
      return 0.9;
    }
    return 1.0;
  }

  Widget _buildPaginatedPage(int index, BuildContext context) {
    final page = _pages[index];
    final settings = widget.settings;
    // LW-10.2: set current chapter for per-chapter CSS
    _currentChapterForCss = page.chapterIndex;
    final style = _getReaderStyle(settings);

    if (page.isCover) {
      return SafeArea(
        key: ValueKey('page-$index'),
        top: false,
        bottom: false,
        child: Directionality(
          textDirection: _readerTextDirection(
            settings.textDirection,
            context,
            bookTextDirection: _bookTextDirection(widget.metadata),
          ),
          child: _buildCoverPage(widget.metadata.coverUrl!, settings, style, context),
        ),
      );
    }

    final chapter =
        _readyChapters[page.chapterIndex] ??
        (page.blockEnd > 0 ? widget.loadedChapters[page.chapterIndex] : null);
    final baseAlign = _resolveTextAlign(settings.textAlign);
    final isAsInBook = settings.textAlign == ReaderTextAlign.asInBook;
    final chapterHighlights = widget.chapterHighlights[page.chapterIndex];

    if (chapter == null) {
      return _readerLoadingPlaceholder(
        settings,
        page.chapterIndex,
        widget.metadata.chapterTitles,
        _getReaderStyle(settings),
      );
    }

    final ctx = _ctx(settings);
    final content = <Widget>[];

    if (page.showChapterTitle && _needsChapterTitle(chapter)) {
      content.add(
        _buildChapterTitle(
          ctx,
          chapter.title,
          style,
          baseAlign,
          settings.blockSpacing,
        ),
      );
    }

    for (int i = page.blockStart; i < page.blockEnd && i < chapter.blocks.length; i++) {
      var block = chapter.blocks[i];
      if (widget.blockTransformers != null) {
        for (final t in widget.blockTransformers!) {
          final transformed = t(block);
          if (transformed == null) break;
          block = transformed;
        }
      }
      // Add spacing between consecutive blocks (except after first block)
      if (i > page.blockStart || (i == 0 && page.top == 0)) {
        final gap = _gapAbove(chapter.blocks, i, settings);
        if (gap > 0) content.add(SizedBox(height: gap));
      }
      content.add(
        BlockPlace(
          chapter: page.chapterIndex,
          block: i,
          child: _buildReaderBlock(
            context,
            ctx,
            block,
            isAsInBook
                ? _resolveTextAlign(settings.textAlign, blockAlign: block.textAlign)
                : baseAlign,
            blockHighlights: chapterHighlights?.where((h) => h.blockIndex == i).toList(),
          ),
        ),
      );
    }

    final margin = _effectiveMargin(
      settings,
      settings.mode,
      screenWidth: MediaQuery.sizeOf(context).width,
    );
    // The side margins are inside the clip: hyphens hang over the text edge.
    final Widget body = Padding(
      padding: EdgeInsets.only(left: margin.left, right: margin.right),
      child: Column(
        // A short title is in the middle of the page, not of its own width.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      ),
    );
    return SafeArea(
      key: ValueKey('page-$index'),
      top: false,
      bottom: false,
      child: Directionality(
        textDirection: _readerTextDirection(
          settings.textDirection,
          context,
          bookTextDirection: _bookTextDirection(widget.metadata),
        ),
        child: Padding(
          padding: EdgeInsets.only(top: margin.top, bottom: margin.bottom),
          child: page.top == 0 && page.height == null
              // A page that is a little taller than measured stays reachable.
              ? SingleChildScrollView(child: body)
              : Align(
                  alignment: Alignment.topCenter,
                  child: ClipRect(
                    child: SizedBox(
                      height: page.height,
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: Transform.translate(offset: Offset(0, -page.top), child: body),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  ReaderCtx _ctx(ReaderSettings settings) {
    return ReaderCtx(
      settings: settings,
      customColors: widget.customColors,
      highlightQuery: widget.highlightQuery,
      brightness: MediaQuery.platformBrightnessOf(context),
      onLinkTap: widget.onLinkTap,
      hyphenationLocale: _hyphenationLocale(settings.hyphenation, widget.metadata),
      embeddedFontFamily: _embeddedFontFamily(widget.metadata),
    );
  }

  TextStyle _getReaderStyle(ReaderSettings settings) {
    return _readerTextStyle(
      settings,
      widget.customColors ??
          ReaderColors.forThemeWithContext(
            settings.theme,
            MediaQuery.platformBrightnessOf(context),
          ),
      embeddedFontFamily: _embeddedFontFamily(widget.metadata),
    );
  }

  Widget _buildTwoPage(int index, BuildContext context) {
    final leftIndex = index * 2;
    final rightIndex = index * 2 + 1;
    return Directionality(
      textDirection: _readerTextDirection(
        widget.settings.textDirection,
        context,
        bookTextDirection: _bookTextDirection(widget.metadata),
      ),
      child: Row(
        children: [
          Expanded(
            child: leftIndex < _pages.length
                ? _buildPaginatedPage(leftIndex, context)
                : const SizedBox.shrink(),
          ),
          Container(
            width: 1,
            color: _getReaderStyle(widget.settings).color?.withValues(alpha: 0.1),
          ),
          Expanded(
            child: rightIndex < _pages.length
                ? _buildPaginatedPage(rightIndex, context)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final layoutMargin = _effectiveMargin(
          widget.settings,
          widget.settings.mode,
          screenWidth: constraints.maxWidth,
        );
        // The page body applies this Padding at render time, so pagination
        // must measure the child constraints after the same inset.
        final availableHeight = constraints.maxHeight - layoutMargin.vertical;
        final contentWidth = constraints.maxWidth - layoutMargin.horizontal;
        final safeAvailableHeight = availableHeight > 1.0 ? availableHeight : 1.0;
        final safeContentWidth = contentWidth > 1.0 ? contentWidth : 1.0;
        // HG-6.1: check layout cache
        final s = widget.settings;
        final textScaler = MediaQuery.textScalerOf(context);
        final useTwoPageLayout = shouldUseTwoPageReaderLayout(
          preferenceEnabled: s.twoPageEnabled,
          deviceSupportsTwoPageMode: context.canUseTwoPageMode,
          contentWidth: safeContentWidth,
          scaledFontSize: textScaler.scale(s.fontSize),
        );
        _usesTwoPageLayout = useTwoPageLayout;
        // Each spread page is rendered in half the available width, after the
        // divider is reserved, so paginate using that actual child width.
        final pageContentWidth = useTwoPageLayout
            ? ((safeContentWidth - 1) / 2).clamp(1.0, safeContentWidth)
            : safeContentWidth;
        // Pictures are limited by the height of the screen.
        final layoutKey =
            '${_textLayoutKey(s, pageContentWidth, textScaler)}_${MediaQuery.sizeOf(context).height}';
        _updateReadyChapters(safeAvailableHeight, pageContentWidth, textScaler, layoutKey);
        final key =
            '${layoutKey}_${useTwoPageLayout}_${safeAvailableHeight.toStringAsFixed(1)}_'
            '${_readyChapters.length}';
        if (key == _cacheKey && _cachedPages.isNotEmpty) {
          _pages = _cachedPages;
        } else {
          _pages = _paginateContent(safeAvailableHeight, pageContentWidth, textScaler);
          _cacheKey = key;
          _cachedPages = _pages;
        }
        final pageCount = _pages.length;
        if (pageCount == 0) {
          return const SizedBox.shrink();
        }
        final effectivePageCount = useTwoPageLayout ? ((pageCount + 1) ~/ 2) : pageCount;

        if (!identical(_pages, _positionedPages)) {
          _positionedPages = _pages;
          _keepPosition();
        }

        Widget itemBuilder(BuildContext context, int index) {
          if (useTwoPageLayout) {
            return _buildTwoPage(index, context);
          }
          return index < _pages.length
              ? _buildPaginatedPage(index, context)
              : const SizedBox.shrink();
        }

        final anim = widget.settings.pageTurnAnimation;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final useSwitcher =
            !reduceMotion &&
            (anim == PageTurnAnimation.fade ||
                anim == PageTurnAnimation.curl ||
                anim == PageTurnAnimation.stack);
        final switcherDuration = anim == PageTurnAnimation.curl ? 350 : 250;
        final physics = anim == PageTurnAnimation.none || _isPreview
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics();

        final Widget pageContent = Directionality(
          textDirection: _readerTextDirection(
            s.textDirection,
            context,
            bookTextDirection: _bookTextDirection(widget.metadata),
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: widget.onTap,
            child: PageView.builder(
              key: ObjectKey(_pageController),
              controller: _pageController,
              physics: physics,
              padEnds: false,
              itemCount: effectivePageCount,
              onPageChanged: (index) =>
                  _handlePageChanged(index, useTwoPageLayout: useTwoPageLayout),
              itemBuilder: useSwitcher
                  ? (context, index) {
                      final child = itemBuilder(context, index);
                      // LW-2.1: 3D page curl with shadow gradient
                      if (anim == PageTurnAnimation.curl) {
                        return AnimatedSwitcher(
                          duration: Duration(milliseconds: switcherDuration),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) {
                            return AnimatedBuilder(
                              animation: animation,
                              child: child,
                              builder: (context, child) {
                                final t = animation.value;
                                final rotation = (1 - t) * 0.4;
                                final opacity = t.clamp(0.0, 1.0);
                                // Shadow peaks mid-animation
                                final shadowAlpha = (0.3 * (t * (1 - t)) * 4).clamp(0.0, 0.3);
                                return Stack(
                                  children: [
                                    Transform(
                                      alignment: Alignment.centerRight,
                                      transform: Matrix4.identity()
                                        ..setEntry(3, 2, 0.002)
                                        ..rotateY(-rotation),
                                      child: Opacity(
                                        opacity: opacity,
                                        child: child,
                                      ),
                                    ),
                                    // Shadow gradient on curling page leading edge
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              end: Alignment.center,
                                              colors: [
                                                Colors.black.withValues(alpha: shadowAlpha),
                                                Colors.transparent,
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                          child: child,
                        );
                      }
                      // LW-2.2: Stack animation — new page slides over from right with shadow
                      if (anim == PageTurnAnimation.stack) {
                        return AnimatedSwitcher(
                          duration: Duration(milliseconds: switcherDuration),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) {
                            return AnimatedBuilder(
                              animation: animation,
                              child: child,
                              builder: (context, child) {
                                final t = animation.value;
                                return Stack(
                                  children: [
                                    child!,
                                    // Shadow gradient on leading edge of incoming page
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              end: Alignment.center,
                                              colors: [
                                                Colors.black.withValues(alpha: 0.25 * (1 - t)),
                                                Colors.transparent,
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                          child: child,
                        );
                      }
                      return AnimatedSwitcher(
                        duration: Duration(milliseconds: switcherDuration),
                        switchInCurve: Curves.easeInOut,
                        switchOutCurve: Curves.easeInOut,
                        child: child,
                      );
                    }
                  : itemBuilder,
            ),
          ),
        );

        if (widget.settings.perceptionExpander || widget.settings.horizontalLimiter) {
          return Stack(
            children: [
              pageContent,
              ..._readerOverlays(
                widget.settings,
                _getReaderStyle(widget.settings).color ?? Colors.black,
                MediaQuery.sizeOf(context).height,
              ),
            ],
          );
        }
        return pageContent;
      },
    );
  }
}

class _SmoothScrollBehavior extends ScrollBehavior {
  const _SmoothScrollBehavior({this.inertia = ScrollInertia.medium});
  final ScrollInertia inertia;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (inertia == ScrollInertia.none) {
      return const ClampingScrollPhysics();
    }
    return switch (platform) {
      TargetPlatform.android ||
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.fuchsia ||
      TargetPlatform.linux => const ClampingScrollPhysics(),
      TargetPlatform.iOS => const BouncingScrollPhysics(),
    };
  }
}

/// LW-8.1: Fixed-layout EPUB — each spine item is a full-screen page.
/// ponytail: image pages full-screen, text pages centered. No absolute
/// positioning, no SVG — add when test corpus includes those features.
class _FixedLayoutBody extends StatefulWidget {
  const _FixedLayoutBody({
    required this.metadata,
    required this.loadedChapters,
    required this.settings,
    required this.initialPage,
    this.onTap,
    this.onPageChanged,
    this.onEndReached,
    this.pageTurns,
  });

  final NormalizedBookMetadata metadata;
  final Map<int, ReaderChapter> loadedChapters;
  final ReaderSettings settings;
  final int initialPage;
  final void Function(TapUpDetails)? onTap;
  final void Function(int page)? onPageChanged;
  final VoidCallback? onEndReached;
  final Stream<int>? pageTurns;

  @override
  State<_FixedLayoutBody> createState() => _FixedLayoutBodyState();
}

class _FixedLayoutBodyState extends State<_FixedLayoutBody> {
  late final PageController _pageController;
  StreamSubscription<int>? _pageTurnsSub;

  int _clampPage(int page) {
    final chapterCount = widget.metadata.chapterCount;
    if (chapterCount <= 0) return 0;
    return page.clamp(0, chapterCount - 1);
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _clampPage(widget.initialPage));
    _pageTurnsSub = widget.pageTurns?.listen((step) {
      if (!_pageController.hasClients) return;
      final page = (_pageController.page?.round() ?? 0) + step;
      // A book of one page has no page to turn to.
      if (page >= widget.metadata.chapterCount) widget.onEndReached?.call();
      _pageController.jumpToPage(_clampPage(page));
    });
  }

  @override
  void didUpdateWidget(covariant _FixedLayoutBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialPage == oldWidget.initialPage) return;

    final targetPage = _clampPage(widget.initialPage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) {
        _pageController.jumpToPage(targetPage);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_pageTurnsSub?.cancel());
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: _readerTextDirection(
        widget.settings.textDirection,
        context,
        bookTextDirection: _bookTextDirection(widget.metadata),
      ),
      child: PageView.builder(
        controller: _pageController,
        onPageChanged: (page) {
          widget.onPageChanged?.call(page);
          if (page == widget.metadata.chapterCount - 1) widget.onEndReached?.call();
        },
        itemCount: widget.metadata.chapterCount,
        itemBuilder: (_, index) {
          final chapter = widget.loadedChapters[index];
          if (chapter == null) return const SizedBox.shrink();

          final imgBlocks = chapter.blocks
              .where((b) => b.type == BlockType.image && b.imageUrl != null)
              .toList();
          if (imgBlocks.isNotEmpty) {
            return _imagePage(imgBlocks.first.imageUrl!, context);
          }
          return _textPage(chapter, theme, context);
        },
      ),
    );
  }

  Widget _imagePage(String url, BuildContext context) {
    return GestureDetector(
      onTapUp: widget.onTap,
      child: InteractiveViewer(
        child: Center(
          child: _loadImage(url, BoxFit.contain),
        ),
      ),
    );
  }

  Widget _textPage(ReaderChapter chapter, ThemeData theme, BuildContext context) {
    final textColor = theme.brightness == Brightness.dark ? Colors.white : Colors.black;
    return GestureDetector(
      onTapUp: widget.onTap,
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (chapter.title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Semantics(
                      header: true,
                      child: Text(
                        chapter.title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                    ),
                  ),
                ...chapter.blocks.where((b) => b.text.isNotEmpty).map((b) {
                  final style = b.type == BlockType.heading
                      ? TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        )
                      : TextStyle(fontSize: 14, color: textColor);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: b.type == BlockType.heading
                        ? Semantics(header: true, child: Text(b.text, style: style))
                        : Text(b.text, style: style),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _loadImage(String url, BoxFit fit) {
    final cacheWidth = (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
        .round();
    final uri = Uri.tryParse(url);
    if (uri != null && uri.scheme == 'data') {
      final separator = url.indexOf(',');
      if (separator > 0 && url.substring(0, separator).toLowerCase().contains(';base64')) {
        try {
          return Image.memory(
            cachedBase64Decode(url),
            fit: fit,
            cacheWidth: cacheWidth,
            errorBuilder: (_, _, _) => const Icon(
              Icons.broken_image,
              size: 64,
              color: Colors.white,
            ),
          );
        } on FormatException {
          return const Icon(Icons.broken_image, size: 64, color: Colors.white);
        }
      }
    }
    if (uri != null && uri.scheme == 'file') {
      return Image.file(
        File(uri.path),
        fit: fit,
        cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image, size: 64, color: Colors.white),
      );
    }
    if (uri == null || !uri.isAbsolute) {
      return Image.file(
        File(url),
        fit: fit,
        cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image, size: 64, color: Colors.white),
      );
    }
    return const Icon(Icons.broken_image, size: 64, color: Colors.white);
  }
}

// LW-3.1: speed-reading mode — one word at a time
class _RsvpModeBody extends StatefulWidget {
  const _RsvpModeBody({
    required this.onTap,
    required this.metadata,
    required this.loadedChapters,
    required this.settings,
    required this.initialChapterIndex,
    required this.initialParagraphIndex,
    this.customColors,
    this.onPageChanged,
    this.onPositionChanged,
  });

  final void Function(TapUpDetails) onTap;
  final NormalizedBookMetadata metadata;
  final Map<int, ReaderChapter> loadedChapters;
  final ReaderSettings settings;
  final int initialChapterIndex;
  final int initialParagraphIndex;
  final ReaderColors? customColors;
  final ValueChanged<int>? onPageChanged;
  final ReadingPlaceChanged? onPositionChanged;

  @override
  State<_RsvpModeBody> createState() => _RsvpModeBodyState();
}

class _RsvpModeBodyState extends State<_RsvpModeBody> {
  List<String> _words = [];
  // Where the words of every paragraph begin.
  List<({int chapter, int block, int start})> _blocks = [];
  int _wordIndex = 0;
  late (int, int) _place = (widget.initialChapterIndex, widget.initialParagraphIndex);
  bool _playing = false;
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  bool get _isReady => _words.isNotEmpty && widget.loadedChapters.containsKey(_place.$1);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        if (_playing) _togglePlay();
      },
    );
    _buildWords();
    _wordIndex = _firstWordAt(_place);
  }

  @override
  void didUpdateWidget(_RsvpModeBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final place = (widget.initialChapterIndex, widget.initialParagraphIndex);
    final isJump =
        place != (oldWidget.initialChapterIndex, oldWidget.initialParagraphIndex) &&
        place != _place;
    final isReloaded = oldWidget.loadedChapters != widget.loadedChapters;
    if (!isJump && !isReloaded) return;
    final wordInBlock = isJump ? 0 : math.max(_wordIndex - _firstWordAt(_place), 0);
    if (isJump) _place = place;
    if (isReloaded) _buildWords();
    _wordIndex = math.min(_firstWordAt(_place) + wordInBlock, math.max(_words.length - 1, 0));
  }

  void _buildWords() {
    _words = [];
    _blocks = [];
    for (final chapter in widget.loadedChapters.keys.toList()..sort()) {
      for (final (block, content) in widget.loadedChapters[chapter]!.blocks.indexed) {
        final text = content.text.trim();
        if (text.isEmpty) continue;
        _blocks.add((chapter: chapter, block: block, start: _words.length));
        _words.addAll(text.split(_wordSplitRegex));
      }
    }
  }

  int _firstWordAt((int, int) place) {
    for (final b in _blocks) {
      if (b.chapter > place.$1 || b.chapter == place.$1 && b.block >= place.$2) return b.start;
    }
    return math.max(_words.length - 1, 0);
  }

  void _showWord(int index) {
    setState(() => _wordIndex = index);
    final block = _blocks.lastWhere((b) => b.start <= index);
    final place = (block.chapter, block.block);
    if (place == _place) return;
    final isNewChapter = place.$1 != _place.$1;
    _place = place;
    widget.onPositionChanged?.call(place.$1, place.$2);
    if (isNewChapter) widget.onPageChanged?.call(place.$1);
  }

  void _togglePlay() {
    if (!_isReady) return;
    if (_playing) {
      _timer?.cancel();
      _timer = null;
      setState(() => _playing = false);
    } else {
      setState(() => _playing = true);
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    final interval = Duration(milliseconds: (60000 / widget.settings.rsvpWpm).round());
    _timer = Timer.periodic(interval, (_) {
      if (!mounted) return;
      if (_wordIndex < _words.length - 1) {
        _showWord(_wordIndex + 1);
      } else {
        _timer?.cancel();
        _timer = null;
        setState(() => _playing = false);
      }
    });
  }

  void _skip(int delta) {
    if (!_isReady) return;
    _showWord((_wordIndex + delta).clamp(0, _words.length - 1));
    if (_playing) _startTimer();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final colors =
        widget.customColors ??
        ReaderColors.forThemeWithContext(s.theme, MediaQuery.platformBrightnessOf(context));
    final word = _isReady ? _words[_wordIndex] : '';
    // Counted in the chapter: the loaded part of the book changes on the way.
    final chapterStart = _firstWordAt((_place.$1, 0));
    final next = _blocks.where((b) => b.chapter > _place.$1).firstOrNull;
    final chapterWords = _isReady ? (next?.start ?? _words.length) - chapterStart : 0;
    final displayedWordIndex = _isReady ? _wordIndex - chapterStart + 1 : 0;
    final progress = chapterWords > 0 ? (displayedWordIndex / chapterWords).clamp(0.0, 1.0) : 0.0;

    return ColoredBox(
      color: colors.scaffold,
      child: SafeArea(
        child: Column(
          children: [
            // Progress bar
            LinearProgressIndicator(
              value: progress,
              minHeight: 2,
              backgroundColor: colors.text.withValues(alpha: 0.1),
              valueColor: AlwaysStoppedAnimation(colors.text.withValues(alpha: 0.4)),
            ),
            // Word display
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // The panel with the other modes opens only on a pause.
                onTapUp: (details) => _playing ? _togglePlay() : widget.onTap(details),
                onLongPress: () => _skip(-10),
                onHorizontalDragEnd: (details) {
                  final dx = details.primaryVelocity ?? 0;
                  _skip(dx < 0 ? 10 : -10);
                },
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      word,
                      semanticsLabel: spokenText(word),
                      style: TextStyle(
                        fontSize: s.fontSize * 1.8,
                        height: 1.3,
                        color: colors.text,
                        fontFamily: s.font.fontFamily,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
            // Controls
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.skip_previous),
                    color: colors.text.withValues(alpha: 0.6),
                    tooltip: 'На 10 слов назад',
                    onPressed: () => _skip(-10),
                  ),
                  const SizedBox(width: 16),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.text.withValues(alpha: 0.15),
                    ),
                    child: IconButton(
                      icon: Icon(_playing ? Icons.pause : Icons.play_arrow, size: 32),
                      color: colors.text,
                      tooltip: _playing ? 'Пауза' : 'Читать',
                      onPressed: _togglePlay,
                    ),
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    icon: const Icon(Icons.skip_next),
                    color: colors.text.withValues(alpha: 0.6),
                    tooltip: 'На 10 слов вперёд',
                    onPressed: () => _skip(10),
                  ),
                ],
              ),
            ),
            // WPM label
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                '${s.rsvpWpm} сл/мин  ·  $displayedWordIndex/$chapterWords',
                style: TextStyle(
                  color: colors.text.withValues(alpha: 0.4),
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
