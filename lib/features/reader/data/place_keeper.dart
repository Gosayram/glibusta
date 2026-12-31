import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import 'parsers/normalized_book.dart';

String _plain(String text) =>
    text.replaceAll(RegExp('[\u00AD\u2060]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// The words a page starts with: [text] from [part] (0..1) of its length, whole words.
/// Null when the paragraph has no words, such as a picture.
String? placeExcerpt(String text, double part) {
  const limit = 120;
  final plain = _plain(text);
  final at = (plain.length * part.clamp(0.0, 1.0)).floor();
  final start = at == 0 ? 0 : plain.lastIndexOf(' ', at) + 1;
  final rest = plain.substring(start);
  if (rest.isEmpty) return null;
  if (rest.length <= limit) return rest;
  final end = rest.lastIndexOf(' ', limit);
  return '${rest.substring(0, end > 0 ? end : limit)}…';
}

/// Where a reading place, a bookmark, a note, a quote or a highlight was before the book was parsed anew.
typedef KeptPlace = ({
  String text,
  int chapter,
  int paragraph,
  Future<void> Function(int chapter, int paragraph) move,
});

/// Places are numbers of a chapter and a paragraph. A new version of the parser may
/// number them in another way, so they are found again by the text.
class PlaceKeeper {
  PlaceKeeper(this._db);

  final AppDatabase _db;

  Future<List<KeptPlace>> collect(
    String bookId,
    Future<ReaderChapter?> Function(int index) oldChapter,
  ) async {
    final chapters = <int, ReaderChapter?>{};
    final places = <KeptPlace>[];
    Future<void> add(
      int chapter,
      int paragraph,
      Future<void> Function(int chapter, int paragraph) move,
    ) async {
      final blocks = (chapters[chapter] ??= await oldChapter(chapter))?.blocks;
      final text = _plain(blocks?.elementAtOrNull(paragraph)?.text ?? '');
      if (text.isEmpty) return;
      places.add((text: text, chapter: chapter, paragraph: paragraph, move: move));
    }

    final progress = await (_db.select(
      _db.readingProgress,
    )..where((t) => t.bookId.equals(bookId))).getSingleOrNull();
    if (progress != null) {
      await add(
        progress.chapterIndex,
        progress.paragraphIndex,
        (chapter, paragraph) =>
            (_db.update(_db.readingProgress)..where((t) => t.bookId.equals(bookId))).write(
              ReadingProgressCompanion(
                currentPosition: Value(chapter),
                chapterIndex: Value(chapter),
                paragraphIndex: Value(paragraph),
              ),
            ),
      );
    }
    for (final mark in await (_db.select(
      _db.bookmarks,
    )..where((t) => t.bookId.equals(bookId))).get()) {
      await add(
        mark.chapterIndex,
        mark.paragraphIndex,
        (chapter, paragraph) =>
            (_db.update(_db.bookmarks)..where((t) => t.id.equals(mark.id))).write(
              BookmarksCompanion(chapterIndex: Value(chapter), paragraphIndex: Value(paragraph)),
            ),
      );
    }
    for (final note in await (_db.select(
      _db.notes,
    )..where((t) => t.bookId.equals(bookId))).get()) {
      await add(
        note.chapterIndex,
        note.paragraphIndex,
        (chapter, paragraph) => (_db.update(_db.notes)..where((t) => t.id.equals(note.id))).write(
          NotesCompanion(chapterIndex: Value(chapter), paragraphIndex: Value(paragraph)),
        ),
      );
    }
    for (final quote in await (_db.select(
      _db.quotes,
    )..where((t) => t.bookId.equals(bookId))).get()) {
      await add(
        quote.chapterIndex,
        quote.paragraphIndex,
        (chapter, paragraph) => (_db.update(_db.quotes)..where((t) => t.id.equals(quote.id))).write(
          QuotesCompanion(chapterIndex: Value(chapter), paragraphIndex: Value(paragraph)),
        ),
      );
    }
    for (final mark in await (_db.select(
      _db.textHighlights,
    )..where((t) => t.bookId.equals(bookId))).get()) {
      await add(
        mark.chapterIndex,
        mark.blockIndex,
        (chapter, paragraph) =>
            (_db.update(_db.textHighlights)..where((t) => t.id.equals(mark.id))).write(
              TextHighlightsCompanion(
                chapterId: Value('$chapter'),
                chapterIndex: Value(chapter),
                blockIndex: Value(paragraph),
              ),
            ),
      );
    }
    return places;
  }

  Future<void> restore(List<KeptPlace> places, NormalizedBook book) async {
    if (places.isEmpty) return;
    final wanted = {for (final place in places) place.text};
    final found = <String, List<(int, int)>>{};
    for (final chapter in book.chapters) {
      for (final (paragraph, block) in chapter.blocks.indexed) {
        final text = _plain(block.text);
        if (wanted.contains(text)) (found[text] ??= []).add((chapter.index, paragraph));
      }
    }
    await _db.transaction(() async {
      for (final place in places) {
        // The same words may stand in several places: the nearest one is meant.
        int distance((int, int) at) =>
            (at.$1 - place.chapter).abs() * 100000 + (at.$2 - place.paragraph).abs();
        final candidates = found[place.text];
        if (candidates == null) continue;
        final nearest = candidates.reduce((a, b) => distance(b) < distance(a) ? b : a);
        if (distance(nearest) > 0) await place.move(nearest.$1, nearest.$2);
      }
    });
  }
}
