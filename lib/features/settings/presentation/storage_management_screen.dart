import 'dart:async';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/platform/app_file_storage.dart';
import '../../../core/services/smart_cleanup_service.dart';
import '../../../core/storage/storage_info_model.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import 'settings_group.dart';

class StorageManagementScreen extends ConsumerStatefulWidget {
  const StorageManagementScreen({super.key});

  @override
  ConsumerState<StorageManagementScreen> createState() => _StorageManagementScreenState();
}

class _StorageManagementScreenState extends ConsumerState<StorageManagementScreen> {
  bool _isCleaning = false;

  @override
  Widget build(BuildContext context) {
    final storageAsync = ref.watch(storageInfoProvider);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AdaptiveAppBar(
        title: Text(l10n.storageTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить',
            onPressed: () => ref.invalidate(storageInfoProvider),
          ),
        ],
      ),
      body: storageAsync.when(
        data: (StorageInfoModel info) => ListView(
          children: [
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding:
                    const EdgeInsets.all(16) +
                    EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.storageTotal(info.totalHuman),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final cat in info.categories)
                      _StorageBar(
                        name: cat.name,
                        sizeHuman: cat.sizeHuman,
                        fraction: info.totalBytes > 0 ? cat.sizeBytes / info.totalBytes : 0,
                        color: _colorForIcon(cat.icon, theme),
                      ),
                  ],
                ),
              ),
            ),
            SettingsGroup(
              title: l10n.storageActions,
              children: [
                _ActionTile(
                  icon: Icons.cleaning_services,
                  title: l10n.storageCleanTemp,
                  subtitle: l10n.storageCleanTempSub,
                  onTap: () => _run(_cleanTemp),
                  enabled: !_isCleaning,
                ),
                _ActionTile(
                  icon: Icons.delete_sweep,
                  title: l10n.storageCleanCache,
                  subtitle: l10n.storageCleanCacheSub,
                  onTap: () => _run(_cleanCache),
                  enabled: !_isCleaning,
                ),
                _ActionTile(
                  icon: Icons.find_in_page,
                  title: l10n.storageFindOrphans,
                  subtitle: l10n.storageFindOrphansSub,
                  onTap: () => _run(_findOrphans),
                  enabled: !_isCleaning,
                ),
                _ActionTile(
                  icon: Icons.fitness_center,
                  title: l10n.storageFindHeavy,
                  subtitle: l10n.storageFindHeavySub,
                  onTap: () => _run(_findHeavyBooks),
                  enabled: !_isCleaning,
                ),
                _ActionTile(
                  icon: Icons.image_not_supported,
                  title: l10n.storageCleanCatalogCovers,
                  subtitle: l10n.storageCleanCatalogCoversSub,
                  onTap: () => _run(_cleanCatalogCovers),
                  enabled: !_isCleaning,
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => Center(child: Text('Ошибка: $e')),
      ),
    );
  }

  Color _colorForIcon(String icon, ThemeData theme) {
    switch (icon) {
      case 'database':
        return theme.colorScheme.primary;
      case 'book':
        return theme.colorScheme.secondary;
      case 'image':
        return theme.colorScheme.tertiary;
      case 'catalog':
        return theme.colorScheme.tertiary;
      case 'cache':
        return theme.colorScheme.secondary;
      case 'temp':
        return theme.colorScheme.outline;
      case 'download':
        return theme.colorScheme.primary;
      default:
        return theme.colorScheme.primary;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _isCleaning = true);
    try {
      await action();
    } on Object catch (e) {
      AppLogger().warning('Storage action failed: $e', name: 'Storage', error: e);
      unawaited(SmartDialog.showToast('Не получилось: $e'));
    } finally {
      if (mounted) setState(() => _isCleaning = false);
    }
  }

  Future<void> _cleanTemp() async {
    final cleanup = ref.read(smartCleanupServiceProvider);
    final (count, bytes) = await cleanup.cleanupTempFiles();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    unawaited(SmartDialog.showToast(l10n.storageTempCleaned(count, formatBytes(bytes))));
    ref.invalidate(storageInfoProvider);
  }

  Future<void> _cleanCache() async {
    final storage = AppFileStorageImpl();
    final cacheDir = (await storage.cacheDir()).path;
    final cleanup = ref.read(smartCleanupServiceProvider);
    final count = await cleanup.cleanupCacheFiles(cacheDir);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    unawaited(SmartDialog.showToast(l10n.storageCacheCleaned(count)));
    ref.invalidate(storageInfoProvider);
  }

  Future<void> _findOrphans() async {
    final storage = AppFileStorageImpl();
    final booksDir = (await storage.booksDir()).path;
    final cleanup = ref.read(smartCleanupServiceProvider);
    final orphans = await cleanup.findOrphanFiles(booksDir);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (orphans.isEmpty) {
      unawaited(SmartDialog.showToast(l10n.storageNoOrphans));
    } else {
      final delete = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text('Лишние файлы (${orphans.length})'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: orphans.length,
              itemBuilder: (_, int i) => ListTile(
                dense: true,
                title: Text(
                  orphans[i].split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(orphans[i], maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Удалить навсегда'),
            ),
          ],
        ),
      );
      if (delete != true) return;
      final (count, bytes) = await cleanup.deleteOrphanFiles(booksDir, orphans);
      unawaited(
        SmartDialog.showToast(
          'Удалено файлов: $count из ${orphans.length} (${formatBytes(bytes)})',
        ),
      );
      if (mounted) ref.invalidate(storageInfoProvider);
    }
  }

  Future<void> _findHeavyBooks() async {
    final cleanup = ref.read(smartCleanupServiceProvider);
    final heavy = await cleanup.findHeavyBooks();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (heavy.isEmpty) {
      unawaited(SmartDialog.showToast(l10n.storageNoHeavy));
    } else {
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text('Тяжёлые книги (${heavy.length})'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: heavy.length,
              itemBuilder: (_, int i) => ListTile(
                dense: true,
                title: Text(heavy[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(heavy[i].sizeHuman),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть')),
          ],
        ),
      );
    }
  }

  Future<void> _cleanCatalogCovers() async {
    await DefaultCacheManager().emptyCache();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    unawaited(SmartDialog.showToast(l10n.storageCatalogCoversCleaned));
    ref.invalidate(storageInfoProvider);
  }
}

class _StorageBar extends StatelessWidget {
  const _StorageBar({
    required this.name,
    required this.sizeHuman,
    required this.fraction,
    required this.color,
  });

  final String name;
  final String sizeHuman;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text(name, style: const TextStyle(fontSize: 13))),
              Text(sizeHuman, style: const TextStyle(fontSize: 12)),
            ],
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              backgroundColor: color.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(color),
              minHeight: 8,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: enabled ? onTap : null,
      enabled: enabled,
    );
  }
}
