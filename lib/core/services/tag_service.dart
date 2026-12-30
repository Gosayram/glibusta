import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

const _uuid = Uuid();

class TagService {
  TagService(this._db);

  final AppDatabase _db;

  Future<Tag> createTag(String name, {String color = '#2196F3'}) async {
    final id = _uuid.v4();
    final tag = TagsCompanion.insert(id: id, name: name, color: Value(color));
    await _db.tagDao.insertTag(tag);
    return _db.tagDao.getTagById(id).then((t) => t!);
  }

  Future<void> deleteTag(String id) => _db.tagDao.deleteTag(id);

  Future<void> updateTag(String id, {required String name, required String color}) =>
      _db.tagDao.updateTag(id, name: name, color: color);

  Future<List<Tag>> getAllTags() => _db.tagDao.getAllTags();

  Stream<List<Tag>> watchAllTags() => _db.tagDao.watchAllTags();

  Future<List<Tag>> getTagsForBook(String bookId) => _db.tagDao.getTagsForBook(bookId);

  Stream<List<Tag>> watchTagsForBook(String bookId) => _db.tagDao.watchTagsForBook(bookId);

  Future<void> setBookTags(String bookId, List<String> tagIds) =>
      _db.tagDao.setBookTags(bookId, tagIds);

  Future<void> addBookToTag(String bookId, String tagId) => _db.tagDao.addBookToTag(bookId, tagId);

  Future<void> removeBookFromTag(String bookId, String tagId) =>
      _db.tagDao.removeBookFromTag(bookId, tagId);
}

final tagServiceProvider = Provider<TagService>((ref) {
  final db = ref.watch(databaseProvider);
  return TagService(db);
});

final allTagsProvider = StreamProvider<List<Tag>>((ref) {
  final service = ref.watch(tagServiceProvider);
  return service.watchAllTags();
});

final bookIdsWithTagProvider = StreamProvider.autoDispose.family<Set<String>, String>(
  (ref, tagId) => ref.watch(databaseProvider).tagDao.watchBookIdsWithTag(tagId),
);
