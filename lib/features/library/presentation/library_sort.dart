import '../../../shared/models/book.dart';
import '../../../shared/utils/author_utils.dart';

/// Sort options that apply only to the current local library view.
enum LibrarySort {
  recentlyAdded,
  title,
  author,
  progress;

  String get label => switch (this) {
    LibrarySort.recentlyAdded => 'Недавно добавленные',
    LibrarySort.title => 'По названию',
    LibrarySort.author => 'По автору',
    LibrarySort.progress => 'По прогрессу',
  };
}

/// Returns a new, deterministically ordered list without mutating [books].
List<Book> sortLibraryBooks(Iterable<Book> books, LibrarySort sort) {
  // The keys are made once for a book: a sort compares each book many times.
  final keyed = [
    for (final book in books)
      (
        book: book,
        key: switch (sort) {
          LibrarySort.title => book.title.toLowerCase(),
          LibrarySort.author => normalizeAuthorForSort(book.displayAuthor),
          LibrarySort.recentlyAdded || LibrarySort.progress => '',
        },
        id: book.id.toLowerCase(),
      ),
  ];
  keyed.sort((left, right) {
    // The progress is ordered by the database only.
    final primary = sort == LibrarySort.recentlyAdded
        ? _addedAt(right.book).compareTo(_addedAt(left.book))
        : left.key.compareTo(right.key);
    return primary != 0 ? primary : left.id.compareTo(right.id);
  });
  return [for (final entry in keyed) entry.book];
}

DateTime _addedAt(Book book) => book.dateAdded ?? DateTime.fromMillisecondsSinceEpoch(0);
