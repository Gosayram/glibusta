import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/shared/widgets/whole_words_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a heading shrinks only when its longest word does not fit', (tester) async {
    // The test font draws every character as wide as the font size.
    const style = TextStyle(fontSize: 20);
    double size(String text, double width) =>
        fittingFontSize(text, style, width, TextScaler.noScaling);

    expect(size('Много коротких слов', 200), 20);
    expect(size('О произведении', 120), closeTo(10, 0.5));
    expect(size('про\u00ADиз\u2060ве\u00ADдение', 240), 20);
  });

  testWidgets('a title breaks after a hyphen, not inside a word', (tester) async {
    double size(String text) {
      final shown = tester.widget<Text>(find.text(text));
      return shown.style!.fontSize!;
    }

    for (final (text, expected) in [('Нью-Йорк', 20), ('Произведение', 16.3), ('а' * 90, 12)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              child: WholeWordsText(text, style: const TextStyle(fontSize: 20)),
            ),
          ),
        ),
      );
      expect(size(text), closeTo(expected, 0.1), reason: text);
    }
  });
}
