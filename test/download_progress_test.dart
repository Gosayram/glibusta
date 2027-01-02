import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/database/app_database.dart';
import 'package:glibusta/features/book_details/presentation/book_details_providers.dart';
import 'package:glibusta/features/book_details/presentation/widgets/bottom_action_bar.dart';
import 'package:glibusta/features/downloads/presentation/download_queue.dart';
import 'package:glibusta/features/search/data/flibusta_models.dart';
import 'package:glibusta/shared/models/book.dart';
import 'package:glibusta/shared/models/download_task.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (total, label) in [(200, '25 %'), (null, 'Загрузка…')]) {
    testWidgets('the page of a book being loaded shows $label', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final book = const SearchBookItem(id: '1', name: 'Dracula').toBook();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            savedBookProvider('1').overrideWith((_) => Stream.value(null)),
            bookDownloadStateProvider(
              '1',
            ).overrideWith((_) => Stream.value(BookDownloadState.downloading)),
            activeDownloadsProvider.overrideWith(
              (_) => Stream.value([
                DownloadTask(
                  id: 't',
                  bookId: '1',
                  format: BookFormat.fb2,
                  sourceUrl: '',
                  targetPath: null,
                  status: DownloadStatus.running,
                  downloadedBytes: 50,
                  totalBytes: total,
                ),
              ]),
            ),
          ],
          child: MaterialApp(
            home: BottomActionBar(
              book: book,
              details: BookDetails(
                book: book,
                description: null,
                availableFormats: const [BookFormat.fb2],
                downloadUrls: const [],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text(label), findsOneWidget);
    });
  }
}
