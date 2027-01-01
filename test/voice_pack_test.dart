import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/speech/voice_catalog.dart';
import 'package:glibusta/core/speech/voice_pack.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serves [content], and breaks the connection after [cutAfter] bytes once.
class _Server implements HttpClientAdapter {
  _Server(this.content, {this.cutAfter});

  final Map<String, List<int>> content;
  int? cutAfter;
  final ranges = <Object?>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    final range = options.headers['range'] as String?;
    ranges.add(range);
    final start = range == null ? 0 : int.parse(RegExp(r'\d+').stringMatch(range)!);
    final body = Uint8List.fromList(content[options.uri.pathSegments.last]!.sublist(start));
    final cut = cutAfter;
    cutAfter = null;
    return ResponseBody(
      cut == null
          ? Stream.value(body)
          : () async* {
              yield Uint8List.sublistView(body, 0, cut);
              throw const SocketException('lost');
            }(),
      range == null ? 200 : 206,
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory root;
  final zip = ZipEncoder().encode(
    Archive()
      ..addFile(ArchiveFile.string('model.onnx', 'model'))
      ..addFile(ArchiveFile.string('big.onnx', 'not needed')),
  );
  final content = {'a.bin': utf8.encode('first voice file'), 'data.zip': zip};
  VoiceFile file(String name, {String? unpackTo}) => VoiceFile(
    'https://voices.test/$name',
    content[name]!.length,
    '${sha256.convert(content[name]!)}',
    unpackTo: unpackTo,
  );
  final pack = VoicePack(
    id: 'one',
    engine: VoiceEngine.rhvoice,
    speakers: const {0: 'А', 1: 'Б'},
    files: [
      file('a.bin'),
      file('data.zip', unpackTo: 'voice'),
      file('data.zip', unpackTo: 'lang'),
    ],
    unused: const ['voice/big.onnx'],
  );

  VoiceStore store(_Server server) => VoiceStore(
    packs: [pack],
    dio: Dio()..httpClientAdapter = server,
    root: () async => root,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('voices');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('an interrupted download goes on from the same place and is unpacked', () async {
    final server = _Server(content, cutAfter: 5);
    final voices = store(server);
    await expectLater(voices.download(pack), throwsA(isA<DioException>()));
    expect(await voices.isInstalled(pack), isFalse);

    final progress = <double>[];
    // Like a screen, it holds what cannot be sent to another isolate.
    final screen = ReceivePort();
    addTearDown(screen.close);
    await voices.download(
      pack,
      onProgress: (value) => screen.isBroadcast ? null : progress.add(value),
    );
    expect(server.ranges, [null, 'bytes=5-', null, null]);
    expect(await voices.isInstalled(pack), isTrue);
    expect(progress.last, 1);
    final dir = await voices.directory(pack);
    final names = [
      for (final entry in dir.listSync(recursive: true))
        if (entry is File) entry.path.substring(dir.path.length + 1),
    ]..sort();
    expect(names, ['a.bin', 'lang/big.onnx', 'lang/model.onnx', 'voice/model.onnx']);
    expect(File('${dir.path}/a.bin').readAsStringSync(), 'first voice file');
  });

  test('a damaged file is not accepted', () async {
    final voices = store(_Server({...content, 'a.bin': utf8.encode('FIRST voice file')}));
    await expectLater(voices.download(pack), throwsFormatException);
    expect(await voices.isInstalled(pack), isFalse);
    await store(_Server(content)).download(pack);
    expect(await voices.isInstalled(pack), isTrue);
  });

  test('deleting the chosen voice returns the system voice', () async {
    final voices = store(_Server(content));
    await voices.download(pack);
    await voices.select((pack: pack, speaker: 1));
    expect(await voices.choice(), (pack: pack, speaker: 1));
    await voices.delete(pack);
    expect(await voices.choice(), isNull);
    expect(await voices.isInstalled(pack), isFalse);
  });

  test('a build to share has no Silero: its licence does not go with the GPL', () {
    expect(voiceCatalog.where((pack) => pack.engine == VoiceEngine.silero), isEmpty);
  });

  test('every voice of the catalogue has its own place and checked files', () {
    expect({for (final pack in voiceCatalog) pack.id}, hasLength(voiceCatalog.length));
    for (final pack in voiceCatalog) {
      expect(pack.id, isNot(contains(':')));
      for (final file in pack.files) {
        expect(file.url, startsWith('https://'));
        expect(file.hash, hasLength(64));
      }
    }
  });
}
