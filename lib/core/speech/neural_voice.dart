import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart';

import 'speech_text.dart';
import 'voice_pack.dart';

/// Speaks with the downloaded voices. A sentence is played while the next ones are prepared.
class NeuralVoice {
  NeuralVoice({VoicePack? pack}) : _pack = pack ?? VoicePack();

  final VoicePack _pack;
  late final AudioPlayer _player = AudioPlayer();
  Future<_Synthesizer>? _synthesizer;
  Timer? _idle;
  var _run = 0;
  var _active = 0;
  var _paused = false;
  var _loaded = false;

  /// The chosen speaker, or null when the system must speak.
  Future<int?> chosenSpeaker() async {
    final speaker = await _pack.speaker();
    return speaker != null && await _pack.isInstalled() ? speaker : null;
  }

  /// Returns when [text] is spoken to the end or stopped; true means the end.
  Future<bool> speak(String text, {required int speaker, required double Function() rate}) async {
    await stop();
    final run = _run;
    _idle?.cancel();
    _active++;
    try {
      final pieces = speechPieces(text);
      if (pieces.isEmpty) return true;
      final synthesizer = await (_synthesizer ??= _Synthesizer.start(
        (await _pack.directory()).path,
      ));
      final dir = await Directory(
        '${(await getTemporaryDirectory()).path}/speech',
      ).create(recursive: true);
      // Long sentences take longer than a short one before them sounds.
      const ahead = 3;
      final ready = <Future<String>>[];
      void prepareNext() {
        final i = ready.length;
        if (i >= pieces.length) return;
        Future<String> prepare() => run != _run
            ? Future.syncValue('')
            : synthesizer.speak(pieces[i], speaker, '${dir.path}/$run-${i % (ahead + 2)}.wav');
        ready.add((i == 0 ? prepare() : ready.last.then((_) => prepare()))..ignore());
      }

      for (var i = 0; i < ahead; i++) {
        prepareNext();
      }
      for (var i = 0; i < pieces.length; i++) {
        final path = await ready[i];
        if (run != _run) return false;
        prepareNext();
        // The player changes the speed: the voice itself swallows words when it hurries.
        await _player.setSpeed(rate());
        await _player.setFilePath(path);
        if (run != _run) return false;
        _loaded = true;
        if (!_paused) unawaited(_player.play());
        await _player.processingStateStream.firstWhere(
          (state) => state == ProcessingState.completed || run != _run,
        );
        if (run != _run) return false;
      }
      return true;
    } on Object {
      // A stopped player breaks off the loading of its file.
      if (run != _run) return false;
      _release();
      rethrow;
    } finally {
      if (run == _run) await stop();
      _active--;
      // The voice takes hundreds of megabytes of memory.
      if (_active == 0) _idle = Timer(const Duration(minutes: 1), _release);
    }
  }

  Future<void> pause() async {
    _paused = true;
    if (_loaded) await _player.pause();
  }

  void resume() {
    _paused = false;
    if (_loaded) unawaited(_player.play());
  }

  Future<void> stop() async {
    _run++;
    _paused = false;
    if (!_loaded) return;
    _loaded = false;
    await _player.stop();
  }

  void _release() {
    unawaited(_synthesizer?.then((s) => s.close(), onError: (_) {}));
    _synthesizer = null;
  }
}

/// The voice model in its own isolate: one sentence takes up to seconds.
class _Synthesizer {
  _Synthesizer(this._requests);

  final SendPort _requests;

  static Future<_Synthesizer> start(String dir) async {
    final ready = ReceivePort();
    await Isolate.spawn(_serve, (dir, ready.sendPort), onError: ready.sendPort);
    final answer = await ready.first;
    if (answer is! SendPort) throw StateError('The voice did not start: $answer');
    return _Synthesizer(answer);
  }

  Future<String> speak(String text, int speaker, String path) async {
    final done = ReceivePort();
    _requests.send((text, speaker, path, done.sendPort));
    final error = await done.first;
    if (error != null) throw StateError('The voice failed: $error');
    return path;
  }

  void close() => _requests.send(null);

  static void _serve((String, SendPort) start) {
    final (dir, ready) = start;
    initBindings();
    final tts = OfflineTts(
      OfflineTtsConfig(
        model: OfflineTtsModelConfig(
          supertonic: OfflineTtsSupertonicModelConfig(
            durationPredictor: '$dir/duration_predictor.int8.onnx',
            textEncoder: '$dir/text_encoder.int8.onnx',
            vectorEstimator: '$dir/vector_estimator.int8.onnx',
            vocoder: '$dir/vocoder.int8.onnx',
            ttsJson: '$dir/tts.json',
            unicodeIndexer: '$dir/unicode_indexer.bin',
            voiceStyle: '$dir/voice.bin',
          ),
          numThreads: (Platform.numberOfProcessors ~/ 2).clamp(1, 4),
        ),
      ),
    );
    final requests = ReceivePort();
    ready.send(requests.sendPort);
    requests.listen((request) {
      if (request is! (String, int, String, SendPort)) {
        tts.free();
        requests.close();
        return;
      }
      final (text, speaker, path, done) = request;
      try {
        final russian = isRussian(text);
        final audio = tts.generateWithConfig(
          text: russian ? speakableRussian(text) : text,
          config: OfflineTtsGenerationConfig(
            sid: speaker,
            extra: {'lang': russian ? 'ru' : 'en'},
          ),
        );
        final written =
            audio.samples.isNotEmpty &&
            writeWave(filename: path, samples: audio.samples, sampleRate: audio.sampleRate);
        done.send(written ? null : 'no sound');
      } on Object catch (e) {
        done.send('$e');
      }
    });
  }
}
