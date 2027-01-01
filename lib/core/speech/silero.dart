// SPDX-License-Identifier: CC-BY-NC-SA-4.0
// A port of https://github.com/some1-in-here/silero-tts-onnx: for non-commercial use only.

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'onnx.dart';
import 'speech_text.dart';

/// The Russian Silero voices v5.
class Silero {
  Silero(String dir, {String library = 'libonnxruntime.so', int threads = 2})
    : _onnx = Onnx(library: library, threads: threads) {
    _acoustic = _onnx.load('$dir/acoustic_v5_ru.onnx');
    _vocoder = _onnx.load('$dir/vocoder_v5_ru.onnx');
    _stress = SileroStress(_onnx, dir);
  }

  static const sampleRate = 48000;
  static const _symbols = '_~|!+,-.:;?абвгдежзийклмнопрстуфхцчшщъыьэюяё–… ';

  final Onnx _onnx;
  late final Pointer<Void> _acoustic;
  late final Pointer<Void> _vocoder;
  late final SileroStress _stress;

  /// [speaker]: Айдар, Бая, Ксения, Евгений, Ксения 2.
  Float32List speak(String text, int speaker) {
    final ready = _stress.apply(latinToRussian(speakableRussian(text))).toLowerCase();
    final ids = [
      _symbols.indexOf('|'),
      for (final letter in ready.replaceAll('—', '–').split(''))
        if (_symbols.contains(letter)) _symbols.indexOf(letter),
      _symbols.indexOf('~'),
    ];
    if (ids.length == 2) return Float32List(0);
    final ones = Float32List(ids.length)..fillRange(0, ids.length, 1);
    final mel = _onnx
        .run(
          _acoustic,
          {
            'sequence': (Int64List.fromList(ids), [1, ids.length]),
            'speaker_ids': (Int64List.fromList([speaker]), [1]),
            'durs_rate': (ones, [1, ids.length]),
            'pitch_coefs': (ones, [1, ids.length]),
          },
          const ['mel'],
        )
        .single;
    final parts = _onnx.run(
      _vocoder,
      {
        'mel': (mel.values, mel.shape),
      },
      const ['mag', 'x', 'y'],
    );
    return soundOfSpectrum(parts[0].values, parts[1].values, parts[2].values, parts[0].shape[2]);
  }

  void free() => _onnx.free();
}

/// Puts `+` before the stressed vowel and restores «ё».
class SileroStress {
  SileroStress(this._onnx, String dir) {
    Map<String, dynamic> read(String name) =>
        jsonDecode(File('$dir/$name.json').readAsStringSync()) as Map<String, dynamic>;
    _homographs = read('homodict');
    _phrases = read('phrases');
    _vocabulary = read('tokenizer')['vocab'] as Map<String, dynamic>;
    _ngrams = read('ngrams');
    _exceptions = read('exceptions');
    _homographModel = _onnx.load('$dir/silero_stress.onnx');
    _ngramModel = _onnx.load('$dir/ngram_core.onnx');
  }

  static const _vowels = 'аоуыэиеяёю';
  static final _word = RegExp('(?=.*[а-яё])[а-яё+]+', caseSensitive: false);

  final Onnx _onnx;
  late final Map<String, dynamic> _homographs;
  late final Map<String, dynamic> _phrases;
  late final Map<String, dynamic> _vocabulary;
  late final Map<String, dynamic> _ngrams;
  late final Map<String, dynamic> _exceptions;
  late final Pointer<Void> _homographModel;
  late final Pointer<Void> _ngramModel;
  final _patterns = <String, RegExp>{};

  String apply(String text) => _stressWords(_stressHomographs(text));

  /// «Замок» and the like, by the words around.
  String _stressHomographs(String text) {
    final out = StringBuffer();
    var done = 0;
    for (final match in _word.allMatches(text)) {
      final word = match[0]!;
      final lower = word.toLowerCase();
      if (!_homographs.containsKey(lower) && !_phrases.containsKey(lower)) continue;
      final answer = _solve(lower, text.substring(0, match.start), text.substring(match.end));
      if (answer == null) continue;
      final stress = answer.indexOf('+');
      final letters = answer.replaceFirst('+', '');
      out.write(text.substring(done, match.start));
      for (var i = 0; i < word.length && i < letters.length; i++) {
        if (i == stress) out.write('+');
        out.write(word[i] == lower[i] ? letters[i] : letters[i].toUpperCase());
      }
      done = match.end;
    }
    return (out..write(text.substring(done))).toString();
  }

  String? _solve(String word, String before, String after) {
    final left = _clean(before, isStart: true);
    final right = _clean(after, isStart: false);
    final marked =
        '${left.substring(max(0, left.length - 150))} [HOMO] $word [/HOMO] '
                '${right.substring(0, min(150, right.length))}'
            .trim();
    final phrases = _phrases[word] as Map<String, dynamic>?;
    if (phrases != null) {
      final match = (_patterns[word] ??= RegExp(
        (phrases['pattern'] as String).replaceAll('(?P<', '(?<'),
        caseSensitive: false,
      )).firstMatch(marked);
      for (final name in match?.groupNames ?? const <String>[]) {
        if (match!.namedGroup(name) == null) continue;
        // The name of the group is the word with the stressed letter in upper case.
        final at = name.split('').indexWhere((c) => c != c.toLowerCase());
        if (at >= 0) return '${name.substring(0, at)}+${name.substring(at).toLowerCase()}';
      }
    }
    final answers = (_homographs[word] as List?)?.cast<String>().toList()?..sort();
    if (answers == null) return null;
    final ids = _tokens(marked);
    final logits = _onnx
        .run(
          _homographModel,
          {
            'input_ids': (Int64List.fromList(ids), [1, ids.length]),
            'homo_start_ids': (Int64List.fromList([ids.indexOf(_id('[HOMO]'))]), [1]),
            'homo_end_ids': (Int64List.fromList([ids.indexOf(_id('[/HOMO]'))]), [1]),
          },
          const ['logits'],
        )
        .single;
    return answers[logits.values.first > 0 ? 1 : 0];
  }

  static String _clean(String text, {required bool isStart}) {
    var t = text
        .replaceAll(RegExp(r'[^a-zA-Zа-яА-ЯёЁ0-9\s.!?,\-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp('-{2,}'), ' - ');
    for (var i = 0; i < 2; i++) {
      t = t
          .replaceAllMapped(RegExp(r'([.!?])\1+'), (m) => m[1]!)
          .replaceAll(RegExp(',{2,}'), ',')
          .replaceAllMapped(RegExp(r'\s+([.,!?])'), (m) => m[1]!);
    }
    t = t
        .replaceAllMapped(RegExp(r'([.,!?])(?=\S)'), (m) => '${m[1]} ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (isStart) t = t.replaceFirst(RegExp(r'^[ .,!?\-]+'), '');
    if (t.isEmpty) return t;
    t = (isStart ? t[0].toUpperCase() : t[0]) + t.substring(1).toLowerCase();
    return isStart || RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
  }

  int _id(String token) => _vocabulary[token] as int? ?? _vocabulary['[UNK]'] as int;

  /// WordPiece: the longest known piece of each word.
  List<int> _tokens(String text) {
    final ids = [_id('[CLS]')];
    for (final match in RegExp(r'\[/?HOMO\]|[.,!?\-]|[^\s.,!?\-]+').allMatches(text)) {
      final word = match[0]!;
      final pieces = <int>[];
      var start = 0;
      while (start < word.length) {
        var end = word.length;
        int? id;
        while (end > start) {
          id = _vocabulary['${start > 0 ? '##' : ''}${word.substring(start, end)}'] as int?;
          if (id != null) break;
          end--;
        }
        if (id == null) break;
        pieces.add(id);
        start = end;
      }
      ids.addAll(start < word.length ? [_id('[UNK]')] : pieces);
    }
    return ids..add(_id('[SEP]'));
  }

  /// All other words, by their letters.
  String _stressWords(String text) {
    final raw = <String>[];
    final clean = <String>[];
    final needed = <bool>[];
    void add(String token, {bool predict = true}) {
      final letters = token.toLowerCase().replaceAll(RegExp('[^а-яё]'), '');
      raw.add(token);
      clean.add(letters);
      needed.add(predict && letters.isNotEmpty);
    }

    void addWord(String word) {
      final parts = word.split('-');
      for (var i = 0; i < parts.length - 1; i++) {
        add('${parts[i]}-');
      }
      add(parts.last, predict: parts.length == 1 || parts.last != 'то');
    }

    var start = 0;
    for (final gap in RegExp(r'[\s.,!?;:<>=()/\\]+').allMatches(text)) {
      addWord(text.substring(start, gap.start));
      add(gap[0]!);
      start = gap.end;
    }
    addWord(text.substring(start));

    final ids = <int>[];
    final offsets = <int>[];
    for (final word in clean) {
      offsets.add(ids.length);
      final marked = '<$word>';
      for (var size = 1; size <= 4; size++) {
        for (var i = 0; i + size <= marked.length; i++) {
          final id = _ngrams[marked.substring(i, i + size)] as int?;
          if (id != null) ids.add(id);
        }
      }
      if (ids.length == offsets.last) ids.add(126521); // unknown
    }
    final answers = _onnx.run(
      _ngramModel,
      {
        'ind': (Int64List.fromList(ids), [ids.length]),
        'offsets': (Int64List.fromList(offsets), [offsets.length]),
      },
      const ['stress_logits', 'yo_logits'],
    );
    return [
      for (var i = 0; i < raw.length; i++)
        if (needed[i])
          _accent(raw[i], clean[i], _best(answers[0], i), _best(answers[1], i))
        else
          raw[i],
    ].join();
  }

  /// The most likely answer of row [row], or null when it is less likely than all the others.
  static int? _best(OnnxTensor logits, int row) {
    final width = logits.shape[1];
    final values = logits.values.sublist(row * width, (row + 1) * width);
    final top = values.reduce(max);
    final sum = values.fold(0.0, (sum, v) => sum + exp(v - top));
    return 1 / sum > 0.5 ? values.indexOf(top) : null;
  }

  String _accent(String raw, String clean, int? stress, int? yo) {
    final word = raw.toLowerCase();
    final hasStress = word.contains('+');
    String withYo(String w, int at) =>
        w.replaceRange(at, at + 1, w[at] == w[at].toLowerCase() ? 'ё' : 'Ё');
    if (word.contains('ё')) {
      return hasStress ? raw : raw.replaceAllMapped(RegExp('[ёЁ]'), (m) => '+${m[0]}');
    }
    if (_exceptions[clean] case [final int stressAt, final int yoAt]) {
      if (hasStress) {
        final at = raw.indexOf('+');
        final letters = raw.replaceAll('+', '');
        return (yoAt != -1 && at == yoAt ? withYo(letters, yoAt) : letters).replaceRange(
          at,
          at,
          '+',
        );
      }
      return (yoAt == -1 ? raw : withYo(raw, yoAt)).replaceRange(stressAt, stressAt, '+');
    }
    final vowels = [
      for (var i = 0; i < word.length; i++)
        if (_vowels.contains(word[i])) i,
    ];
    if (vowels.isEmpty || hasStress) return raw;
    final single = vowels.length == 1;
    if (!single && (stress == null || stress >= vowels.length)) return raw;
    final predicted = stress != null && stress < vowels.length ? vowels[stress] : null;
    final yoPlaces = [
      for (var i = 0; i < word.length; i++)
        if (word[i] == 'е') i,
    ];
    final hasYo = yo != null && yo > 0 && yo <= yoPlaces.length && yoPlaces[yo - 1] == predicted;
    final at = single ? vowels.first : predicted!;
    return (hasYo ? withYo(raw, predicted!) : raw).replaceRange(at, at, '+');
  }
}

/// The inverse short-time Fourier transform: 2400 points, a step of 600, a Hann window.
/// The spectrum is `magnitude * (x + iy)`, 1201 rows of [frames] values.
Float32List soundOfSpectrum(Float32List magnitude, Float32List x, Float32List y, int frames) {
  const size = 2400;
  const step = 600;
  const edge = (size - step) ~/ 2;
  final window = Float64List.fromList([
    for (var i = 0; i < size; i++) 0.5 - 0.5 * cos(2 * pi * i / size),
  ]);
  final sound = Float64List((frames - 1) * step + size);
  final weight = Float64List(sound.length);
  final transform = _InverseFourier(size);
  // The sound is real, so two frames fit one complex transform.
  for (var t = 0; t < frames; t += 2) {
    final real = Float64List(size);
    final imaginary = Float64List(size);
    for (var second = 0; second < 2 && t + second < frames; second++) {
      for (var k = 0; k <= size ~/ 2; k++) {
        final at = k * frames + t + second;
        final re = magnitude[at] * x[at];
        final im = k == 0 || k == size ~/ 2 ? 0.0 : magnitude[at] * y[at];
        void put(int place, double im) {
          real[place] += second == 0 ? re : -im;
          imaginary[place] += second == 0 ? im : re;
        }

        put(k, im);
        if (k > 0 && k < size ~/ 2) put(size - k, -im);
      }
    }
    final (first, next) = transform(real, imaginary);
    for (var second = 0; second < 2 && t + second < frames; second++) {
      final samples = second == 0 ? first : next;
      final start = (t + second) * step;
      for (var i = 0; i < size; i++) {
        sound[start + i] += samples[i] * window[i] / size;
        weight[start + i] += window[i] * window[i];
      }
    }
  }
  return Float32List.fromList([
    for (var i = edge; i < sound.length - edge; i++) sound[i] / weight[i],
  ]);
}

/// Not normalized. The size must be a product of small numbers.
class _InverseFourier {
  _InverseFourier(this._size)
    : _cos = Float64List.fromList([for (var i = 0; i < _size; i++) cos(2 * pi * i / _size)]),
      _sin = Float64List.fromList([for (var i = 0; i < _size; i++) sin(2 * pi * i / _size)]);

  final int _size;
  final Float64List _cos;
  final Float64List _sin;

  (Float64List, Float64List) call(Float64List real, Float64List imaginary) {
    var (re, im) = (real, imaginary);
    var (nextRe, nextIm) = (Float64List(_size), Float64List(_size));
    var stride = 1;
    for (var n = _size; n > 1;) {
      var p = 2;
      while (n % p != 0) {
        p++;
      }
      final m = n ~/ p;
      for (var k = 0; k < m; k++) {
        for (var l = 0; l < p; l++) {
          for (var t = 0; t < stride; t++) {
            var sumRe = 0.0;
            var sumIm = 0.0;
            for (var j = 0; j < p; j++) {
              final from = stride * (k + m * j) + t;
              final turn = l * (j * (_size ~/ p) + k * stride) % _size;
              sumRe += re[from] * _cos[turn] - im[from] * _sin[turn];
              sumIm += re[from] * _sin[turn] + im[from] * _cos[turn];
            }
            nextRe[stride * (p * k + l) + t] = sumRe;
            nextIm[stride * (p * k + l) + t] = sumIm;
          }
        }
      }
      (re, nextRe) = (nextRe, re);
      (im, nextIm) = (nextIm, im);
      n = m;
      stride *= p;
    }
    return (re, im);
  }
}
