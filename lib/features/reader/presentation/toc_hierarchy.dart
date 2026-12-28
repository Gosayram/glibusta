import 'dart:math' as math;

import '../data/parsers/normalized_book.dart';

class TocEntry {
  final int index;
  final String title;
  final int depth;
  final bool isGroup;
  final int groupId;
  final int blockIndex;

  const TocEntry({
    required this.index,
    required this.title,
    required this.depth,
    required this.isGroup,
    required this.groupId,
    this.blockIndex = 0,
  });
}

int detectTocDepth(String title) {
  final trimmed = title.trim();
  final match = RegExp(r'^(\d+(?:[.\-]\d+)*)\s').firstMatch(trimmed);
  if (match != null) {
    return match.group(1)!.split(RegExp(r'[.\-]')).length - 1;
  }
  if (trimmed.startsWith(RegExp(r'[IVX]+\s'))) return 1;
  return 0;
}

List<TocEntry> buildTocHierarchy(List<String> titles) {
  final items = <TocEntry>[];
  final depthStack = <({int depth, int groupId, String title})>[];

  for (var i = 0; i < titles.length; i++) {
    final title = i < titles.length ? titles[i] : '';
    final depth = detectTocDepth(title);

    while (depthStack.isNotEmpty && depthStack.last.depth >= depth) {
      depthStack.removeLast();
    }

    final groupId = depthStack.isNotEmpty ? depthStack.last.groupId : i;
    items.add(TocEntry(index: i, title: title, depth: depth, isGroup: false, groupId: groupId));
    depthStack.add((depth: depth, groupId: i, title: title));
  }

  final childGroupIds = <int>{};
  for (final item in items) {
    if (items.any((e) => e.groupId == item.index && e.index != item.index)) {
      childGroupIds.add(item.index);
    }
  }

  return items.map((item) {
    if (childGroupIds.contains(item.index)) {
      final titleIdx = depthStack.indexWhere((d) => d.groupId == item.index);
      return TocEntry(
        index: item.index,
        title: titleIdx >= 0 ? depthStack[titleIdx].title : item.title,
        depth: item.depth,
        isGroup: true,
        groupId: item.groupId,
      );
    }
    return item;
  }).toList();
}

const _maxTitleLength = 80;

String _truncateTitle(String title) {
  if (title.length <= _maxTitleLength) return title;
  return '${title.substring(0, _maxTitleLength - 1)}\u2026';
}

String _chapterFallbackTitle(List<String> chapterTitles, int chapterIndex) {
  if (chapterIndex < chapterTitles.length) {
    final t = chapterTitles[chapterIndex].trim();
    if (t.isNotEmpty) return _truncateTitle(t);
  }
  return 'Глава ${chapterIndex + 1}';
}

/// The contents list of the book: the publisher's own one when the book has it.
List<TocEntry> buildToc(
  NormalizedBookMetadata metadata, {
  Map<int, ReaderChapter> loadedChapters = const {},
}) {
  final epubToc = metadata.metadata?['epubToc'];
  if (epubToc is List) {
    final entries = buildTocFromEpubToc(epubToc.cast<Map<String, dynamic>>());
    // A single entry is a stub such as "Start", not a contents list.
    if (entries.length > 1) return _withMissingChapters(entries, metadata);
  }
  final byTitles = buildTocHierarchy(metadata.chapterTitles);
  final allFlat = byTitles.every((e) => e.depth == 0 && !e.isGroup);
  return allFlat && loadedChapters.isNotEmpty
      ? buildTocFromHeadings(metadata.chapterTitles, loadedChapters)
      : byTitles;
}

/// Converted books often leave the main text out of their contents list. Adds the
/// chapters it does not mention, unless they only continue under an old title.
List<TocEntry> _withMissingChapters(List<TocEntry> entries, NormalizedBookMetadata metadata) {
  final result = [...entries];
  final listed = {for (final entry in entries) entry.index};
  final titles = {metadata.title.trim(), for (final entry in entries) entry.title.trim()};
  for (final (chapter, rawTitle) in metadata.chapterTitles.indexed) {
    final title = rawTitle.trim();
    if (title.isEmpty || !titles.add(title) || listed.contains(chapter)) continue;
    final next = result.indexWhere((entry) => entry.index > chapter);
    result.insert(
      next < 0 ? result.length : next,
      TocEntry(
        index: chapter,
        title: _truncateTitle(title),
        depth: next < 0 ? 0 : result[next].depth,
        isGroup: false,
        groupId: next < 0 ? chapter : result[next].groupId,
      ),
    );
  }
  return result;
}

/// Entries that are not inside a collapsed group.
List<TocEntry> visibleTocEntries(List<TocEntry> entries, Set<int> collapsedGroups) {
  final visible = <TocEntry>[];
  int? hiddenBelow;
  for (final entry in entries) {
    if (hiddenBelow != null && entry.depth > hiddenBelow) continue;
    hiddenBelow = entry.isGroup && collapsedGroups.contains(entry.groupId) ? entry.depth : null;
    visible.add(entry);
  }
  return visible;
}

/// The entry the reader is in: the first one of the nearest chapter that has any.
int currentTocEntry(List<TocEntry> entries, int chapterIndex) {
  final nearest = entries
      .map((e) => e.index)
      .where((index) => index <= chapterIndex)
      .fold(-1, math.max);
  return entries.indexWhere((e) => e.index == nearest);
}

List<TocEntry> buildTocFromEpubToc(
  List<Map<String, dynamic>> epubTocItems,
) {
  final result = <TocEntry>[];
  void visit(List<Map<String, dynamic>> items, int depth, int? parent) {
    for (final item in items) {
      final title = (item['title'] as String?) ?? '';
      if (title.isEmpty) continue;
      final id = result.length;
      final children = item['children'];
      final isGroup = children is List && children.isNotEmpty;
      result.add(
        TocEntry(
          index: (item['chapterIndex'] as int?) ?? 0,
          title: title,
          depth: depth,
          isGroup: isGroup,
          groupId: isGroup ? id : parent ?? id,
          blockIndex: (item['paragraphIndex'] as int?) ?? 0,
        ),
      );
      if (isGroup) visit(children.cast<Map<String, dynamic>>(), depth + 1, id);
    }
  }

  visit(epubTocItems, 0, null);
  return result;
}

List<TocEntry> buildTocFromHeadings(
  List<String> chapterTitles,
  Map<int, ReaderChapter> loadedChapters,
) {
  final headings = <int, List<({String title, int level, int blockIndex})>>{};
  for (final MapEntry(key: chapterIndex, value: chapter) in loadedChapters.entries) {
    for (final (blockIndex, block) in chapter.blocks.indexed) {
      final level = block.headingLevel;
      if (block.type != BlockType.heading || level == null) continue;
      final title = block.text.replaceAll('\u00AD', '').trim();
      if (title.isEmpty) continue;
      (headings[chapterIndex] ??= []).add((title: title, level: level, blockIndex: blockIndex));
    }
  }
  if (headings.isEmpty) return buildTocHierarchy(chapterTitles);

  final minLevel = headings.values.expand((h) => h).map((h) => h.level).reduce(math.min);
  final chapterCount = math.max(chapterTitles.length, headings.keys.reduce(math.max) + 1);

  final items = <TocEntry>[];
  // Chapters that are not loaded or have no headings still get their entry.
  for (var chapter = 0; chapter < chapterCount; chapter++) {
    final chapterTitle = _chapterFallbackTitle(chapterTitles, chapter);
    final nested = headings[chapter] ?? const [];
    // The chapter's own heading repeats the entry above it.
    final shown =
        nested.isNotEmpty && nested.first.title == chapterTitle.replaceAll('\u00AD', '').trim()
        ? nested.skip(1)
        : nested;
    items.add(
      TocEntry(
        index: chapter,
        title: chapterTitle,
        depth: 0,
        isGroup: nested.length > 1,
        groupId: chapter,
      ),
    );
    for (final heading in shown) {
      items.add(
        TocEntry(
          index: chapter,
          title: _truncateTitle(heading.title),
          depth: heading.level - minLevel + 1,
          isGroup: false,
          groupId: chapter,
          blockIndex: heading.blockIndex,
        ),
      );
    }
  }
  return items;
}
