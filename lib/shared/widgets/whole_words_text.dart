import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Size at which the longest word of [text] still fits on a line: with a large
/// font the line would otherwise break in the middle of the word.
double fittingFontSize(String text, TextStyle style, double maxWidth, TextScaler textScaler) {
  final size = style.fontSize!;
  final painter = TextPainter(
    text: TextSpan(
      text: text.replaceAll(RegExp('[\u00AD\u2060]'), '').replaceAll(RegExp(r'\s+'), '\n'),
      style: style,
    ),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();
  final widest = painter.width;
  painter.dispose();
  if (widest <= maxWidth || size < 1) return size;
  // Measured again: Android enlarges small letters more than big ones.
  final smaller = style.copyWith(fontSize: size * maxWidth / widest * 0.98);
  return fittingFontSize(text, smaller, maxWidth, textScaler);
}

/// Text that gets a little smaller rather than breaks a long word.
class WholeWordsText extends StatelessWidget {
  const WholeWordsText(
    this.text, {
    this.style,
    this.maxLines,
    this.textAlign,
    this.width,
    super.key,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;

  /// Width of the place when it is known. Needed inside [IntrinsicHeight], where
  /// [LayoutBuilder] does not work.
  final double? width;

  @override
  Widget build(BuildContext context) => switch (width) {
    final width? => _build(context, width),
    null => LayoutBuilder(
      builder: (context, constraints) => _build(context, constraints.maxWidth),
    ),
  };

  Widget _build(BuildContext context, double maxWidth) {
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    return Text(
      text,
      maxLines: maxLines,
      textAlign: textAlign,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style.copyWith(
        fontSize:
            fittingFontSize(
              // A line may end after a hyphen.
              text.replaceAll('-', '- '),
              style,
              maxWidth,
              MediaQuery.textScalerOf(context),
              // A word without an end, such as a file name, may break: tiny letters are worse.
            ).clamp(
              min(style.fontSize!, 12 / MediaQuery.textScalerOf(context).scale(1)),
              style.fontSize!,
            ),
      ),
    );
  }
}
