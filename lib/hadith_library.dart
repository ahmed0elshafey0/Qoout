import 'app_palette.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_localizations.dart';
import 'book_storage_service.dart';
import 'fast_page_route.dart';

Color get _green => appPalette.tone(Color(0xFF166A46));
Color get _darkGreen => appPalette.tone(Color(0xFF3E5646));
const _gold = Color(0xFF846D4A);

class HadithBook {
  final String id;
  final String group;
  final String title;
  final String author;
  final String englishTitle;
  final String englishAuthor;
  final int bookId;
  final Map<int, ({String arabic, String english})> chapters;

  const HadithBook({
    required this.id,
    required this.group,
    required this.title,
    required this.author,
    required this.englishTitle,
    required this.englishAuthor,
    required this.bookId,
    required this.chapters,
  });

  String get displayTitle =>
      isEnglish && englishTitle.trim().isNotEmpty ? englishTitle : title;
  String get displayAuthor =>
      isEnglish && englishAuthor.trim().isNotEmpty ? englishAuthor : author;

  factory HadithBook.fromMetadata(
    BookManifestEntry entry,
    Map<String, dynamic> source,
  ) {
    final rawMetadata = source['metadata'];
    final metadata = rawMetadata is Map
        ? Map<String, dynamic>.from(rawMetadata)
        : <String, dynamic>{};
    final rawArabic = metadata['arabic'];
    final arabic = rawArabic is Map
        ? Map<String, dynamic>.from(rawArabic)
        : <String, dynamic>{};
    final rawEnglish = metadata['english'];
    final english = rawEnglish is Map
        ? Map<String, dynamic>.from(rawEnglish)
        : <String, dynamic>{};

    final chapters = <int, ({String arabic, String english})>{};
    final rawChapters = source['chapters'];
    if (rawChapters is List) {
      for (final raw in rawChapters) {
        if (raw is! Map) continue;
        final id = int.tryParse('${raw['id']}');
        if (id == null) continue;
        chapters[id] = (
          arabic: (raw['arabic'] ?? '').toString(),
          english: (raw['english'] ?? '').toString(),
        );
      }
    }

    return HadithBook(
      id: entry.id,
      group: entry.group,
      title: (arabic['title'] ?? entry.id).toString(),
      author: (arabic['author'] ?? '').toString(),
      englishTitle: (english['title'] ?? '').toString(),
      englishAuthor: (english['author'] ?? '').toString(),
      bookId: int.tryParse('${metadata['id']}') ??
          int.tryParse('${source['id']}') ??
          0,
      chapters: chapters,
    );
  }
}

/// Search the displayed catalogue in Arabic or English without making a
/// network request or changing installation/download state.
bool matchesBookCatalogQuery(HadithBook book, String query) {
  final words = _normalizeArabic(query).split(' ').where((word) => word.isNotEmpty);
  final text = _normalizeArabic([
    book.title, book.author, book.englishTitle, book.englishAuthor, book.id,
  ].join(' '));
  return words.every(text.contains);
}

List<HadithBook> _buildHadithBookCatalog(BookCatalogSnapshot snapshot) {
  final books = <HadithBook>[];
  for (final entry in snapshot.manifest.allBooks) {
    final metadata = snapshot.metadataByBook['${entry.group}/${entry.id}'];
    if (metadata == null) {
      // Keep newly listed books visible even if their metadata file was
      // accidentally omitted; the fallback title makes the issue discoverable.
      books.add(HadithBook(
        id: entry.id,
        group: entry.group,
        title: entry.id,
        author: '',
        englishTitle: entry.id,
        englishAuthor: '',
        bookId: 0,
        chapters: const {},
      ));
      continue;
    }
    books.add(HadithBook.fromMetadata(entry, metadata));
  }
  return books;
}

Future<List<HadithBook>> loadHadithBookCatalog() async {
  final snapshot = await BookStorageService.instance.loadCatalogSnapshot();
  return _buildHadithBookCatalog(snapshot);

}

class HadithLibraryPage extends StatefulWidget {
  const HadithLibraryPage({super.key});
  @override
  State<HadithLibraryPage> createState() => _HadithLibraryPageState();
}

class _HadithLibraryPageState extends State<HadithLibraryPage> {
  final TextEditingController _search = TextEditingController();
  String _group = 'الكل';
  String _query = '';
  bool _loading = true;
  String? _error;
  List<HadithBook> _catalog = [];
  Set<String> _installedIds = {};
  final List<String> _filters = const ['الكل', 'الكتب التسعة', 'الأربعون', 'كتب أخرى'];

  List<HadithBook> get _filteredBooks {
    final groupId = switch (_group) {
      'الكتب التسعة' => 'the_9_books',
      'الأربعون' => 'forties',
      'كتب أخرى' => 'other_books',
      _ => null,
    };
    final q = _query.trim().toLowerCase();
    return _catalog.where((book) {
      if (!_installedIds.contains(book.id)) return false;
      final matchesGroup = groupId == null || book.group == groupId;
      final matchesText = q.isEmpty ||
          book.title.toLowerCase().contains(q) ||
          book.author.toLowerCase().contains(q) ||
          book.englishTitle.toLowerCase().contains(q) ||
          book.englishAuthor.toLowerCase().contains(q);
      return matchesGroup && matchesText;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Opening the reading library must be offline and must not download the
      // remote book catalog. Downloads and catalog refreshes live only in the
      // explicit Download / Manage Books screen.
      final installed = await BookStorageService.instance.getInstalledBooks();
      final cachedSnapshot = await BookStorageService.instance.loadCachedCatalogSnapshot();
      final cachedCatalog = cachedSnapshot == null
          ? <HadithBook>[]
          : _buildHadithBookCatalog(cachedSnapshot);
      final catalogById = <String, HadithBook>{
        for (final book in cachedCatalog) book.id: book,
      };
      final localCatalog = <HadithBook>[];
      for (final record in installed.values) {
        final cachedBook = catalogById[record.id];
        final cachedMetadata = cachedSnapshot?.metadataByBook['${record.group}/${record.id}'];
        final fallbackEntry = BookManifestEntry(
          id: record.id,
          group: record.group,
          archive: record.archive,
          driveFileId: record.driveFileId,
        );
        localCatalog.add(cachedBook ?? (cachedMetadata != null
            ? HadithBook.fromMetadata(fallbackEntry, cachedMetadata)
            : HadithBook(
                id: record.id,
                group: record.group,
                title: record.id,
                author: '',
                englishTitle: record.id,
                englishAuthor: '',
                bookId: 0,
                chapters: const {},
              )));
      }
      if (!mounted) return;
      setState(() {
        _catalog = localCatalog;
        _installedIds = installed.keys.toSet();
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openManagement() async {
    await Navigator.push(
      context,
      FastPageRoute(builder: (_) => const BookManagementPage()),
    );
    if (mounted) await _refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = _filteredBooks;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('الكتب', 'Books'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _green))
          : _error != null
              ? _LibraryMessage(
                  icon: Icons.error_outline_rounded,
                  title: tr('تعذّر تحميل فهرس الكتب'),
                  message: _error!,
                  actionLabel: tr('إعادة المحاولة'),
                  onAction: _refresh,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    _ManageBooksBanner(onTap: _openManagement),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Text(
                          tr('الكتب المحمّلة'),
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: theme.colorScheme.onSurface),
                        ),
                        const Spacer(),
                        Text(
                          isEnglish ? '${books.length} books' : '${books.length} كتاب',
                          style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_installedIds.isEmpty)
                      _LibraryMessage(
                        icon: Icons.menu_book_rounded,
                        title: tr('لا توجد كتب محمّلة'),
                        message: tr('لا توجد كتب محمّلة حاليًا. حمّل كتبًا أولًا لتبدأ القراءة.'),
                        actionLabel: tr('تحميل الكتب'),
                        onAction: _openManagement,
                        compact: true,
                      )
                    else ...[
                      TextField(
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: tr('ابحث عن كتاب أو مؤلف...'),
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                          filled: true,
                          fillColor: theme.colorScheme.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _filters.map((filter) => Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(tr(filter)),
                              selected: _group == filter,
                              onSelected: (_) => setState(() => _group = filter),
                            ),
                          )).toList(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (books.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: Text(tr('لا توجد نتائج مطابقة للبحث.'), style: TextStyle(color: theme.colorScheme.onSurfaceVariant))),
                        )
                      else
                        ...books.map((book) => _BookTile(book: book)),
                    ],
                  ],
                ),
    );
  }
}

class _ManageBooksBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _ManageBooksBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [_darkGreen, _green]),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: _green.withValues(alpha: dark ? .12 : .16), blurRadius: 15, offset: const Offset(0, 6))],
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.library_add_rounded, color: Color(0xFFE4D2A8), size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('تحميل / تعديل الكتب'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(tr('حمّل كتبًا جديدة أو أدِر الكتب الموجودة على جهازك'), style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 12, height: 1.45)),
                  ],
                ),
              ),
              Icon(isEnglish ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  const _LibraryMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: compact ? 28 : 46),
      child: Column(
        children: [
          Icon(icon, size: 45, color: appPalette.icon),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: colors.onSurface)),
          const SizedBox(height: 7),
          Text(message, textAlign: TextAlign.center, style: TextStyle(height: 1.6, color: colors.onSurfaceVariant)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.download_rounded), label: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  final HadithBook book;
  const _BookTile({required this.book});

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: ListTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: _green.withValues(alpha: .09), borderRadius: BorderRadius.circular(13)),
            child: Icon(Icons.menu_book_rounded, color: appPalette.icon),
          ),
          title: Text(book.displayTitle, style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
          subtitle: Text(book.displayAuthor, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
          trailing: Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, color: Theme.of(context).colorScheme.onSurfaceVariant),
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => HadithChaptersPage(book: book))),
        ),
      );
}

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

  BookManifestEntry? _manifestEntry(HadithBook book) {
    for (final entry in _manifest?.groups[book.group] ?? const <BookManifestEntry>[]) {
      if (entry.id == book.id) return entry;
    }
    return null;
  }

  Future<void> _install(HadithBook book, BookManifestEntry entry) async {
    setState(() {
      _downloading.add(book.id);
      _progress[book.id] = 0;
    });
    try {
      await BookStorageService.instance.installBook(
        entry: entry,
        onProgress: (value) {
          if (!mounted) return;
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
        onPressed: canInstall ? () => _install(book, entry!) : null,
        icon: const Icon(Icons.download_rounded, size: 18),
        label: Text(tr('تحميل')),
      );
    } else if (hasUpdate) {
      action = FilledButton.tonalIcon(
        onPressed: canInstall ? () => _install(book, entry!) : null,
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
              child: Icon(Icons.menu_book_rounded, color: appPalette.icon),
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

  @override
  Widget build(BuildContext context) {
    final matches = _catalog.where((book) => matchesBookCatalogQuery(book, _query)).toList();
    final groups = {
      for (final group in const ['forties', 'other_books', 'the_9_books'])
        group: matches.where((book) => book.group == group).toList(),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('تحميل / تعديل الكتب'), style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [IconButton(tooltip: tr('تحديث القائمة'), onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _green))
          : _error != null
              ? _LibraryMessage(
                  icon: Icons.cloud_off_rounded,
                  title: tr('تعذّر الوصول إلى قائمة الكتب'),
                  message: _error!,
                  actionLabel: tr('إعادة المحاولة'),
                  onAction: _load,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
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
                        tr('${matches.length} نتيجة من ${_catalog.length} كتاب', '${matches.length} of ${_catalog.length} books'),
                        style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    if (matches.isEmpty)
                      Padding(
                        key: const ValueKey('book_management_no_results'),
                        padding: const EdgeInsets.symmetric(vertical: 30),
                        child: Text(tr('لا توجد كتب مطابقة للبحث.', 'No books match your search.'), textAlign: TextAlign.center),
                      ),
                    for (final group in groups.entries)
                      if (group.value.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(2, 8, 2, 10),
                          child: Text(_groupTitle(group.key), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                        ),
                        ...group.value.map(_bookRow),
                      ],
                    if (_manifest != null && _manifest!.updatedAt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          isEnglish ? 'Catalog updated: ${_manifest!.updatedAt}' : 'آخر تحديث لفهرس الكتب: ${_manifest!.updatedAt}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class HadithChaptersPage extends StatefulWidget {
  final HadithBook book;
  const HadithChaptersPage({super.key, required this.book});

  @override
  State<HadithChaptersPage> createState() => _HadithChaptersPageState();
}

class _HadithChaptersPageState extends State<HadithChaptersPage> {
  List<String> _chapters = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final paths = await BookStorageService.instance.chapterFiles(
        group: widget.book.group,
        bookId: widget.book.id,
      );
      if (mounted) setState(() => _chapters = paths);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _arabicOrdinal(int value) {
    const words = <int, String>{
      1: 'الأول', 2: 'الثاني', 3: 'الثالث', 4: 'الرابع', 5: 'الخامس',
      6: 'السادس', 7: 'السابع', 8: 'الثامن', 9: 'التاسع', 10: 'العاشر',
      11: 'الحادي عشر', 12: 'الثاني عشر', 13: 'الثالث عشر',
      14: 'الرابع عشر', 15: 'الخامس عشر', 16: 'السادس عشر',
      17: 'السابع عشر', 18: 'الثامن عشر', 19: 'التاسع عشر', 20: 'العشرون',
    };
    return words[value] ?? value.toString();
  }

  String _chapterLabel(String path) {
    final name = path.split(Platform.pathSeparator).last.replaceAll('.json', '');
    if (name == 'all') return tr('جميع الأحاديث');
    if (name == 'introduction') return tr('المقدمة');
    final chapterNumber = int.tryParse(name);
    if (chapterNumber == null) return name;
    final chapterTitle = widget.book.chapters[chapterNumber];
    final actualTitle = isEnglish
        ? (chapterTitle?.english ?? '')
        : (chapterTitle?.arabic ?? '');
    final ordinal = isEnglish ? '$chapterNumber' : _arabicOrdinal(chapterNumber);
    final prefix = isEnglish ? 'Chapter $ordinal' : 'الباب $ordinal';
    return actualTitle.isEmpty ? prefix : '$prefix | $actualTitle';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.displayTitle, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: tr('بحث في الكتاب'),
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.push(
              context,
              FastPageRoute(builder: (_) => HadithSearchPage(book: widget.book)),
            ),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _green))
          : _error != null
              ? Center(child: Text(isEnglish ? 'Could not read the downloaded book: $_error' : 'تعذرت قراءة الكتاب المحمّل: $_error'))
              : _chapters.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          tr('لا توجد ملفات أبواب لهذا الكتاب. احذف الكتاب ثم أعد تحميله.'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      // Item 0 is the author line (+ spacing); every following
                      // item is one chapter, built lazily as it scrolls into view.
                      itemCount: _chapters.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(widget.book.displayAuthor, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                          );
                        }
                        final path = _chapters[index - 1];
                        final label = _chapterLabel(path);
                        return Card(
                          color: theme.colorScheme.surface,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: theme.dividerColor),
                          ),
                          child: ListTile(
                            leading: Icon(Icons.library_books_outlined, color: appPalette.icon),
                            title: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface)),
                            trailing: Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, color: theme.colorScheme.onSurfaceVariant),
                            onTap: () => Navigator.push(
                              context,
                              FastPageRoute(builder: (_) => HadithReaderPage(book: widget.book, path: path, title: label)),
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}

class _Hadith {
  final int? id;
  final int? idInBook;
  final int? chapterId;
  final int? bookId;
  final String arabic;
  final String narrator;
  final String english;
  final String grade;

  _Hadith.fromJson(Map<String, dynamic> json)
      : id = intValue(json['id']),
        idInBook = intValue(json['idInBook']),
        chapterId = intValue(json['chapterId']),
        bookId = intValue(json['bookId']),
        arabic = (json['arabic'] ?? '').toString(),
        narrator = (json['english'] is Map ? (json['english']['narrator'] ?? '') : '').toString(),
        english = (json['english'] is Map ? (json['english']['text'] ?? '') : '').toString(),
        grade = _gradeText(json['grade'] ?? json['gradeArabic'] ?? json['hukm'] ?? json['status'] ?? json['grades']);

  static int? intValue(dynamic value) => value is int ? value : int.tryParse('$value');

  static String _gradeText(dynamic value) {
    if (value == null) return '';
    if (value is String || value is num) return value.toString().trim();
    if (value is List) {
      for (final item in value) {
        final result = _gradeText(item);
        if (result.isNotEmpty) return result;
      }
    }
    if (value is Map) {
      for (final key in const ['arabic', 'grade', 'hukm', 'status', 'text', 'name']) {
        final result = _gradeText(value[key]);
        if (result.isNotEmpty) return result;
      }
    }
    return '';
  }
}

Future<List<_Hadith>> _readHadiths(String path) async {
  final raw = await File(path).readAsString();
  final decoded = jsonDecode(raw);
  final list = decoded is List
      ? decoded
      : (decoded is Map && decoded['hadiths'] is List ? decoded['hadiths'] as List : const []);
  return list
      .whereType<Map>()
      .map((entry) => _Hadith.fromJson(Map<String, dynamic>.from(entry)))
      .where((hadith) => hadith.arabic.trim().isNotEmpty)
      .toList();
}

class HadithReaderPage extends StatefulWidget {
  final HadithBook book;
  final String path;
  final String title;

  const HadithReaderPage({super.key, required this.book, required this.path, required this.title});

  @override
  State<HadithReaderPage> createState() => _HadithReaderPageState();
}

const MethodChannel _hadithShareChannel = MethodChannel('com.qoout/share');

class _HadithReaderPageState extends State<HadithReaderPage> {
  late Future<List<_Hadith>> _future;
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _future = _readHadiths(widget.path);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _gradeLabel(_Hadith hadith) {
    if (hadith.grade.isNotEmpty) return hadith.grade;
    // These two collections are explicitly titled Sahih; do not infer a grade
    // for books whose data files do not provide hadith-level grading.
    if (widget.book.id == 'bukhari' || widget.book.id == 'muslim') {
      return isEnglish ? 'Sahih' : 'صحيح';
    }
    return ''; // No unverified grading is displayed.
  }

  String _shareContent(_Hadith hadith) {
    final number = hadith.idInBook ?? hadith.id ?? 0;
    final parts = <String>[
      '${widget.book.displayTitle} | ${widget.title}',
      if (_gradeLabel(hadith).isNotEmpty) 'الحكم: ${_gradeLabel(hadith)}',
      hadith.arabic,
      if (hadith.narrator.trim().isNotEmpty) hadith.narrator.trim(),
      if (hadith.english.trim().isNotEmpty) hadith.english.trim(),
    ];
    return parts.join('\n\n');
  }

  Future<void> _copyHadith(_Hadith hadith) async {
    await Clipboard.setData(ClipboardData(text: _shareContent(hadith)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('تم نسخ الحديث')), duration: const Duration(seconds: 1)),
    );
  }

  Future<void> _shareHadith(_Hadith hadith) async {
    try {
      await _hadithShareChannel.invokeMethod<void>('shareText', {
        'text': _shareContent(hadith),
        'title': tr('مشاركة الحديث'),
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEnglish ? 'Could not open sharing: ${error.message ?? ''}' : 'تعذّرت مشاركة الحديث: ${error.message ?? ''}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEnglish ? 'Sharing is not available on this device.' : 'المشاركة غير متاحة على هذا الجهاز.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(tr(widget.title), maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: tr('بحث في الكتاب'),
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.push(
                context,
                FastPageRoute(builder: (_) => HadithSearchPage(book: widget.book)),
              ),
            ),
          ],
        ),
        body: FutureBuilder<List<_Hadith>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Center(child: CircularProgressIndicator(color: _green));
            }
            if (snapshot.hasError) {
              return Center(child: Text(isEnglish ? 'An error occurred while loading hadiths: ${snapshot.error}' : 'حدث خطأ أثناء تحميل الأحاديث: ${snapshot.error}'));
            }
            final items = snapshot.data ?? const <_Hadith>[];
            if (items.isEmpty) return Center(child: Text(tr('لا توجد أحاديث في هذا الباب.')));

            return Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    // Flutter follows the app's Directionality: in Arabic,
                    // swiping from right to left advances to the next hadith.
                    itemCount: items.length,
                    onPageChanged: (index) => setState(() => _currentPage = index),
                    itemBuilder: (context, index) => _HadithReadingPage(
                      hadith: items[index],
                      book: widget.book,
                      chapterTitle: widget.title,
                      gradeLabel: _gradeLabel(items[index]),
                      onCopy: () => _copyHadith(items[index]),
                      onShare: () => _shareHadith(items[index]),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: tr('الحديث السابق'),
                          onPressed: _currentPage == 0
                              ? null
                              : () => _pageController.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text('${_currentPage + 1} / ${items.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: tr('الحديث التالي'),
                          onPressed: _currentPage >= items.length - 1
                              ? null
                              : () => _pageController.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
}

class _ArabicHadithParts {
  final String isnad;
  final String matn;
  const _ArabicHadithParts({required this.isnad, required this.matn});
}

_ArabicHadithParts? _splitArabicHadith(String source) {
  // Remove tashkeel into a parallel string while keeping offsets into the
  // original text. This lets the UI color the sanad without changing any text.
  final normalized = StringBuffer();
  final sourceOffsets = <int>[];
  var sourceOffset = 0;
  var previousWasSpace = true;
  final marks = RegExp(r'[\u064B-\u065F\u0670\u0640]');

  for (final rune in source.runes) {
    final character = String.fromCharCode(rune);
    final currentOffset = sourceOffset;
    sourceOffset += character.length;
    if (marks.hasMatch(character)) continue;
    if (RegExp(r'\s').hasMatch(character)) {
      if (!previousWasSpace && normalized.isNotEmpty) {
        normalized.write(' ');
        sourceOffsets.add(currentOffset);
        previousWasSpace = true;
      }
    } else {
      normalized.write(character);
      sourceOffsets.add(currentOffset);
      previousWasSpace = false;
    }
  }

  final plain = normalized.toString();
  const markers = <String>[
    'قال رسول الله',
    'قال النبي',
    'عن رسول الله',
    'عن النبي',
    'أن رسول الله',
    'أن النبي',
    'ان رسول الله',
    'ان النبي',
    'سمعت رسول الله',
    'سمعت النبي',
    'يقول رسول الله',
    'يقول النبي',
  ];

  var start = -1;
  for (final marker in markers) {
    final candidate = plain.indexOf(marker);
    if (candidate > 12 && (start == -1 || candidate < start)) start = candidate;
  }
  if (start < 0 || start >= sourceOffsets.length) return null;

  final originalStart = sourceOffsets[start];
  if (originalStart <= 0 || originalStart >= source.length) return null;
  final isnad = source.substring(0, originalStart).trim();
  final matn = source.substring(originalStart).trim();
  if (isnad.length < 12 || matn.length < 10) return null;
  return _ArabicHadithParts(isnad: isnad, matn: matn);
}

class _HadithReadingPage extends StatelessWidget {
  final _Hadith hadith;
  final HadithBook book;
  final String chapterTitle;
  final String gradeLabel;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  const _HadithReadingPage({
    required this.hadith,
    required this.book,
    required this.chapterTitle,
    required this.gradeLabel,
    required this.onCopy,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final arabicParts = _splitArabicHadith(hadith.arabic);
    final hadithNumber = hadith.idInBook ?? hadith.id;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 18),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: theme.dividerColor.withValues(alpha: .42)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: theme.brightness == Brightness.dark ? .08 : .035), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _HadithMetaChip(label: '${tr('حديث')} ${hadithNumber ?? '—'}', color: colors.primary),
                      if (gradeLabel.isNotEmpty) _HadithMetaChip(label: gradeLabel, color: _green),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr('نسخ الحديث'),
                  onPressed: onCopy,
                  icon: Icon(Icons.copy_all_outlined, color: appPalette.icon),
                ),
                IconButton(
                  tooltip: tr('مشاركة الحديث'),
                  onPressed: onShare,
                  icon: Icon(Icons.share_outlined, color: appPalette.icon),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(chapterTitle, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
            const Divider(height: 24),
            if (arabicParts != null) ...[
              SelectableText(
                arabicParts.isnad,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(color: _green, fontSize: 15.5, height: 1.9, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              SelectableText(
                arabicParts.matn,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? appPalette.tone(Color(0xFF9BD7B0))
                      : colors.primary,
                  fontSize: 20,
                  height: 2.0,
                ),
              ),
            ] else
              SelectableText(
                hadith.arabic,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? appPalette.tone(Color(0xFF9BD7B0))
                      : colors.primary,
                  fontSize: 20,
                  height: 2.0,
                ),
              ),
            if (hadith.narrator.trim().isNotEmpty || hadith.english.trim().isNotEmpty) ...[
              const Divider(height: 30),
              if (hadith.narrator.trim().isNotEmpty) ...[
                Text(
                  hadith.narrator.trim(),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: TextStyle(color: _green, fontWeight: FontWeight.w700, fontSize: 15, height: 1.6),
                ),
                const SizedBox(height: 8),
              ],
              if (hadith.english.trim().isNotEmpty)
                SelectableText(
                  hadith.english.trim(),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: TextStyle(color: colors.onSurface, fontSize: 16, height: 1.65),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HadithMetaChip extends StatelessWidget {
  final String label;
  final Color color;
  const _HadithMetaChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(9)),
        child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}

class _HadithCard extends StatelessWidget {
  final _Hadith hadith;
  final HadithBook book;
  const _HadithCard({required this.hadith, required this.book});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = hadith.idInBook ?? hadith.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(book.displayTitle, style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 12))),
              Text('${tr('حديث')} ${number ?? '—'}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 13),
          SelectableText(hadith.arabic, textDirection: TextDirection.rtl, textAlign: TextAlign.justify,
              style: TextStyle(
                fontSize: 19,
                height: 2.0,
                color: theme.brightness == Brightness.dark
                    ? appPalette.tone(Color(0xFF9BD7B0))
                    : theme.colorScheme.primary,
              )),
          if (hadith.narrator.isNotEmpty || hadith.english.isNotEmpty) ...[
            const Divider(height: 24),
            if (hadith.narrator.isNotEmpty) Text(hadith.narrator, style: TextStyle(color: _green, fontSize: 12)),
            if (hadith.english.isNotEmpty) Text(hadith.english, textDirection: TextDirection.ltr,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13, height: 1.5)),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: tr('نسخ الحديث'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: '${hadith.arabic}\n\n${book.displayTitle} — حديث ${number ?? ''}'));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم نسخ الحديث'))));
              },
              icon: Icon(Icons.copy_rounded, color: appPalette.icon, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class HadithSearchPage extends StatefulWidget {final HadithBook book;const HadithSearchPage({super.key,required this.book});@override State<HadithSearchPage> createState()=>_HadithSearchPageState();}

// توحيد الكتابة العربية قبل المقارنة: حذف التشكيل والتطويل وتوحيد صور الألف والهمزات.
String _normalizeArabic(String value) {
  return value.toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ؤ', 'و').replaceAll('ئ', 'ي')
      .replaceAll('ى', 'ي').replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'[^ء-ي0-9a-z\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ').trim();
}

int _editDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      current[j] = [current[j - 1] + 1, previous[j] + 1, previous[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    previous = current;
  }
  return previous[b.length];
}

bool _fuzzyArabicMatch(String text, String query) {
  final normalizedText = _normalizeArabic(text);
  final normalizedQuery = _normalizeArabic(query);
  if (normalizedQuery.isEmpty) return false;
  if (normalizedText.contains(normalizedQuery)) return true;
  final queryWords = normalizedQuery.split(' ').where((w) => w.isNotEmpty).toList();
  final textWords = normalizedText.split(' ').where((w) => w.isNotEmpty).toList();
  // يسمح بخطأ حرف واحد للكلمات القصيرة، وخطأين للكلمات الأطول.
  for (final q in queryWords) {
    final maxDistance = q.length >= 7 ? 2 : 1;
    final matched = textWords.any((word) {
      if ((word.length - q.length).abs() > maxDistance) return false;
      return _editDistance(word, q) <= maxDistance;
    });
    if (!matched) return false;
  }
  return true;
}

class _HadithSearchPageState extends State<HadithSearchPage>{
  final _controller=TextEditingController();
  List<String> _paths=[]; List<_Hadith> _results=[];
  bool _loading=false; bool _pathsLoaded=false; String? _error; String _filter='الكل';
  final _filters=const ['الكل','نص الحديث','الراوي','رقم الحديث'];
  @override void initState(){super.initState();_loadPaths();}
  Future<void> _loadPaths()async{try{final paths=await BookStorageService.instance.chapterFiles(group:widget.book.group,bookId:widget.book.id);if(mounted)setState(()=>_paths=paths);}catch(e){if(mounted)setState(()=>_error=e.toString());}finally{if(mounted)setState(()=>_pathsLoaded=true);}}
  Future<void> _search(String q)async{
    if(q.trim().isEmpty){setState(()=>_results=[]);return;}
    setState(()=>_loading=true);
    try{
      // انتظر اكتمال فهرس الملفات إذا بدأ البحث بسرعة بعد فتح الشاشة.
      while(!_pathsLoaded && _error==null) { await Future<void>.delayed(const Duration(milliseconds:100)); }
      if(_paths.isEmpty){if(mounted)setState(()=>_error='No chapter JSON files were found.');return;}
      final found=<_Hadith>[];
      for(final p in _paths){
        final rows=await _readHadiths(p);
        for(final h in rows){
          final match=switch(_filter){
            'نص الحديث'=>_fuzzyArabicMatch(h.arabic,q)||_fuzzyArabicMatch(h.english,q),
            'الراوي'=>_fuzzyArabicMatch(h.narrator,q),
            'رقم الحديث'=>'${h.idInBook ?? h.id ?? ''}'.contains(q.trim()),
            _=>_fuzzyArabicMatch(h.arabic,q)||_fuzzyArabicMatch(h.english,q)||_fuzzyArabicMatch(h.narrator,q)||'${h.idInBook ?? h.id ?? ''}'.contains(q.trim()),
          };
          if(match)found.add(h);
        }
      }
      if(mounted)setState(()=>_results=found);
    }catch(e){if(mounted)setState(()=>_error=e.toString());}
    finally{if(mounted)setState(()=>_loading=false);}
  }
  @override void dispose(){_controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text('${tr('البحث في')} ${widget.book.displayTitle}')),
    body:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,16,16,8),child:TextField(
        controller:_controller,textInputAction:TextInputAction.search,onSubmitted:_search,
        decoration:InputDecoration(hintText:tr('اكتب كلمة أو رقم الحديث...'),prefixIcon:Icon(Icons.search,color: appPalette.icon),
          suffixIcon:IconButton(icon:const Icon(Icons.close),onPressed:(){_controller.clear();setState(()=>_results=[]);} ),
          filled:true,fillColor:Theme.of(context).colorScheme.surface,border:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:BorderSide.none)),
      )),
      SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:16),children:_filters.map((f)=>Padding(padding:const EdgeInsetsDirectional.only(end:8),child:ChoiceChip(label:Text(tr(f)),selected:_filter==f,onSelected:(_){setState(()=>_filter=f);if(_controller.text.trim().isNotEmpty)_search(_controller.text);}))).toList())),
      Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:6),child:Align(alignment:Alignment.centerRight,child:Text(tr('يتجاهل البحث التشكيل واختلافات الهمزات، ويقبل الكلمات القريبة إملائيًا.'),style:TextStyle(fontSize:11,color:Theme.of(context).colorScheme.onSurfaceVariant)))),
      if(_loading)LinearProgressIndicator(color:_green),
      if(_error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_error!)),
      Expanded(child:_results.isEmpty?Center(child:Text(_loading?tr('جارٍ البحث في أبواب الكتاب...'):tr('اكتب كلمة ثم اضغط بحثًا من لوحة المفاتيح'),style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant))):ListView.builder(padding:const EdgeInsets.all(14),itemCount:_results.length,itemBuilder:(c,i)=>_HadithCard(hadith:_results[i],book:widget.book)))
    ]));
}
