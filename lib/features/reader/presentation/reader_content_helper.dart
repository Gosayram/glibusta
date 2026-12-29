import '../../../core/logging/app_logger.dart';
import '../data/book_open_service.dart';
import '../data/parsers/normalized_book.dart';

const int chapterWindowSize = 2;
// MD-2.3: max loaded chapters before eviction kicks in
const int maxLoadedChapters = 20;
const int continuousBackwardWindow = 10;
final _wordTokenPattern = RegExp(r'\S+');

/// Selected text inside one paragraph.
typedef SelectionPart = ({int block, int start, String text});

final class ReaderContentHelper {
  ReaderContentHelper(this._service, this._bookId, this._logger);

  final BookOpenService _service;
  final String _bookId;
  final AppLogger _logger;
  var _isRepaired = false;

  Future<NormalizedBookMetadata> loadMetadata({void Function(String)? onCacheMode}) async {
    final cached = await _service.getCachedMetadata(_bookId);
    if (cached != null) {
      _logger.fine('Metadata cache hit for $_bookId', name: 'Reader');
      onCacheMode?.call('split');
      return cached;
    }
    _logger.info('Loading fresh metadata for $_bookId', name: 'Reader');
    onCacheMode?.call('fresh');
    final book = await _service.openBookWithCache(_bookId, loadChapters: false);
    return book.toMetadata();
  }

  /// MD-2.3: adaptive window — larger books get a bigger preload window
  int _adaptiveWindow(int chapterCount) {
    if (chapterCount > 500) return 4;
    if (chapterCount > 200) return 3;
    return chapterWindowSize;
  }

  Future<Map<int, ReaderChapter>> ensureChaptersLoaded(
    int centerIndex,
    Map<int, ReaderChapter> currentlyLoaded, {
    required int chapterCount,
    int? windowSize,
  }) async {
    if (chapterCount <= 0) return currentlyLoaded;

    final lastIndex = chapterCount - 1;
    final safeCenter = centerIndex.clamp(0, lastIndex);
    final win = windowSize ?? _adaptiveWindow(chapterCount);
    final minIdx = (safeCenter - win).clamp(0, lastIndex);
    final maxIdx = (safeCenter + win).clamp(0, lastIndex);

    final toLoad = <int>[];
    for (var i = minIdx; i <= maxIdx; i++) {
      if (!currentlyLoaded.containsKey(i)) {
        toLoad.add(i);
      }
    }

    if (toLoad.isEmpty) return currentlyLoaded;

    _logger.fine('Loading chapters: $toLoad', name: 'Reader');
    final updates = Map<int, ReaderChapter>.from(currentlyLoaded);
    // MD-2.3: parallel batch loading instead of sequential
    final results = await Future.wait(
      toLoad.map((idx) => _service.loadChapter(_bookId, idx)),
    );
    if (results.contains(null) && !_isRepaired) {
      // Reading all chapters finds a damaged cache and fills it again.
      _isRepaired = true;
      await _service.openBookWithCache(_bookId);
      for (var i = 0; i < toLoad.length; i++) {
        results[i] ??= await _service.loadChapter(_bookId, toLoad[i]);
      }
    }
    for (var i = 0; i < toLoad.length; i++) {
      final chapter = results[i];
      if (chapter != null) {
        updates[toLoad[i]] = chapter;
      } else {
        _logger.warning('Chapter ${toLoad[i]} returned null', name: 'Reader');
      }
    }
    return updates;
  }

  static Map<int, ReaderChapter> evictDistantChapters(
    int centerIndex,
    Map<int, ReaderChapter> loaded, {
    int? windowSize,
    int? keepFrom,
    bool keepAllBefore = false,
  }) {
    final win = (windowSize ?? chapterWindowSize + 1);
    final int minKeep;
    if (keepAllBefore) {
      minKeep = (centerIndex - continuousBackwardWindow).clamp(0, centerIndex);
    } else {
      minKeep = keepFrom ?? (centerIndex - win).clamp(0, centerIndex + win);
    }
    final maxKeep = centerIndex + win;

    final keysToRemove = <int>[];
    for (final key in loaded.keys) {
      if (key < minKeep || key > maxKeep) {
        keysToRemove.add(key);
      }
    }

    // MD-2.3: memory pressure — if too many chapters loaded, evict farthest
    final needsMemoryEviction = loaded.length > maxLoadedChapters;
    if (keysToRemove.isEmpty && !needsMemoryEviction) return loaded;

    final updated = Map<int, ReaderChapter>.from(loaded);
    for (final key in keysToRemove) {
      updated.remove(key);
    }

    if (needsMemoryEviction) {
      if (keepAllBefore) {
        final toEvict = updated.keys.where((k) => k > centerIndex).toList()..sort();
        for (final key in toEvict) {
          if (updated.length <= maxLoadedChapters) break;
          updated.remove(key);
        }
      } else {
        final sortedKeys = updated.keys.toList()
          ..sort((a, b) => (a - centerIndex).abs().compareTo((b - centerIndex).abs()));
        while (updated.length > maxLoadedChapters) {
          final farthest = sortedKeys.removeLast();
          updated.remove(farthest);
        }
      }
    }

    return updated;
  }

  /// Counts visible text tokens without allocating a list for every block.
  static int countWords(Iterable<ReaderChapter> chapters) {
    var total = 0;
    for (final chapter in chapters) {
      for (final block in chapter.blocks) {
        total += _wordTokenPattern.allMatches(block.text).length;
      }
    }
    return total;
  }

  int computeTotalWords(Map<int, ReaderChapter> chapters) => countWords(chapters.values);

  /// Finds where [selected] text lies in [blocks]: one part per paragraph.
  /// The search starts at [from], where the text nearest to [near] wins.
  static List<SelectionPart> locateSelection(
    List<ReaderBlock> blocks,
    int from,
    String selected, {
    int near = 0,
  }) {
    final text = selected.trim();
    if (text.isEmpty) return const [];
    for (var i = from < 0 ? 0 : from; i < blocks.length; i++) {
      final first = blocks[i].text;
      var whole = first.indexOf(text);
      if (i == from) {
        for (
          var next = whole;
          next >= 0 && (next - near).abs() <= (whole - near).abs();
          next = first.indexOf(text, next + 1)
        ) {
          whole = next;
        }
      }
      if (whole >= 0) return [(block: i, start: whole, text: text)];

      // The selection may go on into the next paragraphs.
      for (
        var start = first.indexOf(text[0]);
        start >= 0;
        start = first.indexOf(text[0], start + 1)
      ) {
        final head = first.substring(start).trimRight();
        if (!text.startsWith(head)) continue;
        final parts = [(block: i, start: start, text: head)];
        var rest = text.substring(head.length).trimLeft();
        for (var j = i + 1; j < blocks.length && rest.isNotEmpty; j++) {
          final next = blocks[j].text.trim();
          if (next.isEmpty) continue;
          final length = next.startsWith(rest) ? rest.length : next.length;
          if (length == next.length && !rest.startsWith(next)) break;
          final offset = blocks[j].text.indexOf(next);
          parts.add((block: j, start: offset, text: next.substring(0, length)));
          rest = rest.substring(length).trimLeft();
        }
        if (rest.isEmpty) return parts;
      }
    }
    return const [];
  }

  /// Estimates a semantic location from reader progress.
  ///
  /// Chapters of an unknown length receive the average of the loaded ones, so
  /// progress remains stable while the window fills.
  static ({int chapterIndex, int paragraphIndex}) estimatePositionFromProgress({
    required double progress,
    required int chapterCount,
    required Map<int, ReaderChapter> loadedChapters,
    List<int> chapterBlocks = const [],
  }) {
    if (chapterCount <= 0) return (chapterIndex: 0, paragraphIndex: 0);

    int? blocksOf(int index) =>
        loadedChapters[index]?.blocks.length ?? chapterBlocks.elementAtOrNull(index);

    var averageBlocks = 1.0;
    if (loadedChapters.isNotEmpty) {
      averageBlocks =
          loadedChapters.values
              .map((chapter) => chapter.blocks.isEmpty ? 1.0 : chapter.blocks.length.toDouble())
              .fold<double>(0, (sum, count) => sum + count) /
          loadedChapters.length;
    }

    var totalWeight = 0.0;
    for (var i = 0; i < chapterCount; i++) {
      final blockCount = blocksOf(i);
      totalWeight += blockCount == null || blockCount <= 0 ? averageBlocks : blockCount.toDouble();
    }

    final targetWeight = progress.clamp(0.0, 1.0) * totalWeight;
    var precedingWeight = 0.0;
    for (var index = 0; index < chapterCount; index++) {
      final blockCount = blocksOf(index);
      final chapterWeight = blockCount == null || blockCount <= 0
          ? averageBlocks
          : blockCount.toDouble();
      final cumulativeWeight = precedingWeight + chapterWeight;
      if (targetWeight <= cumulativeWeight || index == chapterCount - 1) {
        final lastParagraph = (blockCount ?? 0) > 0 ? blockCount! - 1 : 0;
        final localProgress = ((targetWeight - precedingWeight) / chapterWeight).clamp(0.0, 1.0);
        return (
          chapterIndex: index,
          paragraphIndex: (localProgress * lastParagraph).round(),
        );
      }
      precedingWeight = cumulativeWeight;
    }

    return (chapterIndex: chapterCount - 1, paragraphIndex: 0);
  }

  /// Builds a complete chapter list while tolerating incomplete cached titles.
  static List<ReaderChapter> buildSearchChapters(
    NormalizedBookMetadata meta,
    Map<int, ReaderChapter> loadedChapters,
  ) => meta.buildChapters(loadedChapters);

  NormalizedBook buildBookForSearch(
    NormalizedBookMetadata meta,
    Map<int, ReaderChapter> loadedChapters,
  ) {
    final chapters = buildSearchChapters(meta, loadedChapters);
    return NormalizedBook(
      id: meta.id,
      title: meta.title,
      authors: meta.authors,
      description: meta.description,
      coverUrl: meta.coverUrl,
      chapters: chapters,
      metadata: meta.metadata,
    );
  }
}
