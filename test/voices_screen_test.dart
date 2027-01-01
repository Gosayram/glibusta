import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/speech/voice_pack.dart';
import 'package:glibusta/features/settings/presentation/voices_screen.dart';
import 'package:material_ui/material_ui.dart';

class _Pack extends VoicePack {
  bool installed = false;
  int? chosen;
  final finish = Completer<void>();

  @override
  Future<bool> isInstalled() async => installed;
  @override
  Future<int?> speaker() async => chosen;
  @override
  Future<void> select(int? speaker) async => chosen = speaker;
  @override
  Future<void> download({void Function(double)? onProgress, CancelToken? cancelToken}) async {
    onProgress?.call(0.42);
    await finish.future;
    installed = true;
  }

  @override
  Future<void> delete() async {
    installed = false;
    chosen = null;
  }
}

void main() {
  testWidgets('voices are downloaded, chosen and deleted in large print', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pack = _Pack();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [voicePackProvider.overrideWithValue(pack)],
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
    await tester.tap(find.text('Скачать'));
    await tester.pump();
    await tester.pump();
    expect(find.text('42%'), findsOneWidget);

    pack.finish.complete();
    await tester.pumpAndSettle();
    expect(pack.chosen, 0);
    expect(find.text('Мужской 5'), findsOneWidget);
    expect(find.byTooltip('Послушать'), findsOneWidget);

    await tester.ensureVisible(find.text('Удалить голоса'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить голоса'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(pack.chosen, isNull);
    expect(find.text('Скачать'), findsOneWidget);
  });
}
