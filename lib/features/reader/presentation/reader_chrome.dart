import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_radius.dart';

import '../data/reader_colors.dart';
import '../data/reading_info_formatter.dart';
import '../domain/reader.dart';
import 'reader_content.dart' show cachedBase64Decode;

/// Explains the reader controls that are temporarily revealed by a central tap.
///
/// This intentionally documents the current shared chrome behavior instead of
/// introducing separate visibility preferences before their interaction and
/// accessibility policy is defined.
class ReaderChromeVisibilityGuide extends StatelessWidget {
  const ReaderChromeVisibilityGuide({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      key: const Key('reader_chrome_visibility_guide'),
      container: true,
      label:
          'Панели чтения. Центральное касание показывает или скрывает верхнюю и '
          'нижнюю панель. Верхняя панель содержит содержание, поиск и настройки. '
          'Нижняя показывает прогресс и режим чтения. Время автоскрытия настраивается '
          'ниже. Строки информации на странице настраиваются в настройках приложения.',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.touch_app_outlined, color: colors.primary),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Панели чтения', style: TextStyle(fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text(
                      'Коснитесь центра страницы, чтобы показать или скрыть обе панели. '
                      'Верхняя открывает содержание, поиск и настройки; нижняя — прогресс '
                      'и режим чтения.',
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Время автоскрытия меняется ниже. Строки информации сверху и снизу '
                      'настраиваются в настройках приложения.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({
    super.key,
    required this.settings,
    this.colors,
    required this.bookTitle,
    required this.onBack,
    this.bookAuthor,
    this.coverUrl,
    this.onSearch,
    this.onAutoScroll,
    this.onBookmark,
    this.isBookmarked = false,
    this.hasLinkBack = false,
    this.hasLinkForward = false,
    this.onLinkForward,
    this.onBookInfo,
    this.onKaraoke,
    this.onFontIncrease,
    this.onFontDecrease,
    this.onCycleTheme,
  });

  final ReaderSettings settings;

  /// Colours of the page, when they come from a preset and not from the theme.
  final ReaderColors? colors;
  final String bookTitle;
  final VoidCallback onBack;
  final String? bookAuthor;
  final String? coverUrl;
  final VoidCallback? onSearch;
  final VoidCallback? onAutoScroll;
  final VoidCallback? onBookmark;
  final bool isBookmarked;
  final bool hasLinkBack;
  final bool hasLinkForward;
  final VoidCallback? onLinkForward;
  final VoidCallback? onBookInfo;
  final VoidCallback? onKaraoke;
  final VoidCallback? onFontIncrease;
  final VoidCallback? onFontDecrease;
  final VoidCallback? onCycleTheme;

  @override
  Widget build(BuildContext context) {
    final colors = this.colors ?? ReaderColors.forTheme(settings.effectiveUiTheme);
    final bookLabel = bookAuthor?.isNotEmpty == true
        ? 'Книга: $bookTitle. Автор: $bookAuthor'
        : 'Книга: $bookTitle';
    // Phones have no room for all buttons: these move to a menu there.
    final secondaryActions = [
      if (onAutoScroll case final onPressed?)
        (icon: Icons.play_arrow, label: 'Автопрокрутка', onPressed: onPressed),
      if (onBookInfo case final onPressed?)
        (icon: Icons.info_outline, label: 'О книге', onPressed: onPressed),
      if (onKaraoke case final onPressed?)
        (icon: Icons.music_note, label: 'Синхронизация с аудио', onPressed: onPressed),
      if (onCycleTheme case final onPressed?)
        (
          icon: _themeIcon(settings.theme),
          label: 'Тема: ${settings.theme.displayName}',
          onPressed: onPressed,
        ),
      if (onFontDecrease case final onPressed?)
        (icon: Icons.text_decrease, label: 'Уменьшить шрифт', onPressed: onPressed),
      if (onFontIncrease case final onPressed?)
        (icon: Icons.text_increase, label: 'Увеличить шрифт', onPressed: onPressed),
    ];

    return SafeArea(
      bottom: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        color: _barColor(colors),
        child: Row(
          children: [
            // HG-22.3: link back history indicator
            Semantics(
              button: true,
              label: 'Назад',
              child: IconButton(
                icon: hasLinkBack
                    ? const Icon(Icons.subdirectory_arrow_left)
                    : const Icon(Icons.arrow_back),
                color: colors.text,
                tooltip: hasLinkBack ? 'Назад по ссылке' : 'Назад',
                onPressed: onBack,
              ),
            ),
            if (hasLinkForward)
              Semantics(
                button: true,
                label: 'Вперёд по ссылке',
                child: IconButton(
                  icon: const Icon(Icons.subdirectory_arrow_right),
                  color: colors.text,
                  tooltip: 'Вперёд по ссылке',
                  onPressed: onLinkForward,
                ),
              ),
            if (coverUrl != null && coverUrl!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _CoverThumbnail(coverUrl: coverUrl!, color: colors.text),
              ),
            Expanded(
              child: Semantics(
                label: bookLabel,
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bookTitle,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (bookAuthor != null && bookAuthor!.isNotEmpty)
                        Text(
                          bookAuthor!,
                          style: TextStyle(
                            color: colors.text.withValues(alpha: 0.7),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (onSearch != null)
              Semantics(
                button: true,
                label: 'Поиск по книге',
                child: IconButton(
                  icon: const Icon(Icons.search),
                  color: colors.text,
                  tooltip: 'Поиск по книге',
                  onPressed: onSearch,
                ),
              ),
            if (onBookmark != null)
              Semantics(
                button: true,
                label: isBookmarked ? 'Убрать закладку' : 'Добавить закладку',
                child: IconButton(
                  icon: Icon(
                    isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                    color: colors.text,
                  ),
                  tooltip: isBookmarked ? 'Убрать закладку' : 'Добавить закладку',
                  onPressed: onBookmark,
                ),
              ),
            if (MediaQuery.sizeOf(context).width >= 600)
              for (final action in secondaryActions)
                IconButton(
                  icon: Icon(action.icon),
                  color: colors.text,
                  tooltip: action.label,
                  onPressed: action.onPressed,
                )
            else if (secondaryActions.isNotEmpty)
              PopupMenuButton<VoidCallback>(
                icon: Icon(Icons.more_vert, color: colors.text),
                tooltip: 'Ещё',
                onSelected: (onPressed) => onPressed(),
                itemBuilder: (_) => [
                  for (final action in secondaryActions)
                    PopupMenuItem(
                      value: action.onPressed,
                      child: ListTile(leading: Icon(action.icon), title: Text(action.label)),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  IconData _themeIcon(ReaderTheme theme) {
    return switch (theme) {
      ReaderTheme.system => Icons.brightness_auto,
      ReaderTheme.light => Icons.light_mode_outlined,
      ReaderTheme.paper => Icons.menu_book,
      ReaderTheme.sepia => Icons.wb_sunny_outlined,
      ReaderTheme.dark => Icons.dark_mode_outlined,
      ReaderTheme.oled => Icons.contrast,
      ReaderTheme.bedtime => Icons.bedtime,
      ReaderTheme.blackOnWhite ||
      ReaderTheme.whiteOnBlack ||
      ReaderTheme.yellowOnBlack => Icons.visibility,
    };
  }
}

/// Bars stand out from the page by tone, in any reader theme.
Color _barColor(ReaderColors colors) =>
    Color.alphaBlend(colors.text.withValues(alpha: 0.07), colors.scaffold);

class ReaderBottomBar extends StatelessWidget {
  const ReaderBottomBar({
    super.key,
    required this.settings,
    this.colors,
    required this.currentChapterIndex,
    required this.totalChapters,
    required this.scrollProgress,
    required this.estimatedMinutesLeft,
    this.estimatedChapterMinutesLeft = 0,
    required this.chapterTitle,
    this.chapterTitleAt,
    this.onJumpToProgress,
    this.onModeChanged,
    this.onMenuOpen,
    this.onMenuClose,
    this.checkpoints = const [],
    this.onCheckpointForward,
    this.onCheckpointBack,
    this.onPrevChapter,
    this.onNextChapter,
    this.onPrevPage,
    this.onNextPage,
    this.onToc,
    this.onAppearance,
  });

  final ReaderSettings settings;

  /// Colours of the page, when they come from a preset and not from the theme.
  final ReaderColors? colors;
  final int currentChapterIndex;
  final int totalChapters;
  final double scrollProgress;
  final int estimatedMinutesLeft;
  final int estimatedChapterMinutesLeft;
  final String chapterTitle;
  final String Function(int chapterIndex)? chapterTitleAt;
  final ValueChanged<double>? onJumpToProgress;
  final ValueChanged<ReaderMode>? onModeChanged;
  final VoidCallback? onMenuOpen;
  final VoidCallback? onMenuClose;
  final List<double> checkpoints;
  final VoidCallback? onCheckpointForward;
  final VoidCallback? onCheckpointBack;
  final VoidCallback? onPrevChapter;
  final VoidCallback? onNextChapter;
  final VoidCallback? onPrevPage;
  final VoidCallback? onNextPage;
  final VoidCallback? onToc;
  final VoidCallback? onAppearance;

  @override
  Widget build(BuildContext context) {
    final colors = this.colors ?? ReaderColors.forTheme(settings.effectiveUiTheme);
    final percent = (scrollProgress * 100).round();
    final safeTotalChapters = totalChapters > 0 ? totalChapters : 1;
    final currentChapter = currentChapterIndex.clamp(0, safeTotalChapters - 1) + 1;
    final chapterPosition = 'Глава $currentChapter из $safeTotalChapters';
    final detailStyle = TextStyle(color: colors.text.withValues(alpha: 0.75), fontSize: 12);

    Widget chapterButton(IconData icon, String label, VoidCallback? onPressed) => onPressed == null
        ? const SizedBox(width: 48)
        : IconButton(
            icon: Icon(icon),
            color: colors.text,
            tooltip: label,
            onPressed: onPressed,
          );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: _barColor(colors),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  chapterButton(Icons.skip_previous, 'Предыдущая глава', onPrevChapter),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (chapterTitle.isNotEmpty)
                          Semantics(
                            header: true,
                            label: 'Текущая глава: $chapterTitle',
                            child: ExcludeSemantics(
                              child: Text(
                                chapterTitle,
                                style: TextStyle(
                                  color: colors.text,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        // Only the labels go: the buttons lead back to this setting.
                        if (settings.bottomBarContent != BottomBarContent.none)
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            children: [
                              Semantics(
                                label: 'Позиция чтения: $chapterPosition',
                                child: ExcludeSemantics(
                                  child: Text(
                                    _leftLabel(settings, chapterPosition, percent),
                                    style: detailStyle,
                                  ),
                                ),
                              ),
                              Text(
                                _rightLabel(
                                  settings,
                                  chapterPosition,
                                  percent,
                                  estimatedMinutesLeft,
                                ),
                                style: detailStyle,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  chapterButton(Icons.skip_next, 'Следующая глава', onNextChapter),
                ],
              ),
              if (onJumpToProgress != null) ...[
                const SizedBox(height: 4),
                _SliderWithPreview(
                  value: scrollProgress,
                  totalChapters: totalChapters,
                  currentChapterIndex: currentChapterIndex,
                  settings: settings,
                  colors: colors,
                  onChanged: onJumpToProgress!,
                  chapterTitleAt: chapterTitleAt,
                  checkpoints: checkpoints,
                  onCheckpointBack: onCheckpointBack,
                  onCheckpointForward: onCheckpointForward,
                ),
              ],
              _buildActions(context, colors),
            ],
          ),
        ),
      ),
    );
  }

  String _leftLabel(ReaderSettings settings, String chapterPosition, int percent) {
    switch (settings.bottomBarContent) {
      case BottomBarContent.page:
        return chapterPosition;
      case BottomBarContent.percent:
        return '$percent%';
      case BottomBarContent.chapter:
        return chapterPosition;
      case BottomBarContent.time:
        if (estimatedChapterMinutesLeft > 0) {
          return '$chapterPosition · ${formatReadingTimeEstimate(estimatedChapterMinutesLeft)}';
        }
        return chapterPosition;
      case BottomBarContent.none:
        return '';
    }
  }

  String _rightLabel(
    ReaderSettings settings,
    String chapterPosition,
    int percent,
    int minutesLeft,
  ) {
    switch (settings.bottomBarContent) {
      case BottomBarContent.page:
        return '$percent%';
      case BottomBarContent.percent:
        return chapterPosition;
      case BottomBarContent.chapter:
        return '$percent%';
      case BottomBarContent.time:
        return minutesLeft > 0 ? formatReadingTimeEstimate(minutesLeft) : '$percent%';
      case BottomBarContent.none:
        return '';
    }
  }

  Widget _buildActions(BuildContext context, ReaderColors colors) {
    const modes = <ReaderMode, String>{
      ReaderMode.paginated: 'Страницы',
      ReaderMode.continuous: 'Прокрутка',
      ReaderMode.focus: 'Фокус',
      ReaderMode.rsvp: 'RSVP',
    };

    Widget page(IconData icon, String label, VoidCallback onPressed) => IconButton(
      icon: Icon(icon),
      color: colors.text,
      tooltip: label,
      onPressed: onPressed,
    );
    Widget action(IconData icon, String label, VoidCallback onPressed) => Expanded(
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: colors.text,
          padding: const EdgeInsets.symmetric(vertical: 8),
        ),
        onPressed: onPressed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: 24),
            // Three words share the row: the font grows only while they fit.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );

    return Row(
      children: [
        if (onPrevPage case final onPressed?)
          page(Icons.chevron_left, 'Предыдущая страница', onPressed),
        if (onToc case final onPressed?) action(Icons.list, 'Содержание', onPressed),
        if (onModeChanged case final onChanged?)
          Expanded(
            child: MenuAnchor(
              onOpen: onMenuOpen,
              onClose: onMenuClose,
              builder: (_, menu, _) => Row(
                children: [
                  action(
                    Icons.chrome_reader_mode_outlined,
                    modes[settings.mode]!,
                    () => menu.isOpen ? menu.close() : menu.open(),
                  ),
                ],
              ),
              menuChildren: [
                for (final MapEntry(key: mode, value: label) in modes.entries)
                  MenuItemButton(
                    leadingIcon: Icon(mode == settings.mode ? Icons.check : null),
                    onPressed: () => onChanged(mode),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        if (onAppearance case final onPressed?) action(Icons.text_format, 'Оформление', onPressed),
        if (onNextPage case final onPressed?)
          page(Icons.chevron_right, 'Следующая страница', onPressed),
      ],
    );
  }
}

class ReaderProgressBar extends StatelessWidget {
  const ReaderProgressBar({
    super.key,
    required this.scrollProgress,
    required this.theme,
  });

  final double scrollProgress;
  final ReaderTheme theme;

  @override
  Widget build(BuildContext context) {
    final progress = scrollProgress.clamp(0.0, 1.0);
    return SafeArea(
      bottom: false,
      child: Semantics(
        label: 'Прогресс чтения',
        value: '${(progress * 100).round()}%',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 2,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation<Color>(
                ReaderColors.progressColor(theme),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckpointMarkerPainter extends CustomPainter {
  _CheckpointMarkerPainter({
    required this.checkpoints,
    required this.color,
    this.totalChapters = 0,
  });

  final List<double> checkpoints;
  final Color color;
  final int totalChapters;

  @override
  void paint(Canvas canvas, Size size) {
    // The slider insets its track by the overlay radius.
    const inset = 12.0;
    final track = size.width - inset * 2;
    void mark(double at, double height, Paint paint) {
      final x = inset + at.clamp(0.0, 1.0) * track;
      canvas.drawLine(
        Offset(x, (size.height - height) / 2),
        Offset(x, (size.height + height) / 2),
        paint,
      );
    }

    // More marks than this merge into a solid stripe.
    if (totalChapters > 1 && totalChapters <= 40) {
      final dotPaint = Paint()
        ..color = color.withValues(alpha: 0.2)
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < totalChapters; i++) {
        mark(i / totalChapters, 10, dotPaint);
      }
    }

    // Checkpoint markers — thick lines
    final cpPaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    for (final cp in checkpoints) {
      mark(cp, 16, cpPaint);
    }
  }

  @override
  bool shouldRepaint(_CheckpointMarkerPainter oldDelegate) =>
      checkpoints != oldDelegate.checkpoints || totalChapters != oldDelegate.totalChapters;
}

class _SliderWithPreview extends StatefulWidget {
  const _SliderWithPreview({
    required this.value,
    required this.totalChapters,
    required this.currentChapterIndex,
    required this.settings,
    required this.colors,
    required this.onChanged,
    this.chapterTitleAt,
    this.checkpoints = const [],
    this.onCheckpointBack,
    this.onCheckpointForward,
  });

  final double value;
  final int totalChapters;
  final int currentChapterIndex;
  final ReaderSettings settings;
  final ReaderColors colors;
  final ValueChanged<double> onChanged;
  final String Function(int chapterIndex)? chapterTitleAt;
  final List<double> checkpoints;
  final VoidCallback? onCheckpointBack;
  final VoidCallback? onCheckpointForward;

  @override
  State<_SliderWithPreview> createState() => _SliderWithPreviewState();
}

class _SliderWithPreviewState extends State<_SliderWithPreview> {
  bool _dragging = false;
  double _dragValue = 0;
  double _preDragValue = 0;

  Future<void> _showPercentJumpDialog() async {
    final target = await showDialog<double>(
      context: context,
      builder: (context) => _PercentJumpDialog(initialPercent: (widget.value * 100).round()),
    );

    if (target != null && mounted) widget.onChanged(target / 100);
  }

  @override
  Widget build(BuildContext context) {
    final value = _dragging ? _dragValue : widget.value;
    final dragPercent = (value * 100).round();
    final dragChapter = widget.totalChapters > 0
        ? (value * widget.totalChapters).ceil().clamp(1, widget.totalChapters)
        : 1;
    final moved = _dragging && (value - _preDragValue).abs() > 0.005;
    final chapterTitle = widget.chapterTitleAt?.call(dragChapter - 1) ?? '';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_dragging)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: widget.colors.text.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (chapterTitle.isNotEmpty)
                    Text(
                      chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.colors.scaffold,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Глава $dragChapter / ${widget.totalChapters}  ·  $dragPercent%',
                        style: TextStyle(
                          color: widget.colors.scaffold.withValues(alpha: 0.8),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (moved) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _dragValue = _preDragValue;
                              _dragging = false;
                            });
                            widget.onChanged(_preDragValue);
                          },
                          child: Text(
                            'Отмена',
                            style: TextStyle(
                              color: widget.colors.scaffold.withValues(alpha: 0.7),
                              fontSize: 11,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        Row(
          children: [
            if (widget.onCheckpointBack != null)
              _CheckpointButton(
                label: 'Перейти к предыдущей закладке',
                onActivate: widget.onCheckpointBack!,
                color: widget.colors.text.withValues(alpha: 0.6),
              ),
            Expanded(
              child: CustomPaint(
                painter: _CheckpointMarkerPainter(
                  checkpoints: widget.checkpoints,
                  color: widget.colors.text,
                  totalChapters: widget.totalChapters,
                ),
                child: SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: widget.colors.text.withValues(alpha: 0.7),
                    inactiveTrackColor: widget.colors.text.withValues(alpha: 0.15),
                    thumbColor: widget.colors.text,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                    trackHeight: 4,
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  ),
                  child: Slider(
                    value: value.clamp(0.0, 1.0),
                    onChangeStart: (v) => setState(() {
                      _dragging = true;
                      _dragValue = v;
                      _preDragValue = widget.value;
                    }),
                    onChanged: (v) => setState(() => _dragValue = v),
                    onChangeEnd: (v) {
                      setState(() => _dragging = false);
                      widget.onChanged(v);
                    },
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: 'Перейти к проценту',
              child: ExcludeSemantics(
                child: IconButton(
                  icon: const Icon(Icons.pin_drop_outlined),
                  tooltip: 'Перейти к проценту',
                  color: widget.colors.text.withValues(alpha: 0.7),
                  onPressed: _showPercentJumpDialog,
                ),
              ),
            ),
            if (widget.onCheckpointForward != null)
              _CheckpointButton(
                label: 'Перейти к следующей закладке',
                onActivate: widget.onCheckpointForward!,
                color: widget.colors.text.withValues(alpha: 0.6),
              ),
          ],
        ),
      ],
    );
  }
}

class _PercentJumpDialog extends StatefulWidget {
  const _PercentJumpDialog({required this.initialPercent});

  final int initialPercent;

  @override
  State<_PercentJumpDialog> createState() => _PercentJumpDialogState();
}

class _PercentJumpDialogState extends State<_PercentJumpDialog> {
  String? _error;
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialPercent.toString(),
  );

  void _submit() {
    final parsed = double.tryParse(_controller.text.trim().replaceAll(',', '.'));
    if (parsed == null || parsed < 0 || parsed > 100) {
      setState(() => _error = 'Введите число от 0 до 100');
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Перейти к проценту'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Процент чтения',
          hintText: '0–100',
          suffixText: '%',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Перейти'),
        ),
      ],
    );
  }
}

class _CheckpointButton extends StatelessWidget {
  const _CheckpointButton({
    required this.label,
    required this.onActivate,
    required this.color,
  });

  final String label;
  final VoidCallback onActivate;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: IconButton(
          tooltip: label,
          onPressed: onActivate,
          icon: Icon(Icons.bookmark, size: 16, color: color),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

class _CoverThumbnail extends StatefulWidget {
  const _CoverThumbnail({required this.coverUrl, required this.color});

  final String coverUrl;
  final Color color;

  @override
  State<_CoverThumbnail> createState() => _CoverThumbnailState();
}

class _CoverThumbnailState extends State<_CoverThumbnail> {
  /// Kept between builds: the bar is rebuilt on every page, and an embedded
  /// cover can take megabytes.
  late ImageProvider? _image = _load();

  @override
  void didUpdateWidget(_CoverThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverUrl != widget.coverUrl) _image = _load();
  }

  ImageProvider? _load() {
    final url = widget.coverUrl;
    if (!url.startsWith(RegExp('data:', caseSensitive: false))) return NetworkImage(url);
    try {
      return MemoryImage(cachedBase64Decode(url));
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Image(
        image: ResizeImage(
          image,
          height: (36 * MediaQuery.devicePixelRatioOf(context)).round(),
        ),
        width: 24,
        height: 36,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}
