import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/config/app_settings.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/reader/data/auto_theme_service.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/data/parsers/quiz_parser.dart';
import 'package:glibusta/features/reader/data/reader_settings_persistence.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_content_helper.dart';
import 'package:glibusta/features/search/data/flibusta_source.dart';
import 'package:html/parser.dart' show parse;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('tests in a book', () {
    test('a dialogue stays plain text', () {
      expect(QuizParser.testLength(['— Куда ты?', '- Домой.', '- Я с тобой.']), 0);
      expect(QuizParser.testLength(['1. Кто там?', 'Никто не ответил.']), 0);
    });

    test('a numbered question takes only its own answers', () {
      expect(QuizParser.testLength(['1. Сколько?', 'a) Два', 'b) Три', 'Дальше текст']), 3);
    });
  });

  group('locateSelection', () {
    final blocks = [
      for (final (i, text) in ['Глава', 'Он шёл домой.', 'Был вечер.', 'Конец пути.'].indexed)
        ReaderBlock(text: text, index: i),
    ];

    test('finds a word in the middle of a paragraph below the page top', () {
      expect(ReaderContentHelper.locateSelection(blocks, 0, 'вечер'), [
        (block: 2, start: 4, text: 'вечер'),
      ]);
    });

    test('splits a selection that covers several paragraphs', () {
      for (final joint in ['', '\n']) {
        expect(
          ReaderContentHelper.locateSelection(
            blocks,
            0,
            ['домой.', 'Был вечер.', 'Конец'].join(joint),
          ),
          [
            (block: 1, start: 7, text: 'домой.'),
            (block: 2, start: 0, text: 'Был вечер.'),
            (block: 3, start: 0, text: 'Конец'),
          ],
        );
      }
    });

    test('takes the repeated word under the finger, not the first one', () {
      final repeated = [const ReaderBlock(text: 'он и он и он', index: 0)];
      for (final (near, start) in [(0, 0), (6, 5), (12, 10)]) {
        expect(ReaderContentHelper.locateSelection(repeated, 0, 'он', near: near), [
          (block: 0, start: start, text: 'он'),
        ]);
      }
    });

    test('unknown text gives nothing', () {
      expect(ReaderContentHelper.locateSelection(blocks, 0, 'Он ушёл'), isEmpty);
    });
  });

  test('a summer afternoon is a day for the sunset theme', () {
    ReaderTheme at(int hour) => AutoThemeService().resolveTheme(
      AutoThemeMode.sunset,
      ReaderTheme.sepia,
      now: DateTime(2026, 6, 21, hour),
    );

    expect(at(12), ReaderTheme.light);
    expect(at(23), ReaderTheme.dark);
    expect(at(2), ReaderTheme.dark);
  });

  test('the fourth chapter of six starts at half of the book', () {
    expect(progressAtChapter(3, 6), 0.5);
  });

  test('only web addresses are accepted as mirrors', () {
    expect(isSiteAddress('https://example.com'), isTrue);
    for (final bad in ['', 'example.com', 'https://', 'file:///etc/hosts']) {
      expect(isSiteAddress(bad), isFalse, reason: bad);
    }
  });

  test('library search ignores the case of Cyrillic and knows authors', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.authorDao.insertAuthor(AuthorsCompanion.insert(id: 'a1', name: 'Лев Толстой'));
    await db.bookDao.insertBook(
      SavedBooksCompanion.insert(id: 'b1', title: 'Война и мир', authorIds: const Value(['a1'])),
    );

    for (final query in ['ВОЙНА', 'толстой']) {
      expect(await db.bookDao.searchBooksPaged(query, limit: 10), hasLength(1), reason: query);
    }
    expect(await db.bookDao.searchBooksPaged('пушкин', limit: 10), isEmpty);
  });

  test('book page: only the authors of the book, not the menu and the comments', () {
    final page = parse('''
<div><a href="/a/all">[Все]</a><a href="/a/7">Из меню</a></div>
<h1>Флибуста</h1><h1>Книга (fb2)</h1>
<a href="/a/100">Автор Первый</a>, <a href="/a/101">Автор Второй</a>
<h2>Аннотация</h2><p>Текст</p><h2>Впечатления</h2><a href="/a/200">Читатель</a>''');
    expect(FlibustaHtmlSource.bookAuthorLinks(page).map((a) => a.text), [
      'Автор Первый',
      'Автор Второй',
    ]);
  });

  test('without hyphenation words stay whole and highlights keep their offsets', () {
    const chapter = ReaderChapter(
      index: 0,
      title: 'Глава',
      blocks: [
        ReaderBlock(
          index: 0,
          text: 'чув\u00ADства людей',
          richSpans: [
            RichSpan(text: 'чув\u00ADства', italic: true),
            RichSpan(text: ' людей'),
          ],
        ),
      ],
    );

    final block = chapter.withoutHyphenation().blocks.single;

    expect(block.text, isNot(contains('\u00AD')));
    expect(block.text.indexOf('людей'), chapter.blocks.single.text.indexOf('людей'));
    expect(block.richSpans!.map((s) => s.text).join(), block.text);
    expect(block.richSpans!.first.italic, isTrue);
  });

  test('only a word too long for the line keeps its hyphens', () {
    const chapter = ReaderChapter(
      index: 0,
      title: '',
      blocks: [
        ReaderBlock(index: 0, text: 'теле\u00ADпор\u00ADти\u00ADро\u00ADвал\u00ADся ту\u00ADда'),
      ],
    );

    expect(
      chapter.withoutHyphenation(lettersPerLine: 12).blocks.single.text,
      'теле\u00ADпор\u00ADти\u00ADро\u00ADвал\u00ADся ту\u2060да',
    );
  });

  test('a hyphen does not break a short word, a dash and a long word stay', () {
    const chapter = ReaderChapter(
      index: 0,
      title: '',
      blocks: [ReaderBlock(index: 0, text: '- Что-то из-\u00ADза светлого-светлого дня -')],
    );

    final shown = chapter.withoutHyphenation(lettersPerLine: 12).blocks.single.text;
    expect(shown, '- Что\u2011то из\u2011\u2060за светлого-светлого дня -');
    expect(spokenText(shown), '- Что-то из-за светлого-светлого дня -');
  });

  test('short words are tied to the next one only when the line is long', () {
    const text = 'В\u00A0доме в\u00A01800\u00A0году А.\u00A0Блок\u00A0— и\u00A0ни\u00A0к';
    String shown(int letters) => const ReaderChapter(
      index: 0,
      title: '',
      blocks: [ReaderBlock(index: 0, text: text)],
    ).withoutHyphenation(lettersPerLine: letters).blocks.single.text;

    expect(shown(30), text);
    expect(shown(17), 'В доме в\u00A01800\u00A0году А.\u00A0Блок\u00A0— и ни к');
  });

  test('old saved settings lose word breaks and gaps, a later choice is kept', () async {
    SharedPreferences.setMockInitialValues({
      'reader_settings': '{"hyphenation":true,"textAlign":"justify","fontSize":21}',
    });
    final old = await ReaderSettingsPersistence.load();
    expect(old.hyphenation, isFalse);
    expect(old.textAlign, ReaderTextAlign.left);
    expect(old.fontSize, 21);

    await ReaderSettingsPersistence.save(
      old.copyWith(hyphenation: true, textAlign: ReaderTextAlign.justify),
    );
    final chosen = await ReaderSettingsPersistence.load();
    expect(chosen.hyphenation, isTrue);
    expect(chosen.textAlign, ReaderTextAlign.justify);
  });
}
