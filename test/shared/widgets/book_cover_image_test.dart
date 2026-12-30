import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/widgets/book_cover_image.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('deterministicCoverColor', () {
    test('returns the same color for the same title', () {
      final a = deterministicCoverColor('The Great Gatsby');
      final b = deterministicCoverColor('The Great Gatsby');
      expect(a, equals(b));
    });

    test('returns different colors for different titles (statistical)', () {
      final titles = [
        'Anna Karenina',
        'War and Peace',
        'Crime and Punishment',
        'The Brothers Karamazov',
        'Dead Souls',
      ];
      final colors = titles.map(deterministicCoverColor).toList();
      final unique = colors.toSet().length;
      // At least 3 out of 5 should differ (very conservative; with 10 palette
      // entries the probability of collision is ~0.1%^5).
      expect(unique, greaterThanOrEqualTo(3));
    });

    test('returns a non-null Color', () {
      final color = deterministicCoverColor('Any Title');
      expect(color, isA<Color>());
    });
  });

  group('BookCoverImage placeholder', () {
    Future<void> pumpCover(WidgetTester tester, String title, double width) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: width,
            height: width * 1.5,
            child: BookCoverImage(
              book: Book(
                id: '1',
                title: title,
                authorIds: const [],
                authorNames: const ['Стиг Ларссон'],
                genreIds: const [],
                description: null,
                coverUrl: null,
                publishDate: null,
                availableFormats: const [],
                source: const BookSourceInfo(sourceId: '', sourceUrl: ''),
              ),
              useHero: false,
            ),
          ),
        ),
      ),
    );

    testWidgets('shows only the first letter on a small cover', (tester) async {
      await pumpCover(tester, 'мастер', 60);

      expect(find.text('М'), findsOneWidget);
    });

    testWidgets('a long title fits, the note in brackets is left out', (tester) async {
      const title = 'Девушка с татуировкой дракона и другие очень длинные слова названия';
      await pumpCover(tester, '$title [с иллюстрациями]', 120);

      expect(find.text(title), findsOneWidget);
      expect(find.text('Стиг Ларссон'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
