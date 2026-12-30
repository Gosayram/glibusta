import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/wiktionary.dart';

Map<String, Object?> _answer(String title, String? extract) => {
  'query': {
    'pages': [
      {'title': title, if (extract == null) 'missing': true else 'extract': extract},
    ],
  },
};

void main() {
  test('a Russian word goes to the Russian dictionary and is encoded once', () {
    final uri = Wiktionary.articleUri('книга');

    expect(uri.host, 'ru.wiktionary.org');
    expect(uri.queryParameters['titles'], 'книга');
    expect(Wiktionary.host('house'), 'en.wiktionary.org');
  });

  test('only the meanings are taken from a long article', () {
    final russian = Wiktionary.parse(
      _answer(
        'книга',
        '\n= Русский =\n\n=== Произношение ===\nМФА\n\n==== Значение ====\n'
            'носитель информации\n\n==== Синонимы ====\nтом\n= Украинский =\n==== Значение ====\nдругое',
      ),
    );
    expect(russian, (title: 'книга', text: 'носитель информации'));

    final english = Wiktionary.parse(
      _answer(
        'run',
        '== English ==\n=== Etymology ===\nold\n=== Verb ===\nTo move fast.\n'
            '=== Noun ===\nAct of running.\n== French ==\n=== Noun ===\nautre',
      ),
    );
    expect(english?.text, 'Verb\nTo move fast.\n\nNoun\nAct of running.');
  });

  test('an unknown layout is shown whole, a missing article is no answer', () {
    expect(
      Wiktionary.parse(_answer('аз', '= Церковнославянский =\nя'))?.text,
      'Церковнославянский\nя',
    );
    expect(Wiktionary.parse(_answer('нетслова', null)), isNull);
    expect(Wiktionary.parse(const <String, Object?>{'error': 1}), isNull);
  });
}
