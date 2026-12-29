import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/reader/domain/reader.dart';

class CustomFontHelper {
  static const _familyKey = 'custom_font_family';
  static const _pathKey = 'custom_font_path';

  static Future<String?> loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_pathKey);
    final family = prefs.getString(_familyKey);
    if (path == null || family == null) return null;
    final loaded = await _loadAndActivate(path, family);
    if (loaded) return family;
    await prefs.remove(_pathKey);
    await prefs.remove(_familyKey);
    return null;
  }

  static Future<bool> pickAndLoad(String path, String familyName) async {
    // The picker gives a copy in a cache that is cleared at every start.
    final documents = await getApplicationDocumentsDirectory();
    final fonts = await Directory(p.join(documents.path, 'custom_fonts')).create(recursive: true);
    final kept = await File(path).copy(p.join(fonts.path, 'own_${p.basename(path)}'));
    return _loadAndSave(kept.path, familyName);
  }

  static Future<bool> _loadAndSave(String path, String familyName) async {
    final loaded = await _loadAndActivate(path, familyName);
    if (!loaded) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_familyKey, familyName);
    await prefs.setString(_pathKey, path);
    return true;
  }

  static Future<bool> _loadAndActivate(String path, String familyName) async {
    final loaded = await load(path, familyName);
    if (loaded) ReaderFont.activeCustomFontFamily = familyName;
    return loaded;
  }

  static Future<bool> load(String path, String familyName) async {
    try {
      final file = File(path);
      if (!await file.exists()) return false;
      final bytes = await file.readAsBytes();
      final loader = FontLoader(familyName);
      loader.addFont(Future.syncValue(ByteData.view(bytes.buffer, 0, bytes.length)));
      await loader.load();
      return true;
    } on Object catch (_) {
      return false;
    }
  }
}
