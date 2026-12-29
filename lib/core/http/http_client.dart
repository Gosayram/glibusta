import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/utils/cache_entry.dart';
import '../config/app_settings.dart';
import '../encoding/encoding_detection.dart';
import '../logging/app_logger.dart';
import '../theme/app_duration.dart';
import 'dio_provider.dart';

part 'http_client.g.dart';

@riverpod
HttpClient httpClient(Ref ref) {
  final dio = ref.watch(dioProvider);
  final settings = ref.watch(appSettingsControllerProvider);
  return HttpClient(dio, mirrors: [settings.baseUrl, ...settings.mirrors]);
}

class HttpClient {
  final Dio _dio;
  final List<String> _mirrors;
  final _encodingDetector = BookEncodingDetector();
  final _logger = AppLogger();
  Map<String, String> _sessionCookies = {};

  /// How long a silent site may keep the next mirror waiting.
  static const _mirrorHeadStart = Duration(seconds: 3);
  static const _pageLifetime = Duration(minutes: 10);
  static const _maxPages = 50;

  // Static: the provider makes a new client for almost every request.
  static final _pages = <String, CacheEntry<String>>{};
  static String? _lastGoodBase;

  HttpClient(this._dio, {List<String> mirrors = const []})
    : _mirrors = mirrors.isEmpty ? [_dio.options.baseUrl] : mirrors;

  void setSessionCookies(Map<String, String> cookies) {
    _sessionCookies = Map.from(cookies);
  }

  Map<String, String> get sessionCookies => Map.from(_sessionCookies);

  Dio get dio => _dio;

  Future<String> getUri(Uri uri, {CancelToken? cancelToken}) async {
    final url = uri.toString();
    try {
      final response = await _dio.getUri<Uint8List>(
        uri,
        cancelToken: cancelToken,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) return '';
      final result = await _encodingDetector.detect(bytes);
      return result.text;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw HttpException(message: 'Cancelled', url: url);
      }
      _logger.warning('Dio failed for $url: ${e.type}', name: 'Http');
      throw _dioExceptionToHttpException(e, url);
    }
  }

  Future<String> getUriWithFallback(Uri uri, {CancelToken? cancelToken}) async {
    try {
      return await getUri(uri, cancelToken: cancelToken);
    } on HttpException catch (e) {
      // The site has answered: the same request again only loads it more.
      if (e.message == 'Cancelled' || e.statusCode != null) rethrow;
      // Dio works through dart:io here too: the same request would fail again.
      if (io.Platform.isAndroid) rethrow;
      return _rawGet(uri, cancelToken: cancelToken);
    }
  }

  /// Awaits an I/O operation while allowing Dio callers to cancel its fallback.
  ///
  /// Closing the native client in the caller's `finally` aborts the underlying
  /// socket after the cancellation future wins the race.
  Future<T> _awaitWithCancellation<T>(Future<T> operation, CancelToken? cancelToken) {
    if (cancelToken == null) return operation;
    return Future.any<T>([
      operation,
      cancelToken.whenCancel.then<T>(
        (_) => throw const HttpException(message: 'Cancelled'),
      ),
    ]);
  }

  /// Stops waiting for the next download chunk as soon as cancellation completes.
  ///
  /// `HttpClientResponse` is a stream, so checking cancellation only inside an
  /// `await for` body leaves a download blocked until the server sends another
  /// chunk. Racing each `moveNext` call makes cancellation prompt even for a
  /// stalled response. Errors from the cancellation notifier are intentionally
  /// ignored to preserve the previous best-effort cancellation contract.
  Future<T> _awaitDownloadOperation<T>(Future<T> operation, Future<void>? cancellation) {
    if (cancellation == null) return operation;
    return Future.any<T>([
      operation,
      cancellation.then<T>((_) => throw const HttpException(message: 'Cancelled')),
    ]);
  }

  Future<String> _rawGet(Uri uri, {CancelToken? cancelToken}) async {
    final client = io.HttpClient()
      ..connectionTimeout = AppDuration.httpConnect
      ..idleTimeout = AppDuration.httpIdle
      ..maxConnectionsPerHost = 4;

    try {
      final request = await _awaitWithCancellation(client.getUrl(uri), cancelToken);
      request.headers
        ..set(
          io.HttpHeaders.acceptHeader,
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        )
        ..set(io.HttpHeaders.acceptLanguageHeader, 'ru-RU,ru;q=0.9,en-US;q=0.8,en;q=0.7')
        ..set(io.HttpHeaders.acceptEncodingHeader, 'gzip, deflate')
        ..set(io.HttpHeaders.connectionHeader, 'keep-alive');

      if (_sessionCookies.isNotEmpty) {
        final cookieHeader = _sessionCookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
        request.headers.set(io.HttpHeaders.cookieHeader, cookieHeader);
      }

      final ua = await _getOrCreateUserAgent();
      if (ua != null) {
        request.headers.set(io.HttpHeaders.userAgentHeader, ua);
      }

      final response = await _awaitWithCancellation(
        request.close().timeout(AppDuration.httpReceive),
        cancelToken,
      );

      final completer = Completer<Uint8List>();
      final bytes = <int>[];
      response.listen(
        bytes.addAll,
        onDone: () {
          if (!completer.isCompleted) completer.complete(Uint8List.fromList(bytes));
        },
        onError: (Object e) {
          if (!completer.isCompleted) completer.completeError(e);
        },
      );
      final rawBytes = await _awaitWithCancellation(
        completer.future.timeout(AppDuration.httpReceive),
        cancelToken,
      );

      // Otherwise the page of the error is read as a book or a list of books.
      if (response.statusCode >= 400) {
        throw HttpException(
          message: 'Request failed',
          statusCode: response.statusCode,
          url: uri.toString(),
        );
      }
      if (rawBytes.isEmpty) return '';
      final detected = await _encodingDetector.detect(rawBytes);
      return detected.text;
    } on io.SocketException catch (e) {
      throw HttpException(message: 'Network error: ${e.message}', url: uri.toString());
    } on TimeoutException catch (e) {
      throw HttpException(message: 'Connection timed out: ${e.message}', url: uri.toString());
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _getOrCreateUserAgent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('device_user_agent');
    } on Object {
      return null;
    }
  }

  Future<String> get(String url, {CancelToken? cancelToken}) async {
    final uri = Uri.parse(url);
    return getUri(uri, cancelToken: cancelToken);
  }

  HttpException _dioExceptionToHttpException(DioException e, String url) {
    return HttpException(
      message: e.message ?? 'Request failed',
      statusCode: e.response?.statusCode,
      url: url,
    );
  }

  List<String> get _bases =>
      _mirrors.map((url) => url.replaceFirst(RegExp(r'/$'), '')).toSet().toList();

  /// Addresses of the main source and its mirrors, the one that answered last first.
  List<String> get sites {
    final bases = _bases;
    return bases.remove(_lastGoodBase) ? [_lastGoodBase!, ...bases] : bases;
  }

  /// Loads [path] from the first site that answers. With [cached] a page loaded
  /// a few minutes ago is given at once.
  Future<String> getWithMirror(
    String path, {
    CancelToken? cancelToken,
    bool cached = false,
  }) async {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    // Another site has other books under the same path.
    final key = '${_bases.first}$normalizedPath';
    final page = cached ? _pages[key] : null;
    if (page != null && !page.isExpired(_pageLifetime)) return page.value;

    final (base, text) = await _firstAnswer(sites, normalizedPath, cancelToken);
    _lastGoodBase = base;
    if (cached && text.isNotEmpty) {
      _pages.remove(key);
      if (_pages.length >= _maxPages) _pages.remove(_pages.keys.first);
      _pages[key] = CacheEntry(text);
    }
    return text;
  }

  /// A provider or a Wi-Fi portal answers 200 with a page of its own, which must
  /// not win over a working mirror. The parsers read `#main` or a feed.
  static bool _isSourcePage(String text) =>
      text.contains(RegExp('id=["\']?main\\b')) ||
      text.contains(RegExp(r'<(\w+:)?(feed|OpenSearchDescription)\b'));

  Future<String> _sourcePage(Uri uri, CancelToken token) async {
    final text = await getUriWithFallback(uri, cancelToken: token);
    if (_isSourcePage(text)) return text;
    throw HttpException(message: 'Not a page of the source', url: '$uri');
  }

  /// Asks the next site when the previous one failed or stays silent for
  /// [_mirrorHeadStart]; the first answer wins and the other requests stop.
  Future<(String, String)> _firstAnswer(
    List<String> bases,
    String path,
    CancelToken? cancelToken,
  ) async {
    final answer = Completer<(String, String)>();
    final tokens = <CancelToken>[];
    Timer? timer;
    var failed = 0;

    void askNext() {
      timer?.cancel();
      if (answer.isCompleted || tokens.length == bases.length) return;
      final base = bases[tokens.length];
      final token = CancelToken();
      tokens.add(token);
      timer = Timer(_mirrorHeadStart, askNext);
      unawaited(
        _sourcePage(Uri.parse('$base$path'), token).then(
          (text) {
            if (!answer.isCompleted) answer.complete((base, text));
          },
          onError: (Object e, StackTrace st) {
            if (answer.isCompleted) return;
            if (++failed == bases.length) {
              answer.completeError(e, st);
            } else {
              askNext();
            }
          },
        ),
      );
    }

    unawaited(
      cancelToken?.whenCancel.then((_) {
        if (!answer.isCompleted) {
          answer.completeError(const HttpException(message: 'Cancelled'));
        }
      }),
    );
    askNext();
    try {
      return await answer.future;
    } finally {
      timer?.cancel();
      for (final token in tokens) {
        token.cancel();
      }
    }
  }

  Future<void> download(
    String url,
    String savePath, {
    void Function(int received, int total)? onProgress,
    Future<void>? onCancel,
    int startBytes = 0,
  }) async {
    final uri = Uri.parse(url);
    final client = io.HttpClient()
      ..connectionTimeout = AppDuration.httpConnect
      ..idleTimeout = AppDuration.httpDownloadIdle
      ..maxConnectionsPerHost = 4;
    try {
      final cancellation = onCancel?.catchError((Object _) {});
      final request = await _awaitDownloadOperation(client.getUrl(uri), cancellation);
      request.headers
        ..set(io.HttpHeaders.acceptHeader, '*/*')
        ..set(io.HttpHeaders.connectionHeader, 'keep-alive');

      if (startBytes > 0) {
        request.headers.set(io.HttpHeaders.rangeHeader, 'bytes=$startBytes-');
      }

      if (_sessionCookies.isNotEmpty) {
        final cookieHeader = _sessionCookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
        request.headers.set(io.HttpHeaders.cookieHeader, cookieHeader);
      }

      final ua = await _getOrCreateUserAgent();
      if (ua != null) {
        request.headers.set(io.HttpHeaders.userAgentHeader, ua);
      }

      final response = await _awaitDownloadOperation(
        request.close().timeout(AppDuration.httpDownloadResponse),
        cancellation,
      );

      if (response.statusCode < 200 || response.statusCode >= 400) {
        throw HttpException(
          message: 'HTTP ${response.statusCode}',
          statusCode: response.statusCode,
          url: url,
        );
      }

      // ponytail: server may ignore Range and return 200 with the full body —
      // appending would corrupt the file, so truncate and recount from 0.
      final serverHonoredRange = startBytes > 0 && response.statusCode == 206;
      final effectiveMode = serverHonoredRange ? io.FileMode.append : io.FileMode.write;
      final file = io.File(savePath);
      final sink = file.openWrite(mode: effectiveMode);
      try {
        int received = serverHonoredRange ? startBytes : 0;
        final total = serverHonoredRange
            ? response.contentLength + startBytes
            : response.contentLength;

        final iterator = StreamIterator<List<int>>(response);
        try {
          while (await _awaitDownloadOperation(
            iterator.moveNext().timeout(const Duration(minutes: 2)),
            cancellation,
          )) {
            final chunk = iterator.current;
            sink.add(chunk);
            received += chunk.length;
            if (onProgress != null) {
              onProgress(received, total);
            }
          }
        } finally {
          await iterator.cancel();
        }
        await sink.close();

        if (received == 0) {
          throw HttpException(message: 'Empty download', url: url);
        }

        final contentType = response.headers.value(io.HttpHeaders.contentTypeHeader) ?? '';
        if (contentType.contains('text/html') || contentType.contains('text/plain')) {
          if (await isWebPage(file)) {
            await file.delete();
            throw HttpException(message: 'Server returned HTML instead of book file', url: url);
          }
        }
      } on Object catch (_) {
        await sink.close().catchError((_) {});
        try {
          if (await file.exists()) await file.delete();
        } on Object {
          // Best-effort: ignore file deletion errors
        }
        rethrow;
      }
    } finally {
      client.close(force: true);
    }
  }
}

/// Whether a site has sent its page (an error, a sign-in form) instead of a book.
Future<bool> isWebPage(io.File file) async {
  if (!await file.exists()) return false;
  final head = latin1.decode(
    await file.openRead(0, 1024).expand((chunk) => chunk).toList(),
  );
  return _webPage.hasMatch(head);
}

final _webPage = RegExp(
  r'^[^<\w]*(<\?xml[^>]*>\s*)?(<!--.*?-->\s*)*<(!doctype\s+html|html|head|body)\b',
  caseSensitive: false,
  dotAll: true,
);

class HttpException implements Exception {
  final String message;
  final int? statusCode;
  final String? url;

  const HttpException({
    required this.message,
    this.statusCode,
    this.url,
  });

  @override
  String toString() => 'HttpException($statusCode): $message [$url]';
}

/// Whether [error] is a cancelled-request [HttpException] (debounce/dispose),
/// not a real failure — should be silenced, not logged as an error.
bool isCancellation(Object error) => error is HttpException && error.message == 'Cancelled';
