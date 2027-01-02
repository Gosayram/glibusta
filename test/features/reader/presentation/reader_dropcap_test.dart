import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.light(),
    home: Scaffold(
      body: SizedBox(width: 400, height: 800, child: child),
    ),
  );
}

NormalizedBookMetadata _meta() => const NormalizedBookMetadata(
  id: 'test',
  title: 'Test',
  authors: [],
  chapterCount: 1,
  chapterTitles: ['Chapter'],
);

ReaderSettings _settings() => const ReaderSettings(mode: ReaderMode.continuous);

void main() {
  group('LITHIUM-UNKNOWN-004 drop cap', () {
    testWidgets('renders drop cap paragraph with first letter visible', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: 'Chapter',
                blocks: [
                  ReaderBlock(
                    index: 0,
                    text: 'Once upon a time there was a story.',
                    hasDropCap: true,
                  ),
                ],
              ),
            },
            settings: _settings(),
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // One text, so a screen reader and a selection get whole words.
      final text = tester.widget<Text>(find.textContaining('Once upon a time there was a story.'));
      final parts = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(parts.first.text, 'O');
      expect(parts.first.style!.fontSize, greaterThan(parts.last.style!.fontSize! * 2));
    });

    testWidgets('paragraph without hasDropCap renders text content', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: const {
              0: ReaderChapter(
                index: 0,
                title: 'Chapter',
                blocks: [
                  ReaderBlock(
                    index: 0,
                    text: 'Normal paragraph text here.',
                  ),
                ],
              ),
            },
            settings: _settings(),
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Normal paragraph text here.'), findsOneWidget);
    });

    test('only the first paragraph under a title gets a big letter', () {
      const long = 'Жил-был старик со своею старухой у самого синего моря тридцать лет и три года.';
      List<bool> marks(List<ReaderBlock> blocks) => [
        for (final block in ReaderChapter(
          index: 0,
          title: '',
          blocks: blocks,
        ).withInitials().blocks)
          block.hasDropCap,
      ];
      const heading = ReaderBlock(index: 0, text: 'Сказка', type: BlockType.heading);
      const plain = ReaderBlock(index: 1, text: long);
      expect(marks([heading, plain, plain]), [false, true, false]);
      const number = ReaderBlock(index: 2, text: '2', type: BlockType.heading);
      expect(marks([heading, plain, heading, plain]), [false, true, false, true]);
      expect(marks([heading, plain, number, plain]), [false, true, false, false]);
      expect(marks([const ReaderBlock(index: 0, text: 'Глава 1'), plain]), [false, true]);
      expect(marks([const ReaderBlock(index: 0, text: '«$long»'), plain]), [true, false]);
      expect(marks([const ReaderBlock(index: 0, text: '— $long'), plain]), [false, false]);
      const caption = ReaderBlock(
        index: 0,
        text: long,
        richSpans: [RichSpan(text: long, italic: true)],
      );
      expect(marks([heading, caption, plain]), [false, false, true]);
      expect(marks([const ReaderBlock(index: 0, text: 'Перевод А. Петрова.'), plain]), [
        false,
        false,
      ]);
    });

    test('hasDropCap defaults to false in fromJson', () {
      final block = ReaderBlock.fromJson({
        'index': 0,
        'text': 'Test',
        'type': 'paragraph',
      });
      expect(block.hasDropCap, isFalse);
    });

    test('hasDropCap serializes to json when true', () {
      const block = ReaderBlock(
        index: 0,
        text: 'Test',
        hasDropCap: true,
      );
      final json = block.toJson();
      expect(json['hasDropCap'], isTrue);
    });

    test('hasDropCap omitted from json when false', () {
      const block = ReaderBlock(index: 0, text: 'Test');
      final json = block.toJson();
      expect(json.containsKey('hasDropCap'), isFalse);
    });

    test('hasDropCap preserved in withImageUrl', () {
      const block = ReaderBlock(
        index: 0,
        text: 'Test',
        hasDropCap: true,
      );
      final updated = block.withImageUrl('img.png');
      expect(updated.hasDropCap, isTrue);
    });
  });
}
