import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/full_text_search.dart';
import '../../../core/logging/app_logger.dart';
import '../../reader/data/book_open_service.dart';
import '../../reader/domain/reader.dart';

/// Search in the text of the books that were opened at least once.
///
/// It works only on request and only while this screen is open.
class TextSearchScreen extends ConsumerStatefulWidget {
  const TextSearchScreen({super.key, this.query = ''});

  final String query;

  @override
  ConsumerState<TextSearchScreen> createState() => _TextSearchScreenState();
}

class _TextSearchScreenState extends ConsumerState<TextSearchScreen> {
  late final _controller = TextEditingController(text: widget.query);
  String _query = '';
  List<FtsSearchResult>? _results;
  bool _hasFailed = false;
  bool _isOpening = false;
  int _generation = 0;
  int _prepared = 0;
  int _toPrepare = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _search();
    if (await _prepareBooks() && mounted) await _search();
  }

  /// Adds the text of books opened since the last search; stops with the screen.
  Future<bool> _prepareBooks() async {
    final search = ref.read(fullTextSearchProvider);
    final cache = ref.read(bookOpenServiceProvider).cache;
    var hasNew = false;
    try {
      final books = await search.booksWithoutIndex();
      for (final (i, id) in books.indexed) {
        if (!mounted) return false;
        try {
          final chapters = await cache.readText(id);
          if (chapters == null || !mounted) continue;
          setState(() {
            _prepared = i;
            _toPrepare = books.length;
          });
          await search.indexBook(bookId: id, chapters: chapters);
          hasNew = true;
        } on Object catch (e) {
          AppLogger().warning('Text of $id is not searchable: $e', name: 'FTS', error: e);
        }
      }
    } on Object catch (e) {
      AppLogger().warning('Books are not prepared for search: $e', name: 'FTS', error: e);
    }
    if (mounted) setState(() => _toPrepare = 0);
    return hasNew;
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    final generation = ++_generation;
    List<FtsSearchResult>? results;
    try {
      if (query.isNotEmpty) results = await ref.read(fullTextSearchProvider).search(query);
    } on Object catch (e) {
      AppLogger().warning('Text search failed: $e', name: 'FTS', error: e);
      if (mounted && generation == _generation) setState(() => _hasFailed = true);
      return;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _query = query;
      _results = results;
      _hasFailed = false;
    });
  }

  Future<void> _open(FtsSearchResult result) async {
    if (_isOpening) return;
    _isOpening = true;
    try {
      final paragraph = await ref.read(fullTextSearchProvider).paragraphOf(result);
      if (!mounted) return;
      await context.push(
        '/reader/${result.bookId}',
        extra: ReaderPosition(
          bookId: result.bookId,
          chapterIndex: result.chapterIndex,
          paragraphIndex: paragraph,
          updatedAt: DateTime.now(),
        ),
      );
    } finally {
      _isOpening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: widget.query.isEmpty,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Слова из книги',
            filled: false,
            border: InputBorder.none,
          ),
          onSubmitted: (_) => unawaited(_search()),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Найти',
            onPressed: () {
              FocusScope.of(context).unfocus();
              unawaited(_search());
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_toPrepare > 0) ...[
              LinearProgressIndicator(value: _prepared / _toPrepare),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Добавляю книги в поиск: ${_prepared + 1} из $_toPrepare'),
              ),
            ],
            Expanded(child: _buildResults(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext context) {
    final results = _results;
    if (_hasFailed || results == null || results.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Text(
            _hasFailed
                ? 'Поиск не удался. Попробуйте ещё раз'
                : results == null
                ? 'Поиск по тексту книг, которые вы уже открывали. PDF и DjVu не поддерживаются'
                : _toPrepare > 0
                ? 'Пока ничего не найдено'
                : 'В открытых книгах нет «$_query»',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final theme = Theme.of(context);
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final result = results[index];
        return ListTile(
          title: Text(result.bookTitle, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (result.chapterTitle.isNotEmpty)
                Text(
                  result.chapterTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              Text.rich(_snippetSpan(result.snippet, theme.colorScheme.primary)),
            ],
          ),
          onTap: () => unawaited(_open(result)),
        );
      },
    );
  }

  TextSpan _snippetSpan(String snippet, Color color) {
    final parts = snippet.split(FullTextSearchService.matchStart);
    final found = TextStyle(fontWeight: FontWeight.bold, color: color);
    return TextSpan(
      children: [
        TextSpan(text: parts.first),
        for (final part in parts.skip(1))
          if (part.split(FullTextSearchService.matchEnd) case [final word, ...final rest]) ...[
            TextSpan(text: word, style: found),
            TextSpan(text: rest.join()),
          ],
      ],
    );
  }
}
