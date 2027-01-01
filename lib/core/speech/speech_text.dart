/// Prepares text for a neural voice, which misreads digits and abbreviations.
library;

import 'dart:math';

const _units = [
  '', 'один', 'два', 'три', 'четыре', 'пять', 'шесть', 'семь', 'восемь', 'девять', //
  'десять', 'одиннадцать', 'двенадцать', 'тринадцать', 'четырнадцать', 'пятнадцать',
  'шестнадцать', 'семнадцать', 'восемнадцать', 'девятнадцать',
];
const _tens = [
  '', '', 'двадцать', 'тридцать', 'сорок', 'пятьдесят', //
  'шестьдесят', 'семьдесят', 'восемьдесят', 'девяносто',
];
const _hundreds = [
  '', 'сто', 'двести', 'триста', 'четыреста', //
  'пятьсот', 'шестьсот', 'семьсот', 'восемьсот', 'девятьсот',
];

/// Stems of ordinal numbers, by the last word of the cardinal one.
const _ordinalStems = {
  'ноль': 'нулев',
  'один': 'перв',
  'два': 'втор',
  'три': 'трет',
  'четыре': 'четвёрт',
  'пять': 'пят',
  'шесть': 'шест',
  'семь': 'седьм',
  'восемь': 'восьм',
  'девять': 'девят',
  'сорок': 'сороков',
  'пятьдесят': 'пятидесят',
  'шестьдесят': 'шестидесят',
  'семьдесят': 'семидесят',
  'восемьдесят': 'восьмидесят',
  'девяносто': 'девяност',
  'сто': 'сот',
  'двести': 'двухсот',
  'триста': 'трёхсот',
  'четыреста': 'четырёхсот',
  'пятьсот': 'пятисот',
  'шестьсот': 'шестисот',
  'семьсот': 'семисот',
  'восемьсот': 'восьмисот',
  'девятьсот': 'девятисот',
};

const _endings = {
  'й': 'ый',
  'я': 'ая',
  'е': 'ое',
  'ю': 'ую',
  'го': 'ого',
  'му': 'ому',
  'м': 'ом',
  'х': 'ых',
};
const _thirdEndings = {
  'й': 'ий',
  'я': 'ья',
  'е': 'ье',
  'ю': 'ью',
  'го': 'ьего',
  'му': 'ьему',
  'м': 'ьем',
  'х': 'ьих',
};

final _abbreviations = {
  RegExp(r'(?<![а-яё])и\s*т\.\s*д\.', caseSensitive: false): 'и так далее',
  RegExp(r'(?<![а-яё])и\s*т\.\s*п\.', caseSensitive: false): 'и тому подобное',
  RegExp(r'(?<![а-яё])т\.\s*е\.', caseSensitive: false): 'то есть',
  RegExp(r'(?<![а-яё])т\.\s*к\.', caseSensitive: false): 'так как',
  RegExp(r'(?<![а-яё])и\s+др\.', caseSensitive: false): 'и другие',
  RegExp(r'(?<![а-яё])см\.(?=\s)', caseSensitive: false): 'смотри',
  RegExp(r'(?<![а-яё])ул\.(?=\s)', caseSensitive: false): 'улица',
  RegExp(r'(?<![а-яё])стр\.(?=\s)', caseSensitive: false): 'страница',
  RegExp('№'): 'номер ',
  RegExp('§'): 'параграф ',
  RegExp('%'): ' процентов',
};

final _roman = RegExp(
  r'(?<![\p{L}\d])(?=[IVXLC]{2}|[IVX]\s+(?:век|том|глав|част))'
  r'(C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})(?![\p{L}\d])'
  r'(?=(?:\s+(век(?:а|е|у|ом)?)(?!\p{L}))?)',
  unicode: true,
);
final _groupedDigits = RegExp(r'(?<=\d)[\u00A0\u202F\u2009](?=\d{3}(?!\d))');
final _ordinal = RegExp(r'(?<!\d)(\d{1,4})-(й|я|е|ю|го|му|м|х)(?![а-яё])');
final _year = RegExp(r'(?<!\d)(\d{4})(\s+)(год(?:у|а|ом)?)(?![а-яё])');
final _measure = RegExp(r'(\d+)(,\d+)?\s*(кг|км|см|мм)(?![а-яё])\.?');
const _measures = {
  'кг': ('килограмм', 'килограмма', 'килограммов'),
  'км': ('километр', 'километра', 'километров'),
  'см': ('сантиметр', 'сантиметра', 'сантиметров'),
  'мм': ('миллиметр', 'миллиметра', 'миллиметров'),
};
final _digits = RegExp(r'\d+');
final _cyrillic = RegExp('[а-яё]', caseSensitive: false);

/// Whether the voice must speak [text] in Russian.
bool isRussian(String text) => _cyrillic.hasMatch(text);

/// Writes the numbers and the usual abbreviations of a Russian [text] in words.
String speakableRussian(String text) {
  var result = text.replaceAll('\u00AD', '');
  _abbreviations.forEach((pattern, words) => result = result.replaceAll(pattern, words));
  return result
      .replaceAllMapped(_roman, (m) {
        final ending = switch (m[4]) {
          null => '',
          'века' => '-го',
          'веку' => '-му',
          'век' => '-й',
          _ => '-м',
        };
        return '${_romanValue(m[0]!)}$ending';
      })
      .replaceAll(_groupedDigits, '')
      .replaceAllMapped(_measure, (m) {
        final (one, few, many) = _measures[m[3]]!;
        final word = m[2] == null
            ? _plural(int.parse(m[1]!.substring(max(0, m[1]!.length - 2))), one, few, many)
            : few;
        return '${m[1]}${m[2] ?? ''} $word';
      })
      .replaceAllMapped(_ordinal, (m) => _ordinalWords(int.parse(m[1]!), m[2]!))
      .replaceAllMapped(_year, (m) {
        final ending = switch (m[3]) {
          'году' => 'м',
          'года' => 'го',
          'годом' => 'м',
          _ => 'й',
        };
        return '${_ordinalWords(int.parse(m[1]!), ending)}${m[2]}${m[3]}';
      })
      .replaceAll(RegExp(r'(?<=\d)[-–—](?=\d)'), ' — ')
      .replaceAll(RegExp(r'(?<=\d),(?=\d)'), ' запятая ')
      .replaceAllMapped(_digits, (m) => numberWords(m[0]!));
}

/// A cardinal number in words; a long row of digits is read digit by digit.
String numberWords(String digits) {
  if (digits.length > 9 || (digits.length > 1 && digits.startsWith('0'))) {
    return digits.split('').map((d) => d == '0' ? 'ноль' : _units[int.parse(d)]).join(' ');
  }
  final value = int.parse(digits);
  if (value == 0) return 'ноль';
  final millions = value ~/ 1000000;
  final thousands = value ~/ 1000 % 1000;
  return [
    if (millions > 0) ...[_triad(millions), _plural(millions, 'миллион', 'миллиона', 'миллионов')],
    if (thousands > 0) ...[
      if (thousands != 1) _triad(thousands, feminine: true),
      _plural(thousands, 'тысяча', 'тысячи', 'тысяч'),
    ],
    if (value % 1000 > 0) _triad(value % 1000),
  ].join(' ');
}

String _triad(int value, {bool feminine = false}) {
  final rest = value % 100;
  final unit = rest < 20 ? rest : rest % 10;
  return [
    _hundreds[value ~/ 100],
    if (rest >= 20) _tens[rest ~/ 10],
    if (feminine && unit == 1) 'одна' else if (feminine && unit == 2) 'две' else _units[unit],
  ].where((word) => word.isNotEmpty).join(' ');
}

String _plural(int value, String one, String few, String many) {
  final rest = value % 100;
  if (rest > 10 && rest < 20) return many;
  return switch (rest % 10) {
    1 => one,
    2 || 3 || 4 => few,
    _ => many,
  };
}

String _ordinalWords(int value, String ending) {
  // «Двухтысячный» and the like: only whole thousands end so.
  if (value >= 1000 && value % 1000 == 0) {
    final stem = switch (value ~/ 1000) {
      1 => 'тысячн',
      2 => 'двухтысячн',
      3 => 'трёхтысячн',
      _ => null,
    };
    return stem == null ? numberWords('$value') : '$stem${_endings[ending]}';
  }
  final words = numberWords('$value').split(' ');
  final last = words.removeLast();
  final stem = _ordinalStems[last] ?? last.substring(0, last.length - 1);
  final tail = switch ((last, ending)) {
    ('три', _) => _thirdEndings[ending]!,
    ('два' || 'шесть' || 'семь' || 'восемь' || 'сорок' || 'ноль', 'й') => 'ой',
    // «20-е годы», but «1-е место».
    (_, 'е') when value >= 10 && value % 10 == 0 => 'ые',
    _ => _endings[ending]!,
  };
  return [...words, '$stem$tail'].join(' ');
}

int _romanValue(String roman) {
  const values = {'I': 1, 'V': 5, 'X': 10, 'L': 50, 'C': 100};
  var total = 0;
  for (var i = 0; i < roman.length; i++) {
    final value = values[roman[i]]!;
    final next = i + 1 < roman.length ? values[roman[i + 1]]! : 0;
    total += value < next ? -value : value;
  }
  return total;
}

// Not after initials: «А. С. Пушкин» is one sentence.
final _sentenceEnd = RegExp(
  r'(?<=[.!?…][»")]?)(?<!(?<!\p{L})\p{Lu}\.)\s+|\n+',
  unicode: true,
);

/// Splits [text] into sentences, and a sentence longer than [maxLength] at its pauses.
/// The first sound is heard after one piece, not after the whole text.
List<String> speechPieces(String text, {int maxLength = 250}) {
  final pieces = <String>[];
  for (var rest in text.split(_sentenceEnd)) {
    rest = rest.trim();
    while (rest.length > maxLength) {
      final head = rest.substring(0, maxLength);
      var cut = head.lastIndexOf(RegExp(r'[,;:—]\s')) + 1;
      if (cut < maxLength ~/ 3) cut = head.lastIndexOf(' ');
      if (cut <= 0) cut = maxLength;
      pieces.add(rest.substring(0, cut).trim());
      rest = rest.substring(cut).trim();
    }
    if (rest.contains(RegExp(r'[\p{L}\d]', unicode: true))) pieces.add(rest);
  }
  return pieces;
}

const _latin = {
  'sh': 'ш', 'ch': 'ч', 'th': 'т', 'ph': 'ф', 'ck': 'к', 'qu': 'кв', 'ee': 'и', 'oo': 'у', //
  'a': 'а', 'b': 'б', 'c': 'к', 'd': 'д', 'e': 'е', 'f': 'ф', 'g': 'г', 'h': 'х', 'i': 'и',
  'j': 'дж', 'k': 'к', 'l': 'л', 'm': 'м', 'n': 'н', 'o': 'о', 'p': 'п', 'q': 'к', 'r': 'р',
  's': 'с', 't': 'т', 'u': 'у', 'v': 'в', 'w': 'в', 'x': 'кс', 'y': 'и', 'z': 'з',
};
final _latinPattern = RegExp(_latin.keys.join('|'), caseSensitive: false);

/// For the voices that pass over Latin letters in silence.
String latinToRussian(String text) =>
    text.replaceAllMapped(_latinPattern, (m) => _latin[m[0]!.toLowerCase()]!);
