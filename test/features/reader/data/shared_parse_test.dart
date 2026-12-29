import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/book_open_service.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';

void main() {
  test('opening again after a timeout joins the parse that still runs', () async {
    final running = Completer<NormalizedBook>();
    var parses = 0;
    Future<NormalizedBook> open() => BookOpenService.shareOpening('book', () {
      parses++;
      return running.future;
    });

    await expectLater(
      open().timeout(const Duration(milliseconds: 1)),
      throwsA(isA<TimeoutException>()),
    );
    final again = open();
    running.complete(
      const NormalizedBook(
        id: '1',
        title: 'Книга',
        authors: <String>[],
      ),
    );

    expect((await again).title, 'Книга');
    expect(parses, 1);
    await open();
    expect(parses, 2, reason: 'a finished parse is not kept');
  });
}
