import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/data/parsers/normalized_book.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_content.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    theme: brightness == Brightness.dark ? ThemeData.dark() : ThemeData.light(),
    home: Scaffold(
      body: SizedBox(
        width: 400,
        height: 800,
        child: child,
      ),
    ),
  );
}

NormalizedBookMetadata _meta({String? coverUrl}) => NormalizedBookMetadata(
  id: 'test',
  title: 'Test',
  authors: const [],
  coverUrl: coverUrl,
  chapterCount: 1,
  chapterTitles: const ['Chapter One'],
);

Map<int, ReaderChapter> _chapters({
  String title = 'Chapter One',
  List<ReaderBlock> blocks = const [],
}) => {
  0: ReaderChapter(
    index: 0,
    title: title,
    blocks: blocks,
  ),
};

ReaderSettings _settings() => const ReaderSettings();

void main() {
  group('LITHIUM-READ-009 chapter title', () {
    Future<TextStyle> pumpTitle(WidgetTester tester, String title) async {
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: _chapters(title: title),
            settings: _settings(),
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final text = tester.widget<Text>(find.text(title));
      expect(text.textAlign, TextAlign.center);
      expect(
        find.ancestor(
          of: find.text(title),
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true),
        ),
        findsOneWidget,
      );
      return text.style!;
    }

    testWidgets('is centered and larger than the text', (tester) async {
      final style = await pumpTitle(tester, 'Глава первая');

      expect(style.fontSize, _settings().fontSize * 1.4);
      expect(style.fontWeight, FontWeight.bold);
    });

    testWidgets('a long one is set smaller', (tester) async {
      final style = await pumpTitle(
        tester,
        'Глава первая, в которой герой отправляется в очень долгий путь через леса и горы',
      );

      expect(style.fontSize, _settings().fontSize * 1.15);
    });
  });

  group('LITHIUM-PAGE-004 inline image viewport constraints', () {
    testWidgets('image block has viewport-relative ConstrainedBox with ClipRect wrapper', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final blocks = [
        const ReaderBlock(
          index: 0,
          text: '',
          type: BlockType.image,
          imageUrl: '/fake/image.png',
        ),
      ];
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: _chapters(blocks: blocks),
            settings: _settings(),
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final imageConstrainedBox = find.byWidgetPredicate(
        (w) =>
            w is ConstrainedBox &&
            w.constraints.maxWidth == 400.0 &&
            w.constraints.maxHeight >= 559.0 &&
            w.constraints.maxHeight <= 561.0,
      );
      expect(imageConstrainedBox, findsOneWidget);

      final parent = find.ancestor(
        of: imageConstrainedBox,
        matching: find.byType(ClipRect),
      );
      expect(parent, findsWidgets);
    });

    testWidgets('image maxWidth is viewport width scaled by imageWidth setting', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final blocks = [
        const ReaderBlock(
          index: 0,
          text: '',
          type: BlockType.image,
          imageUrl: '/fake/image.png',
        ),
      ];
      await tester.pumpWidget(
        _wrap(
          ReaderContentBody(
            metadata: _meta(),
            loadedChapters: _chapters(blocks: blocks),
            settings: _settings(),
            scrollController: ScrollController(),
            onTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final constrainedBox = find.byWidgetPredicate(
        (w) => w is ConstrainedBox && w.constraints.maxWidth <= 400.0 && w.constraints.maxWidth > 0,
      );
      expect(constrainedBox, findsWidgets);

      final box = tester.widget<ConstrainedBox>(constrainedBox.first);
      expect(box.constraints.maxWidth, 400.0);
      expect(box.constraints.maxHeight, closeTo(560.0, 1.0));
    });
  });
}
