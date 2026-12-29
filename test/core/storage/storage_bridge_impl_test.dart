import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/core/storage/storage_bridge_impl.dart';

void main() {
  const channel = MethodChannel('com.gosayram.glibusta/storage_bridge');

  test('copyToCache forwards the streaming size limit to native storage', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        expect(call.method, 'copyToCache');
        expect(
          call.arguments,
          {'uri': 'content://books/unknown-size.txt', 'maxBytes': 10 * 1024 * 1024},
        );
        return '/cache/book.txt';
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final cachedPath = await StorageBridgeImpl().copyToCache(
      'content://books/unknown-size.txt',
      maxBytes: 10 * 1024 * 1024,
    );

    expect(cachedPath, '/cache/book.txt');
  });
}
