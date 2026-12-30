import 'dart:io';

import 'package:flutter/services.dart';

/// Files and permissions that only the Android side can give.
class StorageBridgeImpl {
  static const _channel = MethodChannel('com.gosayram.glibusta/storage_bridge');

  /// Copies a content URI into the app cache without exceeding [maxBytes]: a
  /// provider can omit or lie about the size of its document.
  Future<String?> copyToCache(String fileUri, {int? maxBytes}) async {
    try {
      return await _channel.invokeMethod<String>('copyToCache', {
        'uri': fileUri,
        'maxBytes': ?maxBytes,
      });
    } on PlatformException {
      return null;
    }
  }

  /// Whether folders of the user can be read. Asks for it when they cannot; since
  /// Android 11 that opens the system settings and waits for the return from them.
  Future<bool> requestFolderAccess() async {
    if (!Platform.isAndroid) return true;
    if (await _channel.invokeMethod<bool>('checkStoragePermission') ?? false) return true;
    return await _channel.invokeMethod<bool>('requestStoragePermission') ?? false;
  }
}
