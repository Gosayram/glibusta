import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/config/app_settings.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/features/catalog/presentation/catalog_screen.dart';
import 'package:glibusta/features/search/data/flibusta_models.dart';
import 'package:glibusta/features/search/data/flibusta_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source extends FlibustaHtmlSource {
  _Source() : super(HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))));

  List<SearchBookItem> books = const [];
  List<SearchBookItem> recent = const [];

  @override
  Future<OpdsBooksResponse> getPopularBooks({CancelToken? cancelToken}) async =>
      OpdsBooksResponse(books: books);

  @override
  Future<RecentBooksResponse> getRecentBooks({
    String? lang,
    String? type,
    CancelToken? cancelToken,
  }) async => RecentBooksResponse(books: recent);
}

void main() {
  test('a page without popular books is not kept for the next attempt', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'BASE_URL=https://lib.example');
    final source = _Source();
    final container = ProviderContainer(
      overrides: [flibustaSourceProvider.overrideWithValue(source)],
    );
    addTearDown(container.dispose);
    container.listen(popularBooksProvider, (_, _) {});

    expect((await container.read(popularBooksProvider.future)).books, isEmpty);

    source.books = const [SearchBookItem(id: '1', name: 'Книга')];
    container.invalidate(popularBooksProvider);

    var result = await container.read(popularBooksProvider.future);
    expect((result.books.single.title, result.areNew), ('Книга', false));

    // The site shows its popular books to the administrators only.
    dotenv.loadFromString(envString: 'BASE_URL=https://other.example');
    container.invalidate(appSettingsControllerProvider);
    source
      ..books = const []
      ..recent = const [SearchBookItem(id: '2', name: 'Новая')];
    container.invalidate(popularBooksProvider);
    result = await container.read(popularBooksProvider.future);
    expect((result.books.single.title, result.areNew), ('Новая', true));
  });
}
