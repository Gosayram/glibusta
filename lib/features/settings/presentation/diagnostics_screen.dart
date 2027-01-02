import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_settings.dart';
import '../../../core/connectivity/offline_mode.dart' show NetworkKind, currentNetworkProvider;
import '../../../core/database/app_database.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/adaptive_context.dart';
import '../../../core/storage/storage_info_model.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/whole_words_text.dart';

class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  Future<DiagnosticsInfo>? _infoFuture;

  /// Apart from the rest: a server that does not answer must not hold the page.
  late Future<_Connection> _connection = _checkConnection();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _infoFuture ??= _gatherInfo(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AdaptiveAppBar(title: Text('Диагностика')),
      body: FutureBuilder<DiagnosticsInfo>(
        future: _infoFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Ошибка загрузки диагностики',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final info = snapshot.data!;
          return ListView(
            children: [
              _withConnection((c) => _healthSection('Состояние системы', info, c?.ok)),
              _section('Приложение', [
                ListTile(
                  title: const Text('Версия'),
                  trailing: Text('${info.appVersion}+${info.buildNumber}'),
                ),
                ListTile(
                  title: const Text('Платформа'),
                  trailing: Text(info.platform),
                ),
              ]),
              _section('Устройство', [
                ListTile(
                  title: const Text('Модель'),
                  trailing: Text(info.deviceModel),
                ),
                if (info.deviceManufacturer.isNotEmpty)
                  ListTile(
                    title: const Text('Производитель'),
                    trailing: Text(info.deviceManufacturer),
                  ),
                ListTile(
                  title: const Text('ОС'),
                  trailing: Text(info.deviceOS),
                ),
              ]),
              _section('Экран', [
                ListTile(
                  title: const Text('Размер'),
                  trailing: Text(
                    '${info.screenWidth.toStringAsFixed(0)}×${info.screenHeight.toStringAsFixed(0)}',
                  ),
                ),
                ListTile(
                  title: const Text('Pixel Ratio'),
                  trailing: Text('${info.pixelRatio}x'),
                ),
                ListTile(
                  title: const Text('Ориентация'),
                  trailing: Text(info.orientation),
                ),
                ListTile(
                  title: const Text('Яркость'),
                  trailing: Text(info.brightness),
                ),
                ListTile(
                  title: const Text('Масштаб текста'),
                  trailing: Text(info.textScale),
                ),
                if (info.paddingTop > 0)
                  ListTile(
                    title: const Text('Insets (верх/низ)'),
                    trailing: Text(
                      '${info.paddingTop.toStringAsFixed(0)} / ${info.paddingBottom.toStringAsFixed(0)}',
                    ),
                  ),
                if (info.viewInsetsBottom > 0)
                  ListTile(
                    title: const Text('Клавиатура'),
                    trailing: Text('${info.viewInsetsBottom.toStringAsFixed(0)}px'),
                  ),
              ]),
              _section('База данных', [
                ListTile(
                  title: const Text('Статус'),
                  trailing: _statusChip(info.dbOk),
                ),
                ListTile(
                  title: const Text('Книг в библиотеке'),
                  trailing: Text('${info.totalBooks}'),
                ),
                ListTile(
                  title: const Text('FB2'),
                  trailing: Text('${info.fb2Count}'),
                ),
                ListTile(
                  title: const Text('EPUB'),
                  trailing: Text('${info.epubCount}'),
                ),
                ListTile(
                  title: const Text('Размер базы данных'),
                  trailing: Text(info.dbSize),
                ),
              ]),
              _section('Хранилище', [
                ListTile(
                  title: const Text('Статус'),
                  trailing: _statusChip(info.storageOk),
                ),
                ListTile(
                  title: const Text('Доступно'),
                  trailing: Text(info.storageFree),
                ),
                ListTile(
                  title: const Text('Занято приложением'),
                  trailing: Text(info.appSize),
                ),
              ]),
              _section('Подключение', [
                _withConnection(
                  (c) => ListTile(
                    title: const Text('Статус'),
                    trailing: c == null ? const Text('Проверка…') : _statusChip(c.ok),
                  ),
                ),
                _withConnection(
                  (c) => ListTile(
                    title: const Text('Сеть'),
                    subtitle: Text(c?.type ?? 'Проверка…'),
                  ),
                ),
              ]),
              _section('Ошибки', [
                ListTile(
                  title: const Text('Последняя ошибка'),
                  subtitle: Text(
                    info.lastError ?? 'Нет ошибок',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  ),
                ),
                if (info.persistentLogSize > 0)
                  ListTile(
                    title: const Text('Файл логов'),
                    trailing: Text(formatBytes(info.persistentLogSize)),
                  ),
                if (info.recentErrors.isNotEmpty)
                  ...info.recentErrors.map(
                    (e) => ListTile(
                      dense: true,
                      title: Text(e, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                    ),
                  ),
                if (info.recentWarnings.isNotEmpty) ...[
                  const Divider(),
                  const ListTile(
                    dense: true,
                    title: Text('Предупреждения', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  ...info.recentWarnings.map(
                    (w) => ListTile(
                      dense: true,
                      title: Text(w, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ]),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _exportReport(context, info),
                        icon: const Icon(Icons.share, size: 18),
                        label: const WholeWordsText('Отчёт'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => _runDiagnostics(),
                        child: const WholeWordsText('Проверить'),
                      ),
                    ),
                    if (info.persistentLogSize > 0) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () => _clearLog(context, ref),
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Очистить лог',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _withConnection(Widget Function(_Connection? connection) builder) {
    return FutureBuilder<_Connection>(
      future: _connection,
      builder: (context, snapshot) => builder(
        snapshot.connectionState == ConnectionState.done ? snapshot.data : null,
      ),
    );
  }

  Widget _healthSection(String title, DiagnosticsInfo info, bool? connectionOk) {
    final items = <_HealthItem>[
      _HealthItem('База данных', info.dbOk),
      _HealthItem('Хранилище', info.storageOk),
      if (connectionOk != null) _HealthItem('Подключение', connectionOk),
    ];
    final allOk = items.every((i) => i.ok);
    Widget state(_HealthItem item) => Text(
      item.ok ? 'OK' : 'Ошибка',
      style: TextStyle(
        color: item.ok
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.error,
        fontWeight: FontWeight.bold,
      ),
    );

    return ExpansionTile(
      initiallyExpanded: true,
      title: Row(
        children: [
          Flexible(child: Text(title)),
          const SizedBox(width: 8),
          if (connectionOk != null || !allOk)
            Icon(
              allOk ? Icons.check_circle : Icons.warning,
              color: allOk
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
              size: 20,
            ),
        ],
      ),
      children: items
          .map(
            (item) => ListTile(
              leading: Icon(
                item.ok ? Icons.check_circle_outline : Icons.error_outline,
                color: item.ok
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.error,
                size: 20,
              ),
              title: Text(item.label),
              subtitle: context.isCrampedByPrint ? state(item) : null,
              trailing: context.isCrampedByPrint ? null : state(item),
            ),
          )
          .followedBy([
            if (connectionOk == null)
              ListTile(
                leading: const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: const Text('Подключение'),
                subtitle: context.isCrampedByPrint ? const Text('Проверка…') : null,
                trailing: context.isCrampedByPrint ? null : const Text('Проверка…'),
              ),
          ])
          .toList(),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return ExpansionTile(
      title: Text(title),
      children: children,
    );
  }

  Widget _statusChip(bool ok) {
    return Chip(
      label: Text(
        ok ? 'OK' : 'Ошибка',
        style: TextStyle(
          color: ok
              ? Theme.of(context).colorScheme.onSecondaryContainer
              : Theme.of(context).colorScheme.onErrorContainer,
          fontSize: 12,
        ),
      ),
      backgroundColor: ok
          ? Theme.of(context).colorScheme.secondaryContainer
          : Theme.of(context).colorScheme.errorContainer,
      side: BorderSide.none,
      padding: EdgeInsets.zero,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Future<_Connection> _checkConnection() async {
    try {
      final network = await ref.read(currentNetworkProvider.future);
      final settings = ref.read(appSettingsControllerProvider);
      final main = _probeServer(settings.baseUrl);
      final mirrors = settings.mirrors.map(_probeServer).toList();
      final kind = switch (network.kind) {
        NetworkKind.offline => 'Нет сети',
        NetworkKind.wifi => 'Wi-Fi',
        NetworkKind.mobile => 'Мобильная сеть',
        NetworkKind.ethernet => 'Кабель',
        NetworkKind.unknown || NetworkKind.other => 'Другая сеть',
      };
      if (await main) return (ok: true, type: kind);
      // Books are found and loaded through any mirror that answers.
      final byMirror = (await Future.wait(mirrors)).contains(true);
      return (
        ok: byMirror,
        type: byMirror
            ? '$kind. Основной сайт не отвечает, работает зеркало'
            : '$kind. Сайт не отвечает',
      );
    } on Object catch (_) {
      return (ok: false, type: 'Ошибка');
    }
  }

  Future<DiagnosticsInfo> _gatherInfo(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final logger = ref.read(appLoggerProvider);

    // Capture MediaQuery values before any async gaps
    final mq = MediaQuery.of(context);
    final screenWidth = mq.size.width;
    final screenHeight = mq.size.height;
    final pixelRatio = mq.devicePixelRatio;
    final orientation = mq.orientation.name;
    final brightness = mq.platformBrightness.name;
    final textScale = mq.textScaler.scale(14).toStringAsFixed(1);
    final padding = mq.padding;
    final viewInsets = mq.viewInsets;

    // DB check
    bool dbOk = true;
    int totalBooks = 0;
    int fb2Count = 0;
    int epubCount = 0;
    try {
      final allBooks = await (db.select(db.savedBooks)).get();
      totalBooks = allBooks.length;
      bool has(SavedBook book, String format) => book.filePath.toLowerCase().endsWith('.$format');
      fb2Count = allBooks.where((b) => has(b, 'fb2')).length;
      epubCount = allBooks.where((b) => has(b, 'epub')).length;
    } on Object catch (_) {
      dbOk = false;
    }

    // Storage check
    bool storageOk = true;
    String storageFree = 'Неизвестно';
    String appSize = 'Неизвестно';
    String dbSize = 'Неизвестно';
    try {
      final dir = await getApplicationSupportDirectory();
      final sizes = await computeStorageInfo(db);
      appSize = sizes.totalHuman;
      dbSize = sizes.categories.first.sizeHuman;
      // Try to get free space
      final result = await Process.run('df', ['-h', dir.path]);
      if (result.exitCode == 0) {
        final lines = (result.stdout as String).split('\n');
        if (lines.length > 1) {
          final parts = lines[1].split(RegExp(r'\s+'));
          if (parts.length >= 4) {
            storageFree = parts[3];
          }
        }
      }
    } on Object catch (_) {
      storageOk = false;
    }

    // Error info
    String? lastError;
    final recentErrors = <String>[];
    final recentWarnings = <String>[];
    int persistentLogSize = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      lastError = prefs.getString('last_error');

      final severeErrors = logger.entries.where((e) => e.level == 'SEVERE').take(5).map((e) {
        final sb = StringBuffer('${e.time.hour}:${e.time.minute} - ${e.message}');
        if (e.error != null) sb.write('\n  Error: ${e.error}');
        if (e.stackTrace != null) {
          final trace = e.stackTrace.toString().split('\n').take(3).join('\n  ');
          sb.write('\n  $trace');
        }
        return sb.toString();
      }).toList();
      recentErrors.addAll(severeErrors);

      final warnings = logger.entries
          .where((e) => e.level == 'WARNING')
          .take(5)
          .map((e) => '${e.time.hour}:${e.time.minute} - ${e.message}')
          .toList();
      recentWarnings.addAll(warnings);

      persistentLogSize = await logger.getPersistentLogSize();
    } on Object catch (_) {}

    // App version
    String appVersion = '';
    String buildNumber = '';
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = info.version;
      buildNumber = info.buildNumber;
    } on Object catch (_) {}

    // Device info
    String deviceModel = 'Неизвестно';
    String deviceManufacturer = '';
    String deviceOS = Platform.operatingSystemVersion;
    String deviceBrand = '';
    try {
      final deviceInfo = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final android = await deviceInfo.androidInfo;
        deviceModel = android.model;
        deviceManufacturer = android.manufacturer;
        deviceBrand = android.brand;
        deviceOS = 'Android ${android.version.release} (SDK ${android.version.sdkInt})';
      } else if (Platform.isIOS) {
        final ios = await deviceInfo.iosInfo;
        deviceModel = ios.model;
        deviceManufacturer = 'Apple';
        deviceBrand = 'Apple';
        deviceOS = 'iOS ${ios.systemVersion}';
      } else if (Platform.isMacOS) {
        final mac = await deviceInfo.macOsInfo;
        deviceModel = mac.model;
        deviceManufacturer = 'Apple';
        deviceBrand = 'Apple';
        deviceOS = 'macOS ${mac.osRelease}';
      }
    } on Object catch (_) {}

    return DiagnosticsInfo(
      appVersion: appVersion,
      buildNumber: buildNumber,
      platform: Platform.operatingSystem,
      totalBooks: totalBooks,
      fb2Count: fb2Count,
      epubCount: epubCount,
      dbSize: dbSize,
      lastError: lastError,
      recentErrors: recentErrors,
      recentWarnings: recentWarnings,
      persistentLogSize: persistentLogSize,
      dbOk: dbOk,
      storageOk: storageOk,
      storageFree: storageFree,
      appSize: appSize,
      deviceModel: deviceModel,
      deviceManufacturer: deviceManufacturer,
      deviceBrand: deviceBrand,
      deviceOS: deviceOS,
      screenWidth: screenWidth,
      screenHeight: screenHeight,
      pixelRatio: pixelRatio,
      orientation: orientation,
      brightness: brightness,
      textScale: textScale,
      paddingTop: padding.top,
      paddingBottom: padding.bottom,
      viewInsetsBottom: viewInsets.bottom,
    );
  }

  Future<void> _exportReport(BuildContext context, DiagnosticsInfo info) async {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final dateFile =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final connection = await _connection;
    final log = (await AppLogger().readPersistentLog()).split('\n');
    final lines = [
      '=== Glibusta Health Report ===',
      'Date: $dateStr',
      '',
      '--- Device ---',
      'Model: ${info.deviceManufacturer.isNotEmpty ? "${info.deviceManufacturer} " : ""}${info.deviceModel}',
      'OS: ${info.deviceOS}',
      'Screen: ${info.screenWidth.toStringAsFixed(0)}x${info.screenHeight.toStringAsFixed(0)} @${info.pixelRatio}x',
      'Orientation: ${info.orientation}',
      'Brightness: ${info.brightness}',
      'Text Scale: ${info.textScale}',
      if (info.paddingTop > 0)
        'Padding: top=${info.paddingTop.toStringAsFixed(0)} bottom=${info.paddingBottom.toStringAsFixed(0)}',
      if (info.viewInsetsBottom > 0) 'Keyboard: ${info.viewInsetsBottom.toStringAsFixed(0)}px',
      '',
      '--- System ---',
      'DB: ${info.dbOk ? "OK" : "ERROR"}',
      'Storage: ${info.storageOk ? "OK" : "ERROR"} (${info.storageFree} free)',
      'Connectivity: ${connection.ok ? "OK" : "ERROR"} (${connection.type})',
      '',
      '--- App ---',
      'Version: ${info.appVersion}+${info.buildNumber}',
      'Platform: ${info.platform}',
      'Books: ${info.totalBooks} (FB2: ${info.fb2Count}, EPUB: ${info.epubCount})',
      'DB Size: ${info.dbSize}',
      'App Size: ${info.appSize}',
      '',
      '--- Errors ---',
      'Last: ${info.lastError ?? "None"}',
      ...info.recentErrors.map((e) => '  $e'),
      '',
      '--- Warnings ---',
      if (info.recentWarnings.isEmpty) '  None',
      ...info.recentWarnings.map((w) => '  $w'),
      '',
      // Also of the starts before: a crash is there.
      '--- Log ---',
      ...log.skip(math.max(0, log.length - 300)),
    ];
    final report = LogEntry.hideSites(lines.join('\n'));

    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/glibusta-logs-$dateFile.txt');
      await file.writeAsString(report);
      final result = await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: 'Glibusta Logs $dateStr'),
      );
      if (result.status != ShareResultStatus.success) return;
    } on Object catch (_) {
      await Clipboard.setData(ClipboardData(text: report));
      if (!context.mounted) return;
      unawaited(SmartDialog.showToast('Отчёт скопирован'));
      return;
    }
    if (!context.mounted) return;
    unawaited(SmartDialog.showToast('Отчёт отправлен'));
  }

  Future<void> _clearLog(BuildContext context, WidgetRef ref) async {
    final logger = ref.read(appLoggerProvider);
    await logger.clearPersistentLog();
    if (!context.mounted) return;
    unawaited(SmartDialog.showToast('Лог очищен'));
  }

  Future<void> _runDiagnostics() async {
    unawaited(SmartDialog.showToast('Проверка...'));
    final info = _gatherInfo(context, ref);
    final connection = _checkConnection();
    await (info, connection).wait;
    if (!mounted) return;
    setState(() {
      _infoFuture = info;
      _connection = connection;
    });
    unawaited(SmartDialog.showToast('Проверка завершена'));
  }
}

typedef _Connection = ({bool ok, String type});

class _HealthItem {
  const _HealthItem(this.label, this.ok);
  final String label;
  final bool ok;
}

class DiagnosticsInfo {
  final String appVersion;
  final String buildNumber;
  final String platform;
  final int totalBooks;
  final int fb2Count;
  final int epubCount;
  final String dbSize;
  final String? lastError;
  final List<String> recentErrors;
  final List<String> recentWarnings;
  final int persistentLogSize;
  final bool dbOk;
  final bool storageOk;
  final String storageFree;
  final String appSize;
  final String deviceModel;
  final String deviceManufacturer;
  final String deviceBrand;
  final String deviceOS;
  final double screenWidth;
  final double screenHeight;
  final double pixelRatio;
  final String orientation;
  final String brightness;
  final String textScale;
  final double paddingTop;
  final double paddingBottom;
  final double viewInsetsBottom;

  DiagnosticsInfo({
    required this.appVersion,
    required this.buildNumber,
    required this.platform,
    required this.totalBooks,
    required this.fb2Count,
    required this.epubCount,
    required this.dbSize,
    this.lastError,
    this.recentErrors = const [],
    this.recentWarnings = const [],
    this.persistentLogSize = 0,
    required this.dbOk,
    required this.storageOk,
    required this.storageFree,
    required this.appSize,
    required this.deviceModel,
    required this.deviceManufacturer,
    required this.deviceBrand,
    required this.deviceOS,
    required this.screenWidth,
    required this.screenHeight,
    required this.pixelRatio,
    required this.orientation,
    required this.brightness,
    required this.textScale,
    required this.paddingTop,
    required this.paddingBottom,
    required this.viewInsetsBottom,
  });
}

Future<bool> _probeServer(
  String baseUrl, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  String ua;
  try {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('device_user_agent');
    ua =
        cached ??
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) '
            'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.6778.81 Mobile Safari/537.36';
  } on Object {
    ua =
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.6778.81 Mobile Safari/537.36';
  }
  final dio = Dio(
    BaseOptions(
      connectTimeout: timeout,
      receiveTimeout: timeout,
      headers: {
        'User-Agent': ua,
        'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
        'Accept-Language': 'ru-RU,ru;q=0.9,en-US;q=0.8,en;q=0.7',
      },
    ),
  );
  (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
    return HttpClient()..badCertificateCallback = kDebugMode ? (_, _, _) => true : null;
  };
  try {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    // Not HEAD: the site answers 400 to it. Other codes than 2xx are thrown by Dio.
    await dio.get<String>('$normalizedBase/opds/');
    return true;
  } on Object catch (_) {
    return false;
  } finally {
    dio.close(force: true);
  }
}
