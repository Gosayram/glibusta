import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/adaptive_context.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'low_vision_switch.dart';
import 'settings_group.dart';

/// Everything that is not a daily destination: reading history and settings.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // With a large print the words need the room of the arrow.
    final arrow = context.isCrampedByPrint ? null : const Icon(Icons.chevron_right);

    Widget tile(IconData icon, String title, String subtitle, String route) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: arrow,
      onTap: () => context.push(route),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.moreTitle), automaticallyImplyLeading: false),
      body: ListView(
        padding:
            const EdgeInsets.only(bottom: 24) +
            EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          SettingsGroup(
            title: 'Моё чтение',
            children: [
              tile(Icons.insights, l10n.statisticsTitle, 'Время, скорость и серии дней', '/stats'),
              tile(
                Icons.sticky_note_2_outlined,
                l10n.annotationsTitle,
                'Закладки, заметки и цитаты из книг',
                '/annotations',
              ),
            ],
          ),
          SettingsGroup(
            title: 'Приложение',
            children: [
              const LowVisionSwitch(),
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: Text(l10n.settingsTitle),
                subtitle: const Text('Источник, загрузки, оформление, резервные копии'),
                trailing: arrow,
                onTap: () => context.go('/settings'),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Порядок в библиотеке',
            children: [
              tile(
                Icons.collections_bookmark_outlined,
                l10n.collectionsTitle,
                'Свои подборки книг',
                '/collections',
              ),
              tile(
                Icons.auto_awesome_motion_outlined,
                'Серии',
                'Книги по циклам',
                '/series',
              ),
              tile(Icons.label_outline, l10n.settingsTags, l10n.settingsTagsSub, '/settings/tags'),
              tile(
                Icons.storage_outlined,
                l10n.settingsStorageManagement,
                l10n.settingsStorageManagementSub,
                '/settings/storage',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
