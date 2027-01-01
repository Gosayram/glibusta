import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/services/tts_controller.dart';
import '../../../core/speech/voice_pack.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import 'settings_group.dart';

typedef VoicesState = ({bool installed, int? speaker, double? progress});

final voicePackProvider = Provider<VoicePack>((ref) => VoicePack());

/// Kept for the whole run of the app: the download goes on when the screen is closed.
final voicesProvider = AsyncNotifierProvider<VoicesNotifier, VoicesState>(VoicesNotifier.new);

class VoicesNotifier extends AsyncNotifier<VoicesState> {
  CancelToken? _cancel;

  VoicePack get _pack => ref.read(voicePackProvider);

  @override
  Future<VoicesState> build() => _read();

  Future<VoicesState> _read() async {
    final installed = await _pack.isInstalled();
    return (
      installed: installed,
      speaker: installed ? await _pack.speaker() : null,
      progress: null,
    );
  }

  Future<void> select(int? speaker) async {
    await _pack.select(speaker);
    state = AsyncData(await _read());
  }

  Future<void> download() async {
    if (_cancel != null) return;
    final cancel = _cancel = CancelToken();
    var shown = 0.0;
    void show(double progress) =>
        state = AsyncData((installed: false, speaker: null, progress: shown = progress));
    show(0);
    try {
      await _pack.download(
        cancelToken: cancel,
        onProgress: (progress) {
          if (progress - shown >= 0.01) show(progress);
        },
      );
      await _pack.select(0);
    } on Object catch (e) {
      debugPrint('Voice download failed: $e');
      if (!cancel.isCancelled) {
        unawaited(
          SmartDialog.showToast(
            'Не удалось скачать голоса. Повторите: загрузка продолжится с этого места',
          ),
        );
      }
    } finally {
      _cancel = null;
      state = AsyncData(await _read());
    }
  }

  void cancelDownload() => _cancel?.cancel();

  Future<void> delete() async {
    TtsController.instance.stop();
    await _pack.delete();
    state = AsyncData(await _read());
  }
}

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
    await _speech.speak(_sample);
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

  @override
  Widget build(BuildContext context) {
    final voices = ref.watch(voicesProvider).value;
    if (voices == null) {
      return const Scaffold(
        appBar: AdaptiveAppBar(title: Text('Голоса для чтения вслух')),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final notifier = ref.read(voicesProvider.notifier);
    final megabytes = ref.read(voicePackProvider).totalBytes ~/ (1024 * 1024);
    final progress = voices.progress;

    return Scaffold(
      appBar: const AdaptiveAppBar(title: Text('Голоса для чтения вслух')),
      body: RadioGroup<int?>(
        groupValue: voices.speaker,
        onChanged: (speaker) async {
          await notifier.select(speaker);
          await _play();
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SettingsGroup(
              title: 'Голос устройства',
              children: [
                RadioListTile<int?>(
                  value: null,
                  title: const Text('Системный голос'),
                  subtitle: const Text('Выбирается в настройках устройства'),
                  secondary: voices.speaker == null ? _playButton() : null,
                ),
                if (defaultTargetPlatform == TargetPlatform.android)
                  ListTile(
                    leading: const Icon(Icons.open_in_new),
                    title: const Text('RHVoice'),
                    subtitle: const Text(
                      'Отдельное приложение с лёгкими русскими голосами для слабых телефонов. '
                      'После установки выберите его в настройках синтеза речи Android',
                    ),
                    onTap: () async {
                      final opened = await launchUrl(
                        Uri.parse(
                          'https://f-droid.org/packages/com.github.olga_yakovleva.rhvoice.android/',
                        ),
                        mode: LaunchMode.externalApplication,
                      ).onError((_, _) => false);
                      if (!opened) {
                        unawaited(SmartDialog.showToast('Не удалось открыть ссылку'));
                      }
                    },
                  ),
              ],
            ),
            SettingsGroup(
              title: 'Живые голоса Supertonic',
              children: [
                if (voices.installed) ...[
                  for (var speaker = 0; speaker < VoicePack.speakerCount; speaker++)
                    RadioListTile<int?>(
                      value: speaker,
                      title: Text(
                        speaker < 5 ? 'Женский ${speaker + 1}' : 'Мужской ${speaker - 4}',
                      ),
                      secondary: voices.speaker == speaker ? _playButton() : null,
                    ),
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: const Text('Удалить голоса'),
                    subtitle: Text('Освободит $megabytes МБ'),
                    onTap: () => _delete(notifier),
                  ),
                ] else ...[
                  ListTile(
                    title: const Text('5 женских и 5 мужских голосов'),
                    subtitle: Text(
                      'Читают по-русски и по-английски без интернета. Размер: $megabytes МБ',
                    ),
                  ),
                  if (progress == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: FilledButton.icon(
                        onPressed: notifier.download,
                        icon: const Icon(Icons.download),
                        label: const Text('Скачать'),
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: LinearProgressIndicator(
                        value: progress,
                        semanticsLabel: 'Загрузка голосов',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 16,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('${(progress * 100).floor()}%'),
                          TextButton(
                            onPressed: notifier.cancelDownload,
                            child: const Text('Остановить'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
              child: Text(
                'Голоса: Supertone Supertonic 3, лицензия OpenRAIL-M. '
                'Загружаются с huggingface.co.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(VoicesNotifier notifier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить голоса?'),
        content: const Text('Вслух снова будет читать системный голос.'),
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
    if (confirmed == true) await notifier.delete();
  }
}
