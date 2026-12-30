import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' show ExternalLibrary;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../src/rust/api/frb_generated.dart';
import '../logging/app_logger.dart';

class AppBootstrap {
  AppBootstrap._();

  static Future<void> init() async {
    await RustLib.init(externalLibrary: _bundledRustCore());
    await dotenv.load();
    if (!dotenv.isEveryDefined(['BASE_URL'])) {
      throw StateError(
        'Required environment variable BASE_URL is not defined. '
        'Check your .env file.',
      );
    }
    Intl.defaultLocale = 'ru';
    _configureErrorHandlers();
    _configureImageCache();
  }

  /// The macOS app carries the core in its Frameworks folder, where the bridge does
  /// not look by itself.
  static ExternalLibrary? _bundledRustCore() {
    if (!Platform.isMacOS) return null;
    final contents = File(Platform.resolvedExecutable).parent.parent;
    final library = File('${contents.path}/Frameworks/libglibusta_core.dylib');
    return library.existsSync() ? ExternalLibrary.open(library.path) : null;
  }

  static void _configureErrorHandlers() {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      AppLogger().severe(
        'Flutter error: ${details.exceptionAsString()}',
        name: details.library ?? 'Flutter',
        error: details.exception,
        st: details.stack,
      );
    };
    PlatformDispatcher.instance.onError = (error, stackTrace) {
      AppLogger().severe('Uncaught error: $error', name: 'Bootstrap', error: error, st: stackTrace);
      return true;
    };
    ErrorWidget.builder = (details) {
      return Material(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Ошибка: ${details.exceptionAsString()}',
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ),
      );
    };
  }

  static void _configureImageCache() {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSize = 100;
    cache.maximumSizeBytes = 50 << 20;
  }

  static Future<void> initApp({required void Function() appRunner}) async {
    await init();
    appRunner();
  }
}
