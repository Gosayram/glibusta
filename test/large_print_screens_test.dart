import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/app/theme.dart';
import 'package:glibusta/core/connectivity/offline_mode.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/database/tables.dart';
import 'package:glibusta/core/storage/storage_info_model.dart';
import 'package:glibusta/features/annotations/presentation/annotations_screen.dart';
import 'package:glibusta/features/auth/presentation/login_screen.dart';
import 'package:glibusta/features/book_details/data/book_comments_service.dart';
import 'package:glibusta/features/book_details/presentation/book_details_providers.dart';
import 'package:glibusta/features/book_details/presentation/book_details_screen.dart';
import 'package:glibusta/features/catalog/data/author_detail_provider.dart';
import 'package:glibusta/features/catalog/data/genre_providers.dart';
import 'package:glibusta/features/catalog/data/recent_books_provider.dart';
import 'package:glibusta/features/catalog/presentation/author_detail_screen.dart';
import 'package:glibusta/features/catalog/presentation/catalog_screen.dart';
import 'package:glibusta/features/catalog/presentation/genre_books_screen.dart';
import 'package:glibusta/features/catalog/presentation/genre_list_screen.dart';
import 'package:glibusta/features/catalog/presentation/recent_books_screen.dart';
import 'package:glibusta/features/collections/presentation/collection_detail_screen.dart';
import 'package:glibusta/features/collections/presentation/collections_screen.dart';
import 'package:glibusta/features/downloads/data/download_repository.dart';
import 'package:glibusta/features/downloads/presentation/download_queue.dart';
import 'package:glibusta/features/downloads/presentation/downloads_screen.dart';
import 'package:glibusta/features/highlights/presentation/highlights_notes_screen.dart';
import 'package:glibusta/features/library/presentation/library_screen.dart';
import 'package:glibusta/features/library/presentation/text_search_screen.dart';
import 'package:glibusta/features/reader/presentation/reading_info_settings_screen.dart';
import 'package:glibusta/features/search/data/flibusta_models.dart';
import 'package:glibusta/features/search/presentation/search_controller.dart';
import 'package:glibusta/features/search/presentation/search_screen.dart';
import 'package:glibusta/features/series/presentation/series_detail_screen.dart';
import 'package:glibusta/features/series/presentation/series_screen.dart';
import 'package:glibusta/features/settings/presentation/diagnostics_screen.dart';
import 'package:glibusta/features/settings/presentation/font_download_screen.dart';
import 'package:glibusta/features/settings/presentation/more_screen.dart';
import 'package:glibusta/features/settings/presentation/settings_screen.dart';
import 'package:glibusta/features/settings/presentation/storage_management_screen.dart';
import 'package:glibusta/features/settings/presentation/tag_management_screen.dart';
import 'package:glibusta/l10n/generated/app_localizations.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:glibusta/shared/models/search_query.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _long = 'Необыкновенные приключения путешественников по Восточно-Сибирской возвышенности';
const _author = 'Константин Константинопольский-Первозванский';
const _found = SearchBookItem(
  id: '1',
  name: _long,
  authors: [SearchAuthorItem(id: '1', name: _author)],
);

class _Queue extends Mock implements DownloadQueue {}

class _FoundBooks extends SearchControllerNotifier {
  @override
  SearchState build() => SearchState(
    books: [for (var i = 0; i < 3; i++) _found.toBook()],
    authors: const [SearchAuthorResult(id: '1', name: _author, bookCount: 1234)],
    lastQuery: _long,
    hasMore: true,
  );
}

Future<void> _fill(AppDatabase db) async {
  for (var i = 0; i < 4; i++) {
    await db
        .into(db.savedBooks)
        .insert(
          SavedBooksCompanion.insert(
            id: '$i',
            title: _long,
            authorIds: const Value(['a']),
            genreIds: const Value(['sf_history_avant']),
            description: const Value('$_long. $_long.'),
            fileSize: const Value(123456789),
            readingStatus: const Value('reading'),
          ),
        );
    await db
        .into(db.readingProgress)
        .insert(ReadingProgressCompanion.insert(bookId: '$i', progressPercent: const Value(0.42)));
    await db
        .into(db.downloads)
        .insert(
          DownloadsCompanion.insert(
            id: '$i',
            bookId: 'd$i',
            bookTitle: const Value(_long),
            format: 'fb2',
            sourceUrl: 'https://example.org/$i',
            status: DownloadStatusDb.values[i + 1],
            downloadedBytes: const Value(12345678),
            totalBytes: const Value(123456789),
          ),
        );
  }
  await db.into(db.authors).insert(AuthorsCompanion.insert(id: 'a', name: _author));
  await db
      .into(db.series)
      .insert(SeriesCompanion.insert(id: 's', name: _long, bookIds: const Value(['0', '1'])));
  for (final id in ['0', '1']) {
    await db
        .into(db.bookSeries)
        .insert(
          BookSeriesCompanion.insert(bookId: id, seriesId: 's', sequenceNumber: const Value(12)),
        );
    await db
        .into(db.bookCollections)
        .insert(BookCollectionsCompanion.insert(bookId: id, collectionId: 'c'));
  }
  await db
      .into(db.collections)
      .insert(CollectionsCompanion.insert(id: 'c', name: _long, bookIds: const Value(['0', '1'])));
  await db
      .into(db.bookmarks)
      .insert(
        BookmarksCompanion.insert(
          id: 'b',
          bookId: '0',
          chapterIndex: 12,
          paragraphIndex: 345,
          selectedText: const Value(_long),
          note: const Value(_long),
        ),
      );
  await db
      .into(db.textHighlights)
      .insert(
        TextHighlightsCompanion.insert(
          id: 'h',
          bookId: '0',
          chapterId: 'x',
          chapterIndex: 12,
          blockIndex: 1,
          startOffset: 0,
          endOffset: 5,
          selectedText: _long,
          noteText: const Value(_long),
        ),
      );
}

/// Words on the screen that go on in the next line.
Set<String> _brokenWords(WidgetTester tester) => {
  for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>())
    if (paragraph.text.toPlainText() case final text)
      for (final word in RegExp(r'\p{L}+', unicode: true).allMatches(text))
        if (paragraph
                .getBoxesForSelection(
                  TextSelection(baseOffset: word.start, extentOffset: word.end),
                )
                .map((box) => box.top.round())
                .toSet()
                .length >
            1)
          word[0]!,
};

/// Every screen on the narrowest phone with the largest print, and lying on its side.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.loadFromString(envString: 'BASE_URL=https://example.org');
    // The font of the tests is twice as wide as the real one.
    await (FontLoader('Inter')..addFont(rootBundle.load('assets/fonts/InterVariable.ttf'))).load();
    await (FontLoader(
      'Literata',
    )..addFont(rootBundle.load('assets/fonts/Literata-Bold.ttf'))).load();
  });
  final screens = <String, Widget Function()>{
    'library': LibraryScreen.new,
    'text search': TextSearchScreen.new,
    'search': SearchScreen.new,
    'catalogue': CatalogScreen.new,
    'genres': GenreListScreen.new,
    'genre': () => const GenreBooksScreen(genreId: 'g'),
    'recent': RecentBooksScreen.new,
    'author': () => const AuthorDetailScreen(authorId: '1'),
    'series list': SeriesScreen.new,
    'series': () => const SeriesDetailScreen(seriesId: 's'),
    'collections': CollectionsScreen.new,
    'collection': () => const CollectionDetailScreen(collectionId: 'c'),
    'downloads': DownloadsScreen.new,
    'book': () => const BookDetailsScreen(bookId: '0'),
    'book of a site': () => const BookDetailsScreen(bookId: 'site'),
    'annotations': AnnotationsScreen.new,
    'notes of a book': () => const HighlightsNotesScreen(bookId: '0'),
    'more': MoreScreen.new,
    'settings': SettingsScreen.new,
    'storage': StorageManagementScreen.new,
    'fonts': FontDownloadScreen.new,
    'tags': TagManagementScreen.new,
    'diagnostics': DiagnosticsScreen.new,
    'reading info': ReadingInfoSettingsScreen.new,
    'login': LoginScreen.new,
  };

  for (final MapEntry(key: name, value: build) in screens.entries) {
    for (final (size, print, isEmpty) in [
      (const Size(320, 640), 2.0, false),
      // A book that is not in the database is looked for on the net.
      if (name != 'book') (const Size(320, 640), 2.0, true),
      (const Size(640, 320), 1.3, false),
    ]) {
      testWidgets('$name${isEmpty ? ' without books' : ''} fits '
          '${size.width.round()}x${size.height.round()}, print x$print', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = print;
        // The buttons of the system lie over the bottom of the screen, in the library over its tabs.
        final bar = name == 'library' ? 0.0 : 48.0;
        tester.view.padding = FakeViewPadding(bottom: bar);
        tester.view.viewPadding = FakeViewPadding(bottom: bar);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        if (!isEmpty) await _fill(db);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              searchControllerProvider.overrideWith(_FoundBooks.new),
              downloadQueueProvider.overrideWithValue(_Queue()),
              bookDetailsProvider('site').overrideWithValue(
                AsyncData(
                  BookDetails(
                    book: const SearchBookItem(
                      id: 'site',
                      name: _long,
                      authors: [SearchAuthorItem(id: '1', name: _author)],
                    ).toBook(),
                    description: _long,
                    availableFormats: const [BookFormat.fb2, BookFormat.epub],
                    downloadUrls: const [],
                  ),
                ),
              ),
              commentsForBookProvider('site').overrideWithValue(
                const AsyncData([BookComment(id: '1', author: _author, text: _long)]),
              ),
              activeDownloadsProvider.overrideWith(
                (ref) => ref.watch(downloadRepositoryProvider).watchAllDownloads(),
              ),
              storageInfoProvider.overrideWithValue(
                const AsyncData(
                  StorageInfoModel(
                    categories: [
                      StorageCategory(name: 'База данных', icon: 'database', sizeBytes: 123456789),
                      StorageCategory(name: 'Временные', icon: 'cache', sizeBytes: 123456789),
                    ],
                  ),
                ),
              ),
              networkStateProvider.overrideWith((ref) => const Stream.empty()),
              categoriesProvider.overrideWithValue(
                const AsyncData([SearchGenreItem(id: 'g', name: _long)]),
              ),
              popularBooksProvider.overrideWithValue(
                AsyncData((books: [for (var i = 0; i < 3; i++) _found.toBook()], areNew: false)),
              ),
              recentBooksProvider.overrideWithValue(
                const AsyncData(RecentBooksResponse(books: [_found, _found])),
              ),
              genreListProvider.overrideWithValue(
                const AsyncData(
                  GenreListResponse(
                    genres: [SearchGenreItem(id: 'g', name: _long)],
                  ),
                ),
              ),
              genreBooksProvider('g').overrideWithBuild(
                (_, _) => const GenreBooksResponse(
                  id: 'g',
                  name: _long,
                  books: [_found],
                  hasMore: true,
                ),
              ),
              authorDetailProvider('1').overrideWithValue(
                AsyncData(
                  AuthorDetailResponse(
                    id: '1',
                    name: _author,
                    biography: '$_long. ' * 9,
                    seriesGroups: [
                      AuthorSeriesGroup(
                        id: 's',
                        name: _long,
                        genres: const [AuthorGenreItem(id: 'g', name: _long)],
                        books: const [
                          AuthorBookItem(
                            id: '1',
                            name: _long,
                            index: 12,
                            size: '1234 Кб',
                            pages: 1234,
                            rating: 4.5,
                            formats: ['fb2', 'epub', 'mobi', 'pdf', 'djvu'],
                          ),
                        ],
                      ),
                    ],
                    books: const [_found],
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.buildLightTheme(),
              locale: const Locale('ru'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: build(),
            ),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(tester.takeException(), isNull);
        final broken = _brokenWords(tester);

        for (var i = 0; i < 12; i++) {
          await tester.dragFrom(size.center(Offset.zero), const Offset(0, -140));
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);
          broken.addAll(_brokenWords(tester));
        }
        expect(broken, <String>{});

        for (final list in tester.stateList<ScrollableState>(find.byType(Scrollable)).toList()) {
          if (!list.mounted || list.position.axis != Axis.vertical) continue;
          // The length of a lazy list is exact only at its end.
          for (var i = 0; i < 5; i++) {
            list.position.jumpTo(list.position.maxScrollExtent);
            await tester.pump(const Duration(milliseconds: 300));
          }
        }
        expect(tester.takeException(), isNull);
        expect([
          for (final text in find.byType(Text).hitTestable().evaluate())
            if (tester.getRect(find.byWidget(text.widget).first).bottom > size.height - bar)
              (text.widget as Text).data,
        ], <String>[]);

        await tester.pumpWidget(const SizedBox());
        // Lets drift close its streams; the database lives in the zone of the test.
        await tester.pump(const Duration(seconds: 1));
        unawaited(db.close());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
