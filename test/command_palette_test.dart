import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/shared/widgets/command_palette.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the arrows choose an action, Enter opens it, a second palette is not opened', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => TextButton(
            onPressed: () {
              unawaited(CommandPalette.show(context));
              unawaited(CommandPalette.show(context));
            },
            child: const Text('open'),
          ),
        ),
        for (final path in ['/library', '/search', '/downloads', '/collections', '/settings'])
          GoRoute(path: path, builder: (_, _) => Text('at $path')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(CommandPalette), findsOneWidget);

    // Down past the last action comes to the first, up goes back to the last.
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(find.text('Тема: Системная').hitTestable(), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('at /downloads'), findsOneWidget);
    expect(find.byType(CommandPalette), findsNothing);
  });
}
