import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/downloads/data/background_download_service.dart';
import 'package:glibusta/features/downloads/domain/download_repository.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRepository extends Mock implements DownloadRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a download carries the session only to the site it belongs to', () async {
    SharedPreferences.setMockInitialValues({});
    final sent = <String>[];
    const channel = MethodChannel('com.bbflight.background_downloader');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'enqueue') return null;
      sent.add((call.arguments as List).first as String);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final service = BackgroundDownloadService(
      _MockRepository(),
      (url) async => url.startsWith('https://lib.example/') ? 'SESS=secret' : null,
    );
    for (final (id, url) in [
      ('t1', 'https://lib.example/b/1/fb2'),
      ('t2', 'https://example.org/1.fb2'),
    ]) {
      await service.enqueue(
        taskId: id,
        bookId: id,
        bookTitle: 'Book',
        format: BookFormat.fb2,
        sourceUrl: url,
      );
    }

    final headers = [
      for (final task in sent) (jsonDecode(task) as Map)['headers'] as Map,
    ];
    expect(headers.first['Cookie'], 'SESS=secret');
    expect(headers.last.containsKey('Cookie'), isFalse);
    expect(headers.last['User-Agent'], isNotEmpty);
  });
}
