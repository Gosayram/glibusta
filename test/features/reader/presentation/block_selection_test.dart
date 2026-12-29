import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/presentation/block_selection.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('tells which of two equal words is selected', (tester) async {
    final area = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: SelectionArea(
          key: area,
          child: const Column(
            children: [
              BlockSelection(chapter: 2, block: 4, child: Text('aaaa bbbb')),
              BlockSelection(chapter: 2, block: 5, child: Text('aaaa cccc aaaa')),
            ],
          ),
        ),
      ),
    );

    // The paragraphs join the selection one frame later.
    await tester.pump();

    SelectionPlace? place() => BlockSelection.startIn(area.currentContext!);
    final line = tester.getRect(find.text('aaaa cccc aaaa'));
    await tester.longPressAt(line.centerRight - const Offset(10, 0));
    await tester.pumpAndSettle();
    expect(place(), (chapter: 2, block: 5, offset: 10));
    await tester.longPressAt(line.centerLeft + const Offset(10, 0));
    await tester.pumpAndSettle();
    expect(place(), (chapter: 2, block: 5, offset: 0));

    // A selection over two paragraphs begins in the first one.
    final gesture = await tester.startGesture(
      tester.getRect(find.text('aaaa bbbb')).centerRight - const Offset(10, 0),
    );
    await tester.pump(kLongPressTimeout * 2);
    await gesture.moveTo(line.center);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(place()?.block, 4);
  });
}
