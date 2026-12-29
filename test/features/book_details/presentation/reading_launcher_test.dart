import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/features/book_details/presentation/reading_launcher.dart';
import 'package:glibusta/features/reader/data/online_read_service.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _SlowService extends Fake implements OnlineReadService {
  final Completer<String> finished = Completer<String>();
  bool cancelled = false;

  @override
  Future<String> prepare(
    String bookId,
    List<BookFormat> availableFormats, {
    void Function(int received, int total)? onProgress,
    Future<void>? onCancel,
  }) {
    onProgress?.call(40, 100);
    unawaited(
      onCancel?.then((_) {
        cancelled = true;
        if (!finished.isCompleted) {
          finished.completeError(const HttpException(message: 'Cancelled'));
        }
      }),
    );
    return finished.future;
  }
}

void main() {
  const book = Book(
    id: '1',
    title: 'Книга',
    authorIds: [],
    genreIds: [],
    description: null,
    coverUrl: null,
    publishDate: null,
    source: BookSourceInfo(sourceId: '1', sourceUrl: 'https://example.org/b/1'),
    availableFormats: [BookFormat.fb2],
  );

  Future<void> open(WidgetTester tester, OnlineReadService service) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => unawaited(startReading(context, ref, book, isDownloaded: false)),
                child: const Text('Читать'),
              ),
            ),
          ),
        ),
        GoRoute(path: '/reader/:id', builder: (_, _) => const Text('Читалка')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onlineReadServiceProvider.overrideWithValue(service)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.tap(find.text('Читать'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('loading a book for reading can be cancelled', (tester) async {
    final service = _SlowService();
    await open(tester, service);
    expect(find.textContaining('40 %'), findsOneWidget);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();

    expect(service.cancelled, isTrue);
    expect(find.text('Читать'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the reader opens when the book has been loaded', (tester) async {
    final service = _SlowService();
    await open(tester, service);
    service.finished.complete('/tmp/1.fb2');
    await tester.pumpAndSettle();

    expect(find.text('Читалка'), findsOneWidget);
    expect(find.text('Отмена'), findsNothing);
  });
}
