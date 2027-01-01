import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart';

import 'rhvoice.dart';
import 'silero.dart';
import 'speech_text.dart';
import 'voice_catalog.dart';
import 'voice_pack.dart';

typedef _Sound = ({Float32List samples, int sampleRate});
typedef _Engine = ({_Sound Function(String text, int speaker) speak, void Function() free});

/// Makes the stops between sentences even: some voices put half a second of silence on both
/// sides of a sentence, others none at all.
Float32List withEvenPause(Float32List samples, int sampleRate) {
  bool sounds(double sample) => sample.abs() > 0.003;
  final first = samples.indexWhere(sounds);
  if (first < 0) return samples;
  // The quiet edges of the sound itself are kept, the rest of the pause is silent.
  final edge = sampleRate ~/ 20;
  final from = max(0, first - edge);
  final to = min(samples.length, samples.lastIndexWhere(sounds) + 1 + edge);
  return Float32List(to - from + sampleRate ~/ 4)..setRange(0, to - from, samples, from);
}

/// The voice model in its own isolate: one sentence takes up to seconds.
class Synthesizer {
  Synthesizer._(this._requests);

  final SendPort _requests;

  static Future<Synthesizer> start(VoiceEngine engine, String dir) async {
    final ready = ReceivePort();
    await Isolate.spawn(_serve, (engine, dir, ready.sendPort), onError: ready.sendPort);
    final answer = await ready.first;
    if (answer is! SendPort) throw StateError('The voice did not start: $answer');
    return Synthesizer._(answer);
  }

  /// Writes the sound of [text] to [path].
  Future<String> speak(String text, int speaker, String path) async {
    final done = ReceivePort();
    _requests.send((text, speaker, path, done.sendPort));
    final error = await done.first;
    if (error != null) throw StateError('The voice failed: $error');
    return path;
  }

  void close() => _requests.send(null);

  static void _serve((VoiceEngine, String, SendPort) start) {
    final (kind, dir, ready) = start;
    initBindings();
    final engine = switch (kind) {
      VoiceEngine.silero =>
        sileroIncluded ? _silero(dir) : throw UnsupportedError('Built without Silero'),
      VoiceEngine.rhvoice => _rhvoice(dir),
      VoiceEngine.piper => _piper(dir),
      VoiceEngine.supertonic => _supertonic(dir),
    };
    final requests = ReceivePort();
    ready.send(requests.sendPort);
    requests.listen((request) {
      if (request is! (String, int, String, SendPort)) {
        engine.free();
        requests.close();
        return;
      }
      final (text, speaker, path, done) = request;
      try {
        final (:samples, :sampleRate) = engine.speak(text, speaker);
        final written =
            samples.isNotEmpty &&
            writeWave(
              filename: path,
              samples: withEvenPause(samples, sampleRate),
              sampleRate: sampleRate,
            );
        done.send(written ? null : 'no sound');
      } on Object catch (e) {
        done.send('$e');
      }
    });
  }

  static int get _threads => (Platform.numberOfProcessors ~/ 2).clamp(1, 4);

  static String _prepared(String text) => isRussian(text) ? speakableRussian(text) : text;

  static _Engine _silero(String dir) {
    final voice = Silero(dir, threads: _threads);
    return (
      speak: (text, speaker) =>
          (samples: voice.speak(text, speaker), sampleRate: Silero.sampleRate),
      free: voice.free,
    );
  }

  static _Engine _rhvoice(String dir) {
    final voice = RhVoice(['$dir/lang', '$dir/voice']);
    return (
      speak: (text, _) {
        final sound = voice.speak(_prepared(text));
        final samples = Float32List(sound.samples.length);
        for (var i = 0; i < samples.length; i++) {
          samples[i] = sound.samples[i] / 32768;
        }
        return (samples: samples, sampleRate: sound.sampleRate);
      },
      free: voice.free,
    );
  }

  static _Engine _piper(String dir) {
    final folder = Directory('$dir/voice').listSync().single.path;
    final model = Directory(folder).listSync().firstWhere((f) => f.path.endsWith('.onnx')).path;
    return _sherpa(
      OfflineTtsModelConfig(
        vits: OfflineTtsVitsModelConfig(
          model: model,
          tokens: '$folder/tokens.txt',
          dataDir: '$folder/espeak-ng-data',
        ),
        numThreads: _threads,
      ),
    );
  }

  static _Engine _supertonic(String dir) => _sherpa(
    OfflineTtsModelConfig(
      supertonic: OfflineTtsSupertonicModelConfig(
        durationPredictor: '$dir/duration_predictor.int8.onnx',
        textEncoder: '$dir/text_encoder.int8.onnx',
        vectorEstimator: '$dir/vector_estimator.int8.onnx',
        vocoder: '$dir/vocoder.int8.onnx',
        ttsJson: '$dir/tts.json',
        unicodeIndexer: '$dir/unicode_indexer.bin',
        voiceStyle: '$dir/voice.bin',
      ),
      numThreads: _threads,
    ),
  );

  static _Engine _sherpa(OfflineTtsModelConfig model) {
    final tts = OfflineTts(OfflineTtsConfig(model: model));
    return (
      speak: (text, speaker) {
        final sound = tts.generateWithConfig(
          text: _prepared(text),
          config: OfflineTtsGenerationConfig(
            sid: speaker,
            extra: {'lang': isRussian(text) ? 'ru' : 'en'},
          ),
        );
        return (samples: sound.samples, sampleRate: sound.sampleRate);
      },
      free: tts.free,
    );
  }
}
