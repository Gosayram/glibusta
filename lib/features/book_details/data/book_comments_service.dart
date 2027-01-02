import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/http/http_client.dart';

part 'book_comments_service.g.dart';

@riverpod
BookCommentsService bookCommentsService(Ref ref) {
  final client = ref.watch(httpClientProvider);
  return BookCommentsService(client);
}

class BookComment {
  final String id;
  final String author;
  final String text;
  final DateTime? createdAt;

  const BookComment({
    required this.id,
    required this.author,
    required this.text,
    this.createdAt,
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

  Future<bool> postComment({
    required String bookId,
    required String body,
    required Map<String, String> cookies,
  }) async {
    try {
      final cookieHeader = cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      // The form belongs to the session, so it comes from the site that gets the answer.
      final page = await _client.dio.get<String>(
        '/b/$bookId',
        options: Options(responseType: ResponseType.plain, headers: {'Cookie': cookieHeader}),
      );
      // Without the form the site no longer knows the reader and would drop the review.
      final address = '/polka/add/$bookId';
      final form = html_parser.parse(page.data ?? '').querySelector('form[action="$address"]');
      if (form == null) return false;

      await _client.dio.post<String>(
        address,
        data: {'text': body},
        options: Options(
          contentType: 'application/x-www-form-urlencoded',
          headers: {'Cookie': cookieHeader},
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      return true;
    } on Object catch (_) {
      return false;
    }
  }

  List<BookComment> _parseComments(String html) {
    final doc = html_parser.parse(html);
    final comments = <BookComment>[];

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
        ),
      );
    }
    return comments;
  }
}
