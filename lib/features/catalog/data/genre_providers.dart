import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/logging/app_logger.dart';
import '../../search/data/flibusta_models.dart';
import '../../search/data/flibusta_source.dart';

part 'genre_providers.g.dart';

@riverpod
Future<GenreListResponse> genreList(Ref ref) async {
  final client = ref.watch(flibustaSourceProvider);
  return client.getGenreList();
}

@riverpod
class GenreBooks extends _$GenreBooks {
  int _page = 0;

  @override
  Future<GenreBooksResponse> build(String genreId) {
    _page = 0;
    return ref.watch(flibustaSourceProvider).getGenreBooks(genreId);
  }

  /// Adds the next page of the genre. False when the site did not give it.
  Future<bool> loadMore() async {
    final shown = state.value;
    if (shown == null) return false;
    try {
      final next = await ref.read(flibustaSourceProvider).getGenreBooks(genreId, page: _page + 1);
      if (!ref.mounted) return true;
      _page++;
      final ids = {for (final book in shown.books) book.id};
      state = AsyncData(
        GenreBooksResponse(
          id: shown.id,
          name: shown.name,
          books: [
            ...shown.books,
            for (final book in next.books)
              if (ids.add(book.id)) book,
          ],
          hasMore: next.hasMore,
        ),
      );
      return true;
    } on Object catch (e) {
      AppLogger().warning('Next page of the genre failed: $e', name: 'Catalog');
      return false;
    }
  }
}
