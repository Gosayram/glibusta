import 'dart:async';
import 'dart:math';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../speech/neural_voice.dart';
import '../speech/voice_pack.dart';

/// The device has no voice for the language of the text.
class SpeechUnavailable implements Exception {
  const SpeechUnavailable();

  static const message =
      'На устройстве нет голоса для этого языка. Скачайте его: Настройки → Голоса для чтения вслух';
}

/// LW-11.1/11.2: TTS controller with headphone auto-pause/resume.
/// ponytail: singleton — single TTS instance shared across app.
/// Listeners hear only of speech that ended by itself: at its end, by an error, by the sleep
/// timer or because the headphones were removed.
class TtsController with ChangeNotifier {
  /// Lowest playback-speed multiplier offered by the reader controls.
  static const double minPlaybackRate = 0.5;

  /// Highest playback-speed multiplier offered by the reader controls.
  static const double maxPlaybackRate = 3;

  static const double _defaultNativeRate = 0.5;
  static const double _defaultPlaybackRate = 1;

  TtsController._({
    FlutterTts Function()? ttsFactory,
    Timer Function(Duration, void Function())? timerFactory,
  }) : _ttsFactory = ttsFactory ?? FlutterTts.new,
       _timerFactory = timerFactory ?? Timer.new,
       _neural = NeuralVoice();
  static final TtsController instance = TtsController._();

  @visibleForTesting
  TtsController.forTesting(
    FlutterTts Function() ttsFactory, {
    Timer Function(Duration, void Function())? timerFactory,
    NeuralVoice? neural,
  }) : _neural = neural,
       _ttsFactory = ttsFactory,
       _timerFactory = timerFactory ?? Timer.new;

  final FlutterTts Function() _ttsFactory;
  final Timer Function(Duration, void Function()) _timerFactory;

  /// The downloaded voices, used instead of the system when the reader chose one.
  final NeuralVoice? _neural;
  var _neuralSpeaks = false;
  var _request = 0;
  late FlutterTts _tts;
  var _isTtsInitialized = false;
  var _ttsAvailable = false;
  bool _isPlaying = false;
  String _lastLang = 'ru-RU';
  late double _lastRate;
  var _playbackRate = _defaultPlaybackRate;
  String? _lastText;
  var _isPaused = false;
  StreamSubscription<dynamic>? _noisySub;
  Timer? _sleepTimer;
  Duration? _sleepTimerDuration;
  var _sleepTimerGeneration = 0;

  void _ensureTts() {
    if (_isTtsInitialized) return;

    try {
      _tts = _ttsFactory();
      _ttsAvailable = true;
    } on Object catch (e) {
      _ttsAvailable = false;
      debugPrint('TTS unavailable: $e');
      return;
    }
    _lastLang = 'ru-RU';
    _lastRate = _defaultNativeRate;
    // ponytail: reset state on natural completion — otherwise
    // isPlaying stays true and pause/stop buttons show wrong state.
    _tts
      ..setCompletionHandler(() {
        _isPlaying = false;
        _isPaused = false;
        notifyListeners();
      })
      ..setErrorHandler((message) {
        debugPrint('TTS failed: $message');
        _isPlaying = false;
        _isPaused = false;
        notifyListeners();
      });
    _isTtsInitialized = true;
  }

  /// Start listening for headphone removal events.
  Future<void> init() async {
    if (_noisySub != null) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        if (_isPlaying) {
          stop();
          notifyListeners();
          debugPrint('TTS auto-paused: headphone removed');
        }
      });
    } on Object catch (e) {
      debugPrint('TTS headphone listener failed: $e');
    }
  }

  /// Throws [SpeechUnavailable] when nothing can read the text.
  Future<void> speak(String text, {String? lang, double? rate}) async {
    final request = ++_request;
    final neural = _neural;
    if (neural != null) {
      VoiceChoice? voice;
      try {
        voice = await neural.chosen();
      } on Object catch (e) {
        debugPrint('Downloaded voice is unavailable: $e');
      }
      if (request != _request) return;
      if (voice != null) {
        if (_isTtsInitialized && _ttsAvailable) await _tts.stop();
        if (request != _request) return;
        _lastText = text;
        _neuralSpeaks = true;
        _isPlaying = true;
        _isPaused = false;
        unawaited(_speakNeural(neural, text, voice));
        return;
      }
      if (_neuralSpeaks) await neural.stop();
      _neuralSpeaks = false;
    }
    await _speakSystem(text, lang: lang, rate: rate);
  }

  Future<void> _speakNeural(NeuralVoice neural, String text, VoiceChoice voice) async {
    final request = _request;
    try {
      final ended = await neural.speak(text, voice: voice, rate: () => _playbackRate);
      if (!ended || request != _request) return;
    } on Object catch (e) {
      debugPrint('Downloaded voice failed: $e');
      if (request != _request) return;
      // The system still can read the text.
      _neuralSpeaks = false;
      if (_isPlaying) {
        try {
          return await _speakSystem(text);
        } on SpeechUnavailable {
          debugPrint('The system has no voice either');
        }
      }
    }
    _isPlaying = false;
    _isPaused = false;
    notifyListeners();
  }

  Future<void> _speakSystem(String text, {String? lang, double? rate}) async {
    _ensureTts();
    if (!_ttsAvailable) throw const SpeechUnavailable();
    // Stopping would make the engine forget the position kept by pause().
    final isResuming = _isPaused && text == _lastText;
    if (!isResuming) {
      await _tts.stop();
    }
    _lastText = text;
    if (lang != null) _lastLang = lang;
    if (rate != null) _lastRate = rate;
    // Without an engine speak() of the plugin never returns.
    if (await _tts.setLanguage(_lastLang) == 0) {
      _isPlaying = false;
      _isPaused = false;
      throw const SpeechUnavailable();
    }
    try {
      await _tts.setSpeechRate(_lastRate);
      // Soft hyphens may be spoken as breaks inside words.
      await _tts.speak(text.replaceAll('\u00AD', ''));
      _isPlaying = true;
      _isPaused = false;
    } on Object catch (e) {
      debugPrint('TTS speak failed: $e');
      _isPlaying = false;
    }
  }

  /// Pauses the current utterance when the platform supports it.
  ///
  /// The `flutter_tts` Android implementation resumes through its own tracked
  /// range offset when [resume] speaks the same text again.
  Future<void> pause() async {
    if (_neuralSpeaks && _isPlaying) {
      _isPlaying = false;
      _isPaused = true;
      return _neural!.pause();
    }
    if (!_isTtsInitialized || !_isPlaying || !_ttsAvailable) return;
    await _tts.pause();
    _isPlaying = false;
    _isPaused = true;
  }

  /// Resumes the last paused utterance through the platform TTS engine.
  Future<void> resume() async {
    if (_neuralSpeaks && _isPaused) {
      _isPlaying = true;
      _isPaused = false;
      return _neural!.resume();
    }
    if (_isPaused && _lastText != null) {
      await speak(_lastText!, lang: _lastLang, rate: _lastRate);
    }
  }

  void stop() {
    _request++;
    _isPlaying = false;
    _isPaused = false;
    if (_neuralSpeaks) {
      _neuralSpeaks = false;
      unawaited(_neural!.stop());
    }
    if (_isTtsInitialized && _ttsAvailable) {
      _tts.stop(); // ignore: discarded_futures
    }
  }

  bool get isPlaying => _isPlaying;

  bool get isPaused => _isPaused;

  bool get hasLastText => _lastText != null;

  /// Reader-facing speech-speed multiplier, from 0.5× to 3×.
  double get playbackRate => _playbackRate;

  /// Language used for the next utterance when the caller does not override it.
  String get language => _lastLang;

  /// Selects the language for subsequent utterances without interrupting speech.
  Future<void> setLanguage(String language) async {
    final String normalizedLanguage = language.trim();
    if (normalizedLanguage.isEmpty) {
      throw ArgumentError.value(language, 'language', 'Must not be empty');
    }

    _ensureTts();
    _lastLang = normalizedLanguage;
    if (!_ttsAvailable) return;
    await _tts.setLanguage(_lastLang);
  }

  /// Changes the speed for the next utterance without interrupting speech.
  ///
  /// `flutter_tts` uses a platform-native 0–1 rate. The reader presents the
  /// more familiar multiplier range and maps it to that native scale.
  Future<void> setPlaybackRate(double rate) async {
    if (rate < minPlaybackRate || rate > maxPlaybackRate) {
      throw ArgumentError.value(
        rate,
        'rate',
        'Must be between $minPlaybackRate and $maxPlaybackRate',
      );
    }

    _ensureTts();
    _playbackRate = rate;
    // Android takes any multiplier, the other platforms stop at 1.
    _lastRate = defaultTargetPlatform == TargetPlatform.android ? rate / 2 : min(rate / 2, 1);
    if (!_ttsAvailable) return;
    await _tts.setSpeechRate(_lastRate);
  }

  /// Stops speech after [duration]. Starting a new timer replaces the old one.
  void startSleepTimer(Duration duration) {
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'Must be greater than zero');
    }

    cancelSleepTimer();
    final int generation = ++_sleepTimerGeneration;
    _sleepTimerDuration = duration;
    _sleepTimer = _timerFactory(duration, () {
      if (generation != _sleepTimerGeneration) return;

      _sleepTimer = null;
      _sleepTimerDuration = null;
      stop();
      notifyListeners();
    });
  }

  /// Cancels the pending sleep timer without changing current speech.
  void cancelSleepTimer() {
    _sleepTimerGeneration++;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerDuration = null;
  }

  /// Whether a timer is currently scheduled to stop speech.
  bool get hasSleepTimer => _sleepTimer != null;

  /// Initially scheduled duration for the active sleep timer.
  Duration? get sleepTimerDuration => _sleepTimerDuration;

  @override
  void dispose() {
    cancelSleepTimer();
    _noisySub?.cancel(); // ignore: discarded_futures
    _noisySub = null;
    _lastText = null;
    if (_neuralSpeaks) unawaited(_neural!.stop());
    if (_isTtsInitialized && _ttsAvailable) {
      _tts.stop(); // ignore: discarded_futures
    }
    _isPlaying = false;
    _isPaused = false;
    super.dispose();
  }
}
