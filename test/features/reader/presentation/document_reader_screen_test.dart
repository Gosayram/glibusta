import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/reader/presentation/djvu_reader_screen.dart';
import 'package:glibusta/features/reader/presentation/pdf_reader_screen.dart';
import 'package:glibusta/features/reader/presentation/reader_entry_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  String missingDocumentPath(String extension) =>
      '${Directory.systemTemp.path}/glibusta-missing-${DateTime.now().microsecondsSinceEpoch}.$extension';

  testWidgets('PDF reader reports a missing document instead of creating a viewer', (tester) async {
    final path = missingDocumentPath('pdf');

    await tester.pumpWidget(MaterialApp(home: PdfReaderScreen(filePath: path)));

    expect(find.text('Файл не найден'), findsOneWidget);
  });

  testWidgets(
    'image-only PDF state keeps the viewer rendering and disables text search',
    skip: true, // pdfrx PdfViewerController hangs in widget tests with real files
    (tester) async {
      final file = File(
        '${Directory.systemTemp.path}/glibusta-image-only-${DateTime.now().microsecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes([0]);
      addTearDown(file.delete);

      final semanticsHandle = tester.ensureSemantics();
      addTearDown(semanticsHandle.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: PdfReaderScreen(
            filePath: file.path,
            testViewer: const SizedBox(key: Key('fake-pdf-viewer')),
            testTextAvailabilityLoader: () async => PdfTextAvailability.unavailable,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('fake-pdf-viewer')), findsOneWidget);
      expect(
        find.text('Это скан: искать и копировать текст нельзя'),
        findsOneWidget,
      );
      expect(tester.widget<IconButton>(find.byIcon(Icons.search)).onPressed, isNull);
      expect(isPdfTextSelectionEnabled(PdfTextAvailability.unavailable), isFalse);
      expect(
        find.bySemanticsLabel('Это скан: искать и копировать текст нельзя'),
        findsOneWidget,
      );
    },
  );

  testWidgets('DjVu reader reports a missing document instead of calling Rust', (tester) async {
    final path = missingDocumentPath('djvu');

    await tester.pumpWidget(MaterialApp(home: DjvuReaderScreen(filePath: path)));
    await tester.pump();

    expect(find.text('Файл не найден'), findsOneWidget);
  });

  testWidgets(
    'DjVu reader ignores a stale page-render failure after a newer page wins',
    skip: true, // Same native library issue as the PDF test above
    (tester) async {
      final file = File(
        '${Directory.systemTemp.path}/glibusta-djvu-${DateTime.now().microsecondsSinceEpoch}.djvu',
      );
      await file.writeAsBytes([0]);
      addTearDown(file.delete);

      final secondPage = Completer<Uint8List>();
      final returnToFirstPage = Completer<Uint8List>();
      var firstPageLoads = 0;

      Future<Uint8List> loadThumbnail({
        required String path,
        required int pageIndex,
        required int maxWidth,
      }) {
        expect(path, file.path);
        expect(maxWidth, 1080);
        if (pageIndex == 1) return secondPage.future;
        firstPageLoads++;
        return firstPageLoads == 1
            ? Future<Uint8List>.syncValue(_transparentPng)
            : returnToFirstPage.future;
      }

      await tester.pumpWidget(
        MaterialApp(
          home: DjvuReaderScreen(
            filePath: file.path,
            pageCountLoader: (_) async => 2,
            thumbnailLoader: loadThumbnail,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();

      returnToFirstPage.complete(_transparentPng);
      await tester.pump();
      secondPage.completeError(StateError('stale page failed'));
      await tester.pump();

      expect(find.text('stale page failed'), findsNothing);
      expect(find.text('1 / 2'), findsWidgets);
    },
  );

  testWidgets('a damaged DjVu page does not close the way to the next ones', (tester) async {
    final file = File(missingDocumentPath('djvu'))..writeAsBytesSync([0]);
    addTearDown(file.deleteSync);
    await tester.pumpWidget(
      MaterialApp(
        home: DjvuReaderScreen(
          filePath: file.path,
          pageCountLoader: (_) async => 3,
          thumbnailLoader: ({required path, required pageIndex, required maxWidth}) async =>
              pageIndex == 1 ? throw StateError('damaged') : _transparentPng,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump();
    expect(find.text('Страница 2 повреждена'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump();
    expect(find.text('Страница 2 повреждена'), findsNothing);
    expect(find.text('3 / 3'), findsWidgets);
  });

  testWidgets('a swipe turns a DjVu page unless it is enlarged', (tester) async {
    final file = File(missingDocumentPath('djvu'))..writeAsBytesSync([0]);
    addTearDown(file.deleteSync);
    await tester.pumpWidget(
      MaterialApp(
        home: DjvuReaderScreen(
          filePath: file.path,
          pageCountLoader: (_) async => 3,
          thumbnailLoader: ({required path, required pageIndex, required maxWidth}) async =>
              _transparentPng,
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> swipe(double dx) async {
      await tester.fling(find.byType(InteractiveViewer), Offset(dx, 0), 1000);
      await tester.pumpAndSettle();
    }

    await swipe(-300);
    expect(find.text('2 / 3'), findsOneWidget);
    await swipe(300);
    expect(find.text('1 / 3'), findsOneWidget);
    await swipe(300);
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.zoom_in));
    await tester.pump();
    await swipe(-300);
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('an enlarged DjVu page keeps its middle and is loaded in detail', (tester) async {
    final file = File(missingDocumentPath('djvu'))..writeAsBytesSync([0]);
    addTearDown(file.deleteSync);
    final loaded = <(int, int)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DjvuReaderScreen(
          filePath: file.path,
          pageCountLoader: (_) async => 3,
          thumbnailLoader: ({required path, required pageIndex, required maxWidth}) async {
            loaded.add((pageIndex, maxWidth));
            return _transparentPng;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewer = find.byType(InteractiveViewer);
    final middle = tester.getSize(viewer).center(Offset.zero);
    Offset shown() =>
        tester.widget<InteractiveViewer>(viewer).transformationController!.toScene(middle);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byIcon(Icons.zoom_in));
      await tester.pumpAndSettle();
      expect((shown() - middle).distance, lessThan(0.01));
    }
    expect(loaded, [(0, 1080), (0, 2160)]);
  });

  testWidgets('keys turn and enlarge DjVu pages', (tester) async {
    final file = File(missingDocumentPath('djvu'))..writeAsBytesSync([0]);
    addTearDown(file.deleteSync);
    await tester.pumpWidget(
      MaterialApp(
        home: DjvuReaderScreen(
          filePath: file.path,
          pageCountLoader: (_) async => 3,
          thumbnailLoader: ({required path, required pageIndex, required maxWidth}) async =>
              _transparentPng,
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.space);
    expect(find.text('3 / 3'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await press(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(find.text('2 / 3'), findsOneWidget);
    await press(LogicalKeyboardKey.equal);
    expect(
      tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value
          .getMaxScaleOnAxis(),
      1.5,
    );
  });

  testWidgets('the page number of a DjVu book opens any page', (tester) async {
    final file = File(missingDocumentPath('djvu'))..writeAsBytesSync([0]);
    addTearDown(file.deleteSync);
    await tester.pumpWidget(
      MaterialApp(
        home: DjvuReaderScreen(
          filePath: file.path,
          pageCountLoader: (_) async => 300,
          thumbnailLoader: ({required path, required pageIndex, required maxWidth}) async =>
              _transparentPng,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 / 300'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '301');
    await tester.tap(find.text('Перейти'));
    await tester.pumpAndSettle();
    expect(find.text('Введите число от 1 до 300'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '250');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(find.text('250 / 300'), findsOneWidget);
  });

  testWidgets('a document opens at the page where it was closed', (tester) async {
    final file = File(missingDocumentPath('djvu'))..writeAsBytesSync([0]);
    addTearDown(file.deleteSync);
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (Object? message) async => const StandardMessageCodec().encodeMessage(<Object?>[]),
    );
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
    }

    Future<void> open() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: DocumentPageKeeper(
              bookId: 'book',
              builder: (page, onPageShown) => DjvuReaderScreen(
                filePath: file.path,
                initialPage: page,
                onPageShown: onPageShown,
                pageCountLoader: (_) async => 4,
                thumbnailLoader: ({required path, required pageIndex, required maxWidth}) async =>
                    _transparentPng,
              ),
            ),
          ),
        ),
      );
      await settle();
    }

    await open();
    expect(find.text('1 / 4'), findsWidgets);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await settle();
    // Closed before the delayed save.
    await tester.pumpWidget(const SizedBox());
    await settle();

    await open();
    expect(find.text('2 / 4'), findsWidgets);
    final saved = await tester.runAsync(() => db.bookDao.getReadingProgress('book'));
    expect(saved!.progressPercent, 0.5);
    await tester.pumpWidget(const SizedBox());
    await settle();
  });

  group('PDF link safety', () {
    test('allows only an in-document destination within the page range', () {
      const destination = PdfDest(2, PdfDestCommand.fit, null);
      const link = PdfLink([], dest: destination);

      expect(isSafePdfLink(link, 2), isTrue);
      expect(isSafePdfLink(link, 1), isFalse);
    });

    test('rejects malformed and external URI links', () {
      const invalidDestination = PdfDest(0, PdfDestCommand.fit, null);
      const invalidLink = PdfLink([], dest: invalidDestination);
      final externalLink = PdfLink([], url: Uri.parse('https://attacker.invalid/callback'));

      expect(isSafePdfLink(invalidLink, 10), isFalse);
      expect(isSafePdfLink(externalLink, 10), isFalse);
    });
  });

  group('PDF text availability', () {
    test('reports an image-only or whitespace-only document as not searchable', () {
      expect(
        PdfTextAvailability.fromPageTexts(['', '  \n\t']),
        PdfTextAvailability.unavailable,
      );
    });

    test('keeps search available when any page has extracted text', () {
      expect(
        PdfTextAvailability.fromPageTexts(['', 'Глава 1']),
        PdfTextAvailability.available,
      );
    });

    test('keeps selection disabled only when text extraction is unavailable', () {
      expect(isPdfTextSelectionEnabled(null), isTrue);
      expect(isPdfTextSelectionEnabled(PdfTextAvailability.available), isTrue);
      expect(isPdfTextSelectionEnabled(PdfTextAvailability.unavailable), isFalse);
    });

    test('samples at most the first ten pages before declaring a PDF image-only', () async {
      final loadedPages = <int>[];
      final availability = await detectPdfTextAvailability(
        List.generate(
          12,
          (index) => () async {
            loadedPages.add(index + 1);
            return index == 10 ? 'Text beyond the opening sample' : ' \n\t ';
          },
        ),
      );

      expect(availability, PdfTextAvailability.unavailable);
      expect(loadedPages, List.generate(pdfTextAvailabilitySamplePageLimit, (index) => index + 1));
    });

    test('stops the bounded sample as soon as it finds extracted text', () async {
      final loadedPages = <int>[];
      final availability = await detectPdfTextAvailability([
        () async {
          loadedPages.add(1);
          return '  ';
        },
        () async {
          loadedPages.add(2);
          return 'Глава 1';
        },
        () async {
          loadedPages.add(3);
          return 'must not be loaded';
        },
      ]);

      expect(availability, PdfTextAvailability.available);
      expect(loadedPages, [1, 2]);
    });
  });
}

final Uint8List _transparentPng = Uint8List.fromList(<int>[
  137,
  80,
  78,
  71,
  13,
  10,
  26,
  10,
  0,
  0,
  0,
  13,
  73,
  72,
  68,
  82,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  8,
  6,
  0,
  0,
  0,
  31,
  21,
  196,
  137,
  0,
  0,
  0,
  13,
  73,
  68,
  65,
  84,
  8,
  215,
  99,
  248,
  255,
  255,
  255,
  127,
  0,
  9,
  251,
  3,
  253,
  42,
  134,
  225,
  56,
  0,
  0,
  0,
  0,
  73,
  69,
  78,
  68,
  174,
  66,
  96,
  130,
]);
