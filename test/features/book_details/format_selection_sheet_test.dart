import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/formats/format_capability.dart';
import 'package:glibusta/features/book_details/presentation/widgets/format_selection_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('fits a phone on its side', (tester) async {
    tester.view
      ..physicalSize = const Size(780, 360)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FormatSelectionSheet(bookTitle: 'Book', formats: BookFormat.values),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('CBR'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
  });
}
