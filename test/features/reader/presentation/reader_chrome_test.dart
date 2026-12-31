import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/domain/reader.dart';
import 'package:glibusta/features/reader/presentation/reader_chrome.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('chrome guide explains central tap and keeps a single semantic node', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReaderChromeVisibilityGuide()),
      ),
    );

    expect(find.byKey(const Key('reader_chrome_visibility_guide')), findsOneWidget);
    expect(find.text('Панели чтения'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(const Key('reader_chrome_visibility_guide'))),
      matchesSemantics(
        label:
            'Панели чтения. Центральное касание показывает или скрывает верхнюю и '
            'нижнюю панель. Верхняя панель содержит содержание, поиск и настройки. '
            'Нижняя показывает прогресс и режим чтения. Время автоскрытия настраивается '
            'ниже. Строки информации на странице настраиваются в настройках приложения.',
      ),
    );
    semantics.dispose();
  });

  testWidgets('shows link forward only while link history can advance', (tester) async {
    var forwardCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            settings: const ReaderSettings(),
            bookTitle: 'Book',
            onBack: () {},
            hasLinkForward: true,
            onLinkForward: () => forwardCalls++,
          ),
        ),
      ),
    );

    final forward = find.byTooltip('Вперёд по ссылке');
    expect(forward, findsOneWidget);
    await tester.tap(forward);
    expect(forwardCalls, 1);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            settings: ReaderSettings(),
            bookTitle: 'Book',
            onBack: _noOp,
          ),
        ),
      ),
    );
    expect(find.byTooltip('Вперёд по ссылке'), findsNothing);
  });

  testWidgets('mode switcher supports keyboard focus and activation', (tester) async {
    ReaderMode? selectedMode;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 1,
            scrollProgress: 0,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onModeChanged: (mode) => selectedMode = mode,
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    Focus.of(tester.element(find.text('Прокрутка'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(selectedMode, ReaderMode.continuous);
  });

  testWidgets('mode switcher does not overflow at 200% system text scale', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: MaterialApp(
          home: Scaffold(
            body: ReaderBottomBar(
              settings: const ReaderSettings(),
              currentChapterIndex: 0,
              totalChapters: 1,
              scrollProgress: 0,
              estimatedMinutesLeft: 0,
              chapterTitle: '',
              onModeChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('uses the actual chapter instead of inferring one from scroll progress', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.chapter),
            currentChapterIndex: 1,
            totalChapters: 10,
            scrollProgress: 0.9,
            estimatedMinutesLeft: 10,
            chapterTitle: 'Настоящая глава',
          ),
        ),
      ),
    );

    expect(find.text('Глава 2 из 10'), findsOneWidget);
    expect(find.text('Глава 9 из 10'), findsNothing);
    expect(
      tester.getSemantics(find.text('Глава 2 из 10')),
      matchesSemantics(label: 'Позиция чтения: Глава 2 из 10'),
    );
    expect(
      tester.getSemantics(find.text('Настоящая глава')),
      matchesSemantics(
        label: 'Текущая глава: Настоящая глава',
        isHeader: true,
      ),
    );

    semantics.dispose();
  });

  testWidgets('exposes checkpoint navigation as labelled keyboard actions', (tester) async {
    var movedBack = 0;
    var movedForward = 0;
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 1,
            totalChapters: 3,
            scrollProgress: 0.5,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (_) {},
            onCheckpointBack: () => movedBack++,
            onCheckpointForward: () => movedForward++,
          ),
        ),
      ),
    );

    final previous = find.bySemanticsLabel('Перейти к предыдущей закладке');
    final next = find.bySemanticsLabel('Перейти к следующей закладке');
    expect(previous, findsOneWidget);
    expect(next, findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(movedBack, 1);
    await tester.tap(next);
    expect(movedForward, 1);

    semantics.dispose();
  });

  testWidgets('jumps to a valid percentage through an accessible dialog', (tester) async {
    double? jumpedTo;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 3,
            scrollProgress: 0.25,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (value) => jumpedTo = value,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    expect(find.text('Перейти к проценту'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '25');

    await tester.enterText(find.byType(TextField), '37.5');
    await tester.tap(find.text('Перейти'));
    await tester.pumpAndSettle();

    expect(jumpedTo, 0.375);
  });

  testWidgets('names the chapter by its real place in the book while dragging', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 3,
            scrollProgress: 0,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            // A short preface, a long first chapter, a short last one.
            chapterStarts: const [0, 0.02, 0.9],
            chapterTitleAt: (index) => ['Предисловие', 'Первая', 'Последняя'][index],
            onJumpToProgress: (_) {},
          ),
        ),
      ),
    );

    final slider = tester.getRect(find.byType(Slider));
    final gesture = await tester.startGesture(slider.center);
    await gesture.moveBy(Offset(slider.width * 0.25, 0));
    await tester.pump();

    expect(find.text('Первая'), findsOneWidget);
    expect(find.textContaining('Глава 2 из 3'), findsOneWidget);
    await gesture.up();
  });

  testWidgets('does not jump when entered percentage is out of bounds', (tester) async {
    var jumps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 1,
            scrollProgress: 0,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (_) => jumps++,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '101');
    await tester.tap(find.text('Перейти'));
    await tester.pump();

    expect(find.text('Введите число от 0 до 100'), findsOneWidget);
    expect(jumps, 0);
  });

  testWidgets('jumps to boundary value 0', (tester) async {
    double? jumpedTo;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 3,
            scrollProgress: 0.5,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (value) => jumpedTo = value,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('Перейти'));
    await tester.pumpAndSettle();

    expect(jumpedTo, 0.0);
  });

  testWidgets('jumps to boundary value 100', (tester) async {
    double? jumpedTo;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 3,
            scrollProgress: 0.5,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (value) => jumpedTo = value,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '100');
    await tester.tap(find.text('Перейти'));
    await tester.pumpAndSettle();

    expect(jumpedTo, 1.0);
  });

  testWidgets('does not jump on non-numeric input', (tester) async {
    var jumps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 1,
            scrollProgress: 0,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (_) => jumps++,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('Перейти'));
    await tester.pump();

    expect(find.text('Введите число от 0 до 100'), findsOneWidget);
    expect(jumps, 0);
  });

  testWidgets('cancel dismisses dialog without jumping', (tester) async {
    var jumps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 1,
            scrollProgress: 0.5,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (_) => jumps++,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    expect(find.text('Отмена'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(jumps, 0);
  });

  testWidgets('dialog shows current percentage as initial value', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 3,
            scrollProgress: 0.73,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '73',
    );
  });

  testWidgets('negative value is rejected', (tester) async {
    var jumps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: const ReaderSettings(),
            currentChapterIndex: 0,
            totalChapters: 1,
            scrollProgress: 0,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onJumpToProgress: (_) => jumps++,
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Перейти к проценту'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '-5');
    await tester.tap(find.text('Перейти'));
    await tester.pump();

    expect(find.text('Введите число от 0 до 100'), findsOneWidget);
    expect(jumps, 0);
  });

  testWidgets('time mode shows chapter position with remaining chapter time', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.time),
            currentChapterIndex: 2,
            totalChapters: 15,
            scrollProgress: 0.3,
            estimatedMinutesLeft: 120,
            estimatedChapterMinutesLeft: 25,
            chapterTitle: '',
          ),
        ),
      ),
    );

    expect(find.text('Глава 3 из 15 · ~25 мин'), findsOneWidget);
    expect(find.text('~2 ч'), findsOneWidget);
  });

  testWidgets('time mode falls back to chapter position when no chapter estimate', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.time),
            currentChapterIndex: 2,
            totalChapters: 15,
            scrollProgress: 0.3,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
          ),
        ),
      ),
    );

    expect(find.text('Глава 3 из 15'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);
  });

  testWidgets('a bar without labels keeps the way back to the settings', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            settings: ReaderSettings(bottomBarContent: BottomBarContent.none),
            currentChapterIndex: 2,
            totalChapters: 15,
            scrollProgress: 0.3,
            estimatedMinutesLeft: 0,
            chapterTitle: '',
            onAppearance: _noOp,
          ),
        ),
      ),
    );

    expect(find.text('30%'), findsNothing);
    expect(find.text('Оформление'), findsOneWidget);
  });

  testWidgets('renders cover thumbnail for HTTP cover URL', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            settings: ReaderSettings(),
            bookTitle: 'Book',
            onBack: _noOp,
            coverUrl: 'https://example.com/cover.jpg',
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('renders cover thumbnail for data URI', (tester) async {
    final base64Image = base64Encode(List.filled(100, 0));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            settings: const ReaderSettings(),
            bookTitle: 'Book',
            onBack: _noOp,
            coverUrl: 'data:image/png;base64,$base64Image',
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('hides cover thumbnail when coverUrl is null', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            settings: ReaderSettings(),
            bookTitle: 'Book',
            onBack: _noOp,
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsNothing);
  });

  testWidgets('hides cover thumbnail when coverUrl is empty', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            settings: ReaderSettings(),
            bookTitle: 'Book',
            onBack: _noOp,
            coverUrl: '',
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsNothing);
  });
}

void _noOp() {}
