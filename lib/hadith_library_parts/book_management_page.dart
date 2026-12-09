part of '../hadith_library.dart';

class BookManagementPage extends StatefulWidget {
  const BookManagementPage({super.key});
  @override
  State<BookManagementPage> createState() => _BookManagementPageState();
}

class _BookManagementPageState extends State<BookManagementPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  List<HadithBook> _catalog = [];
  BookManifest? _manifest;
  Map<String, InstalledBookRecord> _installed = {};
  final Map<String, double?> _progress = {};
  final Set<String> _downloading = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await BookStorageService.instance.loadCatalogSnapshot();
      final catalog = _buildHadithBookCatalog(snapshot);
      final installed = await BookStorageService.instance.getInstalledBooks();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _manifest = snapshot.manifest;
        _installed = installed;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _groupTitle(String group) => switch (group) {
        'forties' => tr('الأربعون'),
        'other_books' => tr('كتب أخرى'),
        'the_9_books' => tr('الكتب التسعة'),
        _ => group,
      };

  // _bookRow runs for every visible row on every download-progress tick, so the
  // manifest is indexed once instead of being scanned linearly per row.
  Map<String, BookManifestEntry>? _entryIndex;
  BookManifest? _entryIndexSource;

  BookManifestEntry? _manifestEntry(HadithBook book) {
    final manifest = _manifest;
    if (manifest == null) return null;
    var index = _entryIndex;
    if (index == null || !identical(_entryIndexSource, manifest)) {
      final built = <String, BookManifestEntry>{};
      manifest.groups.forEach((group, entries) {
        for (final entry in entries) {
          // First match wins, exactly like the previous linear scan.
          built.putIfAbsent('$group|${entry.id}', () => entry);
        }
      });
      _entryIndex = built;
      _entryIndexSource = manifest;
      index = built;
    }
    return index['${book.group}|${book.id}'];
  }

  // Search results and their grouping only depend on the catalog and the query,
  // so they are cached instead of being recomputed by every progress rebuild.
  static const List<String> _groupOrder = ['forties', 'other_books', 'the_9_books'];
  List<HadithBook>? _cachedCatalog;
  String? _cachedQuery;
  List<HadithBook> _cachedMatches = const [];
  List<Object> _cachedRows = const [];

  void _refreshRowCache() {
    if (identical(_cachedCatalog, _catalog) && _cachedQuery == _query) return;
    final matches = _catalog.where((book) => matchesBookCatalogQuery(book, _query)).toList();
    final rows = <Object>[];
    for (final group in _groupOrder) {
      final items = matches.where((book) => book.group == group).toList();
      if (items.isEmpty) continue;
      rows.add(group);
      rows.addAll(items);
    }
    _cachedCatalog = _catalog;
    _cachedQuery = _query;
    _cachedMatches = matches;
    _cachedRows = rows;
  }

  Future<void> _install(HadithBook book, BookManifestEntry entry) async {
    setState(() {
      _downloading.add(book.id);
      _progress[book.id] = 0;
    });
    final progressClock = Stopwatch()..start();
    try {
      await BookStorageService.instance.installBook(
        entry: entry,
        onProgress: (value) {
          if (!mounted) return;
          final previous = _progress[book.id];
          if (value == previous) return;
          final changedMode = (value == null) != (previous == null);
          if (!changedMode && value != 1 && progressClock.elapsedMilliseconds < 120) {
            return;
          }
          progressClock.reset();
          setState(() => _progress[book.id] = value);
        },
      );
      final installed = await BookStorageService.instance.getInstalledBooks();
      if (!mounted) return;
      setState(() => _installed = installed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEnglish ? '${book.displayTitle} is ready offline.' : 'تم تجهيز ${book.title} للقراءة دون إنترنت.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEnglish ? 'Could not install ${book.displayTitle}: $error' : 'تعذّر تحميل ${book.title}: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading.remove(book.id);
          _progress.remove(book.id);
        });
      }
    }
  }

  Future<void> _delete(HadithBook book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('حذف الكتاب')),
        content: Text(isEnglish
            ? 'Remove ${book.displayTitle} from this device? The Google Drive copy will not be deleted.'
            : 'هل تريد حذف ${book.title} من هذا الجهاز؟ لن يتم حذف النسخة الموجودة على Google Drive.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('إلغاء'))),
          FilledButton.tonal(onPressed: () => Navigator.pop(dialogContext, true), child: Text(tr('حذف'))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await BookStorageService.instance.deleteBook(group: book.group, bookId: book.id);
      final installed = await BookStorageService.instance.getInstalledBooks();
      if (mounted) setState(() => _installed = installed);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Widget _bookRow(HadithBook book) {
    final colors = Theme.of(context).colorScheme;
    final entry = _manifestEntry(book);
    final installed = _installed[book.id];
    final isDownloading = _downloading.contains(book.id);
    final hasUpdate = installed != null && entry != null && installed.driveFileId != entry.driveFileId;
    final canInstall = entry != null;

    Widget action;
    if (isDownloading) {
      final value = _progress[book.id];
      action = SizedBox(
        width: 102,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(tr('جارٍ التحميل'), style: TextStyle(fontSize: 11, color: colors.primary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: value, minHeight: 5, borderRadius: BorderRadius.circular(8)),
            if (value != null) Text('${(value * 100).round()}%', style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant)),
          ],
        ),
      );
    } else if (installed == null) {
      action = FilledButton.tonalIcon(
        onPressed: canInstall ? () => _install(book, entry) : null,
        icon: const Icon(Icons.download_rounded, size: 18),
        label: Text(tr('تحميل')),
      );
    } else if (hasUpdate) {
      action = FilledButton.tonalIcon(
        onPressed: canInstall ? () => _install(book, entry) : null,
        icon: const Icon(Icons.system_update_alt_rounded, size: 18),
        label: Text(tr('تحديث')),
      );
    } else {
      action = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, color: appPalette.icon, size: 19),
          const SizedBox(width: 4),
          Text(tr('محمّل'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.primary)),
        ],
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: _green.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
              child: Center(child: QooutAyahIcon(color: appPalette.icon, size: 24)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book.displayTitle, style: TextStyle(fontWeight: FontWeight.w800, color: colors.onSurface)),
                  const SizedBox(height: 3),
                  Text(book.displayAuthor, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant)),
                  if (hasUpdate && !isDownloading)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(tr('يتوفر إصدار جديد من الكتاب'), style: const TextStyle(color: _gold, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            action,
            if (installed != null && !isDownloading)
              IconButton(
                tooltip: tr('حذف الكتاب'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _delete(book),
                icon: Icon(Icons.delete_outline_rounded, color: colors.error, size: 21),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, int matchCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _green.withValues(alpha: .08), borderRadius: BorderRadius.circular(15)),
          child: Row(
            children: [
              Icon(Icons.cloud_download_outlined, color: appPalette.icon),
              const SizedBox(width: 10),
              Expanded(child: Text(tr('اختر الكتب التي تريد تحميلها. ستظل متاحة للقراءة دون إنترنت بعد اكتمال التحميل.'), style: const TextStyle(height: 1.5, fontSize: 12))),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('book_management_search'),
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: tr('بحث باسم الكتاب أو المؤلف', 'Search by book or author'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty ? null : IconButton(
              key: const ValueKey('book_management_clear_search'),
              tooltip: tr('مسح البحث', 'Clear search'),
              onPressed: _clearSearch,
              icon: const Icon(Icons.close_rounded),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 10),
        if (_query.trim().isNotEmpty)
          Text(
            tr('$matchCount نتيجة من ${_catalog.length} كتاب', '$matchCount of ${_catalog.length} books'),
            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        if (matchCount == 0)
          Padding(
            key: const ValueKey('book_management_no_results'),
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Text(tr('لا توجد كتب مطابقة للبحث.', 'No books match your search.'), textAlign: TextAlign.center),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    _refreshRowCache();
    final rows = _cachedRows;
    final matchCount = _cachedMatches.length;
    final manifest = _manifest;
    final hasFooter = manifest != null && manifest.updatedAt.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('تحميل / تعديل الكتب'), style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [IconButton(tooltip: tr('تحديث القائمة'), onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _green))
          : _error != null
              ? _LibraryMessage(
                  icon: Icon(Icons.cloud_off_rounded, size: 45, color: appPalette.icon),
                  title: tr('تعذّر الوصول إلى قائمة الكتب'),
                  message: _error!,
                  actionLabel: tr('إعادة المحاولة'),
                  onAction: _load,
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  // Header + (group titles and book rows) + optional footer.
                  // Only rows near the viewport are built, so a download-progress
                  // tick no longer rebuilds the whole catalog.
                  itemCount: 1 + rows.length + (hasFooter ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == 0) return _header(context, matchCount);
                    final rowIndex = index - 1;
                    if (rowIndex >= rows.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          isEnglish ? 'Catalog updated: ${manifest!.updatedAt}' : 'آخر تحديث لفهرس الكتب: ${manifest!.updatedAt}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      );
                    }
                    final row = rows[rowIndex];
                    if (row is String) {
                      return Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(2, 8, 2, 10),
                        child: Text(_groupTitle(row), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                      );
                    }
                    return _bookRow(row as HadithBook);
                  },
                ),
    );
  }
}
