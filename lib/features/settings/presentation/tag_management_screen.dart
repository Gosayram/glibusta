import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/tag_service.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';

class TagManagementScreen extends ConsumerStatefulWidget {
  const TagManagementScreen({super.key});

  @override
  ConsumerState<TagManagementScreen> createState() => _TagManagementScreenState();
}

class _TagManagementScreenState extends ConsumerState<TagManagementScreen> {
  @override
  Widget build(BuildContext context) {
    final tagsAsync = ref.watch(allTagsProvider);

    return Scaffold(
      appBar: AdaptiveAppBar(
        title: const Text('Теги'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Новый тег',
            onPressed: () => _showCreateTagDialog(context),
          ),
        ],
      ),
      body: tagsAsync.when(
        data: (tags) {
          if (tags.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.label_outline,
                    size: 64,
                    color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Нет тегов',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonal(
                    onPressed: () => _showCreateTagDialog(context),
                    child: const Text('Создать тег'),
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            itemCount: tags.length,
            itemBuilder: (context, index) {
              final tag = tags[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: _parseColor(tag.color),
                  radius: 12,
                ),
                title: Text(tag.name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, size: 20),
                      tooltip: 'Переименовать тег',
                      onPressed: () => _showEditTagDialog(context, tag),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, size: 20),
                      tooltip: 'Удалить тег',
                      onPressed: () => _confirmDeleteTag(context, tag),
                    ),
                  ],
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Ошибка: $e')),
      ),
    );
  }

  void _showCreateTagDialog(BuildContext context) {
    final nameController = TextEditingController();
    String selectedColor = '#2196F3';
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Новый тег'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Название',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 16),
              _ColorPicker(
                selectedColor: selectedColor,
                onColorSelected: (c) => setDialogState(() => selectedColor = c),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            FilledButton(
              onPressed: () {
                if (nameController.text.trim().isNotEmpty) {
                  unawaited(
                    ref
                        .read(tagServiceProvider)
                        .createTag(
                          nameController.text.trim(),
                          color: selectedColor,
                        ),
                  );
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Создать'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditTagDialog(BuildContext context, Tag tag) {
    final nameController = TextEditingController(text: tag.name);
    String selectedColor = tag.color;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Редактировать тег'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Название',
                ),
              ),
              const SizedBox(height: 16),
              _ColorPicker(
                selectedColor: selectedColor,
                onColorSelected: (c) => setDialogState(() => selectedColor = c),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                unawaited(
                  ref
                      .read(tagServiceProvider)
                      .updateTag(
                        tag.id,
                        name: name.isEmpty ? tag.name : name,
                        color: selectedColor,
                      ),
                );
                Navigator.pop(ctx);
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteTag(BuildContext context, Tag tag) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить тег?'),
        content: Text('Тег "${tag.name}" будет удалён из всех книг.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              unawaited(ref.read(tagServiceProvider).deleteTag(tag.id));
              Navigator.pop(ctx);
            },
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
  }

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceFirst('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } on Object catch (_) {
      return Colors.grey;
    }
  }
}

class _ColorPicker extends StatelessWidget {
  const _ColorPicker({required this.selectedColor, required this.onColorSelected});

  final String selectedColor;
  final ValueChanged<String> onColorSelected;

  static const _colors = {
    '#F44336': 'Красный',
    '#E91E63': 'Розовый',
    '#9C27B0': 'Пурпурный',
    '#673AB7': 'Фиолетовый',
    '#3F51B5': 'Индиго',
    '#2196F3': 'Синий',
    '#03A9F4': 'Голубой',
    '#00BCD4': 'Бирюзовый',
    '#009688': 'Сине-зелёный',
    '#4CAF50': 'Зелёный',
    '#8BC34A': 'Салатовый',
    '#CDDC39': 'Лаймовый',
    '#FFC107': 'Янтарный',
    '#FF9800': 'Оранжевый',
    '#FF5722': 'Тёмно-оранжевый',
    '#795548': 'Коричневый',
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      children: [
        for (final MapEntry(key: hex, value: name) in _colors.entries)
          Semantics(
            button: true,
            selected: hex == selectedColor,
            child: IconButton(
              tooltip: name,
              onPressed: () => onColorSelected(hex),
              icon: _circle(context, Color(int.parse('FF${hex.substring(1)}', radix: 16)), hex),
            ),
          ),
      ],
    );
  }

  Widget _circle(BuildContext context, Color color, String hex) {
    final isSelected = hex == selectedColor;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: isSelected
            ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3)
            : null,
      ),
      child: isSelected
          ? Icon(
              Icons.check,
              size: 16,
              color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            )
          : null,
    );
  }
}
