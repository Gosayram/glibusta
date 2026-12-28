// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'search_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CatalogResults {

 LibraryLink get catalog; List<OpdsEntry> get entries; String? get nextUrl; bool get isLoading; bool get failed; bool get hasSearch;
/// Create a copy of CatalogResults
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CatalogResultsCopyWith<CatalogResults> get copyWith => _$CatalogResultsCopyWithImpl<CatalogResults>(this as CatalogResults, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as CatalogResults;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CatalogResults&&(identical(other.catalog, _this.catalog) || other.catalog == _this.catalog)&&const DeepCollectionEquality().equals(other.entries, _this.entries)&&(identical(other.nextUrl, _this.nextUrl) || other.nextUrl == _this.nextUrl)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.failed, _this.failed) || other.failed == _this.failed)&&(identical(other.hasSearch, _this.hasSearch) || other.hasSearch == _this.hasSearch));
}


@override
int get hashCode {
  final _this = this as CatalogResults;
  return Object.hash(runtimeType,_this.catalog,const DeepCollectionEquality().hash(_this.entries),_this.nextUrl,_this.isLoading,_this.failed,_this.hasSearch);
}

@override
String toString() {
  final _this = this as CatalogResults;
  return 'CatalogResults(catalog: ${_this.catalog}, entries: ${_this.entries}, nextUrl: ${_this.nextUrl}, isLoading: ${_this.isLoading}, failed: ${_this.failed}, hasSearch: ${_this.hasSearch})';
}


}

/// @nodoc
abstract mixin class $CatalogResultsCopyWith<$Res>  {
  factory $CatalogResultsCopyWith(CatalogResults value, $Res Function(CatalogResults) _then) = _$CatalogResultsCopyWithImpl;
@useResult
$Res call({
 LibraryLink catalog, List<OpdsEntry> entries, String? nextUrl, bool isLoading, bool failed, bool hasSearch
});




}
/// @nodoc
class _$CatalogResultsCopyWithImpl<$Res>
    implements $CatalogResultsCopyWith<$Res> {
  _$CatalogResultsCopyWithImpl(this._self, this._then);

  final CatalogResults _self;
  final $Res Function(CatalogResults) _then;

/// Create a copy of CatalogResults
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? catalog = null,Object? entries = null,Object? nextUrl = freezed,Object? isLoading = null,Object? failed = null,Object? hasSearch = null,}) {
  return _then(CatalogResults(
null == catalog ? _self.catalog : catalog // ignore: cast_nullable_to_non_nullable
as LibraryLink,entries: null == entries ? _self.entries : entries // ignore: cast_nullable_to_non_nullable
as List<OpdsEntry>,nextUrl: freezed == nextUrl ? _self.nextUrl : nextUrl // ignore: cast_nullable_to_non_nullable
as String?,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,failed: null == failed ? _self.failed : failed // ignore: cast_nullable_to_non_nullable
as bool,hasSearch: null == hasSearch ? _self.hasSearch : hasSearch // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [CatalogResults].
extension CatalogResultsPatterns on CatalogResults {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CatalogResults value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CatalogResults() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CatalogResults value)  $default,){
final _that = this;
switch (_that) {
case _CatalogResults():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CatalogResults value)?  $default,){
final _that = this;
switch (_that) {
case _CatalogResults() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( LibraryLink catalog,  List<OpdsEntry> entries,  String? nextUrl,  bool isLoading,  bool failed,  bool hasSearch)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CatalogResults() when $default != null:
return $default(_that.catalog,_that.entries,_that.nextUrl,_that.isLoading,_that.failed,_that.hasSearch);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( LibraryLink catalog,  List<OpdsEntry> entries,  String? nextUrl,  bool isLoading,  bool failed,  bool hasSearch)  $default,) {final _that = this;
switch (_that) {
case _CatalogResults():
return $default(_that.catalog,_that.entries,_that.nextUrl,_that.isLoading,_that.failed,_that.hasSearch);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( LibraryLink catalog,  List<OpdsEntry> entries,  String? nextUrl,  bool isLoading,  bool failed,  bool hasSearch)?  $default,) {final _that = this;
switch (_that) {
case _CatalogResults() when $default != null:
return $default(_that.catalog,_that.entries,_that.nextUrl,_that.isLoading,_that.failed,_that.hasSearch);case _:
  return null;

}
}

}

/// @nodoc


class _CatalogResults implements CatalogResults {
  const _CatalogResults(this.catalog, { List<OpdsEntry> entries = const [], this.nextUrl, this.isLoading = true, this.failed = false, this.hasSearch = true}): _entries = entries;
  

@override final  LibraryLink catalog;
 final  List<OpdsEntry> _entries;
@override@JsonKey() List<OpdsEntry> get entries {
  if (_entries is EqualUnmodifiableListView) return _entries;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_entries);
}

@override final  String? nextUrl;
@override@JsonKey() final  bool isLoading;
@override@JsonKey() final  bool failed;
@override@JsonKey() final  bool hasSearch;

/// Create a copy of CatalogResults
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CatalogResultsCopyWith<_CatalogResults> get copyWith => __$CatalogResultsCopyWithImpl<_CatalogResults>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CatalogResults&&(identical(other.catalog, catalog) || other.catalog == catalog)&&const DeepCollectionEquality().equals(other.entries, _entries)&&(identical(other.nextUrl, nextUrl) || other.nextUrl == nextUrl)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.failed, failed) || other.failed == failed)&&(identical(other.hasSearch, hasSearch) || other.hasSearch == hasSearch));
}


@override
int get hashCode {
    return Object.hash(runtimeType,catalog,const DeepCollectionEquality().hash(_entries),nextUrl,isLoading,failed,hasSearch);
}

@override
String toString() {
    return 'CatalogResults(catalog: $catalog, entries: $entries, nextUrl: $nextUrl, isLoading: $isLoading, failed: $failed, hasSearch: $hasSearch)';
}


}

/// @nodoc
abstract mixin class _$CatalogResultsCopyWith<$Res> implements $CatalogResultsCopyWith<$Res> {
  factory _$CatalogResultsCopyWith(_CatalogResults value, $Res Function(_CatalogResults) _then) = __$CatalogResultsCopyWithImpl;
@override @useResult
$Res call({
 LibraryLink catalog, List<OpdsEntry> entries, String? nextUrl, bool isLoading, bool failed, bool hasSearch
});




}
/// @nodoc
class __$CatalogResultsCopyWithImpl<$Res>
    implements _$CatalogResultsCopyWith<$Res> {
  __$CatalogResultsCopyWithImpl(this._self, this._then);

  final _CatalogResults _self;
  final $Res Function(_CatalogResults) _then;

/// Create a copy of CatalogResults
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? catalog = null,Object? entries = null,Object? nextUrl = freezed,Object? isLoading = null,Object? failed = null,Object? hasSearch = null,}) {
  return _then(_CatalogResults(
null == catalog ? _self.catalog : catalog // ignore: cast_nullable_to_non_nullable
as LibraryLink,entries: null == entries ? _self._entries : entries // ignore: cast_nullable_to_non_nullable
as List<OpdsEntry>,nextUrl: freezed == nextUrl ? _self.nextUrl : nextUrl // ignore: cast_nullable_to_non_nullable
as String?,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,failed: null == failed ? _self.failed : failed // ignore: cast_nullable_to_non_nullable
as bool,hasSearch: null == hasSearch ? _self.hasSearch : hasSearch // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$SearchState {

 List<Book> get books; List<SearchAuthorResult> get authors; List<CatalogResults> get catalogs;/// The main source is still loading; the catalogues have their own flag.
 bool get isLoading;/// The main source failed.
 String? get error; bool get hasMore; int get currentPage; String get lastQuery; List<String> get history; SearchFilters get filters;
/// Create a copy of SearchState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SearchStateCopyWith<SearchState> get copyWith => _$SearchStateCopyWithImpl<SearchState>(this as SearchState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as SearchState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SearchState&&const DeepCollectionEquality().equals(other.books, _this.books)&&const DeepCollectionEquality().equals(other.authors, _this.authors)&&const DeepCollectionEquality().equals(other.catalogs, _this.catalogs)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.hasMore, _this.hasMore) || other.hasMore == _this.hasMore)&&(identical(other.currentPage, _this.currentPage) || other.currentPage == _this.currentPage)&&(identical(other.lastQuery, _this.lastQuery) || other.lastQuery == _this.lastQuery)&&const DeepCollectionEquality().equals(other.history, _this.history)&&(identical(other.filters, _this.filters) || other.filters == _this.filters));
}


@override
int get hashCode {
  final _this = this as SearchState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.books),const DeepCollectionEquality().hash(_this.authors),const DeepCollectionEquality().hash(_this.catalogs),_this.isLoading,_this.error,_this.hasMore,_this.currentPage,_this.lastQuery,const DeepCollectionEquality().hash(_this.history),_this.filters);
}

@override
String toString() {
  final _this = this as SearchState;
  return 'SearchState(books: ${_this.books}, authors: ${_this.authors}, catalogs: ${_this.catalogs}, isLoading: ${_this.isLoading}, error: ${_this.error}, hasMore: ${_this.hasMore}, currentPage: ${_this.currentPage}, lastQuery: ${_this.lastQuery}, history: ${_this.history}, filters: ${_this.filters})';
}


}

/// @nodoc
abstract mixin class $SearchStateCopyWith<$Res>  {
  factory $SearchStateCopyWith(SearchState value, $Res Function(SearchState) _then) = _$SearchStateCopyWithImpl;
@useResult
$Res call({
 List<Book> books, List<SearchAuthorResult> authors, List<CatalogResults> catalogs, bool isLoading, String? error, bool hasMore, int currentPage, String lastQuery, List<String> history, SearchFilters filters
});


$SearchFiltersCopyWith<$Res> get filters;

}
/// @nodoc
class _$SearchStateCopyWithImpl<$Res>
    implements $SearchStateCopyWith<$Res> {
  _$SearchStateCopyWithImpl(this._self, this._then);

  final SearchState _self;
  final $Res Function(SearchState) _then;

/// Create a copy of SearchState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? books = null,Object? authors = null,Object? catalogs = null,Object? isLoading = null,Object? error = freezed,Object? hasMore = null,Object? currentPage = null,Object? lastQuery = null,Object? history = null,Object? filters = null,}) {
  return _then(SearchState(
books: null == books ? _self.books : books // ignore: cast_nullable_to_non_nullable
as List<Book>,authors: null == authors ? _self.authors : authors // ignore: cast_nullable_to_non_nullable
as List<SearchAuthorResult>,catalogs: null == catalogs ? _self.catalogs : catalogs // ignore: cast_nullable_to_non_nullable
as List<CatalogResults>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,hasMore: null == hasMore ? _self.hasMore : hasMore // ignore: cast_nullable_to_non_nullable
as bool,currentPage: null == currentPage ? _self.currentPage : currentPage // ignore: cast_nullable_to_non_nullable
as int,lastQuery: null == lastQuery ? _self.lastQuery : lastQuery // ignore: cast_nullable_to_non_nullable
as String,history: null == history ? _self.history : history // ignore: cast_nullable_to_non_nullable
as List<String>,filters: null == filters ? _self.filters : filters // ignore: cast_nullable_to_non_nullable
as SearchFilters,
  ));
}
/// Create a copy of SearchState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SearchFiltersCopyWith<$Res> get filters {
  
  return $SearchFiltersCopyWith<$Res>(_self.filters, (value) {
    return _then(_self.copyWith(filters: value));
  });
}
}


/// Adds pattern-matching-related methods to [SearchState].
extension SearchStatePatterns on SearchState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SearchState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SearchState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SearchState value)  $default,){
final _that = this;
switch (_that) {
case _SearchState():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SearchState value)?  $default,){
final _that = this;
switch (_that) {
case _SearchState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<Book> books,  List<SearchAuthorResult> authors,  List<CatalogResults> catalogs,  bool isLoading,  String? error,  bool hasMore,  int currentPage,  String lastQuery,  List<String> history,  SearchFilters filters)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SearchState() when $default != null:
return $default(_that.books,_that.authors,_that.catalogs,_that.isLoading,_that.error,_that.hasMore,_that.currentPage,_that.lastQuery,_that.history,_that.filters);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<Book> books,  List<SearchAuthorResult> authors,  List<CatalogResults> catalogs,  bool isLoading,  String? error,  bool hasMore,  int currentPage,  String lastQuery,  List<String> history,  SearchFilters filters)  $default,) {final _that = this;
switch (_that) {
case _SearchState():
return $default(_that.books,_that.authors,_that.catalogs,_that.isLoading,_that.error,_that.hasMore,_that.currentPage,_that.lastQuery,_that.history,_that.filters);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<Book> books,  List<SearchAuthorResult> authors,  List<CatalogResults> catalogs,  bool isLoading,  String? error,  bool hasMore,  int currentPage,  String lastQuery,  List<String> history,  SearchFilters filters)?  $default,) {final _that = this;
switch (_that) {
case _SearchState() when $default != null:
return $default(_that.books,_that.authors,_that.catalogs,_that.isLoading,_that.error,_that.hasMore,_that.currentPage,_that.lastQuery,_that.history,_that.filters);case _:
  return null;

}
}

}

/// @nodoc


class _SearchState extends SearchState {
  const _SearchState({ List<Book> books = const [],  List<SearchAuthorResult> authors = const [],  List<CatalogResults> catalogs = const [], this.isLoading = false, this.error, this.hasMore = false, this.currentPage = 0, this.lastQuery = '',  List<String> history = const [], this.filters = const SearchFilters()}): _books = books,_authors = authors,_catalogs = catalogs,_history = history,super._();
  

 final  List<Book> _books;
@override@JsonKey() List<Book> get books {
  if (_books is EqualUnmodifiableListView) return _books;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_books);
}

 final  List<SearchAuthorResult> _authors;
@override@JsonKey() List<SearchAuthorResult> get authors {
  if (_authors is EqualUnmodifiableListView) return _authors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_authors);
}

 final  List<CatalogResults> _catalogs;
@override@JsonKey() List<CatalogResults> get catalogs {
  if (_catalogs is EqualUnmodifiableListView) return _catalogs;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_catalogs);
}

/// The main source is still loading; the catalogues have their own flag.
@override@JsonKey() final  bool isLoading;
/// The main source failed.
@override final  String? error;
@override@JsonKey() final  bool hasMore;
@override@JsonKey() final  int currentPage;
@override@JsonKey() final  String lastQuery;
 final  List<String> _history;
@override@JsonKey() List<String> get history {
  if (_history is EqualUnmodifiableListView) return _history;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_history);
}

@override@JsonKey() final  SearchFilters filters;

/// Create a copy of SearchState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SearchStateCopyWith<_SearchState> get copyWith => __$SearchStateCopyWithImpl<_SearchState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SearchState&&const DeepCollectionEquality().equals(other.books, _books)&&const DeepCollectionEquality().equals(other.authors, _authors)&&const DeepCollectionEquality().equals(other.catalogs, _catalogs)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.error, error) || other.error == error)&&(identical(other.hasMore, hasMore) || other.hasMore == hasMore)&&(identical(other.currentPage, currentPage) || other.currentPage == currentPage)&&(identical(other.lastQuery, lastQuery) || other.lastQuery == lastQuery)&&const DeepCollectionEquality().equals(other.history, _history)&&(identical(other.filters, filters) || other.filters == filters));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_books),const DeepCollectionEquality().hash(_authors),const DeepCollectionEquality().hash(_catalogs),isLoading,error,hasMore,currentPage,lastQuery,const DeepCollectionEquality().hash(_history),filters);
}

@override
String toString() {
    return 'SearchState(books: $books, authors: $authors, catalogs: $catalogs, isLoading: $isLoading, error: $error, hasMore: $hasMore, currentPage: $currentPage, lastQuery: $lastQuery, history: $history, filters: $filters)';
}


}

/// @nodoc
abstract mixin class _$SearchStateCopyWith<$Res> implements $SearchStateCopyWith<$Res> {
  factory _$SearchStateCopyWith(_SearchState value, $Res Function(_SearchState) _then) = __$SearchStateCopyWithImpl;
@override @useResult
$Res call({
 List<Book> books, List<SearchAuthorResult> authors, List<CatalogResults> catalogs, bool isLoading, String? error, bool hasMore, int currentPage, String lastQuery, List<String> history, SearchFilters filters
});


@override $SearchFiltersCopyWith<$Res> get filters;

}
/// @nodoc
class __$SearchStateCopyWithImpl<$Res>
    implements _$SearchStateCopyWith<$Res> {
  __$SearchStateCopyWithImpl(this._self, this._then);

  final _SearchState _self;
  final $Res Function(_SearchState) _then;

/// Create a copy of SearchState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? books = null,Object? authors = null,Object? catalogs = null,Object? isLoading = null,Object? error = freezed,Object? hasMore = null,Object? currentPage = null,Object? lastQuery = null,Object? history = null,Object? filters = null,}) {
  return _then(_SearchState(
books: null == books ? _self._books : books // ignore: cast_nullable_to_non_nullable
as List<Book>,authors: null == authors ? _self._authors : authors // ignore: cast_nullable_to_non_nullable
as List<SearchAuthorResult>,catalogs: null == catalogs ? _self._catalogs : catalogs // ignore: cast_nullable_to_non_nullable
as List<CatalogResults>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,hasMore: null == hasMore ? _self.hasMore : hasMore // ignore: cast_nullable_to_non_nullable
as bool,currentPage: null == currentPage ? _self.currentPage : currentPage // ignore: cast_nullable_to_non_nullable
as int,lastQuery: null == lastQuery ? _self.lastQuery : lastQuery // ignore: cast_nullable_to_non_nullable
as String,history: null == history ? _self._history : history // ignore: cast_nullable_to_non_nullable
as List<String>,filters: null == filters ? _self.filters : filters // ignore: cast_nullable_to_non_nullable
as SearchFilters,
  ));
}

/// Create a copy of SearchState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SearchFiltersCopyWith<$Res> get filters {
  
  return $SearchFiltersCopyWith<$Res>(_self.filters, (value) {
    return _then(_self.copyWith(filters: value));
  });
}
}

// dart format on
