// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'catalog_screen.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(categories)
final categoriesProvider = CategoriesProvider._();

final class CategoriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SearchGenreItem>>,
          List<SearchGenreItem>,
          FutureOr<List<SearchGenreItem>>
        >
    with $FutureModifier<List<SearchGenreItem>>, $FutureProvider<List<SearchGenreItem>> {
  CategoriesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'categoriesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$categoriesHash();

  @$internal
  @override
  $FutureProviderElement<List<SearchGenreItem>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<SearchGenreItem>> create(Ref ref) {
    return categories(ref);
  }
}

String _$categoriesHash() => r'c26a0839e1b4759b6097b1d676bc110da2e00432';

@ProviderFor(popularBooks)
final popularBooksProvider = PopularBooksProvider._();

final class PopularBooksProvider
    extends $FunctionalProvider<AsyncValue<PopularBooks>, PopularBooks, FutureOr<PopularBooks>>
    with $FutureModifier<PopularBooks>, $FutureProvider<PopularBooks> {
  PopularBooksProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'popularBooksProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$popularBooksHash();

  @$internal
  @override
  $FutureProviderElement<PopularBooks> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PopularBooks> create(Ref ref) {
    return popularBooks(ref);
  }
}

String _$popularBooksHash() => r'45ca7699bcfff9e2fad4cd62421b2765f578e30e';
