import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/parsers/quiz_parser.dart';
import 'package:glibusta/features/reader/presentation/quiz_widget.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('leaving the results of a test keeps the book open', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: QuizWidget(
            blocks: [
              QuizBlock(question: 'Столица?', options: ['Москва', 'Тверь'], correctIndex: 0),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('B. Тверь'));
    await tester.pump();
    await tester.tap(find.text('Завершить'));
    await tester.pumpAndSettle();
    expect(find.text('Правильно: Москва'), findsOneWidget);

    await tester.tap(find.text('Вернуться к вопросам'));
    await tester.pumpAndSettle();

    expect(find.text('Столица?'), findsOneWidget);
  });
}
