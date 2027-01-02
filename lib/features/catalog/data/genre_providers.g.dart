// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'genre_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(genreList)
final genreListProvider = GenreListProvider._();

final class GenreListProvider
    extends
        $FunctionalProvider<
          AsyncValue<GenreListResponse>,
          GenreListResponse,
          FutureOr<GenreListResponse>
        >
    with $FutureModifier<GenreListResponse>, $FutureProvider<GenreListResponse> {
  GenreListProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'genreListProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$genreListHash();

  @$internal
  @override
  $FutureProviderElement<GenreListResponse> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<GenreListResponse> create(Ref ref) {
    return genreList(ref);
  }
}

String _$genreListHash() => r'9366ff4ab62fdb467903746bffa9e124abccbc1a';

@ProviderFor(GenreBooks)
final genreBooksProvider = GenreBooksFamily._();

final class GenreBooksProvider extends $AsyncNotifierProvider<GenreBooks, GenreBooksResponse> {
  GenreBooksProvider._({
    required GenreBooksFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'genreBooksProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$genreBooksHash();

  @override
  String toString() {
    return r'genreBooksProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  GenreBooks create() => GenreBooks();

  @override
  bool operator ==(Object other) {
    return other is GenreBooksProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$genreBooksHash() => r'32f04dd10d2ba683a9e57ec39fab9d2b28b0b08e';

final class GenreBooksFamily extends $Family
    with
        $ClassFamilyOverride<
          GenreBooks,
          AsyncValue<GenreBooksResponse>,
          GenreBooksResponse,
          FutureOr<GenreBooksResponse>,
          String
        > {
  GenreBooksFamily._()
    : super(
        retry: null,
        name: r'genreBooksProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  GenreBooksProvider call(String genreId) => GenreBooksProvider._(argument: genreId, from: this);

  @override
  String toString() => r'genreBooksProvider';
}

abstract class _$GenreBooks extends $AsyncNotifier<GenreBooksResponse> {
  late final _$args = ref.$arg as String;
  String get genreId => _$args;

  FutureOr<GenreBooksResponse> build(String genreId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<GenreBooksResponse>, GenreBooksResponse>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<GenreBooksResponse>, GenreBooksResponse>,
              AsyncValue<GenreBooksResponse>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
