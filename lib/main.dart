import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/bootstrap/app_bootstrap.dart';
import 'core/bootstrap/app_provider_observer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (packages, file) in const [
      (['glibusta', 'espeak-ng', 'RHVoice'], 'GPL-3.0-or-later'),
      (['RHVoice'], 'RHVoice'),
    ]) {
      yield LicenseEntryWithLineBreaks(
        packages,
        await rootBundle.loadString('LICENSES/$file.txt'),
      );
    }
  });
  Animate.defaultDuration = 300.ms;
  Animate.defaultCurve = Curves.easeOut;
  if (kDebugMode) {
    Animate.restartOnHotReload = true;
  }
  await AppBootstrap.initApp(
    // Async errors go to PlatformDispatcher.onError, set up by AppBootstrap.
    appRunner: () => runApp(
      ProviderScope(
        // The HTTP layer has already tried every mirror. Riverpod's own retries hide the
        // error behind a loading screen for minutes; screens have a retry button.
        retry: (_, _) => null,
        observers: [AppProviderObserver()],
        child: const GlibustaApp(),
      ),
    ),
  );
}
