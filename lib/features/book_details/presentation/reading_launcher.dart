import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/logging/app_logger.dart';
import '../../../shared/models/book.dart';
import '../../reader/data/online_read_service.dart';

/// Opens a book for reading. Downloaded books open immediately; books not in
/// the library are fetched into a temp cache ("read online") and then opened
/// in the native reader. The temp file is cleaned up when the reader closes.
Future<void> startReading(
  BuildContext context,
  WidgetRef ref,
  Book book, {
  required bool isDownloaded,
  List<BookFormat>? availableFormats,
}) async {
  if (isDownloaded) {
    unawaited(context.push('/reader/${book.id}'));
    return;
  }

  final formats = availableFormats ?? book.availableFormats;
  if (formats.isEmpty) {
    unawaited(_toast(context, 'Нет доступных форматов для чтения'));
    return;
  }

  final service = ref.read(onlineReadServiceProvider);
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<double?>(null);
  final cancelled = Completer<void>();
  // The dialog closes by itself only when the user gives up waiting.
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReadLoadingDialog(progress),
    ).then((_) {
      if (!cancelled.isCompleted) cancelled.complete();
    }),
  );

  try {
    await service.prepare(
      book.id,
      formats,
      onCancel: cancelled.future,
      onProgress: (received, total) => progress.value = total > 0 ? received / total : null,
    );
    if (cancelled.isCompleted) return await service.dispose(book.id);
    navigator.pop();
    if (context.mounted) {
      unawaited(context.push('/reader/${book.id}'));
    } else {
      await service.dispose(book.id);
    }
  } on OnlineReadFailure catch (e) {
    if (cancelled.isCompleted) return;
    navigator.pop();
    AppLogger().warning('Online read failed: ${e.message}', name: 'ReadingLauncher');
    if (context.mounted) unawaited(_toast(context, e.message));
  } on Object catch (e, st) {
    if (cancelled.isCompleted) return;
    navigator.pop();
    AppLogger().severe(
      'Online read failed for ${book.id}',
      name: 'ReadingLauncher',
      error: e,
      st: st,
    );
    if (context.mounted) unawaited(_toast(context, 'Не удалось открыть книгу'));
  }
}

Future<void> _toast(BuildContext context, String message) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(SnackBar(content: Text(message)));
}

class _ReadLoadingDialog extends StatelessWidget {
  const _ReadLoadingDialog(this.progress);

  final ValueListenable<double?> progress;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: ValueListenableBuilder(
        valueListenable: progress,
        builder: (_, value, _) => Row(
          children: [
            CircularProgressIndicator(value: value),
            const SizedBox(width: 24),
            Expanded(
              child: Text(
                value == null
                    ? 'Загрузка для чтения…'
                    : 'Загрузка для чтения: ${(value * 100).round()} %',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
      ],
    );
  }
}
