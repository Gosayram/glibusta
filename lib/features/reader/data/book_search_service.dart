import '../../../core/logging/app_logger.dart';
import 'parsers/normalized_book.dart';

class BookSearchResult {
  final int chapterIndex;
  final int paragraphIndex;
  final String chapterTitle;
  final String matchText;
  final String beforeContext;
  final String afterContext;

  const BookSearchResult({
    required this.chapterIndex,
    required this.paragraphIndex,
    required this.chapterTitle,
    required this.matchText,
    required this.beforeContext,
    required this.afterContext,
  });
}

typedef ChapterSearch = List<BookSearchResult> Function(Iterable<ReaderChapter> chapters);

class BookSearchService {
  final NormalizedBook _book;

  /// Runs the search over the whole saved book, or gives null without one.
  final Future<List<BookSearchResult>?> Function(ChapterSearch search)? _searchSaved;

  int _searchGeneration = 0;

  /// [_book] has only the chapters loaded so far.
  BookSearchService(this._book, [this._searchSaved]);

  String get bookId => _book.id;

  Future<List<BookSearchResult>> search(
    String query, {
    int maxResults = 50,
    int? chapterIndex,
    bool matchCase = false,
    bool useRegex = false,
    bool wholeWord = false,
  }) async {
    final words = query.trim();
    if (words.isEmpty) return const [];
    final gen = ++_searchGeneration;

    final RegExp pattern;
    try {
      pattern = useRegex
          ? RegExp(query, caseSensitive: matchCase, multiLine: true)
          : _textPattern(words, matchCase: matchCase, wholeWord: wholeWord);
    } on FormatException {
      return const [];
    }

    final search = _chapterSearch(pattern, maxResults, chapterIndex);
    List<BookSearchResult>? results;
    try {
      results = await _searchSaved?.call(search);
    } on Object catch (e) {
      AppLogger().warning('Saved book is not searched: $e', name: 'Reader', error: e);
    }
    if (gen != _searchGeneration) return const [];
    return results ?? search(_book.chapters);
  }

  /// `\\b` knows only Latin letters, so the word borders are spelled out.
  static RegExp _textPattern(String words, {required bool matchCase, required bool wholeWord}) {
    final text = words.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+');
    const letter = r'[\p{L}\p{N}_]';
    return RegExp(
      wholeWord ? '(?<!$letter)$text(?!$letter)' : text,
      caseSensitive: matchCase,
      unicode: true,
    );
  }

  // Static: the function goes to another isolate and must not take the service along.
  static ChapterSearch _chapterSearch(RegExp pattern, int maxResults, int? chapterIndex) =>
      (chapters) {
        final results = <BookSearchResult>[];
        for (final chapter in chapters) {
          if (chapterIndex != null && chapter.index != chapterIndex) continue;
          final blocks = chapter.blocks;
          for (var i = 0; i < blocks.length; i++) {
            final text = _plain(blocks[i].text);
            final match = pattern.allMatches(text).where((m) => m.end > m.start).firstOrNull;
            if (match == null) continue;
            results.add(
              BookSearchResult(
                chapterIndex: chapter.index,
                // The place in the list: block numbers can run through the whole book.
                paragraphIndex: i,
                chapterTitle: chapter.title,
                matchText: _preview(text, match),
                beforeContext: i > 0 ? _plain(blocks[i - 1].text) : '',
                afterContext: i < blocks.length - 1 ? _plain(blocks[i + 1].text) : '',
              ),
            );
            if (results.length >= maxResults) return results;
          }
        }
        return results;
      };

  static String _plain(String text) => text.replaceAll('\u00AD', '');

  /// The match with some text around it, cut at spaces.
  static String _preview(String text, Match match) {
    const around = 80;
    final start = match.start <= around ? 0 : text.lastIndexOf(' ', match.start - around) + 1;
    final next = match.end + around >= text.length ? -1 : text.indexOf(' ', match.end + around);
    final end = next == -1 ? text.length : next;
    return '${start > 0 ? '…' : ''}${text.substring(start, end)}${end < text.length ? '…' : ''}';
  }

  void cancelPending() {
    _searchGeneration++;
  }

  List<String> suggestions(String prefix, {int maxSuggestions = 8}) {
    final trimmed = prefix.trim();
    if (trimmed.isEmpty) return const [];
    final lower = trimmed.toLowerCase();
    final seen = <String>{};
    final results = <String>[];

    for (final chapter in _book.chapters) {
      for (final block in chapter.blocks) {
        final text = block.text.replaceAll('\u00AD', '');
        if (text.isEmpty) continue;
        final lowerText = text.toLowerCase();
        var idx = 0;
        while (idx < text.length && results.length < maxSuggestions) {
          final found = lowerText.indexOf(lower, idx);
          if (found == -1) break;

          final matchEnd = found + trimmed.length;
          final start = found > 30 ? found - 30 : 0;
          final end = matchEnd + 30 < text.length ? matchEnd + 30 : text.length;
          final snippet =
              (start > 0 ? '…' : '') + text.substring(start, end) + (end < text.length ? '…' : '');

          if (seen.add(snippet)) {
            results.add(snippet);
          }
          idx = matchEnd;
        }
        if (results.length >= maxSuggestions) break;
      }
      if (results.length >= maxSuggestions) break;
    }
    return results;
  }
}
