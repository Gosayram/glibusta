import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/speech/silero.dart';

void main() {
  test('a spectrum of two tones becomes their sum', () {
    const frames = 9;
    const rows = 1201;
    final magnitude = Float32List(rows * frames);
    final x = Float32List(rows * frames);
    final y = Float32List(rows * frames);
    // The phase of a tone goes on from frame to frame, by the step of 600 points.
    void tone(int k, double size) {
      for (var t = 0; t < frames; t++) {
        final phase = 2 * pi * k * 600 * t / 2400;
        // The voice multiplies the sound by the window, which it did not do before.
        magnitude[k * frames + t] = size * 1200;
        x[k * frames + t] = cos(phase);
        y[k * frames + t] = sin(phase);
      }
    }

    tone(40, 0.5);
    tone(333, 0.25);
    final sound = soundOfSpectrum(magnitude, x, y, frames);
    expect(sound, hasLength(frames * 600));
    // In the middle four windows cover each point: their sum is 2, of their squares 1.5.
    for (var i = 1800; i < 3600; i++) {
      final at = i + 900;
      final expected = 0.5 * cos(2 * pi * 40 * at / 2400) + 0.25 * cos(2 * pi * 333 * at / 2400);
      expect(sound[i], closeTo(expected * 2 / 1.5, 1e-4));
    }
  });
}
