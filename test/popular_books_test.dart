import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/http/http_client.dart';
import 'package:glibusta/features/catalog/presentation/catalog_screen.dart';
import 'package:glibusta/features/search/data/flibusta_models.dart';
import 'package:glibusta/features/search/data/flibusta_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source extends FlibustaHtmlSource {
  _Source() : super(HttpClient(Dio(BaseOptions(baseUrl: 'https://lib.example'))));

  List<SearchBookItem> books = const [];

  @override
  Future<OpdsBooksResponse> getPopularBooks({CancelToken? cancelToken}) async =>
      OpdsBooksResponse(books: books);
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

    expect(await container.read(popularBooksProvider.future), isEmpty);

    source.books = const [SearchBookItem(id: '1', name: 'Книга')];
    container.invalidate(popularBooksProvider);

    expect((await container.read(popularBooksProvider.future)).single.title, 'Книга');
  });
}
