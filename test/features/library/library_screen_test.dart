import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/library/data/book_repository_impl.dart';
import 'package:glibusta/features/library/domain/book_repository.dart';
import 'package:glibusta/features/library/presentation/library_screen.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:material_ui/material_ui.dart';

class _FakeBookRepository implements BookRepository {
  @override
  Future<List<Book>> getAllBooks() async => [];

  @override
  Future<List<Book>> getPagedBooks({
    required int limit,
    int offset = 0,
    BookSortField sortField = BookSortField.addedAt,
    bool ascending = false,
    String? formatFilter,
    String? collectionId,
  }) async => [];

  @override
  Future<List<Book>> searchBooksPaged(
    String query, {
    required int limit,
    int offset = 0,
    String? formatFilter,
  }) async => [];

  @override
  Future<List<Book>> getBooksByIds(List<String> ids) async => [];

  @override
  Future<List<Book>> searchBooks(String query) async => [];

  @override
  Future<List<Book>> getBooksWithProgress() async => [];

  @override
  Future<Book?> getBookById(String id) async => null;

  @override
  Future<void> saveBook(Book book) async {}

  @override
  Future<void> updateBook(Book book) async {}

  @override
  Future<void> deleteBook(String id) async {}

  @override
  Future<bool> isBookInLibrary(String id) async => false;
}

void main() {
  Widget buildTestWidget() {
    return ProviderScope(
      overrides: [
        bookRepositoryProvider.overrideWithValue(_FakeBookRepository()),
      ],
      child: const MaterialApp(home: LibraryScreen()),
    );
  }

  group('LibraryScreen', () {
    testWidgets('renders app bar with title', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Библиотека'), findsOneWidget);
    });

    testWidgets('back closes the open menu and not the app', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Вид и порядок'));
      await tester.pumpAndSettle();
      expect(find.text('По автору'), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('По автору'), findsNothing);

      // Closed by itself, the menu leaves nothing to go back from.
      await tester.tap(find.byTooltip('Вид и порядок'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Вид и порядок'));
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isFalse);
    });

    testWidgets('shows empty state when no books', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Ваша библиотека пуста'), findsOneWidget);
    });

    testWidgets('shows import buttons when empty', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Перейти в каталог'), findsOneWidget);
      expect(find.text('Добавить книги'), findsOneWidget);
      // Nothing to filter yet.
      expect(find.text('Непрочитано'), findsNothing);
    });

    testWidgets('has search button in app bar', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.search), findsOneWidget);
    });
  });
}
