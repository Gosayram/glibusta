import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/collections/presentation/smart_collections_provider.dart';

void main() {
  test('a finished book is neither being read nor abandoned', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    addTearDown(container.dispose);

    final longAgo = DateTime.now().subtract(const Duration(days: 60));
    Future<void> add(String id, {double? progress, DateTime? read, String status = 'none'}) async {
      await db
          .into(db.savedBooks)
          .insert(SavedBooksCompanion.insert(id: id, title: id, readingStatus: Value(status)));
      if (progress == null) return;
      await db
          .into(db.readingProgress)
          .insert(
            ReadingProgressCompanion.insert(
              bookId: id,
              progressPercent: Value(progress),
              lastRead: Value(read ?? DateTime.now()),
            ),
          );
    }

    await add('current', progress: 0.5);
    await add('finished', progress: 1);
    await add('finished-old', progress: 1, read: longAgo);
    await add('marked', progress: 0.9, status: 'finished');
    await add('left', progress: 0.1, read: longAgo);
    await add('dropped', progress: 0.1, status: 'dropped');
    await add('untouched');

    final collections = await container.read(smartCollectionsProvider.future);
    List<String> of(SmartCollectionType type) =>
        collections.firstWhere((c) => c.type == type).books.map((b) => b.id).toList();
    expect(of(SmartCollectionType.reading), ['current']);
    expect(of(SmartCollectionType.abandoned), unorderedEquals(['left', 'dropped']));
    expect(of(SmartCollectionType.toRead), ['untouched']);
    expect(of(SmartCollectionType.recentlyOpened), contains('finished'));
  });
}
