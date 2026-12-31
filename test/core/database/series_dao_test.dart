import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> addBook(String id, String number) async {
    await db.into(db.savedBooks).insert(SavedBooksCompanion.insert(id: id, title: id));
    await db.seriesDao.saveSeriesOfBook(id, {
      'sequences': [
        {
          'name': 'Издательская',
          'number': 'Infinity',
          'children': [
            {'name': ' Цикл ', 'number': number, 'children': <Object>[]},
          ],
        },
      ],
    });
  }

  test('books of a series come in reading order, without the trash', () async {
    await addBook('b10', '10');
    await addBook('b2', '2');
    await addBook('b1', '1');
    await db.bookDao.softDeleteBook('b1');

    final series = await db.seriesDao.getSeriesForBook('b2');
    expect(series.map((s) => s.name), unorderedEquals(['Издательская', 'Цикл']));
    final cycle = series.firstWhere((s) => s.name == 'Цикл');
    final books = await db.seriesDao.getBooksInSeries(cycle.id);
    expect(books.map((b) => (b.bookId, b.sequenceNumber)), [('b2', 2), ('b10', 10)]);
  });

  test('a new reading of the file replaces the series; comics name one', () async {
    await addBook('b', '1');
    await db.seriesDao.saveSeriesOfBook('b', {'series': 'Comic', 'number': '7'});

    final rows = await db.seriesDao.getBookSeriesForBook('b');
    expect(rows.single.sequenceNumber, 7);
    expect((await db.seriesDao.getSeriesForBook('b')).single.name, 'Comic');
  });
}
