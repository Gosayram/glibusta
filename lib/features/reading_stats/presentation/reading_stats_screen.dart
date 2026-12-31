import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/stats_export_service.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../home/presentation/reading_heatmap.dart';
import '../../home/presentation/reading_stats_provider.dart';
import '../../library/data/book_titles_provider.dart';
import '../../reading_goals/data/weekly_reading_goal_progress.dart';
import '../../reading_goals/presentation/reading_goal_dialog.dart';
import '../../reading_goals/presentation/reading_goal_provider.dart';
import '../data/reading_milestones.dart';
import '../data/reading_stats_providers.dart' as rsp;
import '../data/reading_trend.dart';
import '../data/reading_trend_settings.dart';
import 'reading_trend_card.dart';

String _formatSessionDuration(int minutes) {
  if (minutes < 1) return '< 1 мин';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  // No-break spaces keep a number beside its unit.
  if (h == 0) return '$m\u00A0мин';
  return m > 0 ? '$h\u00A0ч $m\u00A0мин' : '$h\u00A0ч';
}

/// Explains the next useful step for an enabled daily reading goal.
String formatDailyGoalProgressMessage({
  required int todayMinutes,
  required int goalMinutes,
}) {
  if (todayMinutes == goalMinutes) return 'Цель выполнена точно';
  return todayMinutes > goalMinutes
      ? 'На ${todayMinutes - goalMinutes} мин больше цели'
      : 'Осталось ${goalMinutes - todayMinutes} мин';
}

class ReadingStatsScreen extends ConsumerWidget {
  const ReadingStatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(readingStatsProvider);
    final bookStatsAsync = ref.watch(rsp.bookStatsListProvider);
    final favGenresAsync = ref.watch(rsp.favoriteGenresProvider);

    return Scaffold(
      appBar: AdaptiveAppBar(
        title: const Text('Статистика'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (String value) => _handleExport(context, ref, value),
            itemBuilder: (BuildContext context) => [
              const PopupMenuItem(value: 'json', child: Text('Экспорт JSON')),
              const PopupMenuItem(value: 'csv', child: Text('Экспорт CSV')),
            ],
          ),
        ],
      ),
      body: statsAsync.when(
        data: (ReadingStats stats) {
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              _StreakBanner(stats: stats),
              const SizedBox(height: 12),
              _GoalCard(
                todayMinutes: stats.todayMinutes,
                thisWeekMinutes: stats.thisWeekMinutes,
              ),
              const SizedBox(height: 12),
              _SummaryCards(stats: stats),
              const SizedBox(height: 12),
              _PaceCard(stats: stats),
              const SizedBox(height: 24),
              _LocalMilestonesCard(stats: stats),
              const SizedBox(height: 24),
              Text(
                'Активность',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ReadingHeatmap(data: stats.heatmapData),
                ),
              ),
              const SizedBox(height: 24),
              _WeeklyGoalChart(readings: stats.heatmapData),
              const SizedBox(height: 24),
              Text(
                'Ритм чтения',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _ReadingTrendCard(readings: stats.heatmapData),
              const SizedBox(height: 24),
              Text(
                'Время чтения',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _ReadingHoursChart(),
              const SizedBox(height: 24),
              if (favGenresAsync.value?.isNotEmpty ?? false) ...[
                Text(
                  'Любимые жанры',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              favGenresAsync.when(
                data: (genres) {
                  if (genres.isEmpty) return const SizedBox.shrink();
                  final maxCount = genres.fold<int>(0, (max, e) => e.value > max ? e.value : max);
                  if (maxCount == 0) return const SizedBox.shrink();
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: genres.map((entry) {
                          final ratio = entry.value / maxCount;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 120,
                                  child: Text(
                                    entry.key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: ratio,
                                      minHeight: 12,
                                      backgroundColor: Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerHighest,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 32,
                                  child: Text(
                                    '${entry.value}',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  );
                },
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 24),
              Text(
                'По книгам',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              bookStatsAsync.when(
                data: (bookStats) {
                  if (bookStats.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Пока нет данных о чтении',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Card(
                    child: Column(
                      children: bookStats.take(10).map((bs) {
                        final bookId = bs.bookId;
                        final title = ref.watch(bookTitlesProvider).value?[bookId];
                        final minutes = bs.totalTime.inMinutes;
                        final hours = minutes ~/ 60;
                        final mins = minutes % 60;
                        final timeStr = hours > 0
                            ? (mins > 0 ? '$hours ч $mins мин' : '$hours ч')
                            : '$mins мин';

                        return ListTile(
                          title: Text(
                            title ?? 'Удалённая книга',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(timeStr),
                          trailing: Text(
                            'Сессий: ${bs.sessionsCount}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          onTap: title == null ? null : () => context.push('/reader/$bookId'),
                        );
                      }).toList(),
                    ),
                  );
                },
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (Object e, _) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Ошибка: $e'),
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              const Text('Не удалось загрузить статистику'),
              const SizedBox(height: 8),
              Text(
                '$e',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleExport(BuildContext context, WidgetRef ref, String format) async {
    try {
      final exportService = ref.read(statsExportServiceProvider);
      if (format == 'json') {
        await exportService.shareJson();
      } else {
        await exportService.shareCsv();
      }
    } on Object catch (e) {
      if (!context.mounted) return;
      unawaited(SmartDialog.showToast('Ошибка экспорта: $e'));
    }
  }
}

class _SummaryCards extends StatelessWidget {
  const _SummaryCards({required this.stats});

  final ReadingStats stats;

  @override
  Widget build(BuildContext context) {
    String time(int minutes) => minutes == 0 ? '—' : _formatMinutes(minutes);
    Widget row(Widget left, Widget right) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Expanded(child: left),
          Expanded(child: right),
        ],
      ),
    );

    return Column(
      spacing: 12,
      children: [
        row(
          _StatCard(label: 'Сегодня', value: time(stats.todayMinutes)),
          _StatCard(
            label: 'Страниц сегодня',
            value: stats.todayPages == 0 ? '—' : '${stats.todayPages}',
          ),
        ),
        row(
          _StatCard(label: 'За неделю', value: time(stats.thisWeekMinutes)),
          _StatCard(label: 'За месяц', value: time(stats.thisMonthMinutes)),
        ),
      ],
    );
  }
}

class _PaceCard extends ConsumerWidget {
  const _PaceCard({required this.stats});

  final ReadingStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionStart = ref.watch(rsp.currentSessionStartProvider);
    ref.watch(rsp.sessionTimerProvider);
    final trendIcon = switch (stats.wpmTrend) {
      WpmTrend.up => Icons.trending_up,
      WpmTrend.down => Icons.trending_down,
      WpmTrend.stable => Icons.trending_flat,
      WpmTrend.unknown => null,
    };

    Widget tile(IconData icon, String title, String value, {IconData? trend}) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      // Under the title: a larger font leaves no room beside it.
      subtitle: Row(
        spacing: 4,
        children: [
          if (trend != null) Icon(trend, size: 18),
          Text(value, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    );

    return Card(
      child: Column(
        children: [
          tile(
            Icons.speed,
            'Средняя скорость',
            stats.averageWpm > 0 ? '${stats.averageWpm.round()} сл/мин' : '—',
            trend: stats.averageWpm > 0 ? trendIcon : null,
          ),
          tile(
            Icons.timeline,
            'Средняя сессия',
            stats.totalSessions == 0 ? '—' : _formatMinutes(stats.avgSessionMinutes.round()),
          ),
          if (sessionStart != null)
            tile(
              Icons.play_circle_outline,
              'Текущая сессия',
              _formatSessionDuration(DateTime.now().difference(sessionStart).inMinutes),
            ),
        ],
      ),
    );
  }
}

String _formatMinutes(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  // No-break spaces keep a number beside its unit.
  if (h == 0) return '$m\u00A0мин';
  return m > 0 ? '$h\u00A0ч $m\u00A0мин' : '$h\u00A0ч';
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(value, style: theme.textTheme.headlineSmall),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalMilestonesCard extends StatelessWidget {
  const _LocalMilestonesCard({required this.stats});

  final ReadingStats stats;

  @override
  Widget build(BuildContext context) {
    final milestones = buildLocalReadingMilestones(
      totalMinutes: stats.totalMinutes,
      totalSessions: stats.totalSessions,
      longestStreak: stats.longestStreak,
    );
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Достижения',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  'Считаются только по сохранённым данным на этом устройстве',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                for (final milestone in milestones) ...[
                  Semantics(
                    label: milestone.title,
                    value:
                        '${milestone.progressLabel}. '
                        '${milestone.isUnlocked ? 'Достигнуто' : 'В процессе'}',
                    child: _MilestoneRow(milestone: milestone),
                  ),
                  if (milestone != milestones.last) const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({required this.milestone});

  final ReadingMilestone milestone;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final unlocked = milestone.isUnlocked;
    final color = unlocked ? colorScheme.primary : colorScheme.onSurfaceVariant;

    return ExcludeSemantics(
      child: Row(
        children: [
          Icon(unlocked ? Icons.workspace_premium_outlined : Icons.flag_outlined, color: color),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(milestone.title, style: Theme.of(context).textTheme.titleSmall),
                Text(
                  milestone.description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: milestone.progress),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              milestone.progressLabel,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingTrendCard extends ConsumerWidget {
  const _ReadingTrendCard({required this.readings});

  final List<DayReading> readings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(readingTrendSettingsProvider);

    return settingsAsync.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (settings) {
        final notifier = ref.read(readingTrendSettingsProvider.notifier);
        if (!settings.isEnabled) {
          return Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.insights_outlined),
              title: const Text('Локальный тренд'),
              subtitle: const Text('Показывать ритм чтения только на этом устройстве'),
              value: false,
              onChanged: (enabled) => notifier.saveSettings(settings.copyWith(isEnabled: enabled)),
            ),
          );
        }

        final trend = buildReadingMinutesTrend(
          readings: readings,
          endingAt: DateTime.now(),
          period: settings.period,
        );
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.insights_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Локальный тренд',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Switch(
                      value: true,
                      onChanged: (enabled) =>
                          notifier.saveSettings(settings.copyWith(isEnabled: enabled)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<ReadingTrendPeriod>(
                  segments: ReadingTrendPeriod.values
                      .map(
                        (period) => ButtonSegment<ReadingTrendPeriod>(
                          value: period,
                          label: FittedBox(fit: BoxFit.scaleDown, child: Text(period.label)),
                        ),
                      )
                      .toList(),
                  selected: {settings.period},
                  onSelectionChanged: (selection) {
                    final period = selection.firstOrNull;
                    if (period != null) {
                      unawaited(notifier.saveSettings(settings.copyWith(period: period)));
                    }
                  },
                ),
                const SizedBox(height: 16),
                ReadingTrendChart(trend: trend),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({
    required this.todayMinutes,
    required this.thisWeekMinutes,
  });

  final int todayMinutes;
  final int thisWeekMinutes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalAsync = ref.watch(readingGoalProvider);

    return goalAsync.when(
      data: (goal) {
        if (!goal.isEnabled) {
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => ReadingGoalDialog.show(context),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.flag_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Установить цель чтения',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Отслеживайте ежедневный прогресс',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (goal.dailyMinutes <= 0) {
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => ReadingGoalDialog.show(context),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.flag_outlined, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Установить цель чтения',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final progress = todayMinutes / goal.dailyMinutes;
        final progressClamped = progress.clamp(0.0, 1.0);
        final isMet = progress >= 1.0;
        final progressMessage = formatDailyGoalProgressMessage(
          todayMinutes: todayMinutes,
          goalMinutes: goal.dailyMinutes,
        );
        final weeklyProgress = calculateWeeklyReadingGoalProgress(
          dailyGoalMinutes: goal.dailyMinutes,
          weekMinutes: thisWeekMinutes,
        );
        final weeklyMessage = formatWeeklyGoalProgressMessage(weeklyProgress);

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => ReadingGoalDialog.show(context),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isMet ? Icons.flag : Icons.flag_outlined,
                        color: isMet
                            ? Theme.of(context).colorScheme.tertiary
                            : Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Цель на сегодня',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isMet)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Выполнено',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onTertiaryContainer,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else
                        Text(
                          '${(progressClamped * 100).round()}%',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: progressClamped,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isMet
                          ? Theme.of(context).colorScheme.tertiary
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(
                        progressMessage,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        goal.displayText,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        weeklyProgress.isComplete
                            ? Icons.calendar_month
                            : Icons.calendar_month_outlined,
                        color: weeklyProgress.isComplete
                            ? Theme.of(context).colorScheme.tertiary
                            : Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ритм за неделю',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '${weeklyProgress.completedMinutes} из ${weeklyProgress.targetMinutes} мин',
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: weeklyProgress.completion,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      weeklyProgress.isComplete
                          ? Theme.of(context).colorScheme.tertiary
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    weeklyMessage,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _ReadingHoursChart extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoursAsync = ref.watch(rsp.readingHoursProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: hoursAsync.when(
          data: (hours) {
            final maxVal = hours.cast<num?>().reduce(
              (a, b) => (a ?? 0) > (b ?? 0) ? a : b,
            );
            if (maxVal == null || maxVal == 0) {
              return const SizedBox(
                height: 60,
                child: Center(child: Text('Нет данных')),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'По часам',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 100,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(24, (i) {
                      final value = hours[i];
                      final ratio = maxVal > 0 ? value / maxVal : 0.0;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: ratio,
                                    child: Container(
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: ratio > 0
                                            ? Theme.of(context).colorScheme.primary.withValues(
                                                alpha: 0.3 + ratio * 0.7,
                                              )
                                            : Colors.transparent,
                                        borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(2),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                '$i',
                                style: TextStyle(
                                  fontSize: 8,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            );
          },
          loading: () => const SizedBox(
            height: 60,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (_, _) => const SizedBox(
            height: 60,
            child: Center(child: Text('Ошибка')),
          ),
        ),
      ),
    );
  }
}

class _StreakBanner extends StatelessWidget {
  const _StreakBanner({required this.stats});

  final ReadingStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = stats.currentStreak > 0;
    final foreground = active ? scheme.onPrimaryContainer : scheme.onSurface;

    return Card(
      margin: EdgeInsets.zero,
      color: active ? scheme.primaryContainer : scheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          spacing: 16,
          children: [
            Icon(Icons.local_fire_department, size: 40, color: foreground),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active ? stats.streakText : 'Начните читать сегодня',
                    style: theme.textTheme.headlineSmall?.copyWith(color: foreground),
                  ),
                  if (stats.longestStreak > stats.currentStreak)
                    Text(
                      'Лучшая серия, дней: ${stats.longestStreak}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyGoalChart extends ConsumerWidget {
  const _WeeklyGoalChart({required this.readings});

  final List<DayReading> readings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalAsync = ref.watch(readingGoalProvider);

    return goalAsync.when(
      data: (goal) {
        if (!goal.isEnabled) return const SizedBox.shrink();

        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final dailyMinutesMap = <DateTime, int>{};
        for (final r in readings) {
          final day = DateTime(r.date.year, r.date.month, r.date.day);
          dailyMinutesMap[day] = (dailyMinutesMap[day] ?? 0) + r.minutes;
        }

        final days = List<int>.generate(7, (i) {
          final day = DateTime(now.year, now.month, now.day - 6 + i);
          return dailyMinutesMap[day] ?? 0;
        });
        final maxMinutes = days.cast<int>().fold<int>(0, (a, b) => b > a ? b : a);
        final dayLabels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Прогресс за неделю',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 80,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(7, (i) {
                      final minutes = days[i];
                      final metGoal = minutes >= goal.dailyMinutes;
                      final ratio = maxMinutes > 0 ? minutes / maxMinutes : 0.0;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: ratio,
                                    widthFactor: 1,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: metGoal
                                            ? Theme.of(context).colorScheme.tertiary
                                            : Theme.of(context).colorScheme.surfaceContainerHighest,
                                        borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(3),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                dayLabels[(todayStart.weekday - 7 + i) % 7],
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: [
                    for (final (color, label) in [
                      (Theme.of(context).colorScheme.tertiary, 'Цель достигнута'),
                      (Theme.of(context).colorScheme.surfaceContainerHighest, 'Не достигнута'),
                    ])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Container(width: 12, height: 12, color: color),
                          Flexible(
                            child: Text(label, style: Theme.of(context).textTheme.labelSmall),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}
