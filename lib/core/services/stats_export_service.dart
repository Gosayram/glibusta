import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/app_database.dart';

class StatsExportService {
  StatsExportService(this._db);

  final AppDatabase _db;

  Future<Map<String, String>> _titles() async => {
    for (final book in await _db.select(_db.savedBooks).get()) book.id: book.title,
  };

  Future<String> exportToJson() async {
    final sessions = await _db.select(_db.readingSessions).get();
    final stats = await _db.readingTimeDao.getBookStats();
    final titles = await _titles();

    final data = <String, dynamic>{
      'exportedAt': DateTime.now().toIso8601String(),
      'totalReadingMinutes': stats
          .fold(Duration.zero, (sum, book) => sum + book.totalTime)
          .inMinutes,
      'bookStats': [
        for (final book in stats)
          {
            'bookId': book.bookId,
            'title': titles[book.bookId],
            'totalMinutes': book.totalTime.inMinutes,
            'sessionsCount': book.sessionsCount,
            'lastRead': book.lastRead.toIso8601String(),
          },
      ],
      'sessions': sessions
          .map(
            (s) => {
              'bookId': s.bookId,
              'startedAt': s.startedAt.toIso8601String(),
              'endedAt': s.endedAt?.toIso8601String(),
              'chaptersRead': s.chaptersRead,
            },
          )
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<String> exportToCsv() async {
    final titles = await _titles();
    final buffer = StringBuffer()..writeln('Book ID,Title,Total Minutes,Sessions,Last Read');
    for (final book in await _db.readingTimeDao.getBookStats()) {
      final title = (titles[book.bookId] ?? '').replaceAll('"', '""');
      buffer.writeln(
        '"${book.bookId}","$title",${book.totalTime.inMinutes},${book.sessionsCount},'
        '${book.lastRead.toIso8601String()}',
      );
    }
    return buffer.toString();
  }

  Future<File> saveToFile(String content, String filename) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/glibusta/$filename');
    await file.parent.create(recursive: true);
    return file.writeAsString(content);
  }

  Future<void> shareJson() async {
    final json = await exportToJson();
    final file = await saveToFile(json, 'reading_stats.json');
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: 'Статистика чтения'),
    );
  }

  Future<void> shareCsv() async {
    final csv = await exportToCsv();
    final file = await saveToFile(csv, 'reading_stats.csv');
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: 'Статистика чтения'),
    );
  }
}

final statsExportServiceProvider = Provider<StatsExportService>((ref) {
  return StatsExportService(ref.watch(databaseProvider));
});
