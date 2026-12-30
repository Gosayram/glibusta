import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/utils/format_utils.dart';

void main() {
  test('a Russian noun takes the form of its number', () {
    String books(int count) => pluralRu(count, 'книга', 'книги', 'книг');

    expect([1, 21, 101].map(books), everyElement('книга'));
    expect([2, 4, 22, 103].map(books), everyElement('книги'));
    expect([0, 5, 11, 12, 14, 20, 111].map(books), everyElement('книг'));
  });
}
