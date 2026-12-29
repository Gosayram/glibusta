import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/annotations/presentation/annotations_screen.dart';
import '../features/book_details/presentation/book_details_screen.dart';
import '../features/bookmarks/presentation/bookmarks_screen.dart';
import '../features/catalog/presentation/author_detail_screen.dart';
import '../features/catalog/presentation/catalog_screen.dart';
import '../features/catalog/presentation/genre_books_screen.dart';
import '../features/catalog/presentation/genre_list_screen.dart';
import '../features/catalog/presentation/opds_catalog_screen.dart';
import '../features/catalog/presentation/recent_books_screen.dart';
import '../features/downloads/presentation/downloads_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/library/presentation/text_search_screen.dart';
import '../features/notes/presentation/notes_screen.dart';
import '../features/quotes/presentation/quotes_screen.dart';
import '../features/reader/domain/reader.dart';
import '../features/reader/presentation/chapter_split_rules_screen.dart';
import '../features/reader/presentation/reader_entry_screen.dart';
import '../features/reader/presentation/reading_info_settings_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/series/presentation/series_detail_screen.dart';
import '../features/series/presentation/series_screen.dart';
import '../features/settings/presentation/diagnostics_screen.dart';
import '../features/settings/presentation/font_download_screen.dart';
import '../features/settings/presentation/more_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/settings/presentation/storage_management_screen.dart';
import '../features/settings/presentation/tag_management_screen.dart';
import '../shared/widgets/adaptive_navigation.dart';
import 'routes.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/library',
    errorBuilder: (BuildContext context, GoRouterState state) => _ErrorRoute(
      message: state.error?.toString(),
    ),
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder:
            (BuildContext context, GoRouterState state, StatefulNavigationShell navigationShell) {
              // Back from another section goes to the library first, then out of the app.
              return PopScope(
                canPop: navigationShell.currentIndex == 0,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) navigationShell.goBranch(0);
                },
                child: ShellWithNav(navigationShell: navigationShell),
              );
            },
        branches: <StatefulShellBranch>[
          // ── Library ──
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/library',
                name: 'library',
                builder: (BuildContext context, GoRouterState state) => const LibraryScreen(),
              ),
            ],
          ),
          // ── Find: catalogue with the search on top of it ──
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/catalog',
                name: 'catalog',
                builder: (BuildContext context, GoRouterState state) => const CatalogScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'search',
                    name: 'search',
                    builder: (BuildContext context, GoRouterState state) => SearchScreen(
                      initialCategory: state.uri.queryParameters['category'],
                      initialQuery: state.uri.queryParameters['q'],
                    ),
                  ),
                ],
              ),
            ],
          ),
          // ── Downloads ──
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/downloads',
                name: 'downloads',
                builder: (BuildContext context, GoRouterState state) => const DownloadsScreen(),
              ),
            ],
          ),
          // ── More: reading history and settings ──
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/more',
                name: 'more',
                builder: (BuildContext context, GoRouterState state) => const MoreScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'settings',
                    name: 'settings',
                    builder: (BuildContext context, GoRouterState state) => const SettingsScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      // Short addresses used by shortcuts and the command palette
      GoRoute(
        path: '/search',
        redirect: (_, state) => state.uri.replace(path: '/catalog/search').toString(),
      ),
      GoRoute(
        path: '/settings',
        redirect: (_, state) {
          return state.uri.path == '/settings' ? '/more/settings' : null;
        },
      ),
      // Redirect from root to library
      GoRoute(
        path: '/',
        name: 'home',
        redirect: (_, state) {
          if (state.uri.path == '/') {
            final query = state.uri.query;
            return query.isNotEmpty ? '/library?$query' : '/library';
          }
          return null;
        },
      ),
      // Full-screen routes (outside shell) — typed routes
      ...$appRoutes,
      GoRoute(
        path: '/series',
        name: 'series',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const SeriesScreen(),
      ),
      GoRoute(
        path: '/text-search',
        name: 'text-search',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => TextSearchScreen(
          query: state.uri.queryParameters['q'] ?? '',
        ),
      ),
      GoRoute(
        path: '/opds',
        name: 'opds',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => OpdsCatalogScreen(
          section: state.extra as OpdsSection?,
        ),
      ),
      GoRoute(
        path: '/settings/diagnostics',
        name: 'diagnostics',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const DiagnosticsScreen(),
      ),
      GoRoute(
        path: '/settings/fonts',
        name: 'fonts',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const FontDownloadScreen(),
      ),
      GoRoute(
        path: '/settings/storage',
        name: 'storage',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const StorageManagementScreen(),
      ),
      GoRoute(
        path: '/settings/tags',
        name: 'tags',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const TagManagementScreen(),
      ),
      GoRoute(
        path: '/settings/reading-info',
        name: 'reading-info',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const ReadingInfoSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/chapter-split-rules',
        name: 'chapter-split-rules',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => const ChapterSplitRulesScreen(),
      ),
      GoRoute(
        path: '/404',
        redirect: (_, state) => '/error',
      ),
      GoRoute(
        path: '/error',
        name: 'error',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) => _ErrorRoute(
          message: state.uri.queryParameters['message'],
        ),
      ),
      // Detail routes outside shell (full-screen)
      GoRoute(
        path: '/book/:bookId',
        name: 'bookDetails',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: BookDetailsScreen(bookId: bookId, title: state.extra as String?),
            transitionsBuilder: (_, animation, second, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/reader/:bookId',
        name: 'reader',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          final initialPosition = state.extra is ReaderPosition
              ? state.extra! as ReaderPosition
              : null;
          return CustomTransitionPage<void>(
            key: state.pageKey,
            // The page is the same for all books: without a key the next book is
            // drawn by the closed reader of the previous one.
            child: ReaderEntryScreen(
              key: ValueKey(bookId),
              bookId: bookId,
              initialPosition: initialPosition,
            ),
            // LW-2.3: cover animation — 3D book-opening effect
            transitionsBuilder: (_, animation, second, child) {
              return AnimatedBuilder(
                animation: animation,
                builder: (_, c) {
                  final t = Curves.easeOutCubic.transform(animation.value);
                  final rotation = (1 - t) * 0.8;
                  return Transform(
                    alignment: Alignment.centerRight,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateY(-rotation),
                    child: Opacity(opacity: t.clamp(0.0, 1.0), child: c),
                  );
                },
                child: child,
              );
            },
          );
        },
      ),
      GoRoute(
        path: '/series/:seriesId',
        name: 'seriesDetail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final seriesId = state.pathParameters['seriesId'] ?? '';
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: SeriesDetailScreen(seriesId: seriesId),
            transitionsBuilder: (_, animation, second, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/quotes/:bookId',
        name: 'quotes',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return QuotesScreen(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/annotations/book/:bookId',
        name: 'bookAnnotations',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return AnnotationsScreen(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/author/:authorId',
        name: 'authorDetail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final authorId = state.pathParameters['authorId'] ?? '';
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: AuthorDetailScreen(authorId: authorId),
            transitionsBuilder: (_, animation, second, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/genres',
        name: 'genreList',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: const GenreListScreen(),
            transitionsBuilder: (_, animation, second, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/genre/:genreId',
        name: 'genreBooks',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final genreId = state.pathParameters['genreId'] ?? '';
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: GenreBooksScreen(genreId: genreId),
            transitionsBuilder: (_, animation, second, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/recent',
        name: 'recentBooks',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) {
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: const RecentBooksScreen(),
            transitionsBuilder: (_, animation, second, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/bookmarks/:bookId',
        name: 'bookmarks',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return BookmarksScreen(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/notes/:bookId',
        name: 'notes',
        parentNavigatorKey: rootNavigatorKey,
        builder: (BuildContext context, GoRouterState state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return NotesScreen(bookId: bookId);
        },
      ),
    ],
  );
});

class _ErrorRoute extends StatelessWidget {
  final String? message;

  const _ErrorRoute({this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ошибка')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 64, color: Theme.of(context).colorScheme.error),
                  const SizedBox(height: 16),
                  Text(
                    'Страница не найдена или произошла ошибка навигации',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  if (message != null && message!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      message!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => context.go('/library'),
                    child: const Text('В библиотеку'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
