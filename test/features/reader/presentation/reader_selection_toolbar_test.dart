import 'dart:ui' show SemanticsAction;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/core/services/tts_controller.dart';
import 'package:glibusta/features/reader/presentation/reader_selection_toolbar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockFlutterTts extends Mock implements FlutterTts {}

void main() {
  testWidgets('keeps every selection action reachable on a narrow reader', (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Википедия').hitTestable(), findsNothing);
    await tester.tap(find.text('Ещё'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Свернуть'));
    await tester.tap(find.text('Свернуть'));
    await tester.pump();
    expect(find.text('Ещё'), findsOneWidget);
  });

  testWidgets('uses the parent-updated selection for in-book search', (tester) async {
    String? searchedText;
    tester.view.physicalSize = const Size(1600, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget buildToolbar(String selectedText) {
      return ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: selectedText,
              onDismiss: () {},
              onSearchInBook: (text) => searchedText = text,
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildToolbar('stale selection'));
    await tester.pumpWidget(buildToolbar('current selection'));

    await tester.tap(find.text('В книге'));

    expect(searchedText, 'current selection');
  });

  testWidgets('keeps an accessible stop action for the active selection narration', (
    tester,
  ) async {
    final tts = _MockFlutterTts();
    when(() => tts.setLanguage(any())).thenAnswer((_) async {});
    when(() => tts.setSpeechRate(any())).thenAnswer((_) async {});
    when(() => tts.speak(any())).thenAnswer((_) async {});
    when(() => tts.stop()).thenAnswer((_) async {});
    final controller = TtsController.forTesting(() => tts);
    var dismissals = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () => dismissals++,
              ttsController: controller,
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Озвучить'));
    await tester.tap(find.text('Озвучить'));
    await tester.pump();

    verify(() => tts.speak('Selected text')).called(1);
    expect(find.text('Остановить'), findsOneWidget);
    expect(dismissals, 0);

    clearInteractions(tts); // speak() itself stops the previous utterance
    await tester.ensureVisible(find.text('Остановить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Остановить'));
    await tester.pump();

    verify(() => tts.stop()).called(1);
    expect(find.text('Озвучить'), findsOneWidget);
  });

  testWidgets('pauses and resumes selected-text narration without dismissing the toolbar', (
    tester,
  ) async {
    final tts = _MockFlutterTts();
    when(() => tts.setLanguage(any())).thenAnswer((_) async {});
    when(() => tts.setSpeechRate(any())).thenAnswer((_) async {});
    when(() => tts.speak(any())).thenAnswer((_) async {});
    when(() => tts.pause()).thenAnswer((_) async {});
    when(() => tts.stop()).thenAnswer((_) async {});
    final controller = TtsController.forTesting(() => tts);
    var dismissals = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () => dismissals++,
              ttsController: controller,
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Озвучить'));
    await tester.tap(find.text('Озвучить'));
    await tester.pump();
    await tester.tap(find.text('Пауза'));
    await tester.pump();

    expect(find.text('Продолжить'), findsOneWidget);
    expect(find.text('Остановить'), findsOneWidget);
    verify(() => tts.pause()).called(1);

    clearInteractions(tts);
    await tester.tap(find.text('Продолжить'));
    await tester.pump();

    expect(find.text('Пауза'), findsOneWidget);
    expect(dismissals, 0);
    verify(() => tts.speak('Selected text')).called(1);
    verifyNever(() => tts.stop());
  });

  testWidgets('offers to read aloud again after the speech has ended', (tester) async {
    final tts = _MockFlutterTts();
    when(() => tts.setLanguage(any())).thenAnswer((_) async {});
    when(() => tts.setSpeechRate(any())).thenAnswer((_) async {});
    when(() => tts.speak(any())).thenAnswer((_) async {});
    when(tts.stop).thenAnswer((_) async {});
    final controller = TtsController.forTesting(() => tts);
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(2400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              ttsController: controller,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Озвучить'));
    await tester.pump();
    expect(find.text('Пауза'), findsOneWidget);

    final onEnd =
        verify(() => tts.setCompletionHandler(captureAny())).captured.single as void Function();
    onEnd();
    await tester.pump();
    expect(find.text('Озвучить'), findsOneWidget);
    expect(find.text('Остановить'), findsNothing);
  });

  testWidgets('starts and cancels a sleep timer from the selection toolbar', (tester) async {
    final tts = _MockFlutterTts();
    final controller = TtsController.forTesting(() => tts);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () {},
              ttsController: controller,
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Таймер сна'));
    await tester.tap(find.text('Таймер сна'));
    await tester.pumpAndSettle();
    expect(find.text('Остановит озвучивание через выбранное время'), findsOneWidget);

    await tester.tap(find.text('30 минут'));
    await tester.pumpAndSettle();
    expect(controller.sleepTimerDuration, const Duration(minutes: 30));
    expect(find.text('Таймер: 30 мин'), findsOneWidget);

    await tester.ensureVisible(find.text('Таймер: 30 мин'));
    await tester.tap(find.text('Таймер: 30 мин'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отключить таймер сна'));
    await tester.pumpAndSettle();

    expect(controller.hasSleepTimer, isFalse);
    expect(find.text('Таймер сна'), findsOneWidget);
  });

  testWidgets('sets an accessible playback speed without dismissing the selection', (
    tester,
  ) async {
    final tts = _MockFlutterTts();
    when(() => tts.setSpeechRate(any())).thenAnswer((_) async {});
    final controller = TtsController.forTesting(() => tts);
    var dismissals = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () => dismissals++,
              ttsController: controller,
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Скорость: 1×'));
    await tester.tap(find.text('Скорость: 1×'));
    await tester.pumpAndSettle();

    expect(find.text('Скорость озвучивания'), findsOneWidget);
    expect(find.text('0.5×'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('2×'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('2×'), findsOneWidget);

    await tester.tap(find.text('2×'));
    await tester.pumpAndSettle();

    expect(controller.playbackRate, 2);
    expect(find.text('Скорость: 2×'), findsOneWidget);
    expect(dismissals, 0);
    verify(() => tts.setSpeechRate(1)).called(1);
  });

  testWidgets('selects the next-fragment narration language without dismissing selection', (
    tester,
  ) async {
    final tts = _MockFlutterTts();
    when(() => tts.setLanguage(any())).thenAnswer((_) async {});
    final controller = TtsController.forTesting(() => tts);
    var dismissals = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () => dismissals++,
              ttsController: controller,
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Язык: Русский'));
    await tester.tap(find.text('Язык: Русский'));
    await tester.pumpAndSettle();

    expect(find.text('Язык озвучивания'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(controller.language, 'en-US');
    expect(find.text('Язык: English'), findsOneWidget);
    expect(dismissals, 0);
    verify(() => tts.setLanguage('en-US')).called(1);
  });

  testWidgets('confirms an online dictionary lookup before sending selected text', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Словарь'));
    await tester.tap(find.text('Словарь'));
    await tester.pumpAndSettle();

    expect(find.text('Онлайн-словарь'), findsOneWidget);
    expect(find.textContaining('На en.wiktionary.org будет отправлен'), findsOneWidget);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Онлайн-словарь'), findsNothing);
  });

  testWidgets('a long quote fits above the keyboard', (tester) async {
    tester.view
      ..physicalSize = const Size(1600, 600)
      ..devicePixelRatio = 1
      ..viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Долгая цитата. ' * 200,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Цитата'));
    await tester.pumpAndSettle();

    expect(find.text('Сохранить'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers an accessible highlight color palette before saving', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Выделить'));
    await tester.tap(find.text('Выделить'));
    await tester.pumpAndSettle();

    expect(find.text('Цвет выделения'), findsOneWidget);
    expect(find.text('Жёлтый'), findsOneWidget);
    expect(find.text('Зелёный'), findsOneWidget);
    await tester.ensureVisible(find.text('Синий'));
    expect(find.bySemanticsLabel('Цвет выделения: Синий'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Цвет выделения: Синий'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    semantics.dispose();
  });

  testWidgets('the speech can be stopped when nothing is selected', (tester) async {
    final tts = _MockFlutterTts();
    when(() => tts.setLanguage(any())).thenAnswer((_) async {});
    when(() => tts.setSpeechRate(any())).thenAnswer((_) async {});
    when(() => tts.speak(any())).thenAnswer((_) async {});
    when(() => tts.pause()).thenAnswer((_) async {});
    when(() => tts.stop()).thenAnswer((_) async {});
    final speech = TtsController.forTesting(() => tts);
    addTearDown(speech.dispose);
    await speech.speak('chapter');

    await tester.pumpWidget(MaterialApp(home: ReaderSpeechBar(ttsController: speech)));
    await tester.tap(find.byTooltip('Пауза'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Продолжить'), findsOneWidget);
    await tester.tap(find.byTooltip('Остановить озвучивание'));
    await tester.pumpAndSettle();
    expect(speech.isPaused, isFalse);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('a note starts empty and keeps the words it is about', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          navigatorObservers: [FlutterSmartDialog.observer],
          builder: FlutterSmartDialog.init(),
          home: Scaffold(
            body: ReaderSelectionToolbar(
              bookId: 'book-1',
              chapterIndex: 0,
              paragraphIndex: 0,
              selectedText: 'Selected text',
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Заметка'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    await tester.enterText(find.byType(TextField), 'My thought');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    final note = await tester.runAsync(() => db.select(db.notes).getSingle());
    expect(note!.content, '«Selected text»\n\nMy thought');
    // The toast goes away by its own timer.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
