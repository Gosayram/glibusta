import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_radius.dart';

/// A titled block of list tiles on one tonal surface.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Semantics(
              // Otherwise the title is read as part of the first tile.
              container: true,
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
              ),
            ),
          ),
          Material(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            clipBehavior: Clip.antiAlias,
            child: Column(
              // Each tile is its own stop for a screen reader.
              children: [for (final child in children) Semantics(container: true, child: child)],
            ),
          ),
        ],
      ),
    );
  }
}
