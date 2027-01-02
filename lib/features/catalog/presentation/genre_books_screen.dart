import 'dart:async';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../../shared/widgets/app_animations.dart';
import '../../../shared/widgets/book_card_skeleton.dart';
import '../../../shared/widgets/book_list_item.dart';
import '../../../shared/widgets/error_state_widget.dart';
import '../data/genre_providers.dart';

class GenreBooksScreen extends ConsumerStatefulWidget {
  const GenreBooksScreen({super.key, required this.genreId});

  final String genreId;

  @override
  ConsumerState<GenreBooksScreen> createState() => _GenreBooksScreenState();
}

class _GenreBooksScreenState extends ConsumerState<GenreBooksScreen> {
  bool _isLoadingMore = false;

  Future<void> _loadMore() async {
    setState(() => _isLoadingMore = true);
    final isLoaded = await ref.read(genreBooksProvider(widget.genreId).notifier).loadMore();
    if (!mounted) return;
    setState(() => _isLoadingMore = false);
    if (!isLoaded) unawaited(SmartDialog.showToast('Сайт не ответил. Попробуйте ещё раз.'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final asyncBooks = ref.watch(genreBooksProvider(widget.genreId));

    return Scaffold(
      appBar: AdaptiveAppBar(title: Text(asyncBooks.value?.name ?? l10n.genreTitle)),
      body: asyncBooks.when(
        data: (response) => ListView.builder(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8) +
              EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          itemCount: response.books.length + (response.hasMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == response.books.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: FilledButton.tonal(
                  onPressed: _isLoadingMore ? null : _loadMore,
                  child: Text(_isLoadingMore ? 'Загрузка…' : 'Показать ещё'),
                ),
              );
            }
            final book = response.books[index];
            return BookListItem(
              book: book.toBook(),
              onTap: () => context.push('/book/${book.id}', extra: book.name),
            ).animate().bookCardTransition();
          },
        ),
        loading: () => const BookListSkeleton(),
        error: (_, _) => ErrorStateWidget(
          message: l10n.genreLoadError,
          details: 'Сайт не отдал список книг. Попробуйте позже.',
          onRetry: () => ref.invalidate(genreBooksProvider(widget.genreId)),
        ),
      ),
    );
  }
}
