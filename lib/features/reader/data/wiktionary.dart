/// The built-in dictionary: which Wiktionary to ask and what to show of its article.
abstract final class Wiktionary {
  static final _cyrillic = RegExp('[а-яё]', caseSensitive: false);
  static final _header = RegExp(r'^(=+)\s*(.*?)\s*=+$');
  static const _languages = {'Русский', 'English'};
  static const _meanings = {
    'Значение',
    'Noun',
    'Proper noun',
    'Verb',
    'Adjective',
    'Adverb',
    'Pronoun',
    'Preposition',
    'Conjunction',
    'Interjection',
    'Determiner',
    'Numeral',
    'Phrase',
  };

  static String host(String word) =>
      _cyrillic.hasMatch(word) ? 'ru.wiktionary.org' : 'en.wiktionary.org';

  static Uri articleUri(String word) => Uri.https(host(word), '/w/api.php', {
    'action': 'query',
    'prop': 'extracts',
    'explaintext': '1',
    'redirects': '1',
    'format': 'json',
    'formatversion': '2',
    'titles': word,
  });

  /// The meanings from an answer to [articleUri], null when there is no such article.
  static ({String title, String text})? parse(Object? answer) {
    if (answer case {
      'query': {'pages': [{'title': final String title, 'extract': final String extract}, ...]},
    } when extract.trim().isNotEmpty) {
      final meanings = _meaningsOf(extract);
      return (title: title, text: meanings.isEmpty ? _withoutHeaders(extract) : meanings);
    }
    return null;
  }

  static String _meaningsOf(String extract) {
    final text = StringBuffer();
    var inLanguage = false;
    var wanted = false;
    int? languageLevel;
    for (final line in extract.split('\n')) {
      final header = _header.firstMatch(line.trim());
      if (header == null) {
        if (wanted && line.trim().isNotEmpty) text.writeln(line.trim());
        continue;
      }
      final level = header[1]!.length;
      final name = header[2]!;
      languageLevel ??= level;
      if (level <= languageLevel) inLanguage = _languages.contains(name);
      wanted = inLanguage && _meanings.contains(name);
      if (wanted && name != 'Значение') text.writeln('\n$name');
    }
    return text.toString().trim();
  }

  static String _withoutHeaders(String extract) => extract
      .split('\n')
      .map((line) => _header.firstMatch(line.trim())?[2] ?? line.trim())
      .where((line) => line.isNotEmpty)
      .join('\n');
}
