import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/block_selection.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:glibusta/features/reader/presentation/reader_content_helper.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final mode in [ReaderMode.paginated, ReaderMode.focus, ReaderMode.continuous]) {
    testWidgets('a long press finds its own word among equal ones: ${mode.name}', (tester) async {
      const block = ReaderBlock(text: 'aaaa bb aaaa cc aaaa', index: 0);
      TextPlace? place;
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SelectionArea(
              onSelectionChanged: (content) => selected = content?.plainText,
              child: Listener(
                onPointerDown: (event) => place = textPlaceAt(event),
                child: ReaderContentBody(
                  metadata: const NormalizedBookMetadata(
                    id: 'b',
                    title: 'T',
                    chapterCount: 1,
                    authors: [],
                    chapterTitles: [''],
                  ),
                  loadedChapters: const {
                    0: ReaderChapter(index: 0, title: '', blocks: [block]),
                  },
                  settings: ReaderSettings(mode: mode),
                  scrollController: ScrollController(),
                  onTap: (_) {},
                  onLinkTap: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final text = tester.renderObject<RenderParagraph>(
        find.textContaining('aaaa', findRichText: true).first,
      );
      final start = text.text.toPlainText().lastIndexOf('aaaa');
      final word = text
          .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + 4))
          .first
          .toRect();
      await tester.longPressAt(text.localToGlobal(word.center));
      await tester.pump(const Duration(seconds: 1));

      expect(selected, 'aaaa');
      expect(
        ReaderContentHelper.locateSelection([block], place!.block, selected!, near: place!.offset),
        [(block: 0, start: 16, text: 'aaaa')],
      );
    });
  }
}
