import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for a page of a PDF or DjVu document; null when the reader changed their mind.
Future<int?> showGoToPageDialog(
  BuildContext context, {
  required int currentPage,
  required int pageCount,
}) => showDialog<int>(
  context: context,
  builder: (_) => _GoToPageDialog(currentPage: currentPage, pageCount: pageCount),
);

class _GoToPageDialog extends StatefulWidget {
  const _GoToPageDialog({required this.currentPage, required this.pageCount});

  final int currentPage;
  final int pageCount;

  @override
  State<_GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<_GoToPageDialog> {
  late final _controller = TextEditingController(text: '${widget.currentPage}')
    ..selection = TextSelection(baseOffset: 0, extentOffset: '${widget.currentPage}'.length);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final page = int.tryParse(_controller.text);
    if (page != null && page >= 1 && page <= widget.pageCount) {
      Navigator.pop(context, page);
    } else {
      setState(() => _error = 'Введите число от 1 до ${widget.pageCount}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Перейти к странице'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textInputAction: TextInputAction.go,
        autofocus: true,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Страница, 1–${widget.pageCount}',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        FilledButton(onPressed: _submit, child: const Text('Перейти')),
      ],
    );
  }
}
