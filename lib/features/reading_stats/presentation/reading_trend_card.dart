import 'package:material_ui/material_ui.dart';

import '../../../core/utils/format_utils.dart';
import '../data/reading_trend.dart';

/// A compact local-only visualisation of daily reading time.
class ReadingTrendChart extends StatelessWidget {
  const ReadingTrendChart({
    required this.trend,
    super.key,
  });

  final List<ReadingTrendDay> trend;

  @override
  Widget build(BuildContext context) {
    final maximum = trend.fold<int>(
      0,
      (current, day) => day.minutes > current ? day.minutes : current,
    );
    final total = trend.fold<int>(0, (current, day) => current + day.minutes);
    final activeDays = trend.where((day) => day.minutes > 0).length;
    final activeDaysLabel =
        '$activeDays ${pluralRu(activeDays, 'активный день', 'активных дня', 'активных дней')}';
    final totalHours = total ~/ 60;
    final totalMins = total % 60;
    final totalLabel = totalHours > 0
        ? (totalMins > 0 ? '$totalHours ч $totalMins мин' : '$totalHours ч')
        : '$total мин';

    return Semantics(
      label: 'Ритм чтения: $activeDaysLabel, $total минут за выбранный период',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  totalLabel,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '· $activeDays из ${trend.length} дней с чтением',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 80,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: trend.map((day) {
                  final ratio = maximum == 0 ? 0.0 : day.minutes / maximum;
                  final hasReading = day.minutes > 0;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: ratio,
                          widthFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(2),
                              ),
                              color: hasReading
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.surfaceContainerHighest,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
