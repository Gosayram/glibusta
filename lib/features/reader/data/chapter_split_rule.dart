import 'package:json_annotation/json_annotation.dart';

part 'chapter_split_rule.g.dart';

@JsonSerializable()
class ChapterSplitRule {
  const ChapterSplitRule({
    required this.id,
    required this.name,
    required this.pattern,
    this.isPreset = false,
    this.isRegex = true,
  });

  final String id;
  final String name;
  final String pattern;
  final bool isPreset;
  final bool isRegex;

  static const List<ChapterSplitRule> presets = [
    ChapterSplitRule(
      id: 'english_chapter',
      name: 'Английские главы: Chapter 1',
      pattern: r'^Chapter\s+\d+',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'english_part',
      name: 'Английские части: Part 1',
      pattern: r'^Part\s+\d+',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'number_dots',
      name: 'Номер с точкой: 1. Название',
      pattern: r'^\d+\.\s+',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'number_dash',
      name: 'Номер с тире: 1 - Название',
      pattern: r'^\d+\s*[-–—]\s+',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'hash_number',
      name: 'Номер с решёткой: #1 Название',
      pattern: r'^#\d+\s+',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'separator',
      name: 'Разделитель: --- или ===',
      pattern: r'^[-=]{3,}\s*$',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'chinese_standard',
      name: 'Китайские главы: 第1章',
      pattern: r'^第[零一二三四五六七八九十百千万\d]+章',
      isPreset: true,
    ),
    ChapterSplitRule(
      id: 'chinese_volume',
      name: 'Китайские тома: 第1卷',
      pattern: r'^第[零一二三四五六七八九十百千万\d]+卷',
      isPreset: true,
    ),
  ];

  factory ChapterSplitRule.fromJson(Map<String, dynamic> json) => _$ChapterSplitRuleFromJson(json);

  Map<String, dynamic> toJson() => _$ChapterSplitRuleToJson(this);

  bool matchesLine(String line) {
    if (isRegex) {
      return RegExp(pattern, multiLine: true).hasMatch(line);
    }
    return line.contains(pattern);
  }
}
