import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/models/book.dart';
import '../../library/data/book_repository_impl.dart';

final userCollectionsProvider = StreamProvider<List<Collection>>(
  (ref) => ref.watch(databaseProvider).collectionDao.watchAllCollections(),
);

final collectionBookCountsProvider = StreamProvider<Map<String, int>>(
  (ref) => ref.watch(databaseProvider).collectionDao.watchBookCounts(),
);

final collectionBookIdsProvider = StreamProvider.autoDispose.family<Set<String>, String>(
  (ref, collectionId) => ref.watch(databaseProvider).collectionDao.watchBookIds(collectionId),
);

final collectionProvider = FutureProvider.autoDispose.family<Collection?, String>((
  ref,
  collectionId,
) async {
  return ref.watch(databaseProvider).collectionDao.getCollectionById(collectionId);
});

final collectionBooksProvider = FutureProvider.autoDispose.family<List<Book>, String>((
  ref,
  collectionId,
) async {
  final db = ref.watch(databaseProvider);
  final rows = await db.collectionDao.getBooksInCollection(collectionId);
  return ref.watch(bookRepositoryProvider).getBooksByIds(rows.map((book) => book.id).toList());
});
