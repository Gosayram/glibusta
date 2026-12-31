import 'dart:convert';

import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'series_dao.g.dart';

@DriftAccessor(tables: [Series, BookSeries])
class SeriesDao extends DatabaseAccessor<AppDatabase> with _$SeriesDaoMixin {
  SeriesDao(super.attachedDatabase);

  Future<List<Sery>> getAllSeries() async => select(series).get();

  Future<Sery?> getSeriesById(String id) async =>
      (select(series)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertSeries(SeriesCompanion entry) => into(series).insertOnConflictUpdate(entry);

  Future<List<BookSery>> getBookSeriesForBook(String bookId) async =>
      (select(bookSeries)..where((t) => t.bookId.equals(bookId))).get();

  Future<List<Sery>> getSeriesForBook(String bookId) async {
    final bsRows = await getBookSeriesForBook(bookId);
    if (bsRows.isEmpty) return [];
    final seriesIds = bsRows.map((r) => r.seriesId).toList();
    return (select(series)..where((t) => t.id.isIn(seriesIds))).get();
  }

  /// In reading order, without the books in the trash.
  Future<List<BookSery>> getBooksInSeries(String seriesId) async {
    final books = attachedDatabase.savedBooks;
    final query =
        select(bookSeries).join([
            innerJoin(books, books.id.equalsExp(bookSeries.bookId), useColumns: false),
          ])
          ..where(bookSeries.seriesId.equals(seriesId) & books.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.asc(bookSeries.sequenceNumber, nulls: NullsOrder.last),
            OrderingTerm.asc(books.title),
          ]);
    return query.map((row) => row.readTable(bookSeries)).get();
  }

  /// Keeps the series that the file of the book names in its [metadata].
  Future<void> saveSeriesOfBook(String bookId, Map<String, dynamic>? metadata) => transaction(
    () async {
      final numbers = <String, int?>{};
      void add(Object? name, Object? number) {
        final title = name is String ? name.trim() : '';
        if (title.isNotEmpty) numbers[title] = int.tryParse('$number'.split('.').first);
      }

      void addAll(Object? sequences) {
        if (sequences is! List) return;
        for (final sequence in sequences.whereType<Map<String, dynamic>>()) {
          add(sequence['name'], sequence['number']);
          addAll(sequence['children']);
        }
      }

      addAll(metadata?['sequences']);
      add(metadata?['series'], metadata?['number']);

      await (delete(bookSeries)..where((t) => t.bookId.equals(bookId))).go();
      for (final MapEntry(key: name, value: number) in numbers.entries) {
        final id = 'series_${base64Url.encode(utf8.encode(name.toLowerCase()))}';
        await insertSeries(SeriesCompanion.insert(id: id, name: name));
        await into(bookSeries).insertOnConflictUpdate(
          BookSeriesCompanion.insert(bookId: bookId, seriesId: id, sequenceNumber: Value(number)),
        );
      }
    },
  );
}
