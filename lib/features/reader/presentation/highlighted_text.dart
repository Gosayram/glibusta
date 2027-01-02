import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../data/highlight_decoration.dart';
import '../data/parsers/normalized_book.dart';

final _indents = <double, WidgetSpan>{};

/// The same span for the same width: with a new widget inside, Flutter takes an unchanged
/// text for another one and drops the handles of the selection in it.
WidgetSpan firstLineIndentSpan(double width) =>
    _indents[width] ??= WidgetSpan(child: SizedBox(width: width));

/// A text widget that renders highlight overlays behind the text.
///
/// Highlights are colored rectangles positioned using TextPainter line metrics.
/// The text itself is rendered normally on top of the highlights.
class HighlightedText extends StatefulWidget {
  const HighlightedText({
    required this.text,
    required this.style,
    required this.textAlign,
    required this.highlights,
    this.spans,
    this.firstLineIndent = 0,
    super.key,
  });

  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final List<TextHighlight> highlights;

  /// [text] in parts with their own style and links; together they give [text].
  final List<TextSpan>? spans;
  final double firstLineIndent;

  static Color? colorOf(String name) => _HighlightedTextState.colorMap[name];

  @override
  State<HighlightedText> createState() => _HighlightedTextState();
}

class _HighlightedTextState extends State<HighlightedText> {
  TextPainter? _textPainter;
  Size _lastSize = Size.zero;
  TextDirection? _lastTextDirection;

  static const colorMap = <String, Color>{
    'yellow': Color(0x40FFEB3B),
    'green': Color(0x404CAF50),
    'blue': Color(0x402196F3),
    'pink': Color(0x40E91E63),
    'red': Color(0x40F44336),
    'purple': Color(0x409C27B0),
    'orange': Color(0x40FF9800),
  };

  @override
  void didUpdateWidget(covariant HighlightedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spans != oldWidget.spans ||
        widget.text != oldWidget.text ||
        widget.style != oldWidget.style ||
        widget.textAlign != oldWidget.textAlign ||
        widget.firstLineIndent != oldWidget.firstLineIndent ||
        widget.highlights != oldWidget.highlights) {
      _textPainter = null;
    }
  }

  @override
  void dispose() {
    _textPainter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.highlights.isEmpty) {
      return _buildText();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (maxWidth <= 0) return _buildText();

        _ensureTextPainter(
          maxWidth,
          Directionality.of(context),
          MediaQuery.textScalerOf(context),
        );

        return CustomPaint(
          size: Size(maxWidth, _textPainter!.height),
          painter: _HighlightBlockPainter(
            highlights: widget.highlights,
            textPainter: _textPainter!,
            colorMap: _HighlightedTextState.colorMap,
            textStart: widget.firstLineIndent > 0 ? 1 : 0,
          ),
          child: _buildText(),
        );
      },
    );
  }

  List<TextSpan> get _parts => widget.spans ?? [TextSpan(text: widget.text, style: widget.style)];

  /// The letters from [start] to [end], with [decoration] added to their own style.
  List<TextSpan> _slice(int start, int end, [TextDecoration? decoration]) {
    final result = <TextSpan>[];
    var offset = 0;
    for (final part in _parts) {
      final text = part.text ?? '';
      final from = (start - offset).clamp(0, text.length);
      final to = (end - offset).clamp(0, text.length);
      offset += text.length;
      if (from == to) continue;
      final own = part.style?.decoration;
      result.add(
        TextSpan(
          text: text.substring(from, to),
          semanticsLabel: spokenText(text.substring(from, to)),
          style: decoration == null
              ? part.style
              : part.style?.copyWith(
                  decoration: own == null ? decoration : TextDecoration.combine([own, decoration]),
                ),
          recognizer: part.recognizer,
        ),
      );
    }
    return result;
  }

  /// Takes one character of the text, see [_HighlightBlockPainter.textStart].
  InlineSpan get _indent => firstLineIndentSpan(widget.firstLineIndent);

  Widget _buildText() {
    if (widget.highlights.isEmpty) {
      return Text(
        widget.text,
        semanticsLabel: spokenText(widget.text),
        style: widget.style,
        textAlign: widget.textAlign,
      );
    }

    final spans = <InlineSpan>[if (widget.firstLineIndent > 0) _indent];
    final sorted = List<TextHighlight>.of(widget.highlights)
      ..sort((a, b) => a.startOffset.compareTo(b.startOffset));
    var current = 0;
    for (final h in sorted) {
      // Highlights may overlap; each letter is printed once.
      final start = h.startOffset.clamp(current, widget.text.length);
      final end = h.endOffset.clamp(start, widget.text.length);
      if (start == end) continue;
      if (start > current) {
        spans.addAll(_slice(current, start));
      }
      final deco = HighlightDecoration.fromDbValue(h.decoration);
      spans.addAll(_slice(start, end, deco.toTextDecoration()));
      current = end;
    }
    if (current < widget.text.length) {
      spans.addAll(_slice(current, widget.text.length));
    }

    return Text.rich(
      TextSpan(children: spans),
      textAlign: widget.textAlign,
    );
  }

  void _ensureTextPainter(double maxWidth, TextDirection textDirection, TextScaler textScaler) {
    if (_textPainter != null &&
        _lastSize.width == maxWidth &&
        _textPainter!.textScaler == textScaler &&
        _lastTextDirection == textDirection) {
      return;
    }

    _textPainter?.dispose();
    final hasIndent = widget.firstLineIndent > 0;
    final painter = TextPainter(
      text: TextSpan(
        children: [
          if (hasIndent) _indent,
          ..._parts,
        ],
      ),
      textDirection: textDirection,
      textAlign: widget.textAlign,
      textScaler: textScaler,
    );
    if (hasIndent) {
      painter.setPlaceholderDimensions([
        PlaceholderDimensions(
          size: Size(widget.firstLineIndent, 0),
          alignment: PlaceholderAlignment.bottom,
        ),
      ]);
    }
    _textPainter = painter..layout(maxWidth: maxWidth);
    _lastSize = Size(maxWidth, _textPainter!.height);
    _lastTextDirection = textDirection;
  }
}

class _HighlightBlockPainter extends CustomPainter {
  _HighlightBlockPainter({
    required this.highlights,
    required this.textPainter,
    required this.colorMap,
    required this.textStart,
  });

  final List<TextHighlight> highlights;
  final TextPainter textPainter;
  final Map<String, Color> colorMap;

  /// Where the book text begins in [textPainter]: the indent goes before it.
  final int textStart;

  @override
  void paint(Canvas canvas, Size size) {
    if (textPainter.size == Size.zero) return;

    for (final h in highlights) {
      final color = colorMap[h.color] ?? colorMap['yellow']!;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      final rects = _computeRects(h.startOffset, h.endOffset);
      for (final rect in rects) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)),
          paint,
        );
      }
    }
  }

  List<Rect> _computeRects(
    int startOffset,
    int endOffset,
  ) {
    return highlightRectsForSelection(
      textPainter,
      startOffset + textStart,
      endOffset + textStart,
    );
  }

  @override
  bool shouldRepaint(covariant _HighlightBlockPainter oldDelegate) {
    return highlights != oldDelegate.highlights || textPainter != oldDelegate.textPainter;
  }
}

/// Returns paint bounds for a UTF-16 selection using the laid-out text geometry.
@visibleForTesting
List<Rect> highlightRectsForSelection(
  TextPainter textPainter,
  int startOffset,
  int endOffset,
) {
  final start = startOffset.clamp(0, textPainter.plainText.length);
  final end = endOffset.clamp(start, textPainter.plainText.length);
  if (start == end) return const [];

  // TextPainter owns the visual line breaks and bidirectional caret geometry.
  // Estimating offsets from LineMetrics.width mixes pixels with UTF-16 offsets,
  // which placed later wrapped highlights on the first line.
  return textPainter
      .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: end))
      .map((box) {
        const verticalPadding = 2.0;
        final rect = box.toRect();
        return Rect.fromLTWH(
          rect.left - 2,
          rect.top + verticalPadding,
          rect.width + 4,
          (rect.height - verticalPadding * 2).clamp(2.0, rect.height),
        );
      })
      .toList(growable: false);
}
