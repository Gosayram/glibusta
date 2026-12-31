import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/book_details/presentation/widgets/book_header.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> show(WidgetTester tester, {required List<String> ids}) async {
    final book = Book(
      id: '1',
      title: 'Журнал',
      authorIds: ids,
      authorNames: [for (var i = 1; i <= ids.length; i++) 'Автор $i'],
      genreIds: const [],
      description: null,
      coverUrl: null,
      publishDate: null,
      availableFormats: const [],
      source: const BookSourceInfo(sourceId: 'lib.example', sourceUrl: ''),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: SingleChildScrollView(
              child: BookHeader(
                book: book,
                details: BookDetails(
                  book: book,
                  description: '',
                  downloadUrls: const [],
                  availableFormats: const [],
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/author/:id',
          builder: (_, state) => Text('Страница ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
  }

  testWidgets('many authors are folded, a tap opens the page of one', (tester) async {
    await show(tester, ids: [for (var i = 1; i <= 20; i++) '10$i']);
    expect(find.text('Автор 3'), findsOneWidget);
    expect(find.text('Автор 4'), findsNothing);

    await tester.tap(find.text('Ещё 17'));
    await tester.pumpAndSettle();
    expect(find.text('Автор 20'), findsOneWidget);

    await tester.tap(find.text('Автор 2'));
    await tester.pumpAndSettle();
    expect(find.text('Страница 102'), findsOneWidget);
  });

  testWidgets('an author of an imported file is not a link', (tester) async {
    await show(tester, ids: ['a1b2c3']);
    expect(
      find.ancestor(of: find.text('Автор 1'), matching: find.byType(InkWell)),
      findsNothing,
    );
  });
}
