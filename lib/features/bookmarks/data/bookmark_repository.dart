import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/monotonic_id.dart';

class BookmarkRepository {
  final AppDatabase _db;

  BookmarkRepository(this._db);

  Future<List<Bookmark>> getAllBookmarks(String bookId) async {
    return (_db.select(_db.bookmarks)
          ..where((b) => b.bookId.equals(bookId))
          ..orderBy([(b) => OrderingTerm.asc(b.createdAt)]))
        .get();
  }

  Future<List<Bookmark>> getBookmarksPage({
    String? bookId,
    required int limit,
    required int offset,
  }) {
    final query = _db.select(_db.bookmarks)
      ..orderBy([(b) => OrderingTerm.desc(b.createdAt)])
      ..limit(limit, offset: offset);
    if (bookId != null) {
      query.where((b) => b.bookId.equals(bookId));
    }
    return query.get();
  }

  Future<int> createBookmark({
    required String bookId,
    required int chapterIndex,
    required int paragraphIndex,
    double localOffset = 0.0,
    String? selectedText,
    String? note,
    String? highlightStyle,
    String? highlightColor,
  }) async {
    return _db
        .into(_db.bookmarks)
        .insert(
          BookmarksCompanion.insert(
            id: newMonotonicId(),
            bookId: bookId,
            chapterIndex: chapterIndex,
            paragraphIndex: paragraphIndex,
            localOffset: Value(localOffset),
            selectedText: Value(selectedText),
            note: Value(note),
            highlightStyle: Value(highlightStyle),
            highlightColor: Value(highlightColor),
          ),
        );
  }

  Future<int> deleteBookmark(String id) async {
    return (_db.delete(_db.bookmarks)..where((b) => b.id.equals(id))).go();
  }

  Stream<List<Bookmark>> watchBookmarks(String bookId) {
    return (_db.select(_db.bookmarks)
          ..where((b) => b.bookId.equals(bookId))
          ..orderBy([(b) => OrderingTerm.asc(b.createdAt)]))
        .watch();
  }

  Future<String> exportToJson(String bookId) async {
    final bookmarks = await getAllBookmarks(bookId);
    final list = bookmarks
        .map(
          (b) => {
            'id': b.id,
            'bookId': b.bookId,
            'chapterIndex': b.chapterIndex,
            'paragraphIndex': b.paragraphIndex,
            'localOffset': b.localOffset,
            'selectedText': b.selectedText,
            'note': b.note,
            'highlightStyle': b.highlightStyle,
            'highlightColor': b.highlightColor,
            'createdAt': b.createdAt.toIso8601String(),
          },
        )
        .toList();
    return jsonEncode(list);
  }
}
