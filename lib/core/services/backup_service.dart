import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../logging/app_logger.dart';
import '../platform/app_file_storage.dart';

class ImportResult {
  final bool success;
  final int booksImported;
  final int progressImported;
  final int bookmarksImported;
  final int notesImported;
  final int quotesImported;
  final int collectionsImported;
  final int highlightsImported;
  final String? error;

  const ImportResult({
    required this.success,
    this.booksImported = 0,
    this.progressImported = 0,
    this.bookmarksImported = 0,
    this.notesImported = 0,
    this.quotesImported = 0,
    this.collectionsImported = 0,
    this.highlightsImported = 0,
    this.error,
  });
}

class BackupService {
  final AppDatabase db;
  final String appVersion;
  final _logger = AppLogger();

  static const _settingsKey = 'reader_settings';
  static const _pinnedBooksKey = 'pinned_book_ids';
  static const _readingGoalMinutesKey = 'reading_goal_daily_minutes';
  static const _readingGoalEnabledKey = 'reading_goal_enabled';

  /// Other settings the user made by hand.
  static const _keptPreferences = {
    'theme_mode',
    'low_vision',
    'reader_settings_before_low_vision',
    'reader_color_presets',
    'reader_dictionary_lookup_source',
    'reading_info_config',
    'chapter_split_rules',
    'library_view_mode',
    'reading_trend_enabled',
    'reading_trend_period',
  };

  static bool _isKept(String key) =>
      _keptPreferences.contains(key) || key.startsWith('reader_typo_');

  /// The copy is read whole: a wrong file must not take all the memory.
  static const int maxFileBytes = 100 * 1024 * 1024;

  BackupService({required this.db, required this.appVersion});

  /// Replaced by the copy, like bookmarks and notes.
  List<TableInfo<Table, Object?>> get _ownTables => [
    db.tags,
    db.bookTags,
    db.perBookSettings,
    db.readingTime,
    db.readingSessions,
  ];

  /// Only added to: the books on this device stay. A book without a file gets it
  /// back when the same file is imported again.
  List<TableInfo<Table, Object?>> get _libraryTables => [db.authors, db.savedBooks];

  Future<List<Map<String, Object?>>> _rawRows(TableInfo<Table, Object?> table) async {
    final where = table == db.savedBooks ? ' WHERE deleted_at IS NULL' : '';
    final rows = await db.customSelect('SELECT * FROM "${table.actualTableName}"$where').get();
    return rows.map((row) => row.data).toList();
  }

  List<Map<String, dynamic>> _rowsOf(
    Map<String, dynamic> tables,
    TableInfo<Table, Object?> table,
  ) => (tables[table.actualTableName] as List? ?? const []).cast<Map<String, dynamic>>();

  Future<void> _insertRows(
    TableInfo<Table, Object?> table,
    List<Map<String, dynamic>> rows,
  ) async {
    for (final row in rows) {
      final columns = row.keys.where(table.columnsByName.containsKey).toList();
      await db.customStatement(
        'INSERT INTO "${table.actualTableName}" '
        '(${columns.map((c) => '"$c"').join(', ')}) '
        'VALUES (${List.filled(columns.length, '?').join(', ')}) ON CONFLICT DO NOTHING',
        [for (final column in columns) row[column]],
      );
    }
  }

  /// An older copy may have no such data: then the current one stays.
  Future<void> _replace<T extends Table, D>(
    TableInfo<T, D> table,
    Iterable<Insertable<D>> rows,
  ) async {
    if (rows.isEmpty) return;
    await db.batch((b) {
      b.deleteAll(table);
      b.insertAll(table, rows);
    });
  }

  Future<String> exportData() async {
    _logger.info('Starting export', name: 'Backup');
    try {
      final progress = await db.select(db.readingProgress).get();
      final bookmarks = await db.select(db.bookmarks).get();
      final notes = await db.select(db.notes).get();
      final quotes = await db.select(db.quotes).get();
      final collections = await db.select(db.collections).get();
      final highlights = await db.select(db.textHighlights).get();

      final prefs = await SharedPreferences.getInstance();
      final settingsJson = prefs.getString(_settingsKey);
      Map<String, dynamic> settings = {};
      if (settingsJson != null) {
        settings = jsonDecode(settingsJson) as Map<String, dynamic>;
      }

      final pinnedIds = prefs.getStringList(_pinnedBooksKey) ?? [];
      final goalMinutes = prefs.getInt(_readingGoalMinutesKey) ?? 30;
      final goalEnabled = prefs.getBool(_readingGoalEnabledKey) ?? false;

      final data = {
        'version': '2.1',
        'appVersion': appVersion,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'readingProgress': progress.map(_progressToMap).toList(),
        'bookmarks': bookmarks.map(_bookmarkToMap).toList(),
        'notes': notes.map(_noteToMap).toList(),
        'quotes': quotes.map(_quoteToMap).toList(),
        'collections': collections.map(_collectionToMap).toList(),
        'textHighlights': highlights.map(_highlightToMap).toList(),
        'pinnedBooks': pinnedIds,
        'readingGoal': {
          'dailyMinutes': goalMinutes,
          'isEnabled': goalEnabled,
        },
        'settings': settings,
        'preferences': {
          for (final key in prefs.getKeys().where(_isKept)) key: prefs.get(key),
        },
        'tables': {
          for (final table in [..._ownTables, ..._libraryTables])
            table.actualTableName: await _rawRows(table),
        },
      };

      _logger.info(
        'Export complete: ${progress.length} progress, ${bookmarks.length} bookmarks, ${notes.length} notes, ${quotes.length} quotes, ${collections.length} collections, ${highlights.length} highlights',
        name: 'Backup',
      );
      return const JsonEncoder.withIndent('  ').convert(data);
    } on Exception catch (e) {
      _logger.severe('Export failed: $e', name: 'Backup');
      rethrow;
    }
  }

  Future<ImportResult> importData(String json) async {
    _logger.info('Starting import (size: ${json.length})', name: 'Backup');
    try {
      final parsed = jsonDecode(json);
      if (parsed is! Map<String, dynamic> || !parsed.containsKey('readingProgress')) {
        return const ImportResult(success: false, error: 'это не резервная копия Glibusta');
      }

      final progressList =
          (parsed['readingProgress'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      final bookmarksList =
          (parsed['bookmarks'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      final notesList =
          (parsed['notes'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      final quotesList =
          (parsed['quotes'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      final collectionsList =
          (parsed['collections'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      final highlightsList =
          (parsed['textHighlights'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      final pinnedIds = (parsed['pinnedBooks'] as List?)?.whereType<String>().toList() ?? [];
      final goalMap = parsed['readingGoal'] as Map<String, dynamic>?;
      final settingsMap = parsed['settings'] as Map<String, dynamic>? ?? {};
      final tables = parsed['tables'] as Map<String, dynamic>? ?? {};
      final preferences = parsed['preferences'] as Map<String, dynamic>? ?? {};

      if (!_rowsOf(tables, db.savedBooks).every((book) => isSinglePathSegment('${book['id']}'))) {
        return const ImportResult(
          success: false,
          error: 'в копии есть книга с недопустимым номером',
        );
      }

      // All or nothing: a broken row must not leave half of the old data replaced.
      await db.transaction(() async {
        await _replace(db.readingProgress, progressList.map(_progressFromMap));
        await _replace(db.bookmarks, bookmarksList.map(_bookmarkFromMap));
        await _replace(db.notes, notesList.map(_noteFromMap));
        await _replace(db.quotes, quotesList.map(_quoteFromMap));
        await _replace(db.collections, collectionsList.map(_collectionFromMap));
        await _replace(db.textHighlights, highlightsList.map(_highlightFromMap));
        // The old links point at collections that are gone, also when the new are empty.
        if (collectionsList.isNotEmpty) await db.delete(db.bookCollections).go();
        // Rebuild bookCollections junction from collections.bookIds
        await _replace(db.bookCollections, [
          for (final collection in collectionsList.map(_collectionFromMap))
            for (final bookId in collection.bookIds.value.toSet())
              BookCollectionsCompanion.insert(
                bookId: bookId,
                collectionId: collection.id.value,
              ),
        ]);

        for (final table in _ownTables) {
          final rows = _rowsOf(tables, table);
          if (rows.isEmpty) continue;
          await db.delete(table).go();
          await _insertRows(table, rows);
        }
        for (final table in _libraryTables) {
          await _insertRows(table, _rowsOf(tables, table));
        }
        for (final book in _rowsOf(tables, db.savedBooks)) {
          await db.bookDao.updateReadingStatus(
            book['id'] as String,
            book['reading_status'] as String,
          );
        }
        // Fails on values that the app could not read later.
        for (final table in [..._ownTables, ..._libraryTables]) {
          await db.select(table).get();
        }
        db.markTablesUpdated([..._ownTables, ..._libraryTables]);
      });

      // ponytail: prefs writes are non-fatal after DB commit.
      // Wrap in try-catch so a prefs failure doesn't masquerade as import failure.
      try {
        final prefs = await SharedPreferences.getInstance();
        if (settingsMap.isNotEmpty) {
          await prefs.setString(_settingsKey, jsonEncode(settingsMap));
        }
        for (final MapEntry(:key, :value) in preferences.entries.where((e) => _isKept(e.key))) {
          await switch (value) {
            final bool value => prefs.setBool(key, value),
            final int value => prefs.setInt(key, value),
            final String value => prefs.setString(key, value),
            _ => Future.syncValue(false),
          };
        }
        if (parsed.containsKey('pinnedBooks')) {
          await prefs.setStringList(_pinnedBooksKey, pinnedIds);
        }
        if (goalMap != null) {
          await prefs.setInt(
            _readingGoalMinutesKey,
            (goalMap['dailyMinutes'] as num?)?.toInt() ?? 30,
          );
          final goalEnabled = goalMap['isEnabled'] is bool
              ? goalMap['isEnabled'] as bool
              : (goalMap['isEnabled']?.toString() == 'true');
          await prefs.setBool(_readingGoalEnabledKey, goalEnabled);
        }
      } on Object catch (e) {
        _logger.warning('Prefs sync failed after DB import: $e', name: 'Backup');
      }

      _logger.info(
        'Import complete: ${progressList.length} progress, ${bookmarksList.length} bookmarks, ${notesList.length} notes, ${quotesList.length} quotes, ${collectionsList.length} collections, ${highlightsList.length} highlights',
        name: 'Backup',
      );
      return ImportResult(
        success: true,
        booksImported: _rowsOf(tables, db.savedBooks).length,
        progressImported: progressList.length,
        bookmarksImported: bookmarksList.length,
        notesImported: notesList.length,
        quotesImported: quotesList.length,
        collectionsImported: collectionsList.length,
        highlightsImported: highlightsList.length,
      );
    } on FormatException catch (e) {
      _logger.warning('Import failed: invalid JSON - ${e.message}', name: 'Backup');
      return const ImportResult(success: false, error: 'файл резервной копии повреждён');
    } on Object catch (e) {
      _logger.warning('Import failed: $e', name: 'Backup');
      return ImportResult(success: false, error: e.toString());
    }
  }

  Future<void> clearAllData() async {
    _logger.warning('Clearing all user data', name: 'Backup');
    await db.batch((b) {
      b.deleteAll(db.readingProgress);
      b.deleteAll(db.bookmarks);
      b.deleteAll(db.notes);
      b.deleteAll(db.quotes);
      b.deleteAll(db.textHighlights);
      b.deleteAll(db.readingSessions);
      b.deleteAll(db.readingTime);
      b.deleteAll(db.perBookSettings);
      b.deleteAll(db.searchHistory);
      b.deleteAll(db.downloads);
      b.deleteAll(db.bookCollections);
      b.deleteAll(db.bookTags);
      b.deleteAll(db.bookSeries);
      b.deleteAll(db.collections);
      b.deleteAll(db.tags);
      b.deleteAll(db.series);
      b.deleteAll(db.authors);
      b.deleteAll(db.genres);
      b.deleteAll(db.savedBooks);
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_settingsKey);
    await prefs.remove(_pinnedBooksKey);
    await prefs.remove(_readingGoalMinutesKey);
    await prefs.remove(_readingGoalEnabledKey);
    _logger.info('All data cleared', name: 'Backup');
  }

  Map<String, dynamic> _progressToMap(ReadingProgressData row) {
    return {
      'bookId': row.bookId,
      'currentPosition': row.currentPosition,
      'chapterIndex': row.chapterIndex,
      'paragraphIndex': row.paragraphIndex,
      'localOffset': row.localOffset,
      'progressPercent': row.progressPercent,
      'chapterId': row.chapterId,
      'textOffset': row.textOffset,
      'totalPages': row.totalPages,
      'lastRead': row.lastRead.toIso8601String(),
      'updatedAt': row.updatedAt.toIso8601String(),
    };
  }

  ReadingProgressCompanion _progressFromMap(Map<String, dynamic> map) {
    final updatedAt = map['updatedAt'] != null
        ? DateTime.parse(map['updatedAt'].toString())
        : (map['lastRead'] != null ? DateTime.parse(map['lastRead'].toString()) : DateTime.now());
    return ReadingProgressCompanion.insert(
      bookId: map['bookId'] as String,
      currentPosition: Value((map['currentPosition'] as num?)?.toInt() ?? 0),
      chapterIndex: Value((map['chapterIndex'] as num?)?.toInt() ?? 0),
      paragraphIndex: Value((map['paragraphIndex'] as num?)?.toInt() ?? 0),
      localOffset: Value((map['localOffset'] as num?)?.toDouble() ?? 0.0),
      progressPercent: Value((map['progressPercent'] as num?)?.toDouble() ?? 0.0),
      chapterId: Value(map['chapterId'] as String? ?? ''),
      textOffset: Value((map['textOffset'] as num?)?.toInt() ?? 0),
      totalPages: Value((map['totalPages'] as num?)?.toInt() ?? 0),
      lastRead: Value(
        map['lastRead'] != null ? DateTime.parse(map['lastRead'] as String) : DateTime.now(),
      ),
      updatedAt: Value(updatedAt),
    );
  }

  Map<String, dynamic> _bookmarkToMap(Bookmark row) {
    return {
      'id': row.id,
      'bookId': row.bookId,
      'chapterIndex': row.chapterIndex,
      'paragraphIndex': row.paragraphIndex,
      'localOffset': row.localOffset,
      'selectedText': row.selectedText,
      'note': row.note,
      'highlightStyle': row.highlightStyle,
      'highlightColor': row.highlightColor,
      'createdAt': row.createdAt.toIso8601String(),
    };
  }

  BookmarksCompanion _bookmarkFromMap(Map<String, dynamic> map) {
    return BookmarksCompanion.insert(
      id: map['id'] as String,
      bookId: map['bookId'] as String,
      chapterIndex: (map['chapterIndex'] as num?)?.toInt() ?? 0,
      paragraphIndex: (map['paragraphIndex'] as num?)?.toInt() ?? 0,
      localOffset: Value((map['localOffset'] as num?)?.toDouble() ?? 0.0),
      selectedText: Value(map['selectedText'] as String?),
      note: Value(map['note'] as String?),
      highlightStyle: Value(map['highlightStyle'] as String?),
      highlightColor: Value(map['highlightColor'] as String?),
      createdAt: Value(
        map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> _noteToMap(Note row) {
    return {
      'id': row.id,
      'bookId': row.bookId,
      'chapterIndex': row.chapterIndex,
      'paragraphIndex': row.paragraphIndex,
      'localOffset': row.localOffset,
      'content': row.content,
      'highlightColor': row.highlightColor,
      'createdAt': row.createdAt.toIso8601String(),
      'updatedAt': row.updatedAt?.toIso8601String(),
    };
  }

  NotesCompanion _noteFromMap(Map<String, dynamic> map) {
    return NotesCompanion.insert(
      id: map['id'] as String,
      bookId: map['bookId'] as String,
      chapterIndex: (map['chapterIndex'] as num?)?.toInt() ?? 0,
      paragraphIndex: (map['paragraphIndex'] as num?)?.toInt() ?? 0,
      localOffset: Value((map['localOffset'] as num?)?.toDouble() ?? 0.0),
      content: map['content'] as String,
      highlightColor: Value(map['highlightColor'] as String? ?? '#FFEB3B'),
      createdAt: Value(
        map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : DateTime.now(),
      ),
      updatedAt: Value(
        map['updatedAt'] != null ? DateTime.parse(map['updatedAt'] as String) : null,
      ),
    );
  }

  Map<String, dynamic> _quoteToMap(Quote row) {
    return {
      'id': row.id,
      'bookId': row.bookId,
      'chapterIndex': row.chapterIndex,
      'paragraphIndex': row.paragraphIndex,
      'selectedText': row.selectedText,
      'beforeContext': row.beforeContext,
      'afterContext': row.afterContext,
      'note': row.note,
      'createdAt': row.createdAt.toIso8601String(),
    };
  }

  QuotesCompanion _quoteFromMap(Map<String, dynamic> map) {
    return QuotesCompanion.insert(
      id: map['id'] as String,
      bookId: map['bookId'] as String,
      chapterIndex: (map['chapterIndex'] as num?)?.toInt() ?? 0,
      paragraphIndex: (map['paragraphIndex'] as num?)?.toInt() ?? 0,
      selectedText: map['selectedText'] as String,
      beforeContext: Value(map['beforeContext'] as String?),
      afterContext: Value(map['afterContext'] as String?),
      note: Value(map['note'] as String?),
      createdAt: Value(
        map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> _collectionToMap(Collection row) {
    return {
      'id': row.id,
      'name': row.name,
      'description': row.description,
      'bookIds': row.bookIds,
      'createdAt': row.createdAt.toIso8601String(),
    };
  }

  CollectionsCompanion _collectionFromMap(Map<String, dynamic> map) {
    return CollectionsCompanion.insert(
      id: map['id'] as String,
      name: map['name'] as String,
      description: Value(map['description'] as String?),
      bookIds: Value(
        map['bookIds'] is String
            ? _safeDecodeBookIds(map['bookIds'] as String)
            : (map['bookIds'] as List<dynamic>?)?.cast<String>() ?? [],
      ),
      createdAt: Value(
        map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> _highlightToMap(TextHighlight row) {
    return {
      'id': row.id,
      'bookId': row.bookId,
      'chapterId': row.chapterId,
      'chapterIndex': row.chapterIndex,
      'blockIndex': row.blockIndex,
      'startOffset': row.startOffset,
      'endOffset': row.endOffset,
      'selectedText': row.selectedText,
      'color': row.color,
      'decoration': row.decoration,
      'noteText': row.noteText,
      'isOrphaned': row.isOrphaned,
      'createdAt': row.createdAt.toIso8601String(),
      'updatedAt': row.updatedAt?.toIso8601String(),
    };
  }

  TextHighlightsCompanion _highlightFromMap(Map<String, dynamic> map) {
    return TextHighlightsCompanion.insert(
      id: map['id'] as String,
      bookId: map['bookId'] as String,
      chapterId: map['chapterId'] as String,
      chapterIndex: (map['chapterIndex'] as num?)?.toInt() ?? 0,
      blockIndex: (map['blockIndex'] as num?)?.toInt() ?? 0,
      startOffset: (map['startOffset'] as num?)?.toInt() ?? 0,
      endOffset: (map['endOffset'] as num?)?.toInt() ?? 0,
      selectedText: map['selectedText'] as String,
      color: Value(map['color'] as String? ?? 'yellow'),
      decoration: Value(map['decoration'] as String? ?? 'none'),
      noteText: Value(map['noteText'] as String?),
      isOrphaned: Value(map['isOrphaned'] as bool? ?? false),
      createdAt: Value(
        map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : DateTime.now(),
      ),
      updatedAt: Value(
        map['updatedAt'] != null ? DateTime.parse(map['updatedAt'] as String) : null,
      ),
    );
  }

  static List<String> _safeDecodeBookIds(String raw) {
    try {
      return List<String>.from(jsonDecode(raw) as List<dynamic>);
    } on Object catch (_) {
      return [];
    }
  }
}
