import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A letter of the book: the offset counts the letters on the screen, so a
/// bullet or an indent before the text moves it a little.
typedef TextPlace = ({int chapter, int block, int offset});

/// Marks the paragraph on the screen for [textPlaceAt].
class BlockPlace extends MetaData {
  const BlockPlace({required int chapter, required int block, super.child, super.key})
    : super(metaData: (chapter: chapter, block: block));
}

/// The letter under a finger. The selected text alone does not tell which of
/// two equal words it is.
TextPlace? textPlaceAt(PointerEvent event) {
  final hit = HitTestResult();
  WidgetsBinding.instance.hitTestInView(hit, event.position, event.viewId);
  var offset = 0;
  for (final target in hit.path.map((entry) => entry.target)) {
    if (target is RenderParagraph) {
      offset = target.getPositionForOffset(target.globalToLocal(event.position)).offset;
    } else if (target is RenderMetaData) {
      if (target.metaData case (:final int chapter, :final int block)) {
        return (chapter: chapter, block: block, offset: offset);
      }
    }
  }
  return null;
}
