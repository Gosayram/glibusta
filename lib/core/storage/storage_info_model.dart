import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../database/app_database.dart';
import '../platform/app_file_storage.dart';
import '../utils/format_utils.dart';
export '../utils/format_utils.dart' show formatBytes;

class StorageCategory {
  const StorageCategory({
    required this.name,
    required this.icon,
    required this.sizeBytes,
  });

  final String name;
  final String icon;
  final int sizeBytes;

  String get sizeHuman => formatBytes(sizeBytes);
}

class StorageInfoModel {
  const StorageInfoModel({required this.categories});

  final List<StorageCategory> categories;

  int get totalBytes => categories.fold(0, (sum, c) => sum + c.sizeBytes);
  String get totalHuman => formatBytes(totalBytes);
}

Future<StorageInfoModel> computeStorageInfo(AppDatabase db) async {
  final storage = AppFileStorageImpl();

  final dbFile = File(p.join((await storage.dbDir()).path, 'glibusta.sqlite'));
  final dbSize = await dbFile.exists() ? await dbFile.length() : 0;
  final booksSize = await _dirSize((await storage.booksDir()).path);
  final coversSize = await _dirSize((await storage.coversDir()).path);
  final cacheSize = await _dirSize((await storage.cacheDir()).path);
  final tempDir = (await storage.tempDir()).path;
  var tempSize = 0;
  await for (final file in temporaryFiles()) {
    tempSize += await file.length();
  }
  // Covers shown from the network lie beside, in the folder of the image cache.
  final catalogCoversSize =
      await _dirSize((await storage.catalogCoversDir()).path) +
      await _dirSize(p.join(p.dirname(tempDir), DefaultCacheManager.key));

  const downloadDir = '/storage/emulated/0/Download/Glibusta';
  final downloadSize = await _dirSize(downloadDir);

  return StorageInfoModel(
    categories: [
      StorageCategory(name: 'База данных', icon: 'database', sizeBytes: dbSize),
      StorageCategory(name: 'Книги (внутр.)', icon: 'book', sizeBytes: booksSize),
      StorageCategory(name: 'Загрузки', icon: 'download', sizeBytes: downloadSize),
      StorageCategory(name: 'Обложки', icon: 'image', sizeBytes: coversSize),
      StorageCategory(name: 'Обложки каталога', icon: 'catalog', sizeBytes: catalogCoversSize),
      StorageCategory(name: 'Кеш', icon: 'cache', sizeBytes: cacheSize),
      StorageCategory(name: 'Временные', icon: 'temp', sizeBytes: tempSize),
    ],
  );
}

Future<int> _dirSize(String path) async {
  int total = 0;
  try {
    final dir = Directory(path);
    if (!await dir.exists()) return 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        final stat = await entity.stat();
        total += stat.size;
      }
    }
  } on Object catch (_) {}
  return total;
}

final storageInfoProvider = FutureProvider<StorageInfoModel>((ref) {
  final db = ref.watch(databaseProvider);
  return computeStorageInfo(db);
});
