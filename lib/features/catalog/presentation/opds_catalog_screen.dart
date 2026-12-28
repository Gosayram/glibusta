import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/services/opds_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/models/book.dart';
import '../../../shared/widgets/adaptive_app_bar.dart';
import '../../book_details/presentation/widgets/format_selection_sheet.dart';
import '../../downloads/presentation/download_queue.dart';
import '../../settings/presentation/settings_group.dart';

class OpdsCatalogScreen extends ConsumerStatefulWidget {
  const OpdsCatalogScreen({super.key});

  @override
  ConsumerState<OpdsCatalogScreen> createState() => _OpdsCatalogScreenState();
}

/// One opened feed; [entries] grows as further pages load.
class _Page {
  _Page(this.title, this.url);

  final String title;
  final String url;
  List<OpdsEntry> entries = const [];
  String? nextUrl;
  String? error;
  bool isLoading = false;
}

class _OpdsCatalogScreenState extends ConsumerState<OpdsCatalogScreen> {
  final _searchController = TextEditingController();
  final _pages = <_Page>[];
  String? _searchTemplate;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCatalog(LibraryLink catalog) {
    _searchController.clear();
    _searchTemplate = catalog.searchTemplate;
    _open(catalog.name, catalog.url);
  }

  void _open(String title, String url) {
    final page = _Page(title, url);
    setState(() => _pages.add(page));
    unawaited(_load(page, url));
  }

  Future<void> _load(_Page page, String url) async {
    setState(() {
      page
        ..isLoading = true
        ..error = null;
    });
    final service = ref.read(opdsServiceProvider);
    OpdsFeed? feed;
    String? error;
    try {
      feed = await service.fetchFeed(url);
    } on Object catch (e) {
      AppLogger().warning('OPDS feed failed: $e', name: 'Opds');
      error = e is FormatException ? e.message : 'Каталог не отвечает';
    }
    if (!mounted) return;
    setState(() {
      page
        ..isLoading = false
        ..error = error;
      if (feed != null) {
        page
          ..entries = [...page.entries, ...feed.entries]
          ..nextUrl = feed.nextUrl;
      }
    });

    if (feed == null || _searchTemplate != null || !identical(_pages.firstOrNull, page)) return;
    final template = await service.searchTemplate(feed);
    if (!mounted || !identical(_pages.firstOrNull, page)) return;
    setState(() => _searchTemplate = template);
  }

  void _search(String query) {
    final template = _searchTemplate;
    if (template == null || query.trim().isEmpty) return;
    _open('Поиск: ${query.trim()}', searchUrl(template, query.trim()));
  }

  Future<void> _download(OpdsEntry entry) async {
    final format = entry.downloads.length == 1
        ? entry.downloads.keys.first
        : await showModalBottomSheet<BookFormat>(
            context: context,
            isScrollControlled: true,
            builder: (_) => FormatSelectionSheet(
              bookTitle: entry.title,
              formats: entry.downloads.keys.toList(),
            ),
          );
    if (format == null) return;
    final url = entry.downloads[format]!;
    try {
      await ref
          .read(downloadQueueProvider)
          .enqueue(
            bookId: const Uuid().v5(Namespace.url.value, url),
            bookTitle: entry.title,
            format: format,
            sourceUrl: url,
          );
      unawaited(SmartDialog.showToast('Загрузка: ${entry.title}'));
    } on Object {
      unawaited(SmartDialog.showToast('Не удалось начать загрузку'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final page = _pages.lastOrNull;

    return PopScope(
      canPop: page == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_pages.removeLast);
      },
      child: Scaffold(
        appBar: AdaptiveAppBar(
          title: Text(page?.title ?? l10n.onlineCatalogs),
          actions: [
            if (page == null)
              IconButton(
                icon: const Icon(Icons.add),
                tooltip: 'Открыть каталог по адресу',
                onPressed: _showOpenByAddress,
              ),
          ],
        ),
        body: page == null
            ? _buildCatalogList()
            : Column(
                children: [
                  if (_searchTemplate != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: l10n.catalogSearchHint,
                          prefixIcon: const Icon(Icons.search),
                        ),
                        onSubmitted: _search,
                      ),
                    ),
                  Expanded(child: _buildPage(page)),
                ],
              ),
      ),
    );
  }

  Widget _buildCatalogList() {
    final sites = ref.watch(webLibrariesProvider);
    Widget tile(LibraryLink link, IconData icon, IconData trailing, VoidCallback onTap) => ListTile(
      leading: Icon(icon),
      title: Text(link.name),
      subtitle: Text(link.host),
      trailing: Icon(trailing),
      onTap: onTap,
    );

    return ListView(
      padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        SettingsGroup(
          title: 'Каталоги',
          children: [
            for (final catalog in ref.watch(opdsCatalogsProvider))
              tile(
                catalog,
                Icons.local_library_outlined,
                Icons.chevron_right,
                () => _openCatalog(catalog),
              ),
          ],
        ),
        if (sites.isNotEmpty)
          SettingsGroup(
            title: 'Сайты, откроются в браузере',
            children: [
              for (final site in sites)
                tile(
                  site,
                  Icons.language,
                  Icons.open_in_new,
                  () => unawaited(
                    launchUrl(Uri.parse(site.url), mode: LaunchMode.externalApplication),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildPage(_Page page) {
    final entries = page.entries;
    if (entries.isEmpty) {
      return Center(
        child: page.isLoading
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  Text(page.error ?? AppLocalizations.of(context).nothingFound),
                  if (page.error != null)
                    FilledButton.tonal(
                      onPressed: () => unawaited(_load(page, page.url)),
                      child: const Text('Повторить'),
                    ),
                ],
              ),
      );
    }

    final nextUrl = page.nextUrl;
    return ListView.builder(
      key: ObjectKey(page),
      padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: entries.length + (nextUrl == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index < entries.length) return _buildEntry(entries[index]);
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: page.isLoading
                ? const CircularProgressIndicator()
                : FilledButton.tonal(
                    onPressed: () => unawaited(_load(page, nextUrl!)),
                    child: Text(page.error == null ? 'Показать ещё' : 'Повторить'),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildEntry(OpdsEntry entry) {
    final sectionUrl = entry.sectionUrl;
    final isBook = entry.downloads.isNotEmpty;
    final placeholder = Icon(sectionUrl == null ? Icons.menu_book_outlined : Icons.folder_outlined);
    final details = [
      ?entry.author,
      if (isBook)
        entry.downloads.keys.map((format) => format.name.toUpperCase()).join(', ')
      else if (sectionUrl == null)
        'нет подходящего файла',
    ].join(' · ');

    return ListTile(
      leading: SizedBox(
        width: 40,
        height: 56,
        child: entry.coverUrl == null
            ? placeholder
            : ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: CachedNetworkImage(
                  imageUrl: entry.coverUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => placeholder,
                  errorWidget: (_, _, _) => placeholder,
                ),
              ),
      ),
      title: Text(entry.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: details.isEmpty
          ? null
          : Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: isBook
          ? const Icon(Icons.download)
          : sectionUrl == null
          ? null
          : const Icon(Icons.chevron_right),
      onTap: isBook
          ? () => unawaited(_download(entry))
          : sectionUrl == null
          ? null
          : () => _open(entry.title, sectionUrl),
    );
  }

  void _showOpenByAddress() {
    final l10n = AppLocalizations.of(context);
    final urlController = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Открыть каталог по адресу'),
        content: TextField(
          controller: urlController,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(hintText: l10n.opdsUrlLabel),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              final link = parseLibraryLinks('|${urlController.text}').firstOrNull;
              if (link == null) {
                unawaited(SmartDialog.showToast('Нужен адрес вида https://…'));
                return;
              }
              Navigator.of(ctx).pop();
              _openCatalog(link);
            },
            child: const Text('Открыть'),
          ),
        ],
      ),
    );
  }
}
