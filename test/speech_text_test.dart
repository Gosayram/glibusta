import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/speech/speech_text.dart';
import 'package:glibusta/core/speech/synthesizer.dart';

void main() {
  test('numbers are spoken in words', () {
    for (final (text, expected) in [
      ('В 1812 году', 'В тысяча восемьсот двенадцатом году'),
      ('весной 1943 года', 'весной тысяча девятьсот сорок третьего года'),
      ('2000 год', 'двухтысячный год'),
      ('1900 год', 'тысяча девятисотый год'),
      ('7 сентября', 'семь сентября'),
      ('2-й этаж, 3-я дверь, 1-е место', 'второй этаж, третья дверь, первое место'),
      ('в 20-х, 60-е годы', 'в двадцатых, шестидесятые годы'),
      ('12\u00A0345 рублей', 'двенадцать тысяч триста сорок пять рублей'),
      ('1002000', 'один миллион две тысячи'),
      ('25 %', 'двадцать пять  процентов'),
      ('5 кг, 2км и 21 см', 'пять килограммов, два километра и двадцать один сантиметр'),
      ('1,5 мм', 'один запятая пять миллиметра'),
      ('3,5 и 007', 'три запятая пять и ноль ноль семь'),
      ('1941–1945', 'тысяча девятьсот сорок один — тысяча девятьсот сорок пять'),
      ('в XX веке, III века', 'в двадцатом веке, третьего века'),
      ('XIX век, X век, V том', 'девятнадцатый век, десятый век, пять том'),
    ]) {
      expect(speakableRussian(text), expected);
    }
  });

  test('abbreviations are spoken in words and other text stays', () {
    expect(speakableRussian('дома и т. д., т.е. всё'), 'дома и так далее, то есть всё');
    expect(
      speakableRussian('ко\u00ADра\u00ADбль Иван V. CIVIL, DVD'),
      'корабль Иван V. CIVIL, DVD',
    );
  });

  test('text is cut at sentences, a long one at its pauses', () {
    expect(speechPieces('Пришёл А. С. Пушкин. — Кто там? «Никто…» Да!\n\n* * *'), [
      'Пришёл А. С. Пушкин.',
      '— Кто там?',
      '«Никто…»',
      'Да!',
    ]);
    final long = speechPieces('${'слово ' * 20}, ${'ещё ' * 40}', maxLength: 150);
    expect(long.every((p) => p.length <= 150), isTrue);
    expect(long.join(' ').split(RegExp(r'\s+')).length, 61);
    expect(speechPieces('а' * 600).join().length, 600);
  });

  test('Latin words are written in Russian letters', () {
    expect(latinToRussian('это Windows и The Book'), 'это виндовс и те бук');
  });

  test('the pause after a sentence is the same for every voice', () {
    final tight = Float32List(1000)..fillRange(0, 1000, 0.01);
    final loose = Float32List(3000)..setRange(1000, 2000, tight);
    // 50 ms of its own silence on each side at most, then 250 ms.
    expect(withEvenPause(tight, 1000).length, 1000 + 250);
    final even = withEvenPause(loose, 1000);
    expect(even.length, 50 + 1000 + 50 + 250);
    expect(even[49], 0);
    expect(even[50], closeTo(0.01, 1e-6));
    expect(withEvenPause(Float32List(10), 1000).length, 10);
  });
}
