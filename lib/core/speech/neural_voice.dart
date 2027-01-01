import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'speech_text.dart';
import 'synthesizer.dart';
import 'voice_catalog.dart';
import 'voice_pack.dart';

/// Speaks with the downloaded voices. A sentence is played while the next ones are prepared.
class NeuralVoice {
  final _store = VoiceStore(packs: voiceCatalog);
  late final AudioPlayer _player = AudioPlayer();
  Future<Synthesizer>? _synthesizer;
  VoicePack? _started;
  Timer? _idle;
  var _run = 0;
  var _active = 0;
  var _paused = false;
  var _loaded = false;

  /// The chosen voice, or null when the system must speak.
  Future<VoiceChoice?> chosen() => _store.choice();

  /// Returns when [text] is spoken to the end or stopped; true means the end.
  Future<bool> speak(
    String text, {
    required VoiceChoice voice,
    required double Function() rate,
  }) async {
    await stop();
    final run = _run;
    _idle?.cancel();
    _active++;
    try {
      final pieces = speechPieces(text);
      if (pieces.isEmpty) return true;
      final pack = voice.pack;
      final folder = (await _store.directory(pack)).path;
      if (run != _run) return false;
      if (_started != pack) _release();
      _started = pack;
      final dir = Directory('${(await getTemporaryDirectory()).path}/speech');
      // The sound of what was read before is not needed any more.
      if (_synthesizer == null && dir.existsSync()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      if (run != _run) return false;
      final synthesizer = await (_synthesizer ??= Synthesizer.start(pack.engine, folder));
      // Long sentences take longer than a short one before them sounds.
      const ahead = 3;
      final ready = <Future<String>>[];
      void prepareNext() {
        final i = ready.length;
        if (i >= pieces.length) return;
        Future<String> prepare() => run != _run
            ? Future.syncValue('')
            : synthesizer.speak(
                pieces[i],
                voice.speaker,
                '${dir.path}/$run-${i % (ahead + 2)}.wav',
              );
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
