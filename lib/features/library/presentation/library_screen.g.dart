// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'library_screen.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Tells the library screen that books have changed: invalidate it after a change.
/// It carries no books, reading all of them only for the news would be slow.

@ProviderFor(libraryBooks)
final libraryBooksProvider = LibraryBooksProvider._();

/// Tells the library screen that books have changed: invalidate it after a change.
/// It carries no books, reading all of them only for the news would be slow.

final class LibraryBooksProvider
    extends $FunctionalProvider<Object, Object, Object>
    with $Provider<Object> {
  /// Tells the library screen that books have changed: invalidate it after a change.
  /// It carries no books, reading all of them only for the news would be slow.
  LibraryBooksProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'libraryBooksProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$libraryBooksHash();

  @$internal
  @override
  $ProviderElement<Object> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Object create(Ref ref) {
    return libraryBooks(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Object value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Object>(value),
    );
  }
}

String _$libraryBooksHash() => r'b9320a05c99cfe053cfa9fb19acccccc2aa9e2ec';
