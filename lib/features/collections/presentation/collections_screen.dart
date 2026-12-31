import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glibusta/core/utils/format_utils.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/book_card.dart';
import '../../../shared/widgets/whole_words_text.dart';
import 'smart_collections_provider.dart';
import 'user_collections_provider.dart';

export 'user_collections_provider.dart';

const _margin = EdgeInsets.symmetric(horizontal: 16);

class CollectionsScreen extends ConsumerStatefulWidget {
  const CollectionsScreen({super.key});

  @override
  ConsumerState<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends ConsumerState<CollectionsScreen> {
  @override
  Widget build(BuildContext context) {
    final smartAsync = ref.watch(smartCollectionsProvider);
    final userAsync = ref.watch(userCollectionsProvider);

    return Scaffold(
      appBar: const AdaptiveAppBar(
        title: Text('Коллекции'),
      ),
      // With no collections the card in the list does the same.
      floatingActionButton: userAsync.value?.isNotEmpty ?? false
          ? FloatingActionButton(
              tooltip: 'Новая коллекция',
              onPressed: () => _showCreateDialog(),
              child: const Icon(Icons.add),
            )
          : null,
      body: ListView(
        // Room for the button floating over the last row.
        padding: EdgeInsets.fromLTRB(0, 16, 0, 88 + MediaQuery.paddingOf(context).bottom),
        children: [
          // User collections section
          userAsync.when(
            data: (List<Collection> userCollections) {
              return Padding(
                padding: _margin,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Мои коллекции',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (userCollections.isNotEmpty)
                          Text(
                            '${userCollections.length}',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (userCollections.isEmpty)
                      Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showCreateDialog(),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add_circle_outline,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Создать коллекцию',
                                    style: TextStyle(
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      ...userCollections.map(
                        (col) => _UserCollectionTile(
                          collection: col,
                          bookCount: ref.watch(collectionBookCountsProvider).value?[col.id] ?? 0,
                          onDelete: () => _deleteCollection(col.id),
                          onRename: () => _showRenameDialog(col),
                        ),
                      ),
                    const SizedBox(height: 24),
                  ],
                ),
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
          // Smart collections section
          Padding(
            padding: _margin,
            child: Text(
              'Автоматические',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 8),
          smartAsync.when(
            data: (collections) {
              final nonEmpty = collections.where((c) => !c.isEmpty).toList();
              if (nonEmpty.isEmpty) {
                return Card(
                  margin: _margin,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.collections_bookmark_outlined,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: WholeWordsText(
                            'Добавьте книги, чтобы увидеть автоматические коллекции',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Column(
                children: nonEmpty
                    .map(
                      (collection) => _SmartCollectionSection(
                        collection: collection,
                        onBookTap: (bookId) => unawaited(context.push('/reader/$bookId')),
                      ),
                    )
                    .toList(),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Ошибка: $e')),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreateDialog() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Новая коллекция'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Название коллекции',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: const Text('Создать'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      try {
        final db = ref.read(databaseProvider);
        await db.collectionDao.insertCollection(
          CollectionsCompanion.insert(
            id: const Uuid().v4(),
            name: result,
          ),
        );
        ref.invalidate(userCollectionsProvider);
      } on Object catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка создания: $e')),
          );
        }
      }
    }
  }

  Future<void> _showRenameDialog(Collection collection) async {
    final controller = TextEditingController(text: collection.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Переименовать коллекцию'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Название',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      try {
        final db = ref.read(databaseProvider);
        await (db.update(db.collections)..where((t) => t.id.equals(collection.id))).write(
          CollectionsCompanion(name: Value(result)),
        );
        ref.invalidate(userCollectionsProvider);
      } on Object catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка переименования: $e')),
          );
        }
      }
    }
  }

  Future<void> _deleteCollection(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Удалить коллекцию?'),
        content: const Text('Книги не будут удалены.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        final db = ref.read(databaseProvider);
        await db.collectionDao.deleteCollection(id);
        ref.invalidate(userCollectionsProvider);
      } on Object catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка удаления: $e')),
          );
        }
      }
    }
  }
}

class _UserCollectionTile extends StatelessWidget {
  final Collection collection;
  final int bookCount;
  final VoidCallback onDelete;
  final VoidCallback onRename;

  const _UserCollectionTile({
    required this.collection,
    required this.bookCount,
    required this.onDelete,
    required this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          Icons.folder,
          color: theme.colorScheme.primary,
        ),
        title: Text(
          collection.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '$bookCount ${_pluralizeBooks(bookCount)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'rename') onRename();
            if (value == 'delete') onDelete();
          },
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'rename', child: Text('Переименовать')),
            const PopupMenuItem(value: 'delete', child: Text('Удалить')),
          ],
        ),
        onTap: () => context.push('/collections/${collection.id}'),
      ),
    );
  }

  static String _pluralizeBooks(int n) => pluralRu(n, 'книга', 'книги', 'книг');
}

class _SmartCollectionSection extends StatelessWidget {
  final SmartCollection collection;
  final void Function(String bookId) onBookTap;

  const _SmartCollectionSection({
    required this.collection,
    required this.onBookTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Padding(
          padding: _margin,
          child: MergeSemantics(
            child: Row(
              children: [
                Icon(
                  collection.type.icon,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    collection.type.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${collection.books.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 246,
          child: ListView.separated(
            // The row goes to the edges of the screen, only its ends have a margin.
            padding: _margin,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            scrollDirection: Axis.horizontal,
            itemCount: collection.books.length,
            itemBuilder: (context, index) {
              final book = collection.books[index];
              return SizedBox(
                width: 120,
                child: BookCard(
                  useHero: false,
                  key: ValueKey(book.id),
                  book: book,
                  onTap: () => onBookTap(book.id),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
