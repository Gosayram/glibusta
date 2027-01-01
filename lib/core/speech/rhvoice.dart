import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// RHVoice: small voices that even a weak phone speaks with. Built by scripts/build-rhvoice.sh.
///
/// The structures follow RHVoice.h of the same version.
final class _Callbacks extends Struct {
  external Pointer<NativeFunction<_SetSampleRate>> setSampleRate;
  external Pointer<NativeFunction<_PlaySpeech>> playSpeech;
  @Array(7)
  // Marks, word and sentence bounds, sounds, the end: not used.
  external Array<Pointer<Void>> unused;
}

final class _InitParams extends Struct {
  external Pointer<Utf8> dataPath;
  external Pointer<Utf8> configPath;
  external Pointer<Pointer<Utf8>> resourcePaths;
  external _Callbacks callbacks;
  @Uint32()
  external int options;
}

final class _SynthParams extends Struct {
  external Pointer<Utf8> voiceProfile;
  @Array(3)
  external Array<Double> absolute;
  @Array(3)
  external Array<Double> relative;
  @Int32()
  external int punctuationMode;
  external Pointer<Utf8> punctuationList;
  @Int32()
  external int capitalsMode;
  @Int32()
  external int flags;
}

final class _VoiceInfo extends Struct {
  external Pointer<Utf8> language;
  external Pointer<Utf8> name;
  @Int32()
  external int gender;
  external Pointer<Utf8> country;
}

typedef _SetSampleRate = Int32 Function(Int32, Pointer<Void>);
typedef _PlaySpeech = Int32 Function(Pointer<Int16>, Uint32, Pointer<Void>);

class RhVoice {
  /// [resources] are the folders of the language and of the voice.
  RhVoice(List<String> resources, {String? library})
    : _lib = DynamicLibrary.open(
        library ?? (Platform.isMacOS ? 'libRHVoice.dylib' : 'libRHVoice.so'),
      ) {
    _engine = using((arena) {
      final params = arena<_InitParams>();
      final empty = ''.toNativeUtf8(allocator: arena);
      final paths = arena<Pointer<Utf8>>(resources.length + 1);
      for (final (i, path) in resources.indexed) {
        paths[i] = path.toNativeUtf8(allocator: arena);
      }
      paths[resources.length] = nullptr;
      params.ref
        ..dataPath = empty
        // Must not be empty; no settings file is there.
        ..configPath = paths[0]
        ..resourcePaths = paths
        ..options = 0
        ..callbacks.setSampleRate = _onRate.nativeFunction
        ..callbacks.playSpeech = _onSpeech.nativeFunction;
      for (var i = 0; i < 7; i++) {
        params.ref.callbacks.unused[i] = nullptr;
      }
      return _lib.lookupFunction<
        Pointer<Void> Function(Pointer<_InitParams>),
        Pointer<Void> Function(Pointer<_InitParams>)
      >('RHVoice_new_tts_engine')(params);
    });
    if (_engine == nullptr) {
      _close();
      throw StateError('RHVoice did not start');
    }
    final count = _lib.lookupFunction<Uint32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'RHVoice_get_number_of_voices',
    )(_engine);
    if (count == 0) {
      free();
      throw StateError('RHVoice found no voice');
    }
    _voice = _lib
        .lookupFunction<
          Pointer<_VoiceInfo> Function(Pointer<Void>),
          Pointer<_VoiceInfo> Function(Pointer<Void>)
        >('RHVoice_get_voices')(_engine)
        .ref
        .name
        .toDartString();
  }

  final DynamicLibrary _lib;
  late final Pointer<Void> _engine;
  late final String _voice;
  var _rate = 0;
  final _sound = BytesBuilder();

  late final _onRate = NativeCallable<_SetSampleRate>.isolateLocal(
    (int rate, Pointer<Void> _) {
      _rate = rate;
      return 1;
    },
    exceptionalReturn: 0,
  );

  late final _onSpeech = NativeCallable<_PlaySpeech>.isolateLocal(
    (Pointer<Int16> samples, int count, Pointer<Void> _) {
      _sound.add(samples.cast<Uint8>().asTypedList(count * 2));
      return 1;
    },
    exceptionalReturn: 0,
  );

  /// Mono sound of 16 bits.
  ({Int16List samples, int sampleRate}) speak(String text) {
    _sound.clear();
    final spoken = using((arena) {
      final params = arena<_SynthParams>();
      params.ref
        ..voiceProfile = _voice.toNativeUtf8(allocator: arena)
        ..punctuationMode = 0
        ..punctuationList = nullptr
        ..capitalsMode = 0
        ..flags = 0;
      for (var i = 0; i < 3; i++) {
        params.ref.absolute[i] = 0;
        params.ref.relative[i] = 1;
      }
      final utf8Text = text.toNativeUtf8(allocator: arena);
      final message = _lib
          .lookupFunction<
            Pointer<Void> Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Uint32,
              Int32,
              Pointer<_SynthParams>,
              Pointer<Void>,
            ),
            Pointer<Void> Function(
              Pointer<Void>,
              Pointer<Utf8>,
              int,
              int,
              Pointer<_SynthParams>,
              Pointer<Void>,
            )
          >('RHVoice_new_message')(_engine, utf8Text, utf8Text.length, 0, params, nullptr);
      if (message == nullptr) return false;
      final ok =
          _lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
            'RHVoice_speak',
          )(message) !=
          0;
      _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
        'RHVoice_delete_message',
      )(message);
      return ok;
    });
    if (!spoken) throw StateError('RHVoice did not speak');
    return (samples: Int16List.sublistView(_sound.takeBytes()), sampleRate: _rate);
  }

  void free() {
    _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
      'RHVoice_delete_tts_engine',
    )(_engine);
    _close();
  }

  void _close() {
    _onRate.close();
    _onSpeech.close();
  }
}
