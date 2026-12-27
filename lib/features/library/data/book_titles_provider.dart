import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';

/// Titles of the library books by id, for lists that store only the id.
final bookTitlesProvider = FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final books = await ref.watch(databaseProvider).bookDao.getAllBooks();
  return {
    for (final book in books)
      if (book.title.isNotEmpty) book.id: book.title,
  };
});
