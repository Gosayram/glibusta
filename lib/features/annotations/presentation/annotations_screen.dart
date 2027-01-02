import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/error_state_widget.dart';
import '../../../shared/widgets/whole_words_text.dart';
import '../../library/data/book_titles_provider.dart';
import '../../reader/domain/reader.dart';
import '../data/annotation_export.dart';
import '../data/annotations_providers.dart';

class AnnotationsScreen extends ConsumerStatefulWidget {
  final String? bookId;

  const AnnotationsScreen({super.key, this.bookId});

  @override
  ConsumerState<AnnotationsScreen> createState() => _AnnotationsScreenState();
}

class _AnnotationsScreenState extends ConsumerState<AnnotationsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchController = TextEditingController();
  bool _isSearching = false;
  String? _selectedColor;

  late AnnotationData _data;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) _searchController.clear();
    });
  }

  Future<void> _exportAnnotations([
    AnnotationExportFormat format = AnnotationExportFormat.markdown,
  ]) async {
    final data = _data;
    try {
      final book = widget.bookId == null
          ? null
          : await ref.read(databaseProvider).bookDao.getBookById(widget.bookId!);
      final export = AnnotationExportFormatter.build(
        annotations: data,
        format: format,
        bookTitle: book?.title ?? 'Мои отметки',
      );
      final directory = await getApplicationDocumentsDirectory();
      final file = File(p.join(directory.path, 'glibusta', 'exports', export.filename));
      await file.parent.create(recursive: true);
      await file.writeAsString(export.content);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Экспорт отметок: ${book?.title ?? 'Мои отметки'}',
        ),
      );
    } on Object {
      if (mounted) unawaited(SmartDialog.showToast('Не удалось экспортировать отметки'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final annotations = ref.watch(allAnnotationsProvider(widget.bookId));
    if (annotations.hasError) {
      return Scaffold(
        appBar: const AdaptiveAppBar(title: Text('Отметки')),
        body: ErrorStateWidget(
          message: 'Не удалось загрузить отметки',
          details: annotations.error.toString(),
          onRetry: () => ref.invalidate(allAnnotationsProvider(widget.bookId)),
        ),
      );
    }
    final data = annotations.value;
    if (data == null) {
      return const Scaffold(
        appBar: AdaptiveAppBar(title: Text('Отметки')),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    _data = data;

    return Scaffold(
      appBar: AdaptiveAppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Поиск по отметкам',
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : const Text('Отметки'),
        actions: [
          PopupMenuButton<AnnotationExportFormat>(
            tooltip: 'Экспортировать отметки',
            icon: const Icon(Icons.ios_share),
            onSelected: (format) => unawaited(_exportAnnotations(format)),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: AnnotationExportFormat.markdown,
                child: Text('Экспортировать в Markdown'),
              ),
              PopupMenuItem(
                value: AnnotationExportFormat.plainText,
                child: Text('Экспортировать в TXT'),
              ),
              PopupMenuItem(
                value: AnnotationExportFormat.html,
                child: Text('Экспортировать в HTML'),
              ),
              PopupMenuItem(
                value: AnnotationExportFormat.json,
                child: Text('Экспортировать в JSON'),
              ),
            ],
          ),
          IconButton(
            tooltip: _isSearching ? 'Закрыть поиск' : 'Поиск по отметкам',
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(
              icon: Icon(Icons.bookmark_border),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Закладки')),
            ),
            Tab(
              icon: Icon(Icons.note_alt_outlined),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Заметки')),
            ),
            Tab(
              icon: Icon(Icons.format_quote),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Цитаты')),
            ),
          ],
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final usedColors = _data.notes
        .map((n) => n.highlightColor)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList(growable: false);
    return Column(
      children: [
        if (usedColors.length > 1)
          _ColorFilterRow(
            colors: usedColors,
            selectedColor: _selectedColor,
            onColorTap: (color) {
              setState(() {
                _selectedColor = _selectedColor == color ? null : color;
              });
            },
          ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _BookmarkList(
                bookmarks: _data.bookmarks,
                bookId: widget.bookId,
                query: _searchController.text,
              ),
              _NoteList(
                notes: _data.notes,
                bookId: widget.bookId,
                query: _searchController.text,
                colorFilter: _selectedColor,
              ),
              _QuoteList(
                quotes: _data.quotes,
                bookId: widget.bookId,
                query: _searchController.text,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _place(Map<String, String>? titles, String bookId, int chapterIndex) =>
    [?titles?[bookId], 'глава ${chapterIndex + 1}'].join(' · ');

class _BookmarkList extends ConsumerWidget {
  final List<Bookmark> bookmarks;
  final String? bookId;
  final String query;

  const _BookmarkList({
    required this.bookmarks,
    this.bookId,
    this.query = '',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(bookTitlesProvider).value;
    final filteredBookmarks = bookmarks
        .where((bookmark) => _matchesQuery(query, bookmark.selectedText, bookmark.note))
        .toList(growable: false);
    if (filteredBookmarks.isEmpty) {
      if (bookmarks.isNotEmpty && query.trim().isNotEmpty) return const _SearchEmptyState();
      return const _EmptyState(
        icon: Icons.bookmark_border,
        message: 'Нет закладок',
        hint: 'Создавайте закладки при чтении',
      );
    }

    return ListView.builder(
      padding:
          const EdgeInsets.symmetric(vertical: 8) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemCount: filteredBookmarks.length,
      itemBuilder: (context, index) {
        final bookmark = filteredBookmarks[index];
        return Dismissible(
          key: Key(bookmark.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.error,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            child: Icon(Icons.delete, color: Theme.of(context).colorScheme.onError),
          ),
          confirmDismiss: (_) async {
            if (!context.mounted) return false;
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Удалить закладку?'),
                content: const Text('Это действие нельзя отменить.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Отмена'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Удалить'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return false;
            final repo = ref.read(bookmarkRepoProvider);
            await repo.deleteBookmark(bookmark.id);
            unawaited(SmartDialog.showToast('Закладка удалена'));
            return true;
          },
          child: ListTile(
            leading: const Icon(Icons.bookmark),
            title: bookmark.selectedText != null
                ? WholeWordsText(
                    bookmark.selectedText!,
                    maxLines: 2,
                  )
                : Text('Глава ${bookmark.chapterIndex + 1}, абзац ${bookmark.paragraphIndex + 1}'),
            subtitle: Text(
              bookmark.selectedText != null
                  ? _place(titles, bookmark.bookId, bookmark.chapterIndex)
                  : titles?[bookmark.bookId] ?? '',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            onTap: () => _openReaderAtPosition(
              context,
              bookId: bookmark.bookId,
              chapterIndex: bookmark.chapterIndex,
              paragraphIndex: bookmark.paragraphIndex,
              localOffset: bookmark.localOffset,
              updatedAt: bookmark.createdAt,
            ),
          ),
        );
      },
    );
  }
}

class _NoteList extends ConsumerWidget {
  final List<Note> notes;
  final String? bookId;
  final String query;
  final String? colorFilter;

  const _NoteList({
    required this.notes,
    this.bookId,
    this.query = '',
    this.colorFilter,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(bookTitlesProvider).value;
    final filteredNotes = notes
        .where(
          (note) =>
              _matchesQuery(query, note.content) &&
              (colorFilter == null || note.highlightColor == colorFilter),
        )
        .toList(growable: false);
    if (filteredNotes.isEmpty) {
      if (notes.isNotEmpty && (query.trim().isNotEmpty || colorFilter != null)) {
        return const _SearchEmptyState();
      }
      return const _EmptyState(
        icon: Icons.note_alt_outlined,
        message: 'Нет заметок',
        hint: 'Создавайте заметки при чтении',
      );
    }

    return ListView.builder(
      padding:
          const EdgeInsets.symmetric(vertical: 8) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemCount: filteredNotes.length,
      itemBuilder: (context, index) {
        final note = filteredNotes[index];
        return Dismissible(
          key: Key(note.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.error,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            child: Icon(Icons.delete, color: Theme.of(context).colorScheme.onError),
          ),
          confirmDismiss: (_) async {
            if (!context.mounted) return false;
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Удалить заметку?'),
                content: const Text('Это действие нельзя отменить.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Отмена'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Удалить'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return false;
            final repo = ref.read(noteRepoProvider);
            await repo.deleteNote(note.id);
            unawaited(SmartDialog.showToast('Заметка удалена'));
            return true;
          },
          child: ListTile(
            leading: Icon(
              Icons.note,
              color: _parseColor(note.highlightColor),
            ),
            title: WholeWordsText(
              note.content,
              maxLines: 2,
            ),
            subtitle: Text(
              _place(titles, note.bookId, note.chapterIndex),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            onTap: () => _openReaderAtPosition(
              context,
              bookId: note.bookId,
              chapterIndex: note.chapterIndex,
              paragraphIndex: note.paragraphIndex,
              localOffset: note.localOffset,
              updatedAt: note.updatedAt ?? note.createdAt,
            ),
          ),
        );
      },
    );
  }
}

class _QuoteList extends ConsumerWidget {
  final List<Quote> quotes;
  final String? bookId;
  final String query;

  const _QuoteList({
    required this.quotes,
    this.bookId,
    this.query = '',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(bookTitlesProvider).value;
    final filteredQuotes = quotes
        .where(
          (quote) => _matchesQuery(
            query,
            quote.selectedText,
            quote.note,
            quote.beforeContext,
            quote.afterContext,
          ),
        )
        .toList(growable: false);
    if (filteredQuotes.isEmpty) {
      if (quotes.isNotEmpty && query.trim().isNotEmpty) return const _SearchEmptyState();
      return const _EmptyState(
        icon: Icons.format_quote,
        message: 'Нет цитат',
        hint: 'Выделяйте текст при чтении',
      );
    }

    return ListView.builder(
      padding:
          const EdgeInsets.symmetric(vertical: 8) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemCount: filteredQuotes.length,
      itemBuilder: (context, index) {
        final quote = filteredQuotes[index];
        return Dismissible(
          key: Key(quote.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.error,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            child: Icon(Icons.delete, color: Theme.of(context).colorScheme.onError),
          ),
          confirmDismiss: (_) async {
            if (!context.mounted) return false;
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Удалить цитату?'),
                content: const Text('Это действие нельзя отменить.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Отмена'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Удалить'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return false;
            final repo = ref.read(quoteRepoProvider);
            await repo.deleteQuote(quote.id);
            unawaited(SmartDialog.showToast('Цитата удалена'));
            return true;
          },
          child: ListTile(
            leading: const Icon(Icons.format_quote),
            title: WholeWordsText(
              quote.selectedText,
              maxLines: 3,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  _place(titles, quote.bookId, quote.chapterIndex),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (quote.note != null && quote.note!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    quote.note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
            onTap: () => _openReaderAtPosition(
              context,
              bookId: quote.bookId,
              chapterIndex: quote.chapterIndex,
              paragraphIndex: quote.paragraphIndex,
              updatedAt: quote.createdAt,
            ),
          ),
        );
      },
    );
  }
}

void _openReaderAtPosition(
  BuildContext context, {
  required String bookId,
  required int chapterIndex,
  required int paragraphIndex,
  required DateTime updatedAt,
  double localOffset = 0,
}) {
  unawaited(
    context.push(
      '/reader/$bookId',
      extra: ReaderPosition(
        bookId: bookId,
        chapterIndex: chapterIndex,
        paragraphIndex: paragraphIndex,
        localOffset: localOffset * 100,
        updatedAt: updatedAt,
      ),
    ),
  );
}

bool _matchesQuery(String query, String? first, [String? second, String? third, String? fourth]) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) return true;
  return [first, second, third, fourth].any(
    (value) => value?.toLowerCase().contains(normalizedQuery) ?? false,
  );
}

Color _parseColor(String? hexString) {
  if (hexString == null || hexString.isEmpty) return Colors.amber;
  final cleaned = hexString.startsWith('#') ? hexString.substring(1) : hexString;
  if (cleaned.length != 6 && cleaned.length != 8) return Colors.amber;
  final prefix = cleaned.length == 8 ? '0x' : '0xFF';
  final parsed = int.tryParse('$prefix$cleaned');
  if (parsed == null) return Colors.amber;
  return Color(parsed);
}

class _ColorFilterRow extends StatelessWidget {
  final List<String> colors;
  final String? selectedColor;
  final ValueChanged<String> onColorTap;

  const _ColorFilterRow({
    required this.colors,
    required this.selectedColor,
    required this.onColorTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          for (final hex in colors) ...[
            Semantics(
              button: true,
              selected: selectedColor == hex,
              label: 'Цвет заметок ${colors.indexOf(hex) + 1}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onColorTap(hex),
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: _parseColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selectedColor == hex
                              ? Theme.of(context).colorScheme.onSurface
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String hint;

  const _EmptyState({
    required this.icon,
    required this.message,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(
              fontSize: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hint,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchEmptyState extends StatelessWidget {
  const _SearchEmptyState();

  @override
  Widget build(BuildContext context) {
    return const _EmptyState(
      icon: Icons.search_off,
      message: 'Ничего не найдено',
      hint: 'Измените запрос или очистите поиск',
    );
  }
}
