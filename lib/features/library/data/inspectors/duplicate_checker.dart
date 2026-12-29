import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';

final class DuplicateChecker {
  DuplicateChecker(this._database);

  final AppDatabase _database;

  /// A book in the trash is not a duplicate: importing it again restores it.
  /// The hash covers only the beginning of the file, so the size must match too.
  Future<bool> exists(String hash, int fileSize) async {
    final rows =
        await (_database.select(_database.savedBooks)
              ..where(
                (t) =>
                    t.contentHash.equals(hash) &
                    t.deletedAt.isNull() &
                    (t.fileSize.isNull() | t.fileSize.equals(fileSize)),
              )
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }
}
