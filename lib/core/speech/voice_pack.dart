import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What speaks the voices of a pack.
enum VoiceEngine { silero, rhvoice, piper, supertonic }

/// A file of a voice. An archive is unpacked into the folder [unpackTo] of the pack.
class VoiceFile {
  const VoiceFile(this.url, this.size, this.hash, {this.unpackTo});

  final String url;
  final int size;

  /// SHA-256: the engines read these files in native code.
  final String hash;
  final String? unpackTo;

  String get name => url.substring(url.lastIndexOf('/') + 1);
}

/// Voices that are downloaded and deleted together, and work offline.
class VoicePack {
  const VoicePack({
    required this.id,
    required this.engine,
    required this.speakers,
    required this.files,
    this.unused = const [],
  });

  final String id;
  final VoiceEngine engine;

  /// The names by their number in the model, the best first.
  final Map<int, String> speakers;
  final List<VoiceFile> files;

  /// Files of the archives that are not needed.
  final List<String> unused;

  int get totalBytes => files.fold(0, (sum, file) => sum + file.size);
}

typedef VoiceChoice = ({VoicePack pack, int speaker});

/// The voices on this device and the one chosen by the reader.
class VoiceStore {
  VoiceStore({required this.packs, Dio? dio, Future<Directory> Function()? root})
    // Not the shared client: it signs requests in to the library site.
    : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 30))),
      _root = root ?? getApplicationSupportDirectory;

  final List<VoicePack> packs;
  final Dio _dio;
  final Future<Directory> Function() _root;

  static const _choiceKey = 'speech_voice';

  Future<Directory> directory(VoicePack pack) async =>
      Directory('${(await _root()).path}/voices/${pack.id}');

  Future<bool> isInstalled(VoicePack pack) async => (await directory(pack)).existsSync();

  /// Downloads what is missing. An interrupted download goes on from where it stopped.
  Future<void> download(
    VoicePack pack, {
    void Function(double)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final target = await directory(pack);
    if (target.existsSync()) return;
    // Renamed when everything is in its place, so a folder is always a whole voice.
    final dir = await Directory('${target.path}.part').create(recursive: true);
    var ready = 0;
    for (final (i, file) in pack.files.indexed) {
      // Several archives have the same name.
      final saved = File('${dir.path}/${file.unpackTo == null ? '' : '$i-'}${file.name}');
      if (!saved.existsSync()) {
        final part = File('${saved.path}.part');
        final start = part.existsSync() ? part.lengthSync() : 0;
        if (start < file.size) {
          await _dio.download(
            file.url,
            part.path,
            cancelToken: cancelToken,
            deleteOnError: false,
            fileAccessMode: FileAccessMode.append,
            options: Options(headers: {if (start > 0) 'range': 'bytes=$start-'}),
            onReceiveProgress: (received, _) =>
                onProgress?.call(min(1, (ready + start + received) / pack.totalBytes)),
          );
        }
        if ('${await sha256.bind(part.openRead()).first}' != file.hash) {
          await part.delete();
          throw const FormatException('The downloaded voice file is damaged');
        }
        await part.rename(saved.path);
      }
      ready += file.size;
      onProgress?.call(ready / pack.totalBytes);
    }
    for (final (i, file) in pack.files.indexed) {
      final folder = file.unpackTo;
      if (folder == null) continue;
      final archive = '${dir.path}/$i-${file.name}';
      final to = '${dir.path}/$folder';
      await _unpack(archive, to);
    }
    for (final (i, file) in pack.files.indexed) {
      if (file.unpackTo != null) await File('${dir.path}/$i-${file.name}').delete();
    }
    for (final name in pack.unused) {
      await File('${dir.path}/$name').delete();
    }
    await dir.rename(target.path);
  }

  /// Apart, so that the isolate does not take the variables of [download] with it.
  static Future<void> _unpack(String archive, String to) =>
      Isolate.run(() => extractFileToDisk(archive, to));

  Future<void> delete(VoicePack pack) async {
    if ((await choice())?.pack == pack) await select(null);
    final dir = await directory(pack);
    if (dir.existsSync()) await dir.delete(recursive: true);
  }

  /// The chosen voice, or null for the voice of the system.
  Future<VoiceChoice?> choice() async {
    final saved = (await SharedPreferences.getInstance()).getString(_choiceKey)?.split(':');
    if (saved == null) return null;
    for (final pack in packs) {
      if (pack.id == saved.first && await isInstalled(pack)) {
        final speaker = int.tryParse(saved.last) ?? 0;
        return (
          pack: pack,
          speaker: pack.speakers.containsKey(speaker) ? speaker : pack.speakers.keys.first,
        );
      }
    }
    return null;
  }

  Future<void> select(VoiceChoice? choice) async {
    final prefs = await SharedPreferences.getInstance();
    await (choice == null
        ? prefs.remove(_choiceKey)
        : prefs.setString(_choiceKey, '${choice.pack.id}:${choice.speaker}'));
  }
}
