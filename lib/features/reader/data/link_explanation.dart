import 'parsers/normalized_book.dart';

const _maxLength = 1500;
final _word = RegExp(r'\p{L}{2}', unicode: true);

/// Whether a link explains a word of the text. A line of a contents page, or the way
/// back from a note to its place, is there to go somewhere.
bool isExplainingLink(
  ReaderChapter chapter,
  String href, {
  required ({int chapterIndex, int paragraphIndex}) target,
}) {
  for (final (i, block) in chapter.blocks.indexed) {
    final spans = block.richSpans ?? const <RichSpan>[];
    final link = spans.indexWhere((span) => span.href == href);
    if (link < 0) continue;
    if (isLinkLine(spans)) return false;
    final isBack =
        target.chapterIndex < chapter.index ||
        (target.chapterIndex == chapter.index && target.paragraphIndex < i);
    final opensBlock = !spans.take(link).any((span) => span.text.trim().isNotEmpty);
    return !(isBack && opensBlock);
  }
  return false;
}

/// Nothing but links: a line of a contents page.
bool isLinkLine(List<RichSpan> spans) =>
    spans.every((span) => span.href != null || !_word.hasMatch(span.text));

/// The explanation that starts at [from] and ends where the next one starts, or null
/// when there are no words. [isTarget] tells which paragraphs other links lead to.
String? explanationAt(ReaderChapter chapter, int from, bool Function(int paragraph) isTarget) {
  final parts = <String>[];
  var length = 0;
  var hasText = false;
  for (var i = from; i < chapter.blocks.length && length < _maxLength; i++) {
    final block = chapter.blocks[i];
    final isHeading = block.type == BlockType.heading || block.type == BlockType.subtitle;
    if (hasText && (isHeading || isTarget(i))) break;
    final text = block.text.trim();
    if (text.isEmpty) continue;
    parts.add(text);
    length += text.length;
    if (!isHeading && _word.hasMatch(text)) hasText = true;
  }
  if (!hasText) return null;
  final text = parts.join('\n\n');
  return text.length <= _maxLength * 2 ? text : '${text.substring(0, _maxLength * 2)}…';
}

final _noteNumber = RegExp(r'^[^\p{L}\d]*\d+[^\p{L}\d]*\n+', unicode: true);

/// A note as its window shows it: without the number that was tapped and without the
/// places where the book allows to break words.
String noteText(String text) => spokenText(text).trim().replaceFirst(_noteNumber, '');
