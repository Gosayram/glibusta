import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/speech/voice_pack.dart';
import 'package:glibusta/features/settings/presentation/voices_screen.dart';
import 'package:material_ui/material_ui.dart';

const _many = VoicePack(
  id: 'many',
  engine: VoiceEngine.silero,
  speakers: {1: 'Бая', 0: 'Айдар'},
  files: [VoiceFile('https://voices.test/a', 3 << 20, '')],
);
const _one = VoicePack(
  id: 'one',
  engine: VoiceEngine.rhvoice,
  speakers: {0: 'Анна'},
  files: [VoiceFile('https://voices.test/b', 7 << 20, '')],
);

class _Store extends VoiceStore {
  _Store() : super(packs: const [_many, _one]);

  final installed = <VoicePack>{};
  VoiceChoice? chosen;
  final finish = Completer<void>();

  @override
  Future<bool> isInstalled(VoicePack pack) async => installed.contains(pack);
  @override
  Future<VoiceChoice?> choice() async => chosen;
  @override
  Future<void> select(VoiceChoice? choice) async => chosen = choice;
  @override
  Future<void> download(
    VoicePack pack, {
    void Function(double)? onProgress,
    CancelToken? cancelToken,
  }) async {
    onProgress?.call(0.42);
    await finish.future;
    installed.add(pack);
  }

  @override
  Future<void> delete(VoicePack pack) async {
    installed.remove(pack);
    chosen = null;
  }
}

void main() {
  testWidgets('voices are downloaded, chosen and deleted in large print', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _Store();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [voiceStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 2400),
              textScaler: TextScaler.linear(2),
            ),
            child: VoicesScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('7 МБ'), findsOneWidget);
    await tester.tap(find.byTooltip('Скачать: Голосов: 2'));
    await tester.tap(find.byTooltip('Скачать: Анна'));
    await tester.pump();
    await tester.pump();
    expect(find.text('42% из 3 МБ'), findsOneWidget);
    expect(find.text('42% из 7 МБ'), findsOneWidget);

    store.finish.complete();
    await tester.pumpAndSettle();
    expect(store.installed, {_many, _one});
    expect(find.text('Бая'), findsOneWidget);
    expect(find.byTooltip('Послушать'), findsOneWidget);
    // Inside the tile of the voice a screen reader would not find the button.
    expect(
      find.ancestor(
        of: find.byTooltip('Послушать'),
        matching: find.byType(RadioListTile<VoiceChoice?>),
      ),
      findsNothing,
    );

    await tester.ensureVisible(find.byTooltip('Удалить: Анна'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Удалить: Анна'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(store.installed, {_many});
    expect(find.byTooltip('Скачать: Анна'), findsOneWidget);
  });
}
