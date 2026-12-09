import 'app_palette.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart' hide Text;
import 'qoout_numerals.dart';
import 'qoout_svg_icons.dart';
import 'package:flutter/services.dart';

import 'app_localizations.dart';
import 'book_storage_service.dart';
import 'fast_page_route.dart';

part 'hadith_library_parts/library_widgets.dart';
part 'hadith_library_parts/book_management_page.dart';
part 'hadith_library_parts/chapters_page.dart';
part 'hadith_library_parts/reader_page.dart';
part 'hadith_library_parts/search_page.dart';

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
                  icon: Icon(Icons.error_outline_rounded, size: 45, color: appPalette.icon),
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
                        icon: QooutIslamIcon('books-stack', size: 45, color: appPalette.icon),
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
