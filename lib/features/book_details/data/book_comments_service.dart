import 'package:dio/dio.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart' as html_parser;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/http/http_client.dart';
import '../../../core/logging/app_logger.dart';

part 'book_comments_service.g.dart';

@riverpod
BookCommentsService bookCommentsService(Ref ref) {
  final client = ref.watch(httpClientProvider);
  return BookCommentsService(client);
}

class BookComment {
  /// The id of an own review that the site shows to nobody else.
  static const hiddenId = 'hidden';

  final String id;
  final String author;
  final String text;
  final DateTime? createdAt;

  /// Written from the account that is signed in now: it can be changed and deleted.
  final bool isMine;

  const BookComment({
    required this.id,
    required this.author,
    required this.text,
    this.createdAt,
    this.isMine = false,
  });
}

class BookCommentsService {
  final HttpClient _client;

  BookCommentsService(this._client);

  Future<List<BookComment>> getComments(String bookId) async {
    // A book added from a file has an id of its own that no site knows.
    if (int.tryParse(bookId) == null) return const [];
    return _parseComments(await _client.getWithMirror('/b/$bookId'));
  }

  /// The site keeps one review of a reader for a book: the next one takes its place.
  /// A mirror may give an old copy of the page, so [isChange] tells what
  /// the app knows; null leaves it to the page.
  Future<bool> postComment({
    required String bookId,
    required String body,
    required Map<String, String> cookies,
    bool? isChange,
  }) => _send(bookId, cookies, (page) {
    if (!(isChange ?? !_hasForm(page, '/polka/add/$bookId'))) {
      return ('/polka/add/$bookId', {'text': body});
    }
    final note = page.querySelector('#reviewi$bookId')?.text.trim();
    return (
      '/polka/update/$bookId',
      // A review hidden on the site stays hidden.
      {'text': body, if (note != null && note != 'Отзыв виден всем') 'flag': 'on'},
    );
  });

  Future<bool> deleteComment({required String bookId, required Map<String, String> cookies}) =>
      _send(bookId, cookies, (_) => ('/polka/del/$bookId', const {}));

  bool _hasForm(Document page, String address) =>
      page.querySelector('form[action="$address"]') != null;

  /// Asks for the page of the book first: without its form the site no longer knows the
  /// reader and would drop the request.
  Future<bool> _send(
    String bookId,
    Map<String, String> cookies,
    (String, Map<String, String>) Function(Document page) request,
  ) async {
    try {
      final cookieHeader = cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      // The form belongs to the session, so it comes from the site that gets the answer.
      final page = await _client.dio.get<String>(
        '/b/$bookId',
        // A mirror answers from its cache with the page of a guest, unless the address is new.
        queryParameters: {'t': DateTime.now().millisecondsSinceEpoch},
        options: Options(responseType: ResponseType.plain, headers: {'Cookie': cookieHeader}),
      );
      final document = html_parser.parse(page.data ?? '');
      if (!_hasForm(document, '/polka/add/$bookId') && !_hasForm(document, '/polka/del/$bookId')) {
        return false;
      }
      final (address, data) = request(document);

      await _client.dio.post<String>(
        address,
        data: data,
        options: Options(
          contentType: 'application/x-www-form-urlencoded',
          headers: {'Cookie': cookieHeader},
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      return true;
    } on Object catch (e) {
      AppLogger().warning('Review was not sent: $e', name: 'Comments');
      return false;
    }
  }

  List<BookComment> _parseComments(String html) {
    final doc = html_parser.parse(html);
    final comments = <BookComment>[];

    final mine = doc.querySelector('.myreview')?.text.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Flibusta book reviews are in <span class="container_{bookId}">
    // Format: <b><a href="/polka/show/ID">username</a></b> в HH:MM (+tz) / DD-MM-YYYY, Оценка: rating<br>review text<div></div><hr>
    final reviewNodes = doc.querySelectorAll('span[class^="container_"]');
    var idx = 0;
    for (final node in reviewNodes) {
      final authorEl = node.querySelector('b a');
      final author = authorEl?.text.trim() ?? '';
      if (author.isEmpty) continue;

      // Get the full text, then split at <br> to separate header from body
      final fullText = node.innerHtml;
      final brIndex = fullText.indexOf('<br');
      if (brIndex < 0) continue;

      final bodyHtml = fullText.substring(brIndex);
      final bodyDoc = html_parser.parse(bodyHtml);
      final body = bodyDoc.body?.text.trim() ?? '';
      // Strip trailing <div></div><hr> artifacts
      final cleanBody = body.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleanBody.isEmpty) continue;

      // Try to extract date from the header text before <br>
      DateTime? createdAt;
      final headerText = fullText.substring(0, brIndex);
      final dateMatch = RegExp(r'/\s*(\d{2})-(\d{2})-(\d{4})').firstMatch(headerText);
      if (dateMatch != null) {
        final day = int.tryParse(dateMatch.group(1) ?? '');
        final month = int.tryParse(dateMatch.group(2) ?? '');
        final year = int.tryParse(dateMatch.group(3) ?? '');
        if (day != null && month != null && year != null) {
          createdAt = DateTime(year, month, day);
        }
      }

      comments.add(
        BookComment(
          id: 'review_${idx++}',
          author: author,
          text: cleanBody,
          createdAt: createdAt,
          isMine: cleanBody == mine,
        ),
      );
    }
    if (mine != null && mine.isNotEmpty && !comments.any((c) => c.isMine)) {
      comments.insert(
        0,
        BookComment(id: BookComment.hiddenId, author: '', text: mine, isMine: true),
      );
    }
    return comments;
  }
}
