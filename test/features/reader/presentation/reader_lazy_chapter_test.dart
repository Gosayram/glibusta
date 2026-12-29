import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: ThemeData.light(),
  home: Scaffold(
    body: SizedBox(width: 400, height: 800, child: child),
  ),
);

NormalizedBookMetadata _meta({int chapterCount = 1}) => NormalizedBookMetadata(
  id: 'test',
  title: 'Test',
  authors: const [],
  chapterCount: chapterCount,
  chapterTitles: List.generate(chapterCount, (i) => 'Ch ${i + 1}'),
);

Map<int, ReaderChapter> _singleChapter(List<ReaderBlock> blocks) => {
  0: ReaderChapter(index: 0, title: 'Chapter', blocks: blocks),
};

const _continuous = ReaderSettings(mode: ReaderMode.continuous);

void main() {
  group('lazy chapter rendering', () {
    testWidgets('single block renders correctly', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: _singleChapter([
              const ReaderBlock(index: 0, text: 'Hello world'),
            ]),
            settings: _continuous,
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Hello world'), findsOneWidget);
    });

    testWidgets('empty chapter renders without error', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: const {
              0: ReaderChapter(index: 0, title: 'Empty', blocks: []),
            },
            settings: _continuous,
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Empty'), findsOneWidget);
    });

    testWidgets('scrolling reveals more blocks', (WidgetTester tester) async {
      final blocks = List.generate(
        100,
        (i) => ReaderBlock(index: i, text: 'P $i'),
      );
      final controller = ScrollController();
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: _singleChapter(blocks),
            settings: _continuous,
            scrollController: controller,
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('P 0'), findsOneWidget);

      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();

      expect(find.textContaining('P 99'), findsOneWidget);
    });

    /// The reader as the app uses it: what it reports comes back as its place.
    Future<void> open(
      WidgetTester tester, {
      required (int, int) place,
      required Map<int, ReaderChapter> Function() chapters,
      required ScrollController controller,
      required ValueNotifier<(int, int)> reported,
      ValueNotifier<double>? fontSize,
      int chapterCount = 1,
      VoidCallback? onEndReached,
    }) async {
      reported.value = place;
      await tester.pumpWidget(
        _wrap(
          ListenableBuilder(
            listenable: Listenable.merge([reported, fontSize]),
            builder: (_, _) => ReaderContentBody(
              metadata: _meta(chapterCount: chapterCount),
              loadedChapters: chapters(),
              settings: _continuous.copyWith(fontSize: fontSize?.value ?? 18),
              scrollController: controller,
              initialPage: reported.value.$1,
              initialParagraph: reported.value.$2,
              onFocusPositionChanged: (chapter, paragraph, {part = 0}) =>
                  reported.value = (chapter, paragraph),
              onEndReached: onEndReached,
              onTap: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    ReaderChapter long(int index, String name, int count) => ReaderChapter(
      index: index,
      title: '',
      blocks: List.generate(
        count,
        (i) => ReaderBlock(index: i, text: '$name$i. ${'word ' * (i % 40 + 1)}'),
      ),
    );

    double topOf(WidgetTester tester, String text) =>
        tester.getTopLeft(find.textContaining(text)).dy;

    testWidgets('opens a long chapter at the saved paragraph and builds only the screen', (
      tester,
    ) async {
      final chapter = long(0, 'A', 4000);
      final controller = ScrollController();
      final reported = ValueNotifier((0, 0));
      var ended = false;
      await open(
        tester,
        place: (0, 3000),
        chapters: () => {0: chapter},
        controller: controller,
        reported: reported,
        onEndReached: () => ended = true,
      );

      expect(topOf(tester, 'A3000.'), lessThan(80));
      expect(reported.value, (0, 3000));
      expect(ended, isFalse);
      expect(find.textContaining('word').evaluate().length, lessThan(60));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(reported.value.$2, inInclusiveRange(2980, 2999));

      // The length of the text below is only an estimate until it is laid out.
      while (controller.position.extentAfter > 0) {
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.textContaining('A3999.'), findsOneWidget);
      expect(ended, isTrue);
    });

    testWidgets('a new font size keeps the paragraph at the top', (tester) async {
      final chapter = long(0, 'A', 500);
      final controller = ScrollController();
      final reported = ValueNotifier((0, 0));
      final fontSize = ValueNotifier<double>(18);
      await open(
        tester,
        place: (0, 200),
        chapters: () => {0: chapter},
        controller: controller,
        reported: reported,
        fontSize: fontSize,
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
      await tester.pumpAndSettle();
      final (_, paragraph) = reported.value;
      expect(paragraph, greaterThan(200));

      for (final size in [24.0, 30.0, 14.0]) {
        fontSize.value = size;
        await tester.pumpAndSettle();
        expect(topOf(tester, 'A$paragraph.'), lessThan(80));
        expect(reported.value, (0, paragraph));
      }
    });

    testWidgets('chapters that come and go above the screen do not move the text', (
      tester,
    ) async {
      final all = {for (var i = 0; i < 4; i++) i: long(i, 'ABCD'[i], 30)};
      var loaded = {2: all[2]!};
      final controller = ScrollController();
      final reported = ValueNotifier((0, 0));
      Future<void> show() => open(
        tester,
        place: reported.value,
        chapters: () => loaded,
        controller: controller,
        reported: reported,
        chapterCount: 4,
      );
      reported.value = (2, 10);
      await show();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -150));
      await tester.pumpAndSettle();
      final text = 'C${reported.value.$2 + 1}.';
      final before = topOf(tester, text);

      for (final keys in [
        [0, 1, 2, 3],
        [2, 3],
        [1, 2],
      ]) {
        loaded = {for (final key in keys) key: all[key]!};
        await show();
        expect(topOf(tester, text), moreOrLessEquals(before, epsilon: 0.5));
      }
    });

    testWidgets('a jump to another paragraph moves the text there', (tester) async {
      final chapter = long(0, 'A', 500);
      final reported = ValueNotifier((0, 0));
      await open(
        tester,
        place: (0, 0),
        chapters: () => {0: chapter},
        controller: ScrollController(),
        reported: reported,
      );
      reported.value = (0, 321);
      await tester.pumpAndSettle();
      expect(topOf(tester, 'A321.'), lessThan(80));
    });
  });
}
