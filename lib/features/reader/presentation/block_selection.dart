import 'dart:math';

import 'package:flutter/widgets.dart';

/// Where a selection begins: the offset counts the letters on the screen, so a
/// bullet or an indent before the text moves it a little.
typedef SelectionPlace = ({int chapter, int block, int offset});

/// Knows which part of its paragraph is selected; the selected text alone does
/// not tell which of two equal words it is.
class BlockSelection extends StatefulWidget {
  const BlockSelection({
    required this.chapter,
    required this.block,
    required this.child,
    super.key,
  });

  final int chapter;
  final int block;
  final Widget child;

  /// The beginning of the selection in the paragraphs under [context].
  static SelectionPlace? startIn(BuildContext context) {
    SelectionPlace? first;
    void visit(Element element) {
      if (element is StatefulElement && element.state is _BlockSelectionState) {
        final place = (element.state as _BlockSelectionState)._place;
        if (place != null &&
            (first == null ||
                place.chapter < first!.chapter ||
                (place.chapter == first!.chapter && place.block < first!.block))) {
          first = place;
        }
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return first;
  }

  @override
  State<BlockSelection> createState() => _BlockSelectionState();
}

class _BlockSelectionState extends State<BlockSelection> {
  final _notifier = SelectionListenerNotifier();

  SelectionPlace? get _place {
    final range = _notifier.registered ? _notifier.selection.range : null;
    if (range == null || range.startOffset == range.endOffset) return null;
    return (
      chapter: widget.chapter,
      block: widget.block,
      offset: min(range.startOffset, range.endOffset),
    );
  }

  @override
  void dispose() {
    _notifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionListener(selectionNotifier: _notifier, child: widget.child);
}
