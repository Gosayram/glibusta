import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/collections/presentation/collections_screen.dart';
import 'package:glibusta/features/collections/presentation/smart_collections_provider.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget buildTestWidget({List<Collection> collections = const []}) {
    return ProviderScope(
      overrides: [
        userCollectionsProvider.overrideWithValue(AsyncData(collections)),
        smartCollectionsProvider.overrideWithValue(
          const AsyncData([
            SmartCollection(type: SmartCollectionType.reading, books: []),
            SmartCollection(type: SmartCollectionType.toRead, books: []),
          ]),
        ),
      ],
      child: const MaterialApp(
        home: CollectionsScreen(),
      ),
    );
  }

  group('CollectionsScreen', () {
    testWidgets('renders app bar with title', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Коллекции'), findsOneWidget);
    });

    testWidgets('shows "Мои коллекции" section', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Мои коллекции'), findsOneWidget);
    });

    testWidgets('shows "Автоматические" section', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Автоматические'), findsOneWidget);
    });

    testWidgets('shows create collection prompt when empty', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Создать коллекцию'), findsOneWidget);
      expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
    });

    testWidgets('has one way at a time to make a collection', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        buildTestWidget(
          collections: [
            Collection(id: '1', name: 'Любимое', bookIds: const [], createdAt: DateTime(2026)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('Создать коллекцию'), findsNothing);
    });
  });
}
