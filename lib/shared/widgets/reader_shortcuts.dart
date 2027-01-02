import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ReaderShortcuts extends StatefulWidget {
  const ReaderShortcuts({
    super.key,
    required this.child,
    this.onNextPage,
    this.onPreviousPage,
    this.onIncreaseFontSize,
    this.onDecreaseFontSize,
    this.onSearch,
    this.onBookmarks,
    this.onLibrary,
    this.onSettings,
    this.onClosePanel,
    this.onScrollToTop,
  });

  final Widget child;
  final VoidCallback? onNextPage;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onIncreaseFontSize;
  final VoidCallback? onDecreaseFontSize;
  final VoidCallback? onSearch;
  final VoidCallback? onBookmarks;
  final VoidCallback? onLibrary;
  final VoidCallback? onSettings;
  final VoidCallback? onClosePanel;
  final VoidCallback? onScrollToTop;

  @override
  State<ReaderShortcuts> createState() => _ReaderShortcutsState();
}

class _ReaderShortcutsState extends State<ReaderShortcuts> {
  late Map<ShortcutActivator, Intent> _shortcuts;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'reader_shortcuts');
    _shortcuts = {
      const SingleActivator(LogicalKeyboardKey.arrowRight): const NextPageIntent(),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): const PreviousPageIntent(),
      const SingleActivator(LogicalKeyboardKey.arrowDown): const NextPageIntent(),
      const SingleActivator(LogicalKeyboardKey.arrowUp): const PreviousPageIntent(),
      const SingleActivator(LogicalKeyboardKey.pageDown): const NextPageIntent(),
      const SingleActivator(LogicalKeyboardKey.pageUp): const PreviousPageIntent(),
      const SingleActivator(LogicalKeyboardKey.space): const NextPageIntent(),
      const SingleActivator(LogicalKeyboardKey.space, shift: true): const PreviousPageIntent(),
      const SingleActivator(LogicalKeyboardKey.add): const IncreaseFontSizeIntent(),
      const SingleActivator(LogicalKeyboardKey.equal): const IncreaseFontSizeIntent(),
      const SingleActivator(LogicalKeyboardKey.equal, shift: true): const IncreaseFontSizeIntent(),
      const SingleActivator(LogicalKeyboardKey.minus): const DecreaseFontSizeIntent(),
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): const SearchIntent(),
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): const SearchIntent(),
      const SingleActivator(LogicalKeyboardKey.keyB, meta: true): const BookmarksIntent(),
      const SingleActivator(LogicalKeyboardKey.keyB, control: true): const BookmarksIntent(),
      const SingleActivator(LogicalKeyboardKey.keyL, meta: true): const LibraryIntent(),
      const SingleActivator(LogicalKeyboardKey.keyL, control: true): const LibraryIntent(),
      const SingleActivator(LogicalKeyboardKey.comma, meta: true): const SettingsIntent(),
      const SingleActivator(LogicalKeyboardKey.comma, control: true): const SettingsIntent(),
      const SingleActivator(LogicalKeyboardKey.escape): const ClosePanelIntent(),
      const SingleActivator(LogicalKeyboardKey.home): const ScrollToTopIntent(),
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: _shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          NextPageIntent: _PageKeyAction<NextPageIntent>(
            onInvoke: (_) => widget.onNextPage?.call(),
          ),
          PreviousPageIntent: _PageKeyAction<PreviousPageIntent>(
            onInvoke: (_) => widget.onPreviousPage?.call(),
          ),
          IncreaseFontSizeIntent: _PageKeyAction<IncreaseFontSizeIntent>(
            onInvoke: (_) => widget.onIncreaseFontSize?.call(),
          ),
          DecreaseFontSizeIntent: _PageKeyAction<DecreaseFontSizeIntent>(
            onInvoke: (_) => widget.onDecreaseFontSize?.call(),
          ),
          SearchIntent: CallbackAction<SearchIntent>(
            onInvoke: (_) => widget.onSearch?.call(),
          ),
          BookmarksIntent: CallbackAction<BookmarksIntent>(
            onInvoke: (_) => widget.onBookmarks?.call(),
          ),
          LibraryIntent: CallbackAction<LibraryIntent>(
            onInvoke: (_) => widget.onLibrary?.call(),
          ),
          SettingsIntent: CallbackAction<SettingsIntent>(
            onInvoke: (_) => widget.onSettings?.call(),
          ),
          ClosePanelIntent: CallbackAction<ClosePanelIntent>(
            onInvoke: (_) => widget.onClosePanel?.call(),
          ),
          ScrollToTopIntent: _PageKeyAction<ScrollToTopIntent>(
            onInvoke: (_) => widget.onScrollToTop?.call(),
          ),
        },
        child: Focus(
          autofocus: true,
          focusNode: _focusNode,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Keys without a modifier belong to the text field while one is focused.
class _PageKeyAction<T extends Intent> extends CallbackAction<T> {
  _PageKeyAction({required super.onInvoke});

  @override
  bool isEnabled(T intent) =>
      primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() == null;
}

class NextPageIntent extends Intent {
  const NextPageIntent();
}

class PreviousPageIntent extends Intent {
  const PreviousPageIntent();
}

class IncreaseFontSizeIntent extends Intent {
  const IncreaseFontSizeIntent();
}

class DecreaseFontSizeIntent extends Intent {
  const DecreaseFontSizeIntent();
}

class SearchIntent extends Intent {
  const SearchIntent();
}

class BookmarksIntent extends Intent {
  const BookmarksIntent();
}

class LibraryIntent extends Intent {
  const LibraryIntent();
}

class SettingsIntent extends Intent {
  const SettingsIntent();
}

class ClosePanelIntent extends Intent {
  const ClosePanelIntent();
}

class ScrollToTopIntent extends Intent {
  const ScrollToTopIntent();
}
