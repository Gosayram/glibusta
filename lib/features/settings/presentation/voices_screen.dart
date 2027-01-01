import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/tts_controller.dart';
import '../../../core/speech/voice_catalog.dart';
import '../../../core/speech/voice_pack.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import 'settings_group.dart';

typedef VoicesState = ({
  Set<VoicePack> installed,
  VoiceChoice? choice,
  Map<VoicePack, double> progress,
});

final voiceStoreProvider = Provider<VoiceStore>((ref) => VoiceStore(packs: voiceCatalog));

/// Kept for the whole run of the app: a download goes on when the screen is closed.
final voicesProvider = AsyncNotifierProvider<VoicesNotifier, VoicesState>(VoicesNotifier.new);

class VoicesNotifier extends AsyncNotifier<VoicesState> {
  final _cancels = <VoicePack, CancelToken>{};
  final _progress = <VoicePack, double>{};

  VoiceStore get _store => ref.read(voiceStoreProvider);

  @override
  Future<VoicesState> build() => _read();

  Future<VoicesState> _read() async => (
    installed: {
      for (final pack in _store.packs)
        if (await _store.isInstalled(pack)) pack,
    },
    choice: await _store.choice(),
    progress: {..._progress},
  );

  Future<void> _refresh() async => state = AsyncData(await _read());

  Future<void> select(VoiceChoice? choice) async {
    await _store.select(choice);
    await _refresh();
  }

  Future<void> download(VoicePack pack) async {
    if (_cancels.containsKey(pack)) return;
    final cancel = _cancels[pack] = CancelToken();
    void show(double progress) {
      _progress[pack] = progress;
      if (state.value case final now?) {
        state = AsyncData((
          installed: now.installed,
          choice: now.choice,
          progress: {..._progress},
        ));
      }
    }

    show(0);
    try {
      await _store.download(
        pack,
        cancelToken: cancel,
        onProgress: (progress) {
          if (progress - _progress[pack]! >= 0.01 || progress == 1) show(progress);
        },
      );
      await _store.select((pack: pack, speaker: pack.speakers.keys.first));
    } on Object catch (e) {
      debugPrint('Voice download failed: $e');
      if (!cancel.isCancelled) {
        unawaited(
          SmartDialog.showToast(
            'Не удалось скачать голос. Повторите: загрузка продолжится с этого места',
          ),
        );
      }
    } finally {
      _cancels.remove(pack);
      _progress.remove(pack);
      await _refresh();
    }
  }

  void cancelDownload(VoicePack pack) => _cancels[pack]?.cancel();

  Future<void> delete(VoicePack pack) async {
    TtsController.instance.stop();
    await _store.delete(pack);
    await _refresh();
  }
}

const _engines = {
  VoiceEngine.silero: (
    'Silero',
    'Русские голоса. Ударения и «ё» расставляют по смыслу. '
        'Только для личного, некоммерческого использования',
  ),
  VoiceEngine.supertonic: ('Supertonic', 'Читают по-русски и по-английски'),
  VoiceEngine.piper: ('Piper', 'Русские голоса среднего размера'),
  VoiceEngine.rhvoice: (
    'RHVoice',
    'Маленькие и быстрые русские голоса для слабых телефонов. Звучат механически',
  ),
};

class VoicesScreen extends ConsumerStatefulWidget {
  const VoicesScreen({super.key});

  @override
  ConsumerState<VoicesScreen> createState() => _VoicesScreenState();
}

class _VoicesScreenState extends ConsumerState<VoicesScreen> {
  final _speech = TtsController.instance;

  static const _sample =
      'Тёмные леса были полны тайн. Каждое дерево хранит свою историю, '
      'а старый замок на холме помнит 1812 год.';

  @override
  void initState() {
    super.initState();
    _speech.addListener(_onSpeechEnded);
  }

  @override
  void dispose() {
    _speech
      ..removeListener(_onSpeechEnded)
      ..stop();
    super.dispose();
  }

  void _onSpeechEnded() => setState(() {});

  Future<void> _play() async {
    try {
      await _speech.speak(_sample);
    } on SpeechUnavailable {
      unawaited(
        SmartDialog.showToast('На устройстве нет русского голоса. Скачайте любой из списка'),
      );
    }
    if (mounted) setState(() {});
  }

  Widget _playButton() => _speech.isPlaying
      ? IconButton(
          icon: const Icon(Icons.stop_circle_outlined),
          tooltip: 'Остановить',
          onPressed: () => setState(_speech.stop),
        )
      : IconButton(
          icon: const Icon(Icons.play_circle_outline),
          tooltip: 'Послушать',
          onPressed: _play,
        );

  /// The buttons stand beside the tile: inside it a screen reader does not find them.
  Widget _voiceRow({
    required VoiceChoice? value,
    required bool chosen,
    required String title,
    String? subtitle,
    Widget? delete,
  }) => Row(
    children: [
      Expanded(
        child: RadioListTile<VoiceChoice?>(
          value: value,
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
        ),
      ),
      if (chosen) _playButton(),
      ?delete,
      const SizedBox(width: 12),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final voices = ref.watch(voicesProvider).value;
    final packs = ref.read(voiceStoreProvider).packs;
    return Scaffold(
      appBar: const AdaptiveAppBar(title: Text('Голоса')),
      body: voices == null
          ? const Center(child: CircularProgressIndicator())
          : RadioGroup<VoiceChoice?>(
              groupValue: voices.choice,
              onChanged: (choice) async {
                await ref.read(voicesProvider.notifier).select(choice);
                await _play();
              },
              child: ListView(
                padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  SettingsGroup(
                    title: 'Голос устройства',
                    children: [
                      _voiceRow(
                        value: null,
                        chosen: voices.choice == null,
                        title: 'Системный голос',
                        subtitle: 'Выбирается в настройках устройства',
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
                    child: Text(
                      'Чем выше голос в списке, тем он лучше',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  for (final MapEntry(key: engine, value: (title, about)) in _engines.entries)
                    if (packs.any((pack) => pack.engine == engine))
                      SettingsGroup(
                        title: title,
                        children: [
                          ListTile(
                            title: Text(about, style: Theme.of(context).textTheme.bodyMedium),
                          ),
                          for (final pack in packs)
                            if (pack.engine == engine) ..._packRows(pack, voices),
                        ],
                      ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
                    child: Text(
                      'Голоса работают без интернета и загружаются с сайтов их авторов: '
                      'huggingface.co, github.com, rhvoice.org. '
                      '${sileroIncluded ? 'Silero (CC BY-NC-SA 4.0), ' : ''}'
                      'Руслан (CC BY-NC-SA 4.0) и часть голосов RHVoice (CC BY-NC-ND 4.0) '
                      'разрешены только для личного, некоммерческого использования. '
                      'Supertonic 3 — OpenRAIL-M.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Iterable<Widget> _packRows(VoicePack pack, VoicesState voices) {
    final notifier = ref.read(voicesProvider.notifier);
    final size = '${max(1, pack.totalBytes ~/ (1024 * 1024))} МБ';
    final single = pack.speakers.length == 1;
    final name = single ? pack.speakers.values.single : 'Голосов: ${pack.speakers.length}';
    final error = Theme.of(context).colorScheme.error;

    if (voices.installed.contains(pack)) {
      return [
        for (final MapEntry(key: speaker, value: label) in pack.speakers.entries)
          if ((pack: pack, speaker: speaker) case final choice)
            _voiceRow(
              value: choice,
              chosen: voices.choice == choice,
              title: label,
              delete: single
                  ? IconButton(
                      icon: Icon(Icons.delete_outline, color: error),
                      tooltip: 'Удалить: $name',
                      onPressed: () => _delete(pack, name),
                    )
                  : null,
            ),
        if (!single)
          ListTile(
            leading: Icon(Icons.delete_outline, color: error),
            title: const Text('Удалить голоса'),
            onTap: () => _delete(pack, _engines[pack.engine]!.$1),
          ),
      ];
    }
    final progress = voices.progress[pack];
    return [
      ListTile(
        title: Text(name),
        subtitle: progress == null
            ? Text(size)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    progress < 1 ? '${(progress * 100).floor()}% из $size' : 'Распаковка…',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: progress < 1 ? progress : null,
                    semanticsLabel: 'Загрузка: $name',
                  ),
                ],
              ),
        trailing: progress == null
            ? IconButton(
                icon: const Icon(Icons.download),
                tooltip: 'Скачать: $name',
                onPressed: () => notifier.download(pack),
              )
            : IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Остановить загрузку: $name',
                onPressed: progress < 1 ? () => notifier.cancelDownload(pack) : null,
              ),
        onTap: progress == null ? () => notifier.download(pack) : null,
      ),
    ];
  }

  Future<void> _delete(VoicePack pack, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Удалить: $name?'),
        content: const Text('Скачать можно будет снова.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) await ref.read(voicesProvider.notifier).delete(pack);
  }
}
