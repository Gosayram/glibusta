import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/connectivity/offline_mode.dart';
import 'package:glibusta/features/downloads/presentation/download_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('downloads wait for Wi-Fi only when the mobile network is not allowed', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        networkStateProvider.overrideWithValue(
          const AsyncData(NetworkState(kind: NetworkKind.mobile, isMetered: true)),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(downloadWaitReasonProvider), 'ждёт Wi-Fi');
    await container.read(allowMobileDownloadsProvider.notifier).update(true);
    expect(container.read(downloadWaitReasonProvider), isNull);
  });
}
