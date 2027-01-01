import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../core/database/app_database.dart';
import '../core/logging/app_logger.dart';
import '../core/notifications/download_notification_service.dart';
import '../core/platform/app_platform.dart';
import '../core/platform/file_picker_service.dart';
import '../core/platform/share_handler.dart';
import '../core/services/background_task_provider.dart';
import '../core/services/task_queue_service.dart';
import '../features/downloads/data/download_listener.dart';
import '../features/library/data/book_import_service.dart';
import '../features/library/data/library_scanner.dart';
import '../features/library/presentation/library_screen.dart' show libraryBooksProvider;
import '../l10n/generated/app_localizations.dart';
import '../shared/widgets/command_palette.dart';
import 'router.dart';
import 'theme.dart';

/// Platform-appropriate page transition builder.
/// Android: PredictiveBackPageTransitionsBuilder (supports predictive back gesture)
/// Others: FadeUpwardsPageTransitionsBuilder (Material default)
PageTransitionsBuilder _platformTransitionBuilder(TargetPlatform platform) {
  if (platform == TargetPlatform.android) {
    return const PredictiveBackPageTransitionsBuilder();
  }
  return const FadeUpwardsPageTransitionsBuilder();
}

class GlibustaApp extends ConsumerStatefulWidget {
  const GlibustaApp({super.key});

  @override
  ConsumerState<GlibustaApp> createState() => _GlibustaAppState();
}

class _GlibustaAppState extends ConsumerState<GlibustaApp> {
  ShareHandler? _shareHandler;
  bool _shareHandlerInitialized = false;
  bool _downloadListenerInitialized = false;
  bool _notifPermRequested = false;
  bool _libraryScanned = false;
  StreamSubscription<String>? _notificationTapSub;

  @override
  void initState() {
    super.initState();
    _initPlatform();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shareHandlerInitialized) {
      _shareHandlerInitialized = true;
      final taskQueue = ref.read(taskQueueProvider);
      final importService = ref.read(bookImportServiceProvider);
      _shareHandler = ShareHandler(taskQueue: taskQueue);
      _shareHandler!.init(context, importService.importFile, openBook: _openBook);
    }
    if (!_downloadListenerInitialized) {
      _downloadListenerInitialized = true;
      // Listened to, not read: a provider without listeners gets no news of the
      // settings and the network.
      ref.listenManual(
        downloadListenerProvider,
        (_, listener) => listener.startListening(),
        fireImmediately: true,
      );
    }
    if (!_notifPermRequested && supportsPredictiveBack) {
      _notifPermRequested = true;
      unawaited(_requestNotificationPermission());
    }
    if (_notificationTapSub == null) {
      final notifService = ref.read(downloadNotificationServiceProvider);
      _notificationTapSub = notifService.onTapBookId.listen(_openBook);
      unawaited(() async {
        final bookId = await notifService.bookThatStartedApp();
        await WidgetsBinding.instance.endOfFrame;
        if (mounted && bookId != null) _openBook(bookId);
      }());
    }
    if (!_libraryScanned) {
      _libraryScanned = true;
      unawaited(_scanLibrary());
    }
  }

  void _initPlatform() {
    if (supportsPredictiveBack) {
      _initAndroidEdgeToEdge();
    }
  }

  void _initAndroidEdgeToEdge() {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  }

  static const _platform = MethodChannel('com.gosayram.glibusta/storage_bridge');

  /// From a notification or another app: over the screen that is open, so the way back stays.
  void _openBook(String bookId) {
    if (bookId.isEmpty) return;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null) {
      try {
        final path = '/reader/$bookId';
        final current = GoRouter.of(ctx).state.uri.path;
        if (current == path) return;
        if (current.startsWith('/reader/')) {
          ctx.pushReplacement(path);
        } else {
          unawaited(ctx.push(path));
        }
      } on Object {
        // Context may be stale during widget rebuild
      }
    }
  }

  Future<void> _scanLibrary() async {
    try {
      await BookFilePicker.deleteOldCopies();
      await ref.read(databaseProvider).bookDao.dropEmbeddedCovers();
      final scanner = ref.read(libraryScannerProvider);
      await scanner.scanLazy();
      if (mounted) {
        ref.invalidate(libraryBooksProvider);
      }
    } on Object catch (error, stackTrace) {
      AppLogger().warning(
        'Initial library scan failed: $error',
        name: 'App',
        error: error,
        st: stackTrace,
      );
    }
  }

  Future<void> _requestNotificationPermission() async {
    try {
      await _platform.invokeMethod<bool>('requestNotificationPermission');
    } on MissingPluginException {
      // Not on Android — ignore.
    } on PlatformException catch (error, stackTrace) {
      AppLogger().warning(
        'Notification permission channel failed: ${error.message}',
        name: 'App',
        error: error,
        st: stackTrace,
      );
    }
  }

  @override
  void dispose() {
    unawaited(_notificationTapSub?.cancel());
    _shareHandler?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final lowVision = ref.watch(lowVisionProvider);
    // Downloads, sharing and drag-and-drop import books outside the library screen.
    ref.listen(
      backgroundTaskProvider.select(
        (tasks) => tasks
            .where(
              (task) =>
                  task.type == BackgroundTaskType.import &&
                  task.status == BackgroundTaskStatus.completed,
            )
            .length,
      ),
      (_, _) => ref.invalidate(libraryBooksProvider),
    );
    return DynamicColorBuilder(
      builder: (ColorScheme? dynamicLight, ColorScheme? dynamicDark) {
        final transitions = PageTransitionsTheme(
          builders: {
            for (final p in TargetPlatform.values) p: _platformTransitionBuilder(p),
          },
        );
        final lightTheme = AppTheme.buildLightTheme(
          dynamicScheme: dynamicLight,
          highContrast: lowVision,
        ).copyWith(pageTransitionsTheme: transitions);
        final darkTheme = AppTheme.buildDarkTheme(
          dynamicScheme: dynamicDark,
          highContrast: lowVision,
        ).copyWith(pageTransitionsTheme: transitions);
        return MaterialApp.router(
          title: 'Glibusta',
          theme: lightTheme,
          darkTheme: darkTheme,
          highContrastTheme: AppTheme.buildLightTheme(
            dynamicScheme: dynamicLight,
            highContrast: true,
          ).copyWith(pageTransitionsTheme: transitions),
          highContrastDarkTheme: AppTheme.buildDarkTheme(
            dynamicScheme: dynamicDark,
            highContrast: true,
          ).copyWith(pageTransitionsTheme: transitions),
          themeMode: themeMode,
          routerConfig: router,
          restorationScopeId: 'app',
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          // shortcut: most screens have Russian text in code, so a system in English
          // showed both languages; drop this once every string is in l10n.
          locale: const Locale('ru'),
          builder: FlutterSmartDialog.init(
            builder: (context, child) {
              final scheme = Theme.of(context).colorScheme;
              final iconBrightness = scheme.brightness == Brightness.light
                  ? Brightness.dark
                  : Brightness.light;
              final page = SkeletonizerConfig(
                data: SkeletonizerConfigData(
                  enableSwitchAnimation: true,
                  effectResolver: (_) => ShimmerEffect(
                    baseColor: scheme.surfaceContainerHigh,
                    highlightColor: scheme.surfaceContainerLow,
                  ),
                ),
                child: AnnotatedRegion(
                  value: SystemUiOverlayStyle(
                    // The colour of the tab bar above it, not the white strip of the system.
                    systemNavigationBarColor: scheme.surfaceContainer.withValues(alpha: 0.94),
                    systemNavigationBarContrastEnforced: false,
                    systemNavigationBarIconBrightness: iconBrightness,
                    // For screens with no app bar at the very top, as on a tablet.
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: iconBrightness,
                  ),
                  child: _GlobalKeyboardShortcuts(
                    key: const Key('global-keyboard-shortcuts'),
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              );
              final media = MediaQuery.of(context);
              // Always here: a wrapper that comes and goes would build the screens anew.
              return MediaQuery(
                data: lowVision
                    ? media.copyWith(textScaler: AppTheme.lowVisionScaler(media.textScaler))
                    : media,
                child: page,
              );
            },
          ),
        );
      },
    );
  }
}

class _GlobalKeyboardShortcuts extends StatefulWidget {
  final Widget child;

  const _GlobalKeyboardShortcuts({super.key, required this.child});

  @override
  State<_GlobalKeyboardShortcuts> createState() => _GlobalKeyboardShortcutsState();
}

class _GlobalKeyboardShortcutsState extends State<_GlobalKeyboardShortcuts> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!_hasCommandModifier()) return false;

    // This widget lies above the navigator: its own context knows no routes.
    final navigator = rootNavigatorKey.currentContext;
    if (navigator == null) return false;

    if (event.logicalKey == LogicalKeyboardKey.keyK) {
      unawaited(CommandPalette.show(navigator));
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyF && !_isReaderRoute(navigator)) {
      navigator.go('/search');
      return true;
    }

    return false;
  }

  bool _hasCommandModifier() {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.meta) || keys.contains(LogicalKeyboardKey.control);
  }

  bool _isReaderRoute(BuildContext navigator) =>
      GoRouter.of(navigator).state.uri.path.startsWith('/reader/');
}
