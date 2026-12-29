import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import '../auth/auth_repository.dart';

final _log = Logger('AppInterceptors');

/// Whether the request goes to the site the user signs in to, that is the base one.
/// Other catalogues and the hosts of fonts must not get its session.
bool isAccountSite(RequestOptions options) => _isSameSite(options.uri, options.baseUrl);

bool _isSameSite(Uri uri, String baseUrl) {
  final site = Uri.parse(baseUrl);
  return uri.host == site.host && uri.scheme == site.scheme && uri.port == site.port;
}

/// The Cookie header with the [session] for [uri], null when it must not get one.
String? sessionCookie(UserSession? session, Uri uri, String baseUrl) {
  if (session == null || session.cookies.isEmpty || !_isSameSite(uri, baseUrl)) return null;
  return session.cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
}

class AuthInterceptor extends Interceptor {
  final Ref _ref;

  AuthInterceptor(this._ref);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final session = _ref.read(authStateProvider).value?.session;
    final cookie = sessionCookie(session, options.uri, options.baseUrl);
    if (cookie != null) options.headers['Cookie'] = cookie;
    handler.next(options);
  }
}

class LoggingInterceptor extends Interceptor {
  static Uri _redactedUri(Uri uri) {
    if (uri.query.isEmpty) return uri;
    return uri.replace(query: '');
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _log.info('→ ${options.method} ${_redactedUri(options.uri)}');
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _log.info('← ${response.statusCode} ${_redactedUri(response.requestOptions.uri)}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final status = err.response?.statusCode;
    final message = err.message ?? err.type.name;
    _log.severe(
      '✗ ${err.requestOptions.method} ${_redactedUri(err.requestOptions.uri)} '
      '${status ?? '-'} $message',
    );
    handler.next(err);
  }
}

class ErrorMappingInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final mappedError = _mapError(err);
    handler.next(mappedError);
  }

  DioException _mapError(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return DioException(
          requestOptions: err.requestOptions,
          error: 'Network timeout. Check your connection.',
          type: err.type,
        );
      case DioExceptionType.connectionError:
        return DioException(
          requestOptions: err.requestOptions,
          error: 'No internet connection.',
          type: err.type,
        );
      case DioExceptionType.badResponse:
        return _mapStatusCode(err);
      default:
        return err;
    }
  }

  DioException _mapStatusCode(DioException err) {
    final statusCode = err.response?.statusCode;
    switch (statusCode) {
      case 401:
        return DioException(
          requestOptions: err.requestOptions,
          error: 'Unauthorized. Please log in again.',
          type: err.type,
          response: err.response,
        );
      case 403:
        return DioException(
          requestOptions: err.requestOptions,
          error: 'Access denied.',
          type: err.type,
          response: err.response,
        );
      case 404:
        return DioException(
          requestOptions: err.requestOptions,
          error: 'Resource not found.',
          type: err.type,
          response: err.response,
        );
      case 500:
        return DioException(
          requestOptions: err.requestOptions,
          error: 'Server error. Please try again later.',
          type: err.type,
          response: err.response,
        );
      default:
        return err;
    }
  }
}
