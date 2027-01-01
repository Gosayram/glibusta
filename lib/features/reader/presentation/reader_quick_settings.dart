import 'dart:async';
import 'dart:developer' as developer;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/fonts/custom_font_helper.dart';
import '../../../core/fonts/font_download_service.dart';
import '../../../core/platform/adaptive_context.dart';
import '../../library/domain/book_file_repository.dart';
import '../../settings/presentation/font_download_screen.dart' show fontListProvider;
import '../../settings/presentation/low_vision_switch.dart';
import '../data/color_preset_service.dart';
import '../data/per_book_settings_service.dart';
import '../data/reader_colors.dart';
import '../domain/reader.dart';
import 'color_preset_provider.dart';
import 'reader_controller.dart';
import 'reader_custom_css_editor.dart';
import 'reader_providers.dart';
import 'reader_typography_provider.dart';
import 'reading_break_reminder.dart';

class _TypographyPreset {
  const _TypographyPreset(
    this.name,
    this.font,
    this.fontSize,
    this.lineHeight,
    this.margin,
    this.paragraphSpacing,
    this.paragraphFirstLineIndent,
    this.textAlign,
    this.theme,
  );
  final String name;
  final ReaderFont font;
  final int fontSize;
  final double lineHeight;
  final double margin;
  final double paragraphSpacing;
  final double paragraphFirstLineIndent;
  final ReaderTextAlign textAlign;
  final ReaderTheme theme;
}

class ReaderQuickSettingsSheet extends ConsumerStatefulWidget {
  const ReaderQuickSettingsSheet({super.key, this.bookId});

  final String? bookId;

  @override
  ConsumerState<ReaderQuickSettingsSheet> createState() => _ReaderQuickSettingsSheetState();
}

class _ReaderQuickSettingsSheetState extends ConsumerState<ReaderQuickSettingsSheet> {
  static const _tabs = ['Вид', 'Текст', 'Режим', 'Жесты'];

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(readerSettingsProvider);
    final notifier = ref.read(readerSettingsProvider.notifier);
    final isEink = settings.eink;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: isEink ? Colors.white : scheme.surfaceContainerLow,
        borderRadius: isEink ? null : BorderRadius.circular(28),
        border: isEink ? const Border(top: BorderSide()) : null,
      ),
      padding: const EdgeInsets.only(top: 12),
      child: SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: theme.textTheme.bodyMedium!.copyWith(color: isEink ? Colors.black : null),
          child: DefaultTabController(
            length: _tabs.length,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isEink ? Colors.black54 : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(isEink ? 0 : 2),
                  ),
                ),
                const SizedBox(height: 4),
                TabBar(
                  labelColor: isEink ? Colors.black : null,
                  unselectedLabelColor: isEink ? Colors.black : null,
                  indicatorColor: isEink ? Colors.black : null,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  tabs: [
                    for (final tab in _tabs)
                      Tab(
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text(tab)),
                      ),
                  ],
                ),
                SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.5,
                  child: TabBarView(
                    children: [
                      _buildLookPage(context, settings, notifier, isEink: isEink),
                      _buildTextPage(context, settings, notifier, isEink: isEink),
                      _buildModePage(context, settings, notifier, isEink: isEink),
                      _buildGesturesPage(settings, notifier, isEink: isEink),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(List<Widget> children) => ListView.separated(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
    itemCount: children.length,
    separatorBuilder: (_, _) => const SizedBox(height: 16),
    itemBuilder: (_, index) => children[index],
  );

  Widget _section(String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [_SectionTitle(title), child],
  );

  /// Settings changed rarely stay folded until asked for.
  Widget _group(String title, List<Widget> children) => ExpansionTile(
    key: PageStorageKey(title),
    title: Text(title),
    shape: const Border(),
    collapsedShape: const Border(),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 16),
    children: [
      Column(
        // Without a key of its own a list inside reads "unfolded" as its scroll offset.
        key: PageStorageKey('$title: content'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: children,
      ),
    ],
  );

  // ── Вид: what is changed most often ──

  Widget _buildLookPage(
    BuildContext context,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    required bool isEink,
  }) {
    return _page([
      if (!isEink)
        const Material(
          type: MaterialType.transparency,
          child: LowVisionSwitch(contentPadding: EdgeInsets.zero),
        ),
      _section('Размер шрифта', _buildFontSizeRow(settings, notifier)),
      _section(
        'Цвет страницы',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildThemeRow(context, settings, notifier, isEink: isEink),
            // Several squares look alike: the name tells which one is on.
            if (settings.activeColorPresetId.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ExcludeSemantics(
                  child: Text(
                    settings.theme.displayName,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      _section('Яркость', _buildBrightnessRow(settings, notifier)),
      _section('Тёплый фильтр', _buildWarmthRow(settings, notifier)),
      _group('Свои цвета и фон', [
        _buildColorPresetRow(context, ref, settings, notifier, isEink: isEink),
        _section(
          'Текстура фона',
          _buildBackgroundStyleRow(context, settings, notifier, isEink: isEink),
        ),
        _buildToggleRow(
          'Режим для E-ink экрана',
          Icons.contrast,
          settings.eink,
          notifier.updateEink,
          isEink: isEink,
        ),
      ]),
      _group('Цвет панелей', [_buildUiThemeRow(context, settings, notifier, isEink: isEink)]),
      _group('Смена темы по времени', [_buildAutoThemeRow(settings, notifier)]),
    ]);
  }

  // ── Текст ──

  Widget _buildTextPage(
    BuildContext context,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    required bool isEink,
  }) {
    final bookId = widget.bookId;
    return _page([
      Column(
        children: [
          Row(
            children: [
              const Expanded(child: _SectionTitle('Готовые наборы')),
              IconButton(
                key: const ValueKey('reset-typography-settings'),
                icon: const Icon(Icons.restart_alt),
                tooltip: 'Сбросить настройки типографики',
                onPressed: notifier.resetTypography,
              ),
            ],
          ),
          _buildPresetRow(settings, notifier, isEink: isEink),
        ],
      ),
      _section(
        'Шрифт',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildFontRow(ref, settings, notifier),
            _buildCustomFontTile(context, notifier),
          ],
        ),
      ),
      _section('Между строками', _buildLineHeightRow(settings, notifier)),
      _section('Поля', _buildMarginRow(settings, notifier)),
      _section('Выравнивание', _buildTextAlignRow(settings, notifier)),
      if (bookId != null)
        _group('Только для этой книги', [
          _buildPerBookSection(context, ref, bookId, settings),
          _buildPerBookTypographySection(context, ref, bookId, settings),
        ]),
      _group('Абзацы', [
        _section('Начало абзаца', _buildParagraphIndentModeRow(settings, notifier)),
        if (settings.paragraphIndentMode != ParagraphIndentMode.emptyLine)
          _buildSliderRow(
            'Отступ',
            settings.paragraphFirstLineIndent / 64.0,
            0.0,
            1.0,
            (v) => notifier.updateParagraphFirstLineIndent(v * 64.0),
          ),
        _buildSliderRow(
          'Между абзацами',
          settings.paragraphSpacing / 64.0,
          0.0,
          1.0,
          (v) => notifier.updateParagraphSpacing(v * 64.0),
        ),
        _section('Ширина текста', _buildReaderWidthRow(settings, notifier)),
      ]),
      _group('Буквы и слова', [
        _section('Толщина шрифта', _buildFontWeightRow(settings, notifier)),
        _section('Размер шрифта заметок', _buildNoteFontSizeRow(settings, notifier)),
        _buildSliderRow(
          'Между буквами',
          settings.letterSpacing + 0.5,
          0.0,
          1.0,
          (v) => notifier.updateLetterSpacing(v - 0.5),
        ),
        _buildSliderRow(
          'Между словами',
          (settings.wordSpacing + 2.0) / 4.0,
          0.0,
          1.0,
          (v) => notifier.updateWordSpacing(v * 4.0 - 2.0),
        ),
        _buildToggleRow(
          'Переносы слов',
          Icons.wrap_text,
          settings.hyphenation,
          notifier.updateHyphenation,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Старинные цифры',
          Icons.numbers,
          settings.oldStyleFigures,
          notifier.updateOldStyleFigures,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Капители',
          Icons.text_fields,
          settings.smallCaps,
          notifier.updateSmallCaps,
          isEink: isEink,
        ),
      ]),
      _group('Изображения', [
        _buildToggleRow(
          'Показывать изображения',
          Icons.image_outlined,
          settings.showImages,
          notifier.updateShowImages,
          isEink: isEink,
        ),
        if (settings.showImages) ...[
          _buildSliderRow(
            'Скругление',
            settings.imageCornerRadius / 32,
            0.0,
            1.0,
            (v) => notifier.updateImageCornerRadius(v * 32),
          ),
          _buildSliderRow('Ширина', settings.imageWidth, 0.3, 1.0, notifier.updateImageWidth),
          _section('Положение', _buildImageAlignmentRow(settings, notifier)),
          _section('Цветовой эффект', _buildImageColorEffectRow(settings, notifier)),
        ],
      ]),
      _group('Кодировка и стили книги', [
        if (bookId != null) _section('Кодировка', _EncodingRow(bookId: bookId)),
        _section('Направление текста', _buildTextDirectionRow(settings, notifier)),
        // LW-10.3: Ignore book CSS overrides
        _buildToggleRow(
          'Игнорировать выравнивание книги',
          Icons.format_align_left,
          settings.ignoreBookAlignment,
          notifier.updateIgnoreBookAlignment,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Игнорировать отступы книги',
          Icons.format_indent_increase,
          settings.ignoreBookIndent,
          notifier.updateIgnoreBookIndent,
          isEink: isEink,
        ),
        // LW-10.1: Custom CSS editor
        ReaderCustomCssEditor(css: settings.customCss, onChanged: notifier.updateCustomCss),
      ]),
    ]);
  }

  // ── Режим ──

  Widget _buildModePage(
    BuildContext context,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    required bool isEink,
  }) {
    return _page([
      _section(
        'Режим чтения',
        _enumChoiceChips(
          current: settings.mode,
          labels: const {
            ReaderMode.paginated: 'Страницы',
            ReaderMode.continuous: 'Прокрутка',
            ReaderMode.focus: 'Фокус',
            ReaderMode.rsvp: 'По словам',
          },
          onChanged: notifier.updateMode,
        ),
      ),
      if (settings.mode == ReaderMode.paginated && context.canUseTwoPageMode)
        _buildToggleRow(
          'Две колонки',
          Icons.view_column,
          settings.twoPageEnabled,
          (enabled) => unawaited(
            _updateTwoPagePreference(context: context, notifier: notifier, enabled: enabled),
          ),
          isEink: isEink,
        ),
      if (settings.mode == ReaderMode.rsvp)
        _buildSliderRow(
          'Скорость (слов/мин)',
          (settings.rsvpWpm - 100) / 900,
          0.0,
          1.0,
          (v) => notifier.updateRsvpWpm((v * 900 + 100).round()),
        ),
      if (settings.mode == ReaderMode.continuous)
        _buildToggleRow(
          'Привязка к границам глав',
          Icons.swap_vert,
          settings.scrollSnap,
          notifier.updateScrollSnap,
          isEink: isEink,
        ),
      _section('Анимация страниц', _buildPageTurnAnimationRow(settings, notifier)),
      _buildToggleRow(
        'Не выключать экран',
        Icons.screen_lock_portrait,
        settings.keepScreenAwake,
        notifier.updateKeepScreenAwake,
        isEink: isEink,
      ),
      _buildToggleRow(
        'Восстанавливать позицию',
        Icons.restore,
        settings.restoreLastPosition,
        notifier.updateRestoreLastPosition,
        isEink: isEink,
      ),
      _group('Панели', [
        _buildToggleRow(
          'Информация сверху',
          Icons.info_outline,
          settings.showTopInfoBar,
          notifier.updateShowTopInfoBar,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Панель инструментов',
          Icons.tune,
          settings.showTopToolbar,
          notifier.updateShowTopToolbar,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Нижняя панель',
          Icons.vertical_align_bottom,
          settings.showBottomBar,
          notifier.updateShowBottomBar,
          isEink: isEink,
        ),
        _section('На нижней панели', _buildBottomBarContentRow(settings, notifier)),
        _section('Полоса прогресса', _buildProgressBarPositionRow(settings, notifier)),
        _section('Скрывать панели через, секунд', _buildAutoHideRow(settings, notifier)),
        _buildToggleRow(
          'Скрывать панели при прокрутке',
          Icons.speed,
          settings.hideBarsOnFastScroll,
          notifier.updateHideBarsOnFastScroll,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Полоса прокрутки',
          Icons.view_sidebar_outlined,
          settings.scrollbarIndicator,
          notifier.updateScrollbarIndicator,
          isEink: isEink,
        ),
      ]),
      _group('Экран', [
        _section('Ориентация экрана', _buildOrientationLockRow(settings, notifier)),
        _section('Полноэкранный режим', _buildFullScreenModeRow(settings, notifier)),
      ]),
      _group('Помощь глазам и вниманию', [
        _buildReadingBreakReminderSettings(isEink: isEink),
        _buildToggleRow(
          'Bionic Reading',
          Icons.format_bold,
          settings.bionicReading,
          notifier.updateBionicReading,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Расширитель восприятия',
          Icons.view_sidebar_outlined,
          settings.perceptionExpander,
          notifier.updatePerceptionExpander,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Горизонтальный лимитер',
          Icons.center_focus_strong,
          settings.horizontalLimiter,
          notifier.updateHorizontalLimiter,
          isEink: isEink,
        ),
        if (settings.horizontalLimiter) ...[
          _buildSliderRow(
            'Высота зоны',
            settings.horizontalLimiterHeight,
            0.2,
            0.9,
            notifier.updateHorizontalLimiterHeight,
          ),
          _buildSliderRow(
            'Смещение',
            settings.horizontalLimiterOffset,
            0.1,
            0.9,
            notifier.updateHorizontalLimiterOffset,
          ),
          _buildSliderRow(
            'Затемнение',
            settings.horizontalLimiterDimming,
            0.0,
            0.5,
            notifier.updateHorizontalLimiterDimming,
          ),
          _buildToggleRow(
            'Линии-разделители',
            Icons.horizontal_rule,
            settings.horizontalLimiterLines,
            notifier.updateHorizontalLimiterLines,
            isEink: isEink,
          ),
        ],
      ]),
    ]);
  }

  // ── Жесты ──

  Widget _buildGesturesPage(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    required bool isEink,
  }) {
    return _page([
      _buildToggleRow(
        'Касание слева и справа листает',
        Icons.touch_app_outlined,
        settings.tapTurnsPages,
        notifier.updateTapTurnsPages,
        isEink: isEink,
      ),
      if (settings.tapTurnsPages)
        _buildSliderRow(
          'Ширина боковой зоны',
          settings.tapZoneWidth,
          0.1,
          0.5,
          notifier.updateTapZoneWidth,
        ),
      _section('Двойной тап', _buildDoubleTapActionRow(settings, notifier)),
      _section('Долгое нажатие', _buildLongPressActionRow(settings, notifier)),
      _buildToggleRow(
        'Кнопки громкости листают страницы',
        Icons.volume_up,
        settings.volumeButtonsEnabled,
        notifier.updateVolumeButtonsEnabled,
        isEink: isEink,
      ),
      _buildToggleRow(
        'Вибрация при перелистывании',
        Icons.vibration,
        settings.pageTurnHaptic,
        notifier.updatePageTurnHaptic,
        isEink: isEink,
      ),
      _group('Свайпы', [
        _section('Горизонтальный жест', _buildHorizontalGestureRow(settings, notifier)),
        _section('Чувствительность', _buildHorizontalGestureScrollRow(settings, notifier)),
        _buildToggleRow(
          'Вертикальный: яркость и теплота',
          Icons.swipe_up,
          settings.verticalSwipeBrightness,
          notifier.updateVerticalSwipeBrightness,
          isEink: isEink,
        ),
        _buildToggleRow(
          'Два пальца: главы и назад',
          Icons.swipe_vertical,
          settings.twoFingerChapterNavigation,
          notifier.updateTwoFingerChapterNavigation,
          isEink: isEink,
        ),
      ]),
      _group('Углы экрана', [
        _buildCornerTapMap(settings, notifier),
        _buildCornerLongPressMap(settings, notifier),
      ]),
    ]);
  }

  Future<void> _updateTwoPagePreference({
    required BuildContext context,
    required ReaderSettingsNotifier notifier,
    required bool enabled,
  }) async {
    final bookId = widget.bookId;
    if (bookId == null) {
      notifier.updateTwoPageEnabled(enabled);
      return;
    }

    notifier.applyPerBookTwoPageEnabled(enabled);
    try {
      await ref
          .read(perBookSettingsServiceProvider)
          .saveTwoPageLayoutPreference(
            bookId: bookId,
            deviceClass: readerLayoutDeviceClassFor(
              canUseTwoPageMode: context.canUseTwoPageMode,
            ),
            enabled: enabled,
          );
    } on Object catch (error, stackTrace) {
      developer.log(
        'Failed to save the per-book two-page preference',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Widget _buildReadingBreakReminderSettings({bool isEink = false}) {
    final controller = ref.watch(readingBreakReminderControllerProvider);
    final reminderSettings = controller.state.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildToggleRow(
          'Напомнить сделать паузу (эта сессия)',
          Icons.visibility_outlined,
          reminderSettings.enabled,
          (enabled) => setState(
            () => controller.configure(reminderSettings.copyWith(enabled: enabled)),
          ),
          isEink: isEink,
        ),
        if (reminderSettings.enabled)
          DropdownButton<ReadingBreakInterval>(
            value: reminderSettings.interval,
            isExpanded: true,
            items: [
              for (final interval in ReadingBreakInterval.values)
                DropdownMenuItem(
                  value: interval,
                  child: Text('Каждые ${interval.duration.inMinutes} минут'),
                ),
            ],
            onChanged: (interval) {
              if (interval == null) return;
              setState(() => controller.configure(reminderSettings.copyWith(interval: interval)));
            },
          ),
      ],
    );
  }

  // ── Typography presets ──

  Widget _buildPresetRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    bool isEink = false,
  }) {
    const presets = <_TypographyPreset>[
      _TypographyPreset(
        'Классика',
        ReaderFont.literata,
        18,
        1.6,
        20,
        20,
        0,
        ReaderTextAlign.left,
        ReaderTheme.sepia,
      ),
      _TypographyPreset(
        'Компактно',
        ReaderFont.inter,
        14,
        1.3,
        12,
        14,
        0,
        ReaderTextAlign.left,
        ReaderTheme.light,
      ),
      _TypographyPreset(
        'Комфортно',
        ReaderFont.literata,
        22,
        1.8,
        24,
        24,
        16,
        ReaderTextAlign.left,
        ReaderTheme.paper,
      ),
      _TypographyPreset(
        'Минимализм',
        ReaderFont.system,
        16,
        1.5,
        16,
        18,
        0,
        ReaderTextAlign.left,
        ReaderTheme.system,
      ),
    ];

    final scheme = Theme.of(context).colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: textScaler.scale(72),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: presets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final p = presets[i];
          final active =
              settings.font == p.font &&
              settings.fontSize.round() == p.fontSize &&
              settings.lineHeight == p.lineHeight;
          return Semantics(
            button: true,
            selected: active,
            child: GestureDetector(
              onTap: () => notifier.applyTypographyPreset(
                font: p.font,
                fontSize: p.fontSize,
                lineHeight: p.lineHeight,
                margin: p.margin,
                paragraphSpacing: p.paragraphSpacing,
                paragraphFirstLineIndent: p.paragraphFirstLineIndent,
                textAlign: p.textAlign,
                theme: p.theme,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: textScaler.scale(100),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isEink
                      ? (active ? Colors.black : Colors.white)
                      : (active ? scheme.secondaryContainer : scheme.surfaceContainerHigh),
                  borderRadius: BorderRadius.circular(isEink ? 0 : 12),
                  border: isEink ? Border.all() : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      p.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isEink
                            ? (active ? Colors.white : Colors.black)
                            : (active ? scheme.onSecondaryContainer : scheme.onSurface),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aa ${p.fontSize}',
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: p.font.fontFamily,
                        color: isEink
                            ? (active ? Colors.white70 : Colors.black54)
                            : (active ? scheme.onSecondaryContainer : scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Shared builders ──

  static Widget _buildThemeRow(
    BuildContext context,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    bool isEink = false,
  }) {
    // "System" follows the app; the panel itself may be dark because of the page.
    final brightness = Theme.of(Navigator.of(context, rootNavigator: true).context).brightness;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: ReaderTheme.values.map((theme) {
        final isSelected = settings.activeColorPresetId.isEmpty && settings.theme == theme;
        final colors = ReaderColors.forThemeWithContext(theme, brightness);
        final preview = colors.preview;
        return Semantics(
          button: true,
          selected: isSelected,
          label: '${theme.displayName}. ${preview.semanticLabel}',
          hint: 'Двойное касание для выбора темы.',
          excludeSemantics: true,
          child: Tooltip(
            message: '${theme.displayName}\n${preview.semanticLabel}',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => notifier.updateTheme(theme),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.scaffold,
                    borderRadius: BorderRadius.circular(isEink ? 0 : 8),
                    border: Border.all(
                      color: isEink
                          ? Colors.black
                          : (isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      'Aa',
                      style: TextStyle(
                        color: isEink ? Colors.black : colors.text,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  static Widget _buildBackgroundStyleRow(
    BuildContext context,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    bool isEink = false,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: BackgroundStyle.values.map((style) {
        final isSelected = settings.backgroundStyle == style;
        final preview = _backgroundStylePreview(style);
        return Semantics(
          button: true,
          selected: isSelected,
          label: style.displayName,
          hint: 'Двойное касание для выбора текстуры фона.',
          excludeSemantics: true,
          child: Tooltip(
            message: style.displayName,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => notifier.updateBackgroundStyle(style),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: preview,
                    borderRadius: BorderRadius.circular(isEink ? 0 : 8),
                    border: Border.all(
                      color: isEink
                          ? Colors.black
                          : (isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      'Aa',
                      style: TextStyle(
                        color: switch (style) {
                          BackgroundStyle.solid => Theme.of(context).colorScheme.onSurfaceVariant,
                          BackgroundStyle.darkPaper => Colors.white70,
                          _ => Colors.black54,
                        },
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  static Gradient? _backgroundStylePreview(BackgroundStyle style) {
    return switch (style) {
      BackgroundStyle.solid => null,
      BackgroundStyle.paper => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF8F4EC), Color(0xFFF0EBE0)],
      ),
      BackgroundStyle.parchment => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFE8D5B7), Color(0xFFD4BC94)],
      ),
      BackgroundStyle.darkPaper => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A2725), Color(0xFF1E1C1A)],
      ),
      BackgroundStyle.warmSepia => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF0E0C0), Color(0xFFE0D0A8)],
      ),
    };
  }

  static Widget _buildUiThemeRow(
    BuildContext context,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    bool isEink = false,
  }) {
    final brightness = Theme.of(Navigator.of(context, rootNavigator: true).context).brightness;
    final isSynced = settings.uiTheme == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildToggleRow(
          'Как у страницы',
          Icons.link,
          isSynced,
          (synced) => notifier.updateUiTheme(synced ? null : settings.theme),
          isEink: isEink,
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: isSynced ? 0.4 : 1.0,
          child: IgnorePointer(
            ignoring: isSynced,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ReaderTheme.values.map((theme) {
                final current = settings.effectiveUiTheme;
                final isSelected = current == theme;
                final colors = ReaderColors.forThemeWithContext(theme, brightness);
                final preview = colors.preview;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: '${theme.displayName}. ${preview.semanticLabel}',
                  hint: 'Двойное касание для выбора темы интерфейса.',
                  excludeSemantics: true,
                  child: Tooltip(
                    message: '${theme.displayName}\n${preview.semanticLabel}',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => notifier.updateUiTheme(theme),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colors.scaffold,
                            borderRadius: BorderRadius.circular(isEink ? 0 : 8),
                            border: Border.all(
                              color: isEink
                                  ? Colors.black
                                  : (isSelected
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(
                                            context,
                                          ).colorScheme.outline.withValues(alpha: 0.3)),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              'Aa',
                              style: TextStyle(
                                color: isEink ? Colors.black : colors.text,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColorPresetRow(
    BuildContext context,
    WidgetRef ref,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier, {
    bool isEink = false,
  }) {
    final presetsAsync = ref.watch(colorPresetListProvider);
    return presetsAsync.when(
      data: (presets) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: presets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final preset = presets[index];
                final isSelected = settings.activeColorPresetId == preset.id;
                final preview = ReaderColorPreview.fromColors(
                  background: preset.backgroundColor,
                  text: preset.fontColor,
                  link: ReaderColors.forTheme(settings.theme).link,
                );
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: '${preset.name}. ${preview.semanticLabel}',
                  hint: 'Двойное касание для выбора. Долгое нажатие для редактирования.',
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    onTap: () => notifier.updateActiveColorPresetId(preset.id),
                    onLongPress: () => _showColorPresetEditor(
                      context,
                      ref,
                      preset,
                      notifier,
                    ),
                    child: Tooltip(
                      message: '${preset.name}\n${preview.semanticLabel}',
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: preset.backgroundColor,
                          borderRadius: BorderRadius.circular(isEink ? 0 : 8),
                          border: Border.all(
                            color: isEink
                                ? Colors.black
                                : (isSelected
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(
                                          context,
                                        ).colorScheme.outline.withValues(alpha: 0.3)),
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            'Aa',
                            style: TextStyle(
                              color: preset.fontColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton.icon(
                icon: const Icon(Icons.add_circle_outline, size: 20),
                label: const Text('Добавить'),
                onPressed: () => _showColorPresetEditor(context, ref, null, notifier),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Долгое нажатие на набор — изменить',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  void _showColorPresetEditor(
    BuildContext context,
    WidgetRef ref,
    ColorPreset? existing,
    ReaderSettingsNotifier notifier,
  ) {
    var bgColor = existing?.backgroundColor ?? Colors.white;
    var fgColor = existing?.fontColor ?? Colors.black87;
    var linkColor = existing?.linkColor ?? Colors.blue.shade700;
    var highlightColor = existing?.highlightColor ?? const Color(0x40FFEB3B);
    final nameController = TextEditingController(text: existing?.name ?? '');

    unawaited(
      showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            // The large print does not fit otherwise.
            scrollable: true,
            title: Text(existing != null ? 'Редактировать' : 'Новый пресет'),
            content: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'Название'),
                  ),
                  const SizedBox(height: 16),
                  _buildColorPickerRow(
                    ctx,
                    'Фон',
                    bgColor,
                    (c) => setDialogState(() => bgColor = c),
                  ),
                  const SizedBox(height: 8),
                  _buildColorPickerRow(
                    ctx,
                    'Текст',
                    fgColor,
                    (c) => setDialogState(() => fgColor = c),
                  ),
                  const SizedBox(height: 8),
                  _buildColorPickerRow(
                    ctx,
                    'Ссылки',
                    linkColor,
                    (c) => setDialogState(() => linkColor = c),
                  ),
                  const SizedBox(height: 8),
                  _buildColorPickerRow(
                    ctx,
                    'Выделение',
                    highlightColor,
                    (c) => setDialogState(() => highlightColor = c),
                  ),
                  const SizedBox(height: 16),
                  // Live preview card
                  _PresetPreviewCard(
                    background: bgColor,
                    text: fgColor,
                    link: linkColor,
                    highlight: highlightColor,
                  ),
                  const SizedBox(height: 12),
                  _ContrastWarning(background: bgColor, foreground: fgColor),
                  _ContrastWarning(background: bgColor, foreground: linkColor),
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await ref.read(colorPresetListProvider.notifier).remove(existing.id);
                    final currentSettings = ref.read(readerSettingsProvider);
                    if (currentSettings.activeColorPresetId == existing.id) {
                      notifier.updateActiveColorPresetId('');
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Удалить'),
                ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () {
                  final name = nameController.text.trim().isEmpty
                      ? 'Мой'
                      : nameController.text.trim();
                  final preset = ColorPreset(
                    id: existing?.id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
                    name: name,
                    backgroundColor: bgColor,
                    fontColor: fgColor,
                    linkColor: linkColor,
                    highlightColor: highlightColor,
                  );
                  if (existing != null) {
                    unawaited(ref.read(colorPresetListProvider.notifier).updatePreset(preset));
                  } else {
                    unawaited(ref.read(colorPresetListProvider.notifier).add(preset));
                  }
                  notifier.updateActiveColorPresetId(preset.id);
                  Navigator.of(ctx).pop();
                },
                child: const Text('Сохранить'),
              ),
            ],
          ),
        ),
      ).whenComplete(nameController.dispose),
    );
  }

  static Widget _buildColorPickerRow(
    BuildContext ctx,
    String label,
    Color color,
    ValueChanged<Color> onChanged,
  ) {
    return Row(
      children: [
        IconButton(
          tooltip: '$label: выбрать цвет',
          onPressed: () async {
            final picked = await showColorPicker(context: ctx, initialColor: color);
            if (picked != null) onChanged(picked);
          },
          icon: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.grey),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(fontSize: 13)),
      ],
    );
  }

  static Widget _buildFontRow(
    WidgetRef ref,
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    final downloaded = [
      for (final font in ref.watch(fontListProvider).value ?? const <DownloadableFont>[])
        if (font.isDownloaded) font,
    ];
    final active = ReaderFont.activeCustomFontFamily;
    final isCustom = settings.font == ReaderFont.custom;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final font in ReaderFont.values)
          if (font != ReaderFont.custom)
            ChoiceChip(
              label: Text(font.displayName),
              selected: settings.font == font,
              onSelected: (_) => notifier.updateFont(font),
            ),
        for (final font in downloaded)
          ChoiceChip(
            label: Text(font.name),
            selected: isCustom && active == font.family,
            onSelected: (_) async {
              final file = await FontDownloadService.getFontFile(font.id);
              if (file != null && await CustomFontHelper.pickAndLoad(file.path, font.family)) {
                _applyCustomFont(notifier);
              }
            },
          ),
        if (active != null && downloaded.every((font) => font.family != active))
          ChoiceChip(
            label: Text(active),
            selected: isCustom,
            onSelected: (_) => notifier.updateFont(ReaderFont.custom),
          ),
      ],
    );
  }

  /// The settings hold only "a font of the user", so one such font after another
  /// would change nothing in them and the book would stay as it is.
  static void _applyCustomFont(ReaderSettingsNotifier notifier) => notifier
    ..updateFont(ReaderFont.system)
    ..updateFont(ReaderFont.custom);

  static Widget _buildCustomFontTile(
    BuildContext context,
    ReaderSettingsNotifier notifier,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton.icon(
        icon: const Icon(Icons.font_download_outlined, size: 18),
        label: const Text('Загрузить .ttf'),
        onPressed: () => _pickCustomFont(context, notifier),
      ),
    );
  }

  static Future<void> _pickCustomFont(
    BuildContext context,
    ReaderSettingsNotifier notifier,
  ) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['ttf', 'otf', 'woff', 'woff2'],
      );
      if (file == null || file.path == null) return;
      final familyName = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      final ok = await CustomFontHelper.pickAndLoad(file.path!, familyName);
      if (!ok) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось загрузить шрифт')),
          );
        }
        return;
      }
      _applyCustomFont(notifier);
    } on Object catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e')),
        );
      }
    }
  }

  static Widget _buildFontSizeRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.remove, size: 20),
          tooltip: 'Уменьшить шрифт',
          onPressed: settings.fontSize > minReaderFontSize
              ? () => notifier.updateFontSize(settings.fontSize - 1)
              : null,
        ),
        Expanded(
          child: Slider(
            value: settings.fontSize,
            min: minReaderFontSize,
            max: maxReaderFontSize,
            divisions: (maxReaderFontSize - minReaderFontSize).round(),
            label: '${settings.fontSize.round()}px',
            semanticFormatterCallback: (value) =>
                'Размер шрифта ${value.round()} пунктов, от ${minReaderFontSize.round()} до ${maxReaderFontSize.round()} пунктов',
            onChanged: (v) => notifier.updateFontSize(v),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add, size: 20),
          tooltip: 'Увеличить шрифт',
          onPressed: settings.fontSize < maxReaderFontSize
              ? () => notifier.updateFontSize(settings.fontSize + 1)
              : null,
        ),
        SizedBox(
          width: 40,
          child: Text(
            '${settings.fontSize.round()}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  static Widget _buildNoteFontSizeRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    final effectiveNoteFontSize = settings.noteFontSize ?? settings.fontSize;
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.remove, size: 20),
          tooltip: 'Уменьшить шрифт',
          onPressed: effectiveNoteFontSize > minReaderFontSize
              ? () => notifier.updateNoteFontSize(effectiveNoteFontSize - 1)
              : null,
        ),
        Expanded(
          child: Slider(
            value: effectiveNoteFontSize,
            min: minReaderFontSize,
            max: maxReaderFontSize,
            divisions: (maxReaderFontSize - minReaderFontSize).round(),
            label: '${effectiveNoteFontSize.round()}px',
            semanticFormatterCallback: (value) =>
                'Размер шрифта заметок ${value.round()} пунктов, от ${minReaderFontSize.round()} до ${maxReaderFontSize.round()} пунктов',
            onChanged: (v) => notifier.updateNoteFontSize(v),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add, size: 20),
          tooltip: 'Увеличить шрифт',
          onPressed: effectiveNoteFontSize < maxReaderFontSize
              ? () => notifier.updateNoteFontSize(effectiveNoteFontSize + 1)
              : null,
        ),
        SizedBox(
          width: 40,
          child: Text(
            settings.noteFontSize != null ? '${effectiveNoteFontSize.round()}' : 'Авто',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.restart_alt, size: 18),
          tooltip: 'Сбросить к размеру основного шрифта',
          onPressed: settings.noteFontSize != null ? () => notifier.updateNoteFontSize(null) : null,
        ),
      ],
    );
  }

  static Widget _buildFontWeightRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Row(
      children: [
        const Icon(Icons.straighten, size: 20),
        Expanded(
          child: Slider(
            value: settings.fontWeightDelta,
            min: -1,
            divisions: 4,
            label: settings.fontWeightDelta == 0
                ? 'Норма'
                : settings.fontWeightDelta > 0
                ? 'Жирнее'
                : 'Тоньше',
            onChanged: (v) => notifier.updateFontWeightDelta(v),
          ),
        ),
      ],
    );
  }

  static Widget _buildLineHeightRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    const values = [1.3, 1.4, 1.55, 1.7, 1.9];
    return Wrap(
      spacing: 8,
      children: values.map((v) {
        final isSelected = (settings.lineHeight - v).abs() < 0.01;
        return ChoiceChip(
          label: Text(v.toStringAsFixed(2)),
          selected: isSelected,
          onSelected: (_) => notifier.updateLineHeight(v),
        );
      }).toList(),
    );
  }

  Widget _buildTextAlignRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    const aligns = ReaderTextAlign.values;
    const labels = {
      ReaderTextAlign.left: 'Слева',
      ReaderTextAlign.justify: 'По ширине',
      ReaderTextAlign.center: 'Центр',
      ReaderTextAlign.right: 'Справа',
      ReaderTextAlign.asInBook: 'Как в книге',
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: aligns.map((align) {
        return ChoiceChip(
          label: Text(labels[align] ?? align.name),
          selected: settings.textAlign == align,
          onSelected: (_) => notifier.updateTextAlign(align),
        );
      }).toList(),
    );
  }

  Widget _buildMarginRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    final pct = settings.marginAsPercent;
    const pxValues = [8.0, 12.0, 16.0, 20.0, 24.0, 32.0];
    const pctValues = [2.0, 4.0, 6.0, 8.0, 10.0, 12.0];
    final values = pct ? pctValues : pxValues;
    final unit = pct ? '%' : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!settings.separateMargins)
          Wrap(
            spacing: 8,
            children: values.map((v) {
              final isSelected = (settings.margin - v).abs() < 0.5;
              return ChoiceChip(
                label: Text('${v.round()}$unit'),
                selected: isSelected,
                onSelected: (_) => notifier.updateMargin(v),
              );
            }).toList(),
          )
        else
          _buildSeparateMargins(settings, notifier),
        const SizedBox(height: 4),
        Row(
          children: [
            Switch.adaptive(
              value: settings.separateMargins,
              onChanged: notifier.updateSeparateMargins,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Раздельные отступы',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('px')),
                ButtonSegment(value: true, label: Text('%')),
              ],
              selected: {pct},
              onSelectionChanged: (s) => notifier.updateMarginAsPercent(s.first),
              style: const ButtonStyle(
                visualDensity: VisualDensity(horizontal: -3, vertical: -3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSeparateMargins(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    Widget marginSlider(String label, double value, ValueChanged<double> onChanged) {
      return _buildSliderRow(label, value / 48.0, 0.0, 1.0, (v) => onChanged(v * 48.0));
    }

    return Column(
      children: [
        marginSlider('Сверху', settings.marginTop, notifier.updateMarginTop),
        marginSlider('Снизу', settings.marginBottom, notifier.updateMarginBottom),
        marginSlider('Слева', settings.marginLeft, notifier.updateMarginLeft),
        marginSlider('Справа', settings.marginRight, notifier.updateMarginRight),
      ],
    );
  }

  static Widget _buildAutoThemeRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: AutoThemeMode.values.map((mode) {
            final isSelected = settings.autoThemeMode == mode;
            return ChoiceChip(
              label: Text(mode.displayName),
              selected: isSelected,
              onSelected: (_) => notifier.updateAutoThemeMode(mode),
            );
          }).toList(),
        ),
        if (settings.autoThemeMode == AutoThemeMode.custom) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('День с: ', style: TextStyle(fontSize: 13)),
              DropdownButton<int>(
                value: settings.customDayHour,
                isDense: true,
                items: List.generate(
                  24,
                  (i) => DropdownMenuItem(value: i, child: Text('$i:00')),
                ),
                onChanged: (v) {
                  if (v != null) notifier.updateCustomDayHour(v);
                },
              ),
              const SizedBox(width: 16),
              const Text('Ночь с: ', style: TextStyle(fontSize: 13)),
              DropdownButton<int>(
                value: settings.customNightHour,
                isDense: true,
                items: List.generate(
                  24,
                  (i) => DropdownMenuItem(value: i, child: Text('$i:00')),
                ),
                onChanged: (v) {
                  if (v != null) notifier.updateCustomNightHour(v);
                },
              ),
            ],
          ),
        ],
        if (settings.autoThemeMode != AutoThemeMode.off) ...[
          const SizedBox(height: 12),
          const Text('Ночная тема:', style: TextStyle(fontSize: 13)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                const [
                  ReaderTheme.dark,
                  ReaderTheme.oled,
                  ReaderTheme.bedtime,
                  ReaderTheme.whiteOnBlack,
                  ReaderTheme.yellowOnBlack,
                ].map((theme) {
                  final isSelected = settings.nightTheme == theme;
                  return ChoiceChip(
                    label: Text(theme.displayName),
                    selected: isSelected,
                    onSelected: (_) => notifier.updateNightTheme(theme),
                  );
                }).toList(),
          ),
        ],
      ],
    );
  }

  // ponytail: one generic builder replaces 14 copy-paste enum rows
  static Widget _enumChoiceChips<T extends Enum>({
    required T current,
    required Map<T, String> labels,
    required ValueChanged<T> onChanged,
  }) {
    return Wrap(
      spacing: 8,
      children: labels.entries
          .map(
            (e) => ChoiceChip(
              label: Text(e.value),
              selected: current == e.key,
              onSelected: (_) => onChanged(e.key),
            ),
          )
          .toList(),
    );
  }

  static Widget _buildBrightnessRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Row(
      children: [
        const Icon(Icons.brightness_low, size: 20),
        Expanded(
          child: Slider(
            value: settings.brightness,
            min: 0.2,
            divisions: 8,
            label: '${(settings.brightness * 100).round()}%',
            onChanged: (v) => notifier.updateBrightness(v),
          ),
        ),
        const Icon(Icons.brightness_high, size: 20),
      ],
    );
  }

  static Widget _buildWarmthRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Row(
      children: [
        const Icon(Icons.wb_sunny_outlined, size: 20),
        Expanded(
          child: Slider(
            value: settings.warmth,
            divisions: 10,
            label: '${(settings.warmth * 100).round()}%',
            onChanged: (v) => notifier.updateWarmth(v),
          ),
        ),
        const Icon(Icons.wb_sunny, size: 20, color: Colors.orange),
      ],
    );
  }

  static Widget _buildSliderRow(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(label),
          ),
          Expanded(
            flex: 5,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${(value * 100).round()}%',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  // ponytail: enum rows → inline _enumChoiceChips
  static Widget _buildImageAlignmentRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.imageAlignment,
    labels: const {
      ImageAlignment.start: 'По левому краю',
      ImageAlignment.center: 'По центру',
      ImageAlignment.end: 'По правому краю',
    },
    onChanged: (v) => notifier.updateImageAlignment(v),
  );

  static Widget _buildImageColorEffectRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.imageColorEffect,
    labels: const {
      ImageColorEffect.off: 'Нет',
      ImageColorEffect.grayscale: 'Ч/Б',
      ImageColorEffect.fontColor: 'Цвет шрифта',
      ImageColorEffect.backgroundColor: 'Цвет фона',
    },
    onChanged: (v) => notifier.updateImageColorEffect(v),
  );

  static Widget _buildToggleRow(
    String label,
    IconData icon,
    bool value,
    ValueChanged<bool> onChanged, {
    bool isEink = false,
  }) {
    // The sheet has a colour of its own, which would hide the ripple.
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, size: 20, color: isEink ? Colors.black : null),
        title: Text(label, style: TextStyle(fontSize: 14, color: isEink ? Colors.black : null)),
        value: value,
        onChanged: onChanged,
        activeThumbColor: isEink ? Colors.black : null,
        activeTrackColor: isEink ? Colors.black26 : null,
        inactiveTrackColor: isEink ? Colors.grey.shade300 : null,
      ),
    );
  }

  static Widget _buildAutoHideRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    const values = [0, 3, 5, 10, 15];
    return Wrap(
      spacing: 8,
      children: values.map((v) {
        final isSelected = settings.autoHideDelay == v;
        return ChoiceChip(
          label: Text(v == 0 ? 'Никогда' : '$v'),
          selected: isSelected,
          onSelected: (_) => notifier.updateAutoHideDelay(v),
        );
      }).toList(),
    );
  }

  static Widget _buildProgressBarPositionRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.progressBarPosition,
    labels: const {
      ProgressBarPosition.top: 'Сверху',
      ProgressBarPosition.bottom: 'Снизу',
      ProgressBarPosition.hidden: 'Скрыта',
    },
    onChanged: (v) => notifier.updateProgressBarPosition(v),
  );

  static Widget _buildBottomBarContentRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.bottomBarContent,
    labels: const {
      BottomBarContent.percent: 'Процент',
      BottomBarContent.page: 'Страница',
      BottomBarContent.chapter: 'Глава',
      BottomBarContent.time: 'Время',
      BottomBarContent.none: 'Без подписи',
    },
    onChanged: (v) => notifier.updateBottomBarContent(v),
  );

  static Widget _buildPageTurnAnimationRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.pageTurnAnimation,
    labels: const {
      PageTurnAnimation.none: 'Нет',
      PageTurnAnimation.slide: 'Слайд',
      PageTurnAnimation.fade: 'Затухание',
      PageTurnAnimation.curl: 'Свёртывание',
      PageTurnAnimation.stack: 'Стопка',
    },
    onChanged: (v) => notifier.updatePageTurnAnimation(v),
  );

  static Widget _buildTextDirectionRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.textDirection,
    labels: const {
      ReaderTextDirection.ltr: 'LTR',
      ReaderTextDirection.rtl: 'RTL',
      ReaderTextDirection.auto: 'Авто',
    },
    onChanged: (v) => notifier.updateTextDirection(v),
  );

  static Widget _buildReaderWidthRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Row(
      children: [
        const Icon(Icons.drag_handle, size: 20),
        Expanded(
          child: Slider(
            value: settings.readerWidth,
            min: 600,
            max: 1000,
            divisions: 20,
            label: '${settings.readerWidth.round()}px',
            onChanged: (v) => notifier.updateReaderWidth(v),
          ),
        ),
        SizedBox(
          width: 50,
          child: Text(
            '${settings.readerWidth.round()}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  static Widget _buildDoubleTapActionRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.doubleTapAction,
    labels: const {
      DoubleTapAction.toggleUI: 'Панели чтения',
      DoubleTapAction.addBookmark: 'Закладка',
      DoubleTapAction.searchInBook: 'Поиск',
      DoubleTapAction.disabled: 'Выкл',
    },
    onChanged: (v) => notifier.updateDoubleTapAction(v),
  );

  static Widget _buildLongPressActionRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.longPressAction,
    labels: const {
      LongPressAction.selectText: 'Выделить текст',
      LongPressAction.addBookmark: 'Закладка',
      LongPressAction.openMenu: 'Меню',
      LongPressAction.disabled: 'Выкл',
    },
    onChanged: (v) => notifier.updateLongPressAction(v),
  );

  static Widget _buildCornerTapMap(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    const labels = <ReaderCorner, String>{
      ReaderCorner.topLeft: 'Верхний левый',
      ReaderCorner.topRight: 'Верхний правый',
      ReaderCorner.bottomLeft: 'Нижний левый',
      ReaderCorner.bottomRight: 'Нижний правый',
    };
    final actions = <ReaderCorner, CornerTapAction>{
      ReaderCorner.topLeft: settings.topLeftCornerTapAction,
      ReaderCorner.topRight: settings.topRightCornerTapAction,
      ReaderCorner.bottomLeft: settings.bottomLeftCornerTapAction,
      ReaderCorner.bottomRight: settings.bottomRightCornerTapAction,
    };
    final isDefault = actions.values.every((action) => action == CornerTapAction.inherit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Тапы по углам')),
            TextButton(
              onPressed: isDefault ? null : notifier.resetCornerTapActions,
              child: const Text('Сбросить'),
            ),
          ],
        ),
        const Text(
          'Угловой тап имеет приоритет над перелистыванием по краю. '
          'Долгое нажатие остаётся доступным для выделения текста.',
        ),
        const SizedBox(height: 8),
        for (final corner in ReaderCorner.values)
          DropdownButtonFormField<CornerTapAction>(
            key: ValueKey('corner-tap-${corner.name}'),
            initialValue: actions[corner],
            decoration: InputDecoration(labelText: labels[corner]),
            items: [
              for (final action in CornerTapAction.values)
                DropdownMenuItem(value: action, child: Text(action.displayName)),
            ],
            onChanged: (action) {
              if (action != null) notifier.updateCornerTapAction(corner, action);
            },
          ),
      ],
    );
  }

  static Widget _buildCornerLongPressMap(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    const labels = <ReaderCorner, String>{
      ReaderCorner.topLeft: 'Верхний левый',
      ReaderCorner.topRight: 'Верхний правый',
      ReaderCorner.bottomLeft: 'Нижний левый',
      ReaderCorner.bottomRight: 'Нижний правый',
    };
    final actions = <ReaderCorner, CornerLongPressAction>{
      ReaderCorner.topLeft: settings.topLeftCornerLongPressAction,
      ReaderCorner.topRight: settings.topRightCornerLongPressAction,
      ReaderCorner.bottomLeft: settings.bottomLeftCornerLongPressAction,
      ReaderCorner.bottomRight: settings.bottomRightCornerLongPressAction,
    };
    final isDefault = actions.values.every((action) => action == CornerLongPressAction.inherit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Долгое нажатие по углам')),
            TextButton(
              key: const ValueKey('reset-corner-long-press-actions'),
              onPressed: isDefault ? null : notifier.resetCornerLongPressActions,
              child: const Text('Сбросить'),
            ),
          ],
        ),
        const Text(
          'Настроенное действие срабатывает только в этом углу; '
          'в остальном тексте долгое нажатие сохраняет выделение.',
        ),
        const SizedBox(height: 8),
        for (final corner in ReaderCorner.values)
          DropdownButtonFormField<CornerLongPressAction>(
            key: ValueKey('corner-long-press-${corner.name}'),
            initialValue: actions[corner],
            decoration: InputDecoration(labelText: labels[corner]),
            items: [
              for (final action in CornerLongPressAction.values)
                DropdownMenuItem(value: action, child: Text(action.displayName)),
            ],
            onChanged: (action) {
              if (action != null) notifier.updateCornerLongPressAction(corner, action);
            },
          ),
      ],
    );
  }

  static Widget _buildHorizontalGestureRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.horizontalGesture,
    labels: const {
      HorizontalGesture.off: 'Выкл',
      HorizontalGesture.on: 'Вкл',
      HorizontalGesture.inverse: 'Инверсия',
    },
    onChanged: (v) => notifier.updateHorizontalGesture(v),
  );

  static Widget _buildHorizontalGestureScrollRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.horizontalGestureScroll,
    labels: const {
      HorizontalGestureScroll.half: '1/2 экрана',
      HorizontalGestureScroll.twoThirds: '2/3 экрана',
      HorizontalGestureScroll.threeQuarters: '3/4 экрана',
    },
    onChanged: (v) => notifier.updateHorizontalGestureScroll(v),
  );

  static Widget _buildFullScreenModeRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) {
    return Wrap(
      spacing: 8,
      children: FullScreenMode.values.map((mode) {
        final selected = settings.fullScreenMode == mode;
        return ChoiceChip(
          label: Text(mode.displayName),
          selected: selected,
          onSelected: selected ? null : (_) => notifier.updateFullScreenMode(mode),
        );
      }).toList(),
    );
  }

  static Widget _buildOrientationLockRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.orientationLock,
    labels: const {
      OrientationLock.none: 'Система',
      OrientationLock.portrait: 'Книжная',
      OrientationLock.landscape: 'Альбомная',
    },
    onChanged: (v) => notifier.updateOrientationLock(v),
  );

  static Widget _buildParagraphIndentModeRow(
    ReaderSettings settings,
    ReaderSettingsNotifier notifier,
  ) => _enumChoiceChips(
    current: settings.paragraphIndentMode,
    labels: const {
      ParagraphIndentMode.asInBook: 'Как в книге',
      ParagraphIndentMode.firstLine: 'Первая строка',
      ParagraphIndentMode.emptyLine: 'Пустая строка',
      ParagraphIndentMode.custom: 'Свой',
    },
    onChanged: (v) => notifier.updateParagraphIndentMode(v),
  );

  static Widget _buildPerBookSection(
    BuildContext context,
    WidgetRef ref,
    String bookId,
    ReaderSettings settings,
  ) {
    return FutureBuilder<bool>(
      future: ref.read(perBookSettingsServiceProvider).hasPerBookSettings(bookId),
      builder: (context, snapshot) {
        final hasPerBook = snapshot.data ?? false;
        final theme = Theme.of(context);
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                hasPerBook ? Icons.bookmark : Icons.bookmark_add_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasPerBook ? 'Индивидуальные настройки' : 'Сохранить оформление для этой книги',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final service = ref.read(perBookSettingsServiceProvider);
                  if (hasPerBook) {
                    await service.resetToGlobal(bookId);
                    await ref.read(readerControllerProvider(bookId)).reloadSettings();
                  } else {
                    await service.saveReadingAppearance(bookId, settings);
                  }
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                child: Text(hasPerBook ? 'Сбросить' : 'Сохранить'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPerBookTypographySection(
    BuildContext context,
    WidgetRef ref,
    String bookId,
    ReaderSettings settings,
  ) {
    final typo = ref.watch(readerTypographyProvider(bookId));
    final notifier = ref.read(readerTypographyProvider(bookId).notifier);
    final theme = Theme.of(context);
    final hasOverrides = !typo.isEmpty;

    Future<void> removeOwn(Future<void> change) async {
      await change;
      if (mounted) await ref.read(readerControllerProvider(bookId)).reloadSettings();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.text_fields, size: 16, color: theme.colorScheme.tertiary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Индивидуальная типографика',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (hasOverrides)
                TextButton(
                  onPressed: () => removeOwn(notifier.reset()),
                  child: const Text('Сбросить'),
                ),
            ],
          ),
          if (!hasOverrides)
            TextButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Сохранить текущую типографику'),
              onPressed: () => notifier.update(
                ReaderTypography(
                  fontSize: settings.fontSize,
                  lineHeight: settings.lineHeight,
                  marginHorizontal: settings.margin,
                  fontFamily: settings.font.name,
                ),
              ),
            )
          else ...[
            _buildPerBookSlider(
              'Шрифт',
              typo.fontSize ?? settings.fontSize,
              minReaderFontSize,
              maxReaderFontSize,
              (v) => notifier.update(typo.copyWith(fontSize: v)),
              onClear: () => removeOwn(notifier.update(typo.copyWith(clearFontSize: true))),
              isOverridden: typo.fontSize != null,
            ),
            _buildPerBookSlider(
              'Строки',
              typo.lineHeight ?? settings.lineHeight,
              1.0,
              3.0,
              (v) => notifier.update(typo.copyWith(lineHeight: v)),
              onClear: () => removeOwn(notifier.update(typo.copyWith(clearLineHeight: true))),
              isOverridden: typo.lineHeight != null,
            ),
            _buildPerBookSlider(
              'Отступы',
              typo.marginHorizontal ?? settings.margin,
              0,
              60,
              (v) => notifier.update(typo.copyWith(marginHorizontal: v)),
              onClear: () => removeOwn(notifier.update(typo.copyWith(clearMarginHorizontal: true))),
              isOverridden: typo.marginHorizontal != null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPerBookSlider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    required VoidCallback onClear,
    required bool isOverridden,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            '$label ${max <= 3 ? value.toStringAsFixed(1) : value.round()}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: isOverridden ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        if (isOverridden)
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            tooltip: '$label: как у всех книг',
            onPressed: onClear,
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _ContrastWarning extends StatelessWidget {
  const _ContrastWarning({required this.background, required this.foreground});
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final preview = ReaderColorPreview.fromColors(
      background: background,
      text: foreground,
      link: foreground,
    );
    final ratio = preview.textContrast;
    final passes = ratio >= 4.5;
    if (passes) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: Colors.amber.shade700),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Контраст ${ratio.toStringAsFixed(1)}:1 — ниже нормы WCAG AA (4.5:1)',
              style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetPreviewCard extends StatelessWidget {
  const _PresetPreviewCard({
    required this.background,
    required this.text,
    required this.link,
    required this.highlight,
  });

  final Color background;
  final Color text;
  final Color link;
  final Color highlight;

  @override
  Widget build(BuildContext context) {
    final preview = ReaderColorPreview.fromColors(
      background: background,
      text: text,
      link: link,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Обычный текст',
            style: TextStyle(color: text, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Текст с ',
                  style: TextStyle(color: text, fontSize: 14),
                ),
                TextSpan(
                  text: 'ссылкой',
                  style: TextStyle(
                    color: link,
                    fontSize: 14,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            color: highlight,
            child: Text('Выделенный текст', style: TextStyle(color: text, fontSize: 14)),
          ),
          const SizedBox(height: 8),
          Text(
            'Т ${preview.textContrast.toStringAsFixed(1)} · С ${preview.linkContrast.toStringAsFixed(1)}',
            style: TextStyle(
              fontSize: 10,
              color: text.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

Future<Color?> showColorPicker({
  required BuildContext context,
  required Color initialColor,
}) {
  final colors = [
    Colors.white,
    Colors.black,
    Colors.grey.shade800,
    Colors.grey.shade500,
    Colors.red.shade700,
    Colors.pink.shade300,
    Colors.purple.shade300,
    Colors.deepPurple.shade300,
    Colors.blue.shade700,
    Colors.blue.shade300,
    Colors.cyan.shade300,
    Colors.teal.shade300,
    Colors.green.shade700,
    Colors.lightGreen.shade300,
    Colors.amber.shade700,
    Colors.orange.shade700,
    const Color(0xFFF5F0E6),
    const Color(0xFFF4ECD8),
    const Color(0xFF111318),
    const Color(0xFF1A1612),
    const Color(0xFFFAF8FF),
    const Color(0xFF2C2C2C),
  ];
  return showDialog<Color>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Выберите цвет'),
      content: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: colors.map((c) {
          final isSelected = c.toARGB32() == initialColor.toARGB32();
          final hex = (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
          return IconButton(
            tooltip: 'Цвет #$hex',
            isSelected: isSelected,
            onPressed: () => Navigator.of(ctx).pop(c),
            icon: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected ? Colors.blue : Colors.grey.withValues(alpha: 0.3),
                  width: isSelected ? 2 : 1,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    ),
  );
}

/// The encoding belongs to one book: the next one is right without it.
class _EncodingRow extends ConsumerStatefulWidget {
  const _EncodingRow({required this.bookId});

  final String bookId;

  @override
  ConsumerState<_EncodingRow> createState() => _EncodingRowState();
}

class _EncodingRowState extends ConsumerState<_EncodingRow> {
  static const _labels = <String?, String>{
    null: 'Авто',
    'utf-8': 'UTF-8',
    'windows-1251': 'Windows-1251',
    'koi8-r': 'KOI8-R',
    'ibm866': 'CP866',
    'iso-8859-5': 'ISO-8859-5',
    'utf-16le': 'UTF-16 LE',
    'utf-16be': 'UTF-16 BE',
  };

  String? _chosen;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final chosen = await ref.read(bookFileRepositoryProvider).getChosenEncoding(widget.bookId);
    if (mounted) setState(() => _chosen = chosen);
  }

  void _choose(String? encoding) {
    if (encoding == _chosen) return;
    setState(() => _chosen = encoding);
    unawaited(ref.read(readerControllerProvider(widget.bookId)).chooseEncoding(encoding));
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry(key: encoding, value: label) in _labels.entries)
        ChoiceChip(
          label: Text(label),
          selected: encoding == _chosen,
          onSelected: (_) => _choose(encoding),
        ),
    ],
  );
}
