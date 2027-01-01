import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The downloadable Supertonic 3 voices: ten speakers, Russian and English, work offline.
class VoicePack {
  VoicePack({Dio? dio, Future<Directory> Function()? root, this.files = supertonic})
    // Not the shared client: it signs requests in to the library site.
    : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 30))),
      _root = root ?? getApplicationSupportDirectory;

  final Dio _dio;
  final Future<Directory> Function() _root;

  /// Size and SHA-256 of each file.
  final Map<String, (int, String)> files;

  static const _speakerKey = 'speech_speaker';
  static const speakerCount = 10;

  static const _url =
      'https://huggingface.co/csukuangfj2/sherpa-onnx-supertonic-3-tts-int8-2026-05-11/resolve/'
      'cca5a0e6c96e1d2c720986bf7e75fcc81dee3ae4/';

  static const supertonic = {
    'duration_predictor.int8.onnx': (
      3700147,
      'c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db',
    ),
    'text_encoder.int8.onnx': (
      36416150,
      'c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff',
    ),
    'tts.json': (8253, '42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09'),
    'unicode_indexer.bin': (
      262144,
      '8402ca48e5189a8950138580b0fff64db6f072f24ac07cd54ba8b2fbb9883b30',
    ),
    'vector_estimator.int8.onnx': (
      78400833,
      '20cd86fa5c6effedfda0e7cffe5b0569ca401c440a0c3a1d72bf39286c0db3fd',
    ),
    'vocoder.int8.onnx': (
      25991073,
      'e923d60f53f95eb1ce235f1dc33ec56d9c057823c96fa6f8acf98f32b0da6152',
    ),
    'voice.bin': (517168, '67d5209b0ee8ce6c74105ffbe12fe6a7628aea3b4ba2fcb308a4a67938a93ce8'),
  };

  int get totalBytes => files.values.fold(0, (sum, file) => sum + file.$1);

  Future<Directory> directory() async => Directory('${(await _root()).path}/voices/supertonic-3');

  Future<bool> isInstalled() async {
    final dir = await directory();
    for (final name in files.keys) {
      if (!File('${dir.path}/$name').existsSync()) return false;
    }
    return true;
  }

  /// Downloads what is missing. An interrupted download goes on from where it stopped.
  Future<void> download({void Function(double)? onProgress, CancelToken? cancelToken}) async {
    final dir = await (await directory()).create(recursive: true);
    var ready = 0;
    for (final MapEntry(key: name, value: (size, hash)) in files.entries) {
      final file = File('${dir.path}/$name');
      if (!file.existsSync()) {
        final part = File('${file.path}.part');
        final start = part.existsSync() ? part.lengthSync() : 0;
        if (start < size) {
          await _dio.download(
            '$_url$name',
            part.path,
            cancelToken: cancelToken,
            deleteOnError: false,
            fileAccessMode: FileAccessMode.append,
            options: Options(headers: {if (start > 0) 'range': 'bytes=$start-'}),
            onReceiveProgress: (received, _) =>
                onProgress?.call(min(1, (ready + start + received) / totalBytes)),
          );
        }
        if ('${await sha256.bind(part.openRead()).first}' != hash) {
          await part.delete();
          throw const FormatException('The downloaded voice file is damaged');
        }
        await part.rename(file.path);
      }
      ready += size;
      onProgress?.call(ready / totalBytes);
    }
  }

  Future<void> delete() async {
    await select(null);
    final dir = await directory();
    if (dir.existsSync()) await dir.delete(recursive: true);
  }

  /// The speaker chosen by the reader, or null for the voice of the system.
  Future<int?> speaker() async => (await SharedPreferences.getInstance()).getInt(_speakerKey);

  Future<void> select(int? speaker) async {
    final prefs = await SharedPreferences.getInstance();
    await (speaker == null ? prefs.remove(_speakerKey) : prefs.setInt(_speakerKey, speaker));
  }
}
