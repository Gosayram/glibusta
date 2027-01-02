import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../models/book.dart';
import 'whole_words_text.dart';

/// Book-cloth tones, all dark enough for white lettering.
const _palette = [
  Color(0xFF2F4B3C), // forest
  Color(0xFF6B2F35), // oxblood
  Color(0xFF2C3E5C), // navy
  Color(0xFF7A5326), // ochre
  Color(0xFF50375A), // plum
  Color(0xFF2B5559), // petrol
  Color(0xFF5B4636), // umber
  Color(0xFF46505A), // slate
  Color(0xFF5E5A2E), // olive
  Color(0xFF7A3F2B), // brick
];

/// Deterministic color from book [title]. Same title always returns same color.
Color deterministicCoverColor(String title) {
  if (title.isEmpty) return _palette.first;
  final index = title.hashCode.abs() % _palette.length;
  return _palette[index];
}

class BookCoverImage extends StatelessWidget {
  final Book book;
  final double? width;
  final double? height;

  /// Width only: with a height too Flutter stretches the picture to that shape.
  final int? memCacheWidth;
  final BoxFit fit;
  final bool useHero;

  const BookCoverImage({
    super.key,
    required this.book,
    this.width,
    this.height,
    this.memCacheWidth,
    this.fit = BoxFit.cover,
    this.useHero = true,
  });

  @override
  Widget build(BuildContext context) {
    // Priority: local coverPath > HTTP coverUrl > data: URI > placeholder
    if (book.coverPath != null && book.coverPath!.isNotEmpty) {
      final file = File(book.coverPath!);
      final placeholder = _buildPlaceholder(context);
      final cacheW =
          memCacheWidth ??
          (width != null
              ? (width! * MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0)).round()
              : null);

      final imageWidget = Stack(
        fit: StackFit.expand,
        children: [
          placeholder,
          Image.file(
            file,
            width: width,
            height: height,
            fit: fit,
            cacheWidth: cacheW,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ],
      );
      return useHero ? Hero(tag: 'book_cover_${book.id}', child: imageWidget) : imageWidget;
    }

    // coverUrl: only valid for HTTP(S) URLs — skip data: URIs
    final isHttpUrl =
        book.coverUrl != null &&
        book.coverUrl!.isNotEmpty &&
        (book.coverUrl!.startsWith('http://') || book.coverUrl!.startsWith('https://'));

    if (!isHttpUrl) {
      return _buildPlaceholder(context);
    }

    final placeholder = _buildPlaceholder(context);
    final cacheW =
        memCacheWidth ??
        (width != null
            ? (width! * MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0)).round()
            : null);

    final imageWidget = Stack(
      fit: StackFit.expand,
      children: [
        placeholder,
        CachedNetworkImage(
          imageUrl: book.coverUrl!,
          width: width,
          height: height,
          fit: fit,
          memCacheWidth: cacheW,
          placeholder: (context, url) => const SizedBox.shrink(),
          errorWidget: (context, url, error) => const SizedBox.shrink(),
        ),
      ],
    );

    if (useHero) {
      return Hero(
        tag: 'book_cover_${book.id}',
        child: imageWidget,
      );
    }
    return imageWidget;
  }

  Widget _buildPlaceholder(BuildContext context) {
    // A title may begin with a quotation mark.
    final letter =
        RegExp(r'[\p{L}\p{N}]', unicode: true).firstMatch(book.title)?[0]?.toUpperCase() ?? '?';

    return Container(
      width: width,
      height: height,
      color: deterministicCoverColor(book.title),
      // The light falls from the left, a fold runs along the spine.
      foregroundDecoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0x33000000), Color(0x1FFFFFFF), Color(0x00FFFFFF), Color(0x26000000)],
          stops: [0.035, 0.05, 0.12, 1],
        ),
      ),
      // The card around the cover already reads the title out.
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const style = TextStyle(
              fontFamily: 'Literata',
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.2,
              letterSpacing: 0, // or the theme adds its own and the measured word breaks
            );
            final coverWidth = constraints.maxWidth;
            if (!coverWidth.isFinite || coverWidth < 88) {
              return Center(
                child: Text(letter, style: style.copyWith(fontSize: 22)),
              );
            }
            final baseSize = (coverWidth * 0.115).clamp(12.0, 22.0);
            // The longest word has to fit, or it is broken in the middle; so is a
            // line held together by non-breaking spaces.
            final fullTitle = book.title.replaceAll('\u00A0', ' ');
            // "Книга [с иллюстрациями]": the note is under the cover, not on it.
            final shortTitle = fullTitle.replaceAll(RegExp(r'\s*\[[^\]]*\]'), '').trim();
            final title = shortTitle.isEmpty ? fullTitle : shortTitle;
            double fitted(String text, TextStyle style) => fittingFontSize(
              text.replaceAll('-', '- '),
              style,
              coverWidth * 0.8,
              TextScaler.noScaling,
            ).clamp(7, style.fontSize!);
            final titleStyle = style.copyWith(fontSize: baseSize);
            final authorStyle = style.copyWith(
              fontSize: (coverWidth * 0.075).clamp(10, 14),
              fontWeight: FontWeight.w400,
            );
            return Padding(
              padding: EdgeInsets.all(coverWidth * 0.1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: Text(
                            title.isNotEmpty ? title : 'Без названия',
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                            textScaler: TextScaler.noScaling,
                            style: titleStyle.copyWith(fontSize: fitted(title, titleStyle)),
                          ),
                        ),
                        Container(
                          width: coverWidth * 0.18,
                          height: 2,
                          margin: EdgeInsets.symmetric(vertical: coverWidth * 0.06),
                          color: Colors.white54,
                        ),
                      ],
                    ),
                  ),
                  if (book.displayAuthor.isNotEmpty)
                    Text(
                      book.displayAuthor,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: authorStyle.copyWith(
                        fontSize: fitted(book.displayAuthor, authorStyle),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
