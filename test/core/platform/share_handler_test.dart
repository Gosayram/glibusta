import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/platform/share_handler.dart';
import 'package:glibusta/core/services/background_task_provider.dart';
import 'package:glibusta/core/services/task_queue_service.dart';
import 'package:glibusta/features/library/data/book_import_service.dart';
import 'package:material_ui/material_ui.dart';

class FakeTaskQueueService extends Fake implements TaskQueueService {
  @override
  Future<T> run<T>({
    required BackgroundTaskType type,
    required String message,
    required Future<T> Function() task,
    String Function(T result)? successMessage,
  }) => task();
}

void main() {
  const file = {'uri': 'content://downloads/document/42', 'name': 'Моя книга.epub'};
  late List<Map<String, Object>> waiting;

  Future<BuildContext> pumpContext(WidgetTester tester) async {
    waiting = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(ShareHandler.channel, (
      call,
    ) async {
      final files = waiting;
      waiting = [];
      return files;
    });
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (buildContext) {
            context = buildContext;
            return const SizedBox();
          },
        ),
      ),
    );
    return context;
  }

  ShareHandler handlerWith(SharedUriCache cache) {
    final handler = ShareHandler(
      taskQueue: FakeTaskQueueService(),
      forceEnable: true,
      cacheSharedUri: cache,
    );
    addTearDown(handler.dispose);
    return handler;
  }

  /// What the activity does when a file comes to a running app.
  void sendWhileRunning(WidgetTester tester) => unawaited(
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      ShareHandler.channel.name,
      ShareHandler.channel.codec.encodeMethodCall(const MethodCall('shared')),
      (_) {},
    ),
  );

  testWidgets('imports a copy of a shared file and deletes the copy', (tester) async {
    final context = await pumpContext(tester);
    waiting = [file];
    final copy = File('${Directory.systemTemp.path}/shared_copy.epub')..writeAsStringSync('book');
    final uris = <String>[];
    final imports = <(String, String?)>[];

    await tester.runAsync(() async {
      handlerWith((uri) async {
        uris.add(uri);
        return copy.path;
      }).init(context, (path, {fallbackTitle}) async {
        imports.add((path, fallbackTitle));
        return ImportResult.failure('test import result');
      });
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(uris, ['content://downloads/document/42']);
    expect(imports, [(copy.path, 'Моя книга')]);
    expect(copy.existsSync(), isFalse);
  });

  testWidgets('a file tapped in another app is opened, a sent one is only added', (tester) async {
    final context = await pumpContext(tester);
    final opened = <String>[];
    final handler = handlerWith((_) async => '/cache/tapped.epub');
    for (final (open, result) in [
      (true, ImportResult.success('Книга', bookId: 'new')),
      (true, ImportResult.duplicate('Книга', 'hash', existingBookId: 'old')),
      (false, ImportResult.failure('sent')),
    ]) {
      waiting = [
        {...file, 'open': open},
      ];
      handler.init(context, (_, {fallbackTitle}) async => result, openBook: opened.add);
      await tester.pump();
    }
    expect(opened, ['new', 'old']);
  });

  testWidgets('handles a failed copy without an uncaught error', (tester) async {
    final context = await pumpContext(tester);
    waiting = [file];
    var imported = false;
    handlerWith((_) async => throw StateError('permission was revoked')).init(context, (
      _, {
      fallbackTitle,
    }) async {
      imported = true;
      return ImportResult.failure('unexpected');
    });
    await tester.pump();
    await tester.pump();

    expect(imported, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a file sent to a running app is imported once after a new init', (tester) async {
    final context = await pumpContext(tester);
    final handler = handlerWith((_) async => '/cache/reopened.epub');
    final first = <String>[];
    final second = <String>[];
    for (final imports in [first, second]) {
      handler.init(context, (path, {fallbackTitle}) async {
        imports.add(path);
        return ImportResult.failure('test import result');
      });
      await tester.pump();
    }

    waiting = [file];
    // Not awaited: deleting the copy is real file work, it never ends in fake time.
    sendWhileRunning(tester);
    await tester.pump();

    expect(first, isEmpty);
    expect(second, ['/cache/reopened.epub']);
  });

  testWidgets('does not finish a stale import after a new init', (tester) async {
    final context = await pumpContext(tester);
    waiting = [file];
    final cachedPath = Completer<String?>();
    final handler = handlerWith((_) => cachedPath.future);
    final imports = <String>[];
    Future<ImportResult> import(String path, {String? fallbackTitle}) async {
      imports.add(path);
      return ImportResult.failure('unexpected');
    }

    handler.init(context, import);
    await tester.pump();
    handler.init(context, import);
    cachedPath.complete('/cache/stale.epub');
    await tester.pump();
    await tester.pump();

    expect(imports, isEmpty);
  });
}
