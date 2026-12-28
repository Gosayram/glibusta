import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/adaptive_app_bar.dart';
import '../data/chapter_split_rule.dart';
import '../data/chapter_split_service.dart';

class ChapterSplitRulesScreen extends ConsumerStatefulWidget {
  const ChapterSplitRulesScreen({super.key});

  @override
  ConsumerState<ChapterSplitRulesScreen> createState() => _ChapterSplitRulesScreenState();
}

class _ChapterSplitRulesScreenState extends ConsumerState<ChapterSplitRulesScreen> {
  late final ChapterSplitService _service;
  final _testController = TextEditingController();
  ChapterSplitRule? _testResult;
  var _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = ref.read(chapterSplitServiceProvider);
    unawaited(_loadRules());
  }

  Future<void> _loadRules() async {
    await _service.load();
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _testController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AdaptiveAppBar(
        title: const Text('Деление на главы'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _isLoading ? null : () => _showAddRuleDialog(context),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const _SectionHeader(title: 'Проверка правила'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _testController,
                          decoration: const InputDecoration(
                            labelText: 'Вставьте кусок текста',
                            hintText: 'Глава 1. Начало\nГлава 2. Конец',
                          ),
                          maxLines: 5,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            FilledButton(
                              onPressed: _testPattern,
                              child: const Text('Проверить'),
                            ),
                            if (_testResult != null) ...[
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Подошло: ${_testResult!.name}',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const _SectionHeader(title: 'Готовые правила'),
                ...ChapterSplitRule.presets.map(
                  (rule) => _RuleTile(
                    rule: rule,
                    onTest: () => _testWithRule(rule),
                  ),
                ),
                const SizedBox(height: 24),
                const _SectionHeader(title: 'Свои правила'),
                ..._service.rules
                    .where((r) => !r.isPreset)
                    .map(
                      (rule) => _RuleTile(
                        rule: rule,
                        onTest: () => _testWithRule(rule),
                        onDelete: () => _deleteRule(rule),
                        onEdit: () => _showEditRuleDialog(context, rule),
                      ),
                    ),
              ],
            ),
    );
  }

  void _testPattern() {
    final text = _testController.text;
    if (text.isEmpty) return;
    setState(() {
      _testResult = _service.detectPattern(text);
    });
  }

  void _testWithRule(ChapterSplitRule rule) {
    final text = _testController.text;
    if (text.isEmpty) return;
    final matches = text.split('\n').where((line) => rule.matchesLine(line.trim())).toList();
    setState(() {
      _testResult = rule;
    });
    unawaited(SmartDialog.showToast('«${rule.name}»: найдено строк ${matches.length}'));
  }

  void _showAddRuleDialog(BuildContext context) {
    final nameController = TextEditingController();
    final patternController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новое правило'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Название',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: patternController,
              decoration: const InputDecoration(
                labelText: 'Шаблон (регулярное выражение)',
                hintText: r'^Chapter\s+\d+',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (nameController.text.isNotEmpty && patternController.text.isNotEmpty) {
                try {
                  RegExp(patternController.text);
                  _service.addRule(
                    ChapterSplitRule(
                      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                      name: nameController.text,
                      pattern: patternController.text,
                    ),
                  );
                  Navigator.pop(ctx);
                  setState(() {});
                } on FormatException {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Это не регулярное выражение')),
                  );
                }
              }
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
  }

  void _showEditRuleDialog(BuildContext context, ChapterSplitRule rule) {
    final nameController = TextEditingController(text: rule.name);
    final patternController = TextEditingController(text: rule.pattern);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Изменить правило'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Название',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: patternController,
              decoration: const InputDecoration(
                labelText: 'Шаблон (регулярное выражение)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (nameController.text.isNotEmpty && patternController.text.isNotEmpty) {
                try {
                  RegExp(patternController.text);
                  _service.updateRule(
                    ChapterSplitRule(
                      id: rule.id,
                      name: nameController.text,
                      pattern: patternController.text,
                      isPreset: rule.isPreset,
                    ),
                  );
                  Navigator.pop(ctx);
                  setState(() {});
                } on FormatException {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Это не регулярное выражение')),
                  );
                }
              }
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  void _deleteRule(ChapterSplitRule rule) {
    _service.deleteRule(rule.id);
    setState(() {});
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

class _RuleTile extends StatelessWidget {
  const _RuleTile({
    required this.rule,
    required this.onTest,
    this.onDelete,
    this.onEdit,
  });

  final ChapterSplitRule rule;
  final VoidCallback onTest;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(rule.name),
        subtitle: Text(
          rule.pattern,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.play_arrow, size: 20),
              onPressed: onTest,
              tooltip: 'Проверить',
            ),
            if (onEdit != null)
              IconButton(
                icon: const Icon(Icons.edit, size: 20),
                onPressed: onEdit,
                tooltip: 'Изменить',
              ),
            if (onDelete != null)
              IconButton(
                icon: const Icon(Icons.delete, size: 20),
                onPressed: onDelete,
                tooltip: 'Удалить',
              ),
          ],
        ),
      ),
    );
  }
}
