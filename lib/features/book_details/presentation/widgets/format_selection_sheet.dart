import 'package:material_ui/material_ui.dart';

import '../../../../core/formats/format_capability.dart';

class FormatSelectionSheet extends StatelessWidget {
  final String bookTitle;
  final List<BookFormat> formats;

  const FormatSelectionSheet({super.key, required this.bookTitle, required this.formats});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Скачать в формате',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (bookTitle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                bookTitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          const Divider(height: 1),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.5,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: formats.map((format) {
                  final info = _formatInfo(format);
                  final cap = format.capability;
                  final warning = format.warningLabel();
                  return ListTile(
                    leading: Icon(info.icon),
                    title: Row(
                      children: [
                        Text(info.label),
                        if (warning != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              cap.label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(info.description, style: theme.textTheme.bodySmall),
                    onTap: () => Navigator.of(context).pop(format),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  _FormatInfo _formatInfo(BookFormat format) {
    switch (format) {
      case BookFormat.fb2:
        return const _FormatInfo(
          Icons.description,
          'FB2',
          'FictionBook 2 — стандарт Флибусты',
        );
      case BookFormat.epub:
        return const _FormatInfo(
          Icons.menu_book,
          'EPUB',
          'Universal Publication — для большинства ридеров',
        );
      case BookFormat.mobi:
        return const _FormatInfo(
          Icons.tablet_mac,
          'MOBI',
          'Mobipocket — для Kindle',
        );
      case BookFormat.azw3:
        return const _FormatInfo(
          Icons.tablet_mac,
          'AZW3',
          'Kindle Format 8 — частичная поддержка',
        );
      case BookFormat.prc:
        return const _FormatInfo(
          Icons.tablet_mac,
          'PRC',
          'Palm/Mobipocket legacy',
        );
      case BookFormat.pdf:
        return const _FormatInfo(
          Icons.picture_as_pdf,
          'PDF',
          'Portable Document — для печати и экрана',
        );
      case BookFormat.txt:
        return const _FormatInfo(
          Icons.text_snippet,
          'TXT',
          'Текстовый файл — универсальный',
        );
      case BookFormat.rtf:
        return const _FormatInfo(
          Icons.article,
          'RTF',
          'Rich Text Format — текст с базовым форматированием',
        );
      case BookFormat.djvu:
        return const _FormatInfo(
          Icons.image,
          'DJVU',
          'DjVu — сканы и документы',
        );
      case BookFormat.docx:
        return const _FormatInfo(
          Icons.description,
          'DOCX',
          'Microsoft Word Document',
        );
      case BookFormat.cbz:
        return const _FormatInfo(
          Icons.book,
          'CBZ',
          'Comic Book ZIP — комиксы',
        );
      case BookFormat.cbr:
        return const _FormatInfo(
          Icons.book,
          'CBR',
          'Comic Book RAR — комиксы',
        );
      case BookFormat.unknown:
        return _FormatInfo(
          Icons.help_outline,
          format.name.toUpperCase(),
          'Неизвестный формат',
        );
    }
  }
}

class _FormatInfo {
  final IconData icon;
  final String label;
  final String description;

  const _FormatInfo(this.icon, this.label, this.description);
}
