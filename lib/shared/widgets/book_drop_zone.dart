import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/file_picker_service.dart';

class BookDropZone extends ConsumerWidget {
  final Widget child;
  final void Function(List<String> paths) onBooksDropped;

  const BookDropZone({
    super.key,
    required this.child,
    required this.onBooksDropped,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      // Right click only; the add button does the same for everyone else.
      excludeFromSemantics: true,
      onSecondaryTapUp: (details) => _showImportDialog(context),
      child: child,
    );
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final picker = BookFilePicker();
    final paths = await picker.pickBookFiles();
    if (paths.isNotEmpty) {
      onBooksDropped(paths);
    }
  }
}
