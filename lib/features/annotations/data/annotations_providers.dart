import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../bookmarks/data/bookmark_repository.dart';
import '../../notes/data/note_repository.dart';
import '../../quotes/data/quote_repository.dart';

enum AnnotationType { bookmarks, notes, quotes }

class AnnotationData {
  final List<Bookmark> bookmarks;
  final List<Note> notes;
  final List<Quote> quotes;

  const AnnotationData({
    required this.bookmarks,
    required this.notes,
    required this.quotes,
  });
}

final bookmarkRepoProvider = Provider<BookmarkRepository>((ref) {
  return BookmarkRepository(ref.watch(databaseProvider));
});

final noteRepoProvider = Provider<NoteRepository>((ref) {
  return NoteRepository(ref.watch(databaseProvider));
});

final quoteRepoProvider = Provider<QuoteRepository>((ref) {
  return QuoteRepository(ref.watch(databaseProvider));
});

/// Annotations of one book, or of all books, kept up to date with the database.
final allAnnotationsProvider = StreamProvider.autoDispose.family<AnnotationData, String?>((
  ref,
  bookId,
) async* {
  final db = ref.watch(databaseProvider);
  final bookmarkRepo = ref.watch(bookmarkRepoProvider);
  final noteRepo = ref.watch(noteRepoProvider);
  final quoteRepo = ref.watch(quoteRepoProvider);

  // In SQLite a negative limit means no limit.
  Future<AnnotationData> load() async => AnnotationData(
    bookmarks: await bookmarkRepo.getBookmarksPage(bookId: bookId, limit: -1, offset: 0),
    notes: await noteRepo.getNotesPage(bookId: bookId, limit: -1, offset: 0),
    quotes: await quoteRepo.getQuotesPage(bookId: bookId, limit: -1, offset: 0),
  );

  yield await load();
  final changes = db.tableUpdates(
    TableUpdateQuery.onAllTables([db.bookmarks, db.notes, db.quotes]),
  );
  await for (final _ in changes) {
    yield await load();
  }
});

final annotationCountProvider = FutureProvider.family<int, String?>((ref, bookId) async {
  final bookmarkRepo = ref.watch(bookmarkRepoProvider);
  final noteRepo = ref.watch(noteRepoProvider);
  final quoteRepo = ref.watch(quoteRepoProvider);

  final counts = await Future.wait([
    bookmarkRepo.countBookmarks(bookId: bookId),
    noteRepo.countNotes(bookId: bookId),
    quoteRepo.countQuotes(bookId: bookId),
  ]);

  return counts[0] + counts[1] + counts[2];
});
