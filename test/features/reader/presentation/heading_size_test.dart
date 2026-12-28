import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a heading shrinks only when its longest word does not fit', (tester) async {
    // The test font draws every character as wide as the font size.
    const style = TextStyle(fontSize: 20);
    double size(String text, double width) =>
        fittingHeadingSize(text, style, width, TextScaler.noScaling);

    expect(size('Много коротких слов', 200), 20);
    expect(size('О произведении', 120), closeTo(10, 0.5));
    expect(size('про\u00ADиз\u2060ве\u00ADдение', 240), 20);
  });
}
