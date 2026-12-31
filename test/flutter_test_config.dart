import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/l10n/generated/app_localizations.dart';
import 'package:glibusta/src/rust/api/frb_generated.dart';
import 'package:stack_trace/stack_trace.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Allow stack_trace package traces in Flutter test framework.
  FlutterError.demangleStackTrace = (StackTrace stack) {
    if (stack is Trace) return stack.vmTrace;
    return stack;
  };

  // ponytail: init FRB once globally so any test touching the Rust bridge works.
  // Safe to call multiple times — FRB ignores redundant inits.
  try {
    await RustLib.init();
  } on Object {
    // Native lib unavailable (e.g. CI without compiled Rust) — tests that
    // call Rust functions will fail individually instead of hanging.
  }

  // Several test files run in one process (scripts/bundle_tests.py), so nothing may be left
  // behind: a deferred library stays bound to the test that loaded it first, and a screen
  // keeps its size.
  for (final locale in AppLocalizations.supportedLocales) {
    await AppLocalizations.delegate.load(locale);
  }
  tearDown(() {
    final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher;
    dispatcher.implicitView?.reset();
    dispatcher.clearAllTestValues();
  });

  await testMain();
}
