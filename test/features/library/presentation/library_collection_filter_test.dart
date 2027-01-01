import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/library/presentation/library_screen.dart';
import 'package:glibusta/features/settings/presentation/tag_management_screen.dart';
import 'package:glibusta/shared/widgets/book_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;

  Future<void> open(WidgetTester tester, Widget screen) async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    for (final id in ['1', '2', '3']) {
      await db.bookDao.insertBook(SavedBooksCompanion.insert(id: id, title: 'Книга $id'));
    }
    await db.tagDao.insertTag(TagsCompanion.insert(id: 't', name: 'Отпуск'));
    await db.tagDao.setBookTags('2', ['t']);
    await db.collectionDao.insertCollection(CollectionsCompanion.insert(id: 'c', name: 'Любимое'));
    await db.collectionDao.addBookToCollection('1', 'c');
    await db.collectionDao.addBookToCollection('2', 'c');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: screen, builder: FlutterSmartDialog.init()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a tag and a collection filter the books and follow their changes', (tester) async {
    List<String> shown() => [
      for (final card in tester.widgetList<BookCard>(find.byType(BookCard))) card.book.title,
    ]..sort();

    await open(tester, const LibraryScreen());
    expect(shown(), ['Книга 1', 'Книга 2', 'Книга 3']);

    await tap(tester, find.widgetWithText(FilterChip, 'Коллекция'));
    await tap(tester, find.text('Любимое'));
    expect(shown(), ['Книга 1', 'Книга 2']);

    await tap(tester, find.widgetWithText(FilterChip, 'Тег'));
    await tap(tester, find.widgetWithText(MenuItemButton, 'Отпуск'));
    expect(shown(), ['Книга 2']);

    await db.collectionDao.removeBookFromCollection('2', 'c');
    await tester.pumpAndSettle();
    expect(shown(), isEmpty);
    await close(tester);
  });

  testWidgets('a collection is created from the sheet of a book', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.reset);
    await open(tester, const LibraryScreen());
    await tester.longPress(find.byType(BookCard).first);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Действия с книгой'));
    await tap(tester, find.text('В коллекцию'));
    await tap(tester, find.text('Новая'));
    await tester.enterText(find.byType(TextField), 'Дача');
    await tester.tap(find.text('Создать'));
    await tester.pump(const Duration(milliseconds: 50));
    // The keyboard goes away while the dialog is still closing.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    await tap(tester, find.text('Сохранить'));

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1)); // the toasts, one after another
    }
    expect((await db.collectionDao.getAllCollections()).last.bookIds, hasLength(1));
    await close(tester);
  });

  testWidgets('a tag is created from the sheet of a book', (tester) async {
    await open(tester, const LibraryScreen());
    await tester.longPress(find.byType(BookCard).first);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Действия с книгой'));
    await tap(tester, find.text('Теги'));
    await tap(tester, find.text('Новый'));
    await tester.enterText(find.byType(TextField), 'Дача');
    await tap(tester, find.text('Создать'));
    await tap(tester, find.text('Сохранить'));

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1)); // the toast
    }
    final tag = (await db.tagDao.getAllTags()).singleWhere((tag) => tag.name == 'Дача');
    expect(
      await db.select(db.bookTags).get(),
      contains(predicate<BookTag>((t) => t.tagId == tag.id)),
    );
    await close(tester);
  });

  testWidgets('a tag keeps the new name when its colour changes too', (tester) async {
    await open(tester, const TagManagementScreen());
    await tap(tester, find.byTooltip('Переименовать тег'));
    await tester.enterText(find.byType(TextField), 'Море');
    await tap(tester, find.byTooltip('Зелёный'));
    await tap(tester, find.text('Сохранить'));

    final tag = (await db.tagDao.getAllTags()).single;
    expect((tag.name, tag.color), ('Море', '#4CAF50'));
    await close(tester);
  });
}
