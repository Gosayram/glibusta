import '../../../shared/models/book.dart';

// ── Response models ───────────────────────────────────────────────────────────

class SearchAuthorItem {
  final String id;
  final String name;

  const SearchAuthorItem({required this.id, required this.name});
}

class SearchBookItem {
  final String id;
  final String name;
  final List<SearchAuthorItem> authors;

  const SearchBookItem({required this.id, required this.name, this.authors = const []});

  Book toBook({String sourceUrl = ''}) => Book(
    id: id,
    title: name,
    authorIds: [for (final author in authors) author.id],
    authorNames: [for (final author in authors) author.name],
    genreIds: const [],
    description: null,
    coverUrl: null,
    publishDate: null,
    availableFormats: const [],
    source: BookSourceInfo(sourceId: 'flibusta-api', sourceUrl: sourceUrl),
  );
}

class SearchGenreItem {
  final String id;
  final String name;

  const SearchGenreItem({required this.id, required this.name});
}

class RecentBooksResponse {
  final List<SearchBookItem> books;

  const RecentBooksResponse({required this.books});
}

class AuthorDetailResponse {
  final String id;
  final String name;
  final String? avatarUrl;
  final String biography;
  final List<AuthorSeriesGroup> seriesGroups;

  /// Books that are in no series.
  final List<AuthorBookItem> otherBooks;
  final List<SearchBookItem> books;

  const AuthorDetailResponse({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.biography = '',
    this.seriesGroups = const [],
    this.otherBooks = const [],
    required this.books,
  });
}

class AuthorSeriesGroup {
  final String id;
  final String name;
  final List<AuthorGenreItem> genres;
  final List<AuthorBookItem> books;

  AuthorSeriesGroup({
    required this.id,
    required this.name,
    List<AuthorGenreItem>? genres,
    List<AuthorBookItem>? books,
  }) : genres = genres ?? [],
       books = books ?? [];
}

class AuthorGenreItem {
  final String id;
  final String name;

  const AuthorGenreItem({required this.id, required this.name});
}

class AuthorBookItem {
  final String id;
  final String name;
  final int? index;
  final String? size;
  final int? pages;
  final double? rating;
  final List<String> formats;

  const AuthorBookItem({
    required this.id,
    required this.name,
    this.index,
    this.size,
    this.pages,
    this.rating,
    this.formats = const [],
  });
}

class GenreBooksResponse {
  final String id;
  final String name;
  final List<SearchBookItem> books;
  final bool hasMore;

  const GenreBooksResponse({
    required this.id,
    required this.name,
    required this.books,
    this.hasMore = false,
  });
}

class GenreListResponse {
  final List<SearchGenreItem> genres;

  const GenreListResponse({required this.genres});
}

class OpdsBooksResponse {
  final List<SearchBookItem> books;

  const OpdsBooksResponse({required this.books});
}
