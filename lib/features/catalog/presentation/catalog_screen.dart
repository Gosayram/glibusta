import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../../core/config/app_settings.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/http/http_client.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/models/book.dart';
import '../../../shared/utils/cache_entry.dart';
import '../../../shared/widgets/book_card.dart';
import '../../../shared/widgets/book_card_skeleton.dart';
import '../../../shared/widgets/error_state_widget.dart';
import '../../../shared/widgets/restorable_scroll_view.dart';
import '../../search/data/flibusta_models.dart';
import '../../search/data/flibusta_source.dart';

part 'catalog_screen.g.dart';

const _cacheTtl = Duration(minutes: 10);
final _categoriesCache = <String, CacheEntry<List<SearchGenreItem>>>{};
final _booksCache = <String, CacheEntry<PopularBooks>>{};

/// The site may keep its popular books from readers: then these are the new ones.
typedef PopularBooks = ({List<Book> books, bool areNew});

@riverpod
Future<List<SearchGenreItem>> categories(Ref ref) async {
  final site = ref.watch(appSettingsControllerProvider.select((s) => s.baseUrl));
  final cached = _categoriesCache[site];
  if (cached != null && !cached.isExpired(_cacheTtl)) return cached.value;

  final apiClient = ref.watch(flibustaSourceProvider);
  try {
    final response = await apiClient.getGenreList();
    final result = response.genres;
    _categoriesCache[site] = CacheEntry(result);
    return result;
  } on Object catch (e) {
    AppLogger().warning('Genre list failed, using defaults: $e', name: 'Catalog');
    return const [
      SearchGenreItem(id: 'sf', name: 'Фантастика'),
      SearchGenreItem(id: 'detive', name: 'Детективы'),
      SearchGenreItem(id: 'love', name: 'Романы'),
      SearchGenreItem(id: 'science', name: 'Научная литература'),
      SearchGenreItem(id: 'history', name: 'История'),
      SearchGenreItem(id: 'adventures', name: 'Приключения'),
    ];
  }
}

@riverpod
Future<PopularBooks> popularBooks(Ref ref) async {
  final site = ref.watch(appSettingsControllerProvider.select((s) => s.baseUrl));
  final cached = _booksCache[site];
  if (cached != null && !cached.isExpired(_cacheTtl)) return cached.value;

  final apiClient = ref.watch(flibustaSourceProvider);
  try {
    var items = (await apiClient.getPopularBooks()).books;
    final areNew = items.isEmpty;
    if (areNew) items = (await apiClient.getRecentBooks()).books;
    final rawBase = apiClient.dio.options.baseUrl;
    final base = rawBase.endsWith('/') ? rawBase.substring(0, rawBase.length - 1) : rawBase;
    final books = [for (final item in items) item.toBook(sourceUrl: '$base/b/${item.id}')];
    // An empty list kept here would make "try again" useless.
    final result = (books: books, areNew: areNew);
    if (books.isNotEmpty) _booksCache[site] = CacheEntry(result);
    return result;
  } on Object catch (e) {
    AppLogger().warning('Popular books query failed: $e', name: 'Catalog', error: e);
    return const (books: <Book>[], areNew: false);
  }
}

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  Future<Map<String, bool>>? _downloadStatusFuture;
  List<Book> _lastBooks = const [];
  String? _lastLoggedError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final categoriesAsync = ref.watch(categoriesProvider);
    final popularAsync = ref.watch(popularBooksProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.findTitle), automaticallyImplyLeading: false),
      body: RefreshIndicator(
        onRefresh: () async {
          HttpClient.forgetPages();
          _categoriesCache.clear();
          _booksCache.clear();
          await [
            ref.refresh(categoriesProvider.future),
            ref.refresh(popularBooksProvider.future),
          ].wait;
        },
        child: RestorableListView(
          restorationId: 'catalog-scroll',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: SearchBar(
                hintText: 'Книга или автор',
                leading: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.search),
                ),
                // The field itself lives on the search screen.
                readOnly: true,
                onTap: () => context.go('/search'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                spacing: 8,
                children: [
                  _QuickAccessTile(
                    icon: Icons.auto_stories_outlined,
                    label: 'Новинки',
                    onTap: () => context.push('/recent'),
                  ),
                  _QuickAccessTile(
                    icon: Icons.category_outlined,
                    label: l10n.genresTitle,
                    onTap: () => context.push('/genres'),
                  ),
                  _QuickAccessTile(
                    icon: Icons.public,
                    label: 'Каталоги',
                    onTap: () => context.push('/opds'),
                  ),
                ],
              ),
            ),
            _title(popularAsync.value?.areNew ?? false ? 'Новое на сайте' : l10n.popularSection),
            popularAsync.when(
              data: (popular) => popular.books.isEmpty
                  ? _buildUnavailable(context)
                  : _buildPopularBooks(context, ref, popular.books),
              loading: () => Skeletonizer.zone(
                child: _bookRow(count: 4, builder: (_, _) => const BookCardSkeleton()),
              ),
              error: (e, _) => ErrorStateWidget(
                message: l10n.recentBooksLoadError,
                details: e.toString(),
                onRetry: () => ref.invalidate(popularBooksProvider),
              ),
            ),
            _title(l10n.genresTitle),
            categoriesAsync.when(
              data: (categories) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final category in categories.take(8))
                      ActionChip(
                        // A long name takes two lines instead of losing its end.
                        label: Text(category.name, maxLines: 2, softWrap: true),
                        onPressed: () => context.push('/genre/${category.id}'),
                      ),
                  ],
                ),
              ),
              loading: () => Skeletonizer.zone(
                child: Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 16,
                    children: [
                      for (final width in const [112.0, 96.0, 80.0, 144.0, 88.0, 120.0])
                        Bone(width: width, height: 32, borderRadius: BorderRadius.circular(8)),
                    ],
                  ),
                ),
              ),
              error: (e, _) => ErrorStateWidget(
                message: l10n.categoriesLoadError,
                details: e.toString(),
                onRetry: () => ref.invalidate(categoriesProvider),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _title(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  Widget _bookRow({required int count, required IndexedWidgetBuilder builder}) => SizedBox(
    height: 284,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 16),
      itemBuilder: (context, index) => SizedBox(width: 144, child: builder(context, index)),
    ),
  );

  /// The source answers nothing at all when it is blocked or down.
  Widget _buildUnavailable(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Список сейчас недоступен', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Проверьте интернет, попробуйте позже или укажите другое зеркало.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: () => ref.invalidate(popularBooksProvider),
                  child: const Text('Повторить'),
                ),
                TextButton(
                  onPressed: () => context.go('/settings'),
                  child: const Text('Сменить зеркало'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPopularBooks(BuildContext context, WidgetRef ref, List<Book> books) {
    if (!identical(books, _lastBooks)) {
      _lastBooks = books;
      _downloadStatusFuture = _getDownloadStatusMap(ref, books);
    }
    return FutureBuilder<Map<String, bool>>(
      future: _downloadStatusFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError && _lastLoggedError != '${snapshot.error}') {
          _lastLoggedError = '${snapshot.error}';
          AppLogger().warning(
            'Failed to fetch download status: $_lastLoggedError',
            name: 'Catalog',
          );
        }
        // The books do not wait for the download marks.
        return _bookRow(
          count: books.length,
          builder: (_, index) => BookCard(
            key: ValueKey(books[index].id),
            book: books[index],
            isDownloaded: snapshot.data?[books[index].id],
          ),
        );
      },
    );
  }

  Future<Map<String, bool>> _getDownloadStatusMap(WidgetRef ref, List<Book> books) async {
    final bookIds = books.map((book) => book.id).toList();
    final database = ref.read(databaseProvider);
    final downloadedMap = <String, bool>{};
    if (bookIds.isNotEmpty) {
      final downloadRows = await (database.select(
        database.downloads,
      )..where((tbl) => tbl.bookId.isIn(bookIds))).get();
      for (final row in downloadRows) {
        // Consider a book downloaded if status is completed
        downloadedMap[row.bookId] = row.status == DownloadStatusDb.completed;
      }
    }
    return downloadedMap;
  }
}

class _QuickAccessTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAccessTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Material(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              spacing: 6,
              children: [
                Icon(icon, color: theme.colorScheme.onSecondaryContainer),
                // Three tiles in a row leave no room for a larger font.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: MediaQuery.sizeOf(context).width < 360 ? 1.15 : 1.3,
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
