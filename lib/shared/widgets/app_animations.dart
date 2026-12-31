import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

/// Extension methods for applying reusable animation presets.
///
/// Usage:
/// ```dart
/// widget.animate().fadeIn().slideX();
/// // or with presets:
/// widget.animate().bookCardTransition();
/// ```
extension AppAnimationsExt on Animate {
  /// Book card appearing in a horizontal or vertical list.
  Animate bookCardTransition() => fadeIn(duration: 300.ms).slideX(begin: 0.05, duration: 300.ms);

  /// List tile (bookmark, note, quote, series) appearing.
  Animate listTileTransition() => fadeIn(duration: 300.ms).slideX(begin: 0.03, duration: 300.ms);

  /// Book card in a series detail grid.
  Animate seriesBookCardTransition() => fadeIn(
    duration: 400.ms,
  ).scale(begin: const Offset(0.95, 0.95), duration: 400.ms);

  /// Entire content block fading in (book details page).
  Animate contentFadeIn() => fadeIn(duration: 400.ms);

  /// Genre grid card — fast fade for dense grids.
  Animate genreCardFadeIn() => fadeIn(duration: 200.ms);

  /// Author list item — compact fade.
  Animate authorListItemFadeIn() => fadeIn(duration: 250.ms);
}
