import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/link_explanation.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';

ReaderChapter _chapter(int index, List<ReaderBlock> blocks) =>
    ReaderChapter(index: index, title: '', blocks: blocks);

ReaderBlock _block(List<RichSpan> spans) =>
    ReaderBlock(index: 0, text: spans.map((s) => s.text).join(), richSpans: spans);

void main() {
  const ahead = (chapterIndex: 5, paragraphIndex: 0);
  const behind = (chapterIndex: 0, paragraphIndex: 3);

  test('tells an explained word from a contents line and a way back', () {
    final chapter = _chapter(2, [
      _block(const [RichSpan(text: 'Глава 1', href: 'c1')]),
      _block(const [RichSpan(text: 'На '), RichSpan(text: 'юте', href: 'yut')]),
      _block(const [RichSpan(text: '1', href: 'back'), RichSpan(text: ' Текст сноски')]),
      _block(const [RichSpan(text: 'Бак', href: 'bak'), RichSpan(text: ' корабля')]),
    ]);
    expect(isExplainingLink(chapter, 'c1', target: ahead), isFalse);
    expect(isExplainingLink(chapter, 'yut', target: ahead), isTrue);
    expect(isExplainingLink(chapter, 'back', target: behind), isFalse);
    expect(isExplainingLink(chapter, 'bak', target: ahead), isTrue);
    expect(isExplainingLink(chapter, 'нет', target: ahead), isFalse);
  });

  test('an explanation ends where the next one starts', () {
    final chapter = _chapter(0, const [
      ReaderBlock(index: 0, text: 'Ют', type: BlockType.heading),
      ReaderBlock(index: 1, text: 'Кормовая часть палубы.'),
      ReaderBlock(index: 2, text: 'Там стоит рулевой.'),
      ReaderBlock(index: 3, text: 'Ял — шлюпка.'),
    ]);
    expect(
      explanationAt(chapter, 0, (i) => i == 3),
      'Ют\n\nКормовая часть палубы.\n\nТам стоит рулевой.',
    );
    expect(explanationAt(chapter, 4, (_) => false), isNull);
  });

  test('a note loses its number and the breaks of words, a year stays', () {
    expect(noteText('1\n\nЗдесь и да\u00ADлее'), 'Здесь и далее');
    expect(noteText('[2]\nЛодка'), 'Лодка');
    expect(noteText('1812 год\n\nВойна'), '1812 год\n\nВойна');
    expect(noteText('15'), '15');
  });
}
