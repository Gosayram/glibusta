import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';

final class DuplicateChecker {
  DuplicateChecker(this._database);

  final AppDatabase _database;

  /// A book in the trash is not a duplicate: importing it again restores it.
  Future<bool> exists(String hash) async {
    final rows =
        await (_database.select(_database.savedBooks)
              ..where((t) => t.contentHash.equals(hash) & t.deletedAt.isNull())
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }
}
