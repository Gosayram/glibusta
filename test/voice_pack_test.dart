import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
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
  final content = {'a.bin': utf8.encode('first voice file'), 'b.bin': utf8.encode('second')};
  final files = content.map((k, v) => MapEntry(k, (v.length, '${sha256.convert(v)}')));

  VoicePack pack(_Server server) =>
      VoicePack(dio: Dio()..httpClientAdapter = server, root: () async => root, files: files);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('voices');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('an interrupted download goes on from the same place', () async {
    final server = _Server(content, cutAfter: 5);
    final voices = pack(server);
    await expectLater(voices.download(), throwsA(isA<DioException>()));
    expect(await voices.isInstalled(), isFalse);

    final progress = <double>[];
    await voices.download(onProgress: progress.add);
    expect(server.ranges, [null, 'bytes=5-', null]);
    expect(await voices.isInstalled(), isTrue);
    expect(progress.last, 1);
    final dir = await voices.directory();
    expect(File('${dir.path}/a.bin').readAsStringSync(), 'first voice file');
  });

  test('a damaged file is not accepted', () async {
    final voices = pack(_Server({...content, 'b.bin': utf8.encode('SECOND')}));
    await expectLater(voices.download(), throwsFormatException);
    expect(await voices.isInstalled(), isFalse);
    await pack(_Server(content)).download();
    expect(await voices.isInstalled(), isTrue);
  });

  test('deleting the voices returns the system voice', () async {
    final voices = pack(_Server(content));
    await voices.download();
    await voices.select(3);
    expect(await voices.speaker(), 3);
    await voices.delete();
    expect(await voices.speaker(), isNull);
    expect(await voices.isInstalled(), isFalse);
  });
}
