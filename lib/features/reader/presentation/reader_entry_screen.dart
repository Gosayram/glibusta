import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/fonts/custom_font_helper.dart';
import '../../../core/formats/format_capability.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../library/domain/book_file_repository.dart';
import '../data/online_read_service.dart';
import '../data/parsers/format_detector.dart';
import '../data/reader_colors.dart';
import '../domain/reader.dart';
import 'color_preset_provider.dart';
import 'djvu_reader_screen.dart';
import 'pdf_reader_screen.dart';
import 'reader_providers.dart';
import 'reader_screen.dart';

/// Resolves the local file path for a book: an online-read temp copy (via the
/// registry) takes precedence, then the downloads table, then saved books. Asked
/// again on every opening: the file may have been added or deleted since.
final readerFilePathProvider = FutureProvider.autoDispose
    .family<({String path, bool exists, String bookId}), String>(
      (ref, bookId) async {
        // Pages are laid out with the reader's own font from the start.
        if (ReaderFont.activeCustomFontFamily == null) await CustomFontHelper.loadSaved();
        final path = await ref.watch(bookFileRepositoryProvider).getFilePath(bookId);
        final exists = path != null && path.isNotEmpty && await File(path).exists();
        // A download from a catalogue has the id of its source; progress and notes
        // belong to the library book with the same file.
        final books = ref.watch(databaseProvider).bookDao;
        final libraryId = exists && await books.getBookById(bookId) == null
            ? await books.getBookIdByPath(path)
            : null;
        return (path: path ?? '', exists: exists, bookId: libraryId ?? bookId);
      },
    );

class ReaderEntryScreen extends ConsumerStatefulWidget {
  const ReaderEntryScreen({super.key, required this.bookId, this.initialPosition});

  final String bookId;
  final ReaderPosition? initialPosition;

  @override
  ConsumerState<ReaderEntryScreen> createState() => _ReaderEntryScreenState();
}

class _ReaderEntryScreenState extends ConsumerState<ReaderEntryScreen> {
  // Captured up front: ref is already disposed when State.dispose runs.
  late final OnlineReadService _onlineReadService;

  @override
  void initState() {
    super.initState();
    _onlineReadService = ref.read(onlineReadServiceProvider);
  }

  @override
  void dispose() {
    // Clean up an online-read temp file, if this session used one. A no-op for
    // books opened from the library downloads.
    unawaited(
      _onlineReadService.dispose(widget.bookId).catchError((Object _) {}),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fileAsync = ref.watch(readerFilePathProvider(widget.bookId));
    return fileAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => _ReaderOpenError(message: error.toString()),
      data: (data) {
        if (data.path.isEmpty) {
          return const _ReaderOpenError(message: 'Путь к файлу не указан');
        }
        if (!data.exists) {
          return const _ReaderOpenError(
            message:
                'Файл книги не найден. Добавьте его снова — закладки и место чтения сохранятся.',
          );
        }

        final format = detectBookFormat(data.path);
        if (format == BookFormat.pdf) {
          return DocumentPageKeeper(
            bookId: data.bookId,
            builder: (page, onPageShown) => PdfReaderScreen(
              filePath: data.path,
              initialPage: page,
              onPageShown: onPageShown,
            ),
          );
        }
        if (format == BookFormat.djvu) {
          return DocumentPageKeeper(
            bookId: data.bookId,
            builder: (page, onPageShown) => DjvuReaderScreen(
              filePath: data.path,
              initialPage: page,
              onPageShown: onPageShown,
            ),
          );
        }
        if (format.canReadInApp) {
          return ReaderPanelTheme(
            child: ReaderScreen(bookId: data.bookId, initialPosition: widget.initialPosition),
          );
        }
        return const _ReaderOpenError(message: 'Формат не поддерживается');
      },
    );
  }
}

/// Sheets and dialogs over a dark page are dark in a light app too: a white one
/// blinds at night. They take the theme from above the reader when they open.
class ReaderPanelTheme extends ConsumerWidget {
  const ReaderPanelTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (theme, presetId, eink) = ref.watch(
      readerSettingsProvider.select((s) => (s.theme, s.activeColorPresetId, s.eink)),
    );
    final preset = ref
        .watch(colorPresetListProvider)
        .value
        ?.where((preset) => preset.id == presetId)
        .firstOrNull;
    final page =
        preset?.backgroundColor ??
        // "System" follows the app, so there is nothing to change.
        (theme == ReaderTheme.system ? null : ReaderColors.forTheme(theme).scaffold);
    final dark =
        !eink &&
        page != null &&
        ThemeData.estimateBrightnessForColor(page) == Brightness.dark &&
        Theme.of(context).brightness == Brightness.light;
    // The app's own dark theme, with its dynamic colours and contrast.
    final darkTheme = dark ? context.findAncestorWidgetOfExactType<MaterialApp>()?.darkTheme : null;
    return Theme(data: darkTheme ?? Theme.of(context), child: child);
  }
}

/// Opens a PDF or DjVu at the page where it was left and saves the shown page.
class DocumentPageKeeper extends ConsumerStatefulWidget {
  const DocumentPageKeeper({super.key, required this.bookId, required this.builder});

  final String bookId;
  final Widget Function(int initialPage, void Function(int page, int pageCount) onPageShown)
  builder;

  @override
  ConsumerState<DocumentPageKeeper> createState() => _DocumentPageKeeperState();
}

class _DocumentPageKeeperState extends ConsumerState<DocumentPageKeeper> {
  late final _books = ref.read(databaseProvider).bookDao;
  late final _progress = _books.getReadingProgress(widget.bookId);
  Timer? _saveTimer;
  (int, int)? _unsaved;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      readerSettingsProvider.select((settings) => settings.keepScreenAwake),
      (_, keepAwake) => unawaited(WakelockPlus.toggle(enable: keepAwake)),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable());
    _save();
    super.dispose();
  }

  void _onPageShown(int page, int pageCount) {
    if (pageCount <= 0) return;
    _unsaved = (page, pageCount);
    // Pages flying by are not worth a write.
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _save);
  }

  void _save() {
    _saveTimer?.cancel();
    final unsaved = _unsaved;
    if (unsaved == null) return;
    _unsaved = null;
    final (page, pageCount) = unsaved;
    unawaited(
      _books
          .upsertReadingProgress(
            ReadingProgressCompanion.insert(
              bookId: widget.bookId,
              currentPosition: Value(page - 1),
              chapterIndex: Value(page - 1),
              progressPercent: Value(page / pageCount),
              totalPages: Value(pageCount),
              lastRead: Value(DateTime.now()),
              updatedAt: Value(DateTime.now()),
            ),
          )
          .then(
            (_) {},
            onError: (Object e) =>
                AppLogger().warning('Page is not saved: $e', name: 'Reader', error: e),
          ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _progress,
    builder: (context, snapshot) => snapshot.connectionState != ConnectionState.done
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : widget.builder((snapshot.data?.chapterIndex ?? 0) + 1, _onPageShown),
  );
}

class _ReaderOpenError extends StatelessWidget {
  const _ReaderOpenError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    AppLogger().warning('Reader open error: $message', name: 'Reader');
    return Scaffold(
      appBar: const AdaptiveAppBar(title: Text('Открытие книги')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
