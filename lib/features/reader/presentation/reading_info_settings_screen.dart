import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/adaptive_app_bar.dart';
import '../data/reading_info_formatter.dart';
import '../data/reading_info_model.dart';
import 'reading_info_provider.dart';

class ReadingInfoSettingsScreen extends ConsumerWidget {
  const ReadingInfoSettingsScreen({super.key, this.bookId});

  final String? bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch<ReadingInfoModel>(readingInfoProvider);

    return Scaffold(
      appBar: AdaptiveAppBar(
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Строки у края')),
        actions: [
          IconButton(
            icon: const Icon(Icons.restore),
            tooltip: 'Сбросить',
            onPressed: () => ref.read<ReadingInfoNotifier>(readingInfoProvider.notifier).reset(),
          ),
        ],
      ),
      body: ListView(
        padding:
            const EdgeInsets.all(16) +
            EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          const _SectionHeader(title: 'Сверху'),
          _SlotPicker(
            label: 'Слева',
            value: config.headerLeft,
            onChanged: (InfoSlotMode mode) => ref
                .read<ReadingInfoNotifier>(readingInfoProvider.notifier)
                .update((s) => s.copyWith(headerLeft: mode)),
          ),
          _SlotPicker(
            label: 'По центру',
            value: config.headerCenter,
            onChanged: (InfoSlotMode mode) => ref
                .read<ReadingInfoNotifier>(readingInfoProvider.notifier)
                .update((s) => s.copyWith(headerCenter: mode)),
          ),
          _SlotPicker(
            label: 'Справа',
            value: config.headerRight,
            onChanged: (InfoSlotMode mode) => ref
                .read<ReadingInfoNotifier>(readingInfoProvider.notifier)
                .update((s) => s.copyWith(headerRight: mode)),
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Снизу'),
          _SlotPicker(
            label: 'Слева',
            value: config.footerLeft,
            onChanged: (InfoSlotMode mode) => ref
                .read<ReadingInfoNotifier>(readingInfoProvider.notifier)
                .update((s) => s.copyWith(footerLeft: mode)),
          ),
          _SlotPicker(
            label: 'По центру',
            value: config.footerCenter,
            onChanged: (InfoSlotMode mode) => ref
                .read<ReadingInfoNotifier>(readingInfoProvider.notifier)
                .update((s) => s.copyWith(footerCenter: mode)),
          ),
          _SlotPicker(
            label: 'Справа',
            value: config.footerRight,
            onChanged: (InfoSlotMode mode) => ref
                .read<ReadingInfoNotifier>(readingInfoProvider.notifier)
                .update((s) => s.copyWith(footerRight: mode)),
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Вид'),
          ListTile(
            title: const Text('Размер шрифта'),
            subtitle: Slider(
              value: config.fontSize,
              min: 10,
              max: 40,
              divisions: 9,
              label: config.fontSize.toStringAsFixed(0),
              onChanged: (double value) =>
                  ref.read<ReadingInfoNotifier>(readingInfoProvider.notifier).updateFontSize(value),
            ),
          ),
          ListTile(
            title: const Text('Отступ'),
            subtitle: Slider(
              value: config.margin,
              min: 4,
              max: 40,
              divisions: 9,
              label: config.margin.toStringAsFixed(0),
              onChanged: (double value) =>
                  ref.read<ReadingInfoNotifier>(readingInfoProvider.notifier).updateMargin(value),
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Пример'),
          _PreviewWidget(config: config),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SlotPicker extends StatelessWidget {
  const _SlotPicker({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final InfoSlotMode value;
  final ValueChanged<InfoSlotMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: DropdownButtonFormField<InfoSlotMode>(
        decoration: InputDecoration(labelText: label),
        isExpanded: true,
        initialValue: value,
        items: InfoSlotMode.values.map((InfoSlotMode mode) {
          return DropdownMenuItem<InfoSlotMode>(
            value: mode,
            child: Text(_modeLabel(mode)),
          );
        }).toList(),
        onChanged: (InfoSlotMode? mode) {
          if (mode != null) onChanged(mode);
        },
      ),
    );
  }

  String _modeLabel(InfoSlotMode mode) {
    switch (mode) {
      case InfoSlotMode.none:
        return 'Пусто';
      case InfoSlotMode.chapterTitle:
        return 'Название главы';
      case InfoSlotMode.chapterProgress:
        return 'Процент книги';
      case InfoSlotMode.bookProgress:
        return 'Номер главы';
      case InfoSlotMode.battery:
        return 'Заряд';
      case InfoSlotMode.time:
        return 'Время';
      case InfoSlotMode.batteryAndTime:
        return 'Заряд и время';
      case InfoSlotMode.remainingChapter:
        return 'Осталось в главе';
      case InfoSlotMode.remainingBook:
        return 'Осталось в книге';
      case InfoSlotMode.wpm:
        return 'Скорость чтения';
      case InfoSlotMode.sessionTime:
        return 'Время за чтением';
      case InfoSlotMode.streak:
        return 'Серия дней';
      case InfoSlotMode.todayTime:
        return 'Сегодня мин';
    }
  }
}

class _PreviewWidget extends StatelessWidget {
  const _PreviewWidget({required this.config});

  final ReadingInfoModel config;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textStyle = TextStyle(
      fontSize: config.fontSize,
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Container(
      padding: EdgeInsets.all(config.margin),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _buildPreviewSlot(config.headerLeft, textStyle)),
              Expanded(child: _buildPreviewSlot(config.headerCenter, textStyle)),
              Expanded(child: _buildPreviewSlot(config.headerRight, textStyle)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 100,
            alignment: Alignment.center,
            child: Text(
              'Текст книги',
              style: theme.textTheme.bodyLarge,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _buildPreviewSlot(config.footerLeft, textStyle)),
              Expanded(child: _buildPreviewSlot(config.footerCenter, textStyle)),
              Expanded(child: _buildPreviewSlot(config.footerRight, textStyle)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewSlot(InfoSlotMode mode, TextStyle style) {
    switch (mode) {
      case InfoSlotMode.none:
        return const SizedBox.shrink();
      case InfoSlotMode.chapterTitle:
        return Text('Глава 1', style: style, textAlign: TextAlign.center);
      case InfoSlotMode.chapterProgress:
        return Text('42%', style: style, textAlign: TextAlign.center);
      case InfoSlotMode.bookProgress:
        return Text('Гл. 5 из 12', style: style, textAlign: TextAlign.center);
      case InfoSlotMode.battery:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.battery_full, size: style.fontSize, color: style.color),
            const SizedBox(width: 4),
            Text('85%', style: style),
          ],
        );
      case InfoSlotMode.time:
        return Text('14:30', style: style, textAlign: TextAlign.center);
      case InfoSlotMode.batteryAndTime:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.battery_full, size: style.fontSize, color: style.color),
            const SizedBox(width: 4),
            Text('14:30', style: style),
          ],
        );
      case InfoSlotMode.remainingChapter:
        return Text(
          formatCurrentChapterTimeEstimate(bookMinutesLeft: 95, chaptersRemaining: 3),
          style: style,
          textAlign: TextAlign.center,
        );
      case InfoSlotMode.remainingBook:
        return Text(formatReadingTimeEstimate(95), style: style, textAlign: TextAlign.center);
      case InfoSlotMode.wpm:
        return Text('245 сл/мин', style: style, textAlign: TextAlign.center);
      case InfoSlotMode.sessionTime:
        return Text('12 мин', style: style);
      case InfoSlotMode.streak:
        return Text('🔥 7 дней', style: style);
      case InfoSlotMode.todayTime:
        return Text('23 мин', style: style);
    }
  }
}
