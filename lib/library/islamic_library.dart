import 'package:flutter/services.dart';

import 'category_icons.dart';
import 'metadata_queue.dart';
import 'library_style.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import '../qoout_prefs.dart';

import 'book_database.dart';
import 'book_store.dart';
import 'book_text.dart';
export 'book_store.dart';
export 'book_text.dart';
import '../book_storage_service.dart';
import '../hadith_library.dart' show HadithBook, HadithChaptersPage;
import '../fast_page_route.dart';
import '../quran/reader_palette.dart';

part 'islamic_library_parts/book_download_page.dart';
part 'islamic_library_parts/book_reader.dart';

const _base = 'books/shamela_liberary';

class IslamicLibraryPage extends StatefulWidget {
  const IslamicLibraryPage({super.key});
  @override
  State<IslamicLibraryPage> createState() => _LibraryState();
}

class _LibraryState extends State<IslamicLibraryPage> {
  final store = IslamicBookStore.instance;
  List<Map<String, dynamic>> books = [];
  List<HadithBook> legacy = [];
  Set<String> favorites = {};
  String query = '';
  bool onlyFavorites = false;
  Map<String, int> positions = {};
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final rows = await store.installed();
    final p = await QoootPrefs.instance();
    final old = await BookStorageService.instance.getInstalledBooks();
    final cache = await BookStorageService.instance.loadCachedCatalogSnapshot();
    final oldBooks = <HadithBook>[];
    for (final b in old.values) {
      final m = cache?.metadataByBook['${b.group}/${b.id}'];
      oldBooks.add(
        m == null
            ? HadithBook(
                id: b.id,
                group: b.group,
                title: b.id,
                author: '',
                englishTitle: '',
                englishAuthor: '',
                bookId: 0,
                chapters: const {},
              )
            : HadithBook.fromMetadata(
                BookManifestEntry(
                  id: b.id,
                  group: b.group,
                  archive: b.archive,
                  driveFileId: b.driveFileId,
                ),
                m,
              ),
      );
    }
    if (mounted)
      setState(() {
        positions = {
          for (final b in rows)
            store.key(b['path']):
                p.getInt('book_position_${store.key(b['path'])}') ?? 1,
        };
        books = rows;
        legacy = oldBooks;
        favorites = (p.getStringList('book_favorites_v1') ?? []).toSet();
      });
  }

  Future<void> manage(Map<String, dynamic> b) async {
    await showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(b['title_ar'] ?? '')),
            ListTile(
              leading: const Icon(Icons.favorite_outline),
              title: const Text('إضافة / إزالة من المفضلة'),
              onTap: () async {
                final k = store.key(b['path']);
                favorites.contains(k) ? favorites.remove(k) : favorites.add(k);
                await (await QoootPrefs.instance()).setStringList(
                  'book_favorites_v1',
                  favorites.toList(),
                );
                if (c.mounted) Navigator.pop(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('حذف الكتاب من الجهاز'),
              onTap: () async {
                Navigator.pop(c);
                await store.remove(b);
              },
            ),
          ],
        ),
      ),
    );
    await load();
  }

  Future<void> openDownloads() async {
    await Navigator.push(
      context,
      FastPageRoute(builder: (_) => const BookDownloadPage()),
    );
    await load();
  }

  Future<void> deleteLegacy(HadithBook b) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف الكتاب من الجهاز؟'),
        content: Text(b.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await BookStorageService.instance.deleteBook(
        group: b.group,
        bookId: b.id,
      );
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = books
        .where(
          (b) =>
              (!onlyFavorites || favorites.contains(store.key(b['path']))) &&
              normalizeBookSearch(
                '${b['title_ar']} ${b['main_author_name_ar']}',
              ).contains(normalizeBookSearch(query)),
        )
        .toList();
    final old = onlyFavorites
        ? <HadithBook>[]
        : legacy
              .where(
                (b) => normalizeBookSearch(
                  '${b.title} ${b.author}',
                ).contains(normalizeBookSearch(query)),
              )
              .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'المكتبة',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'تحميل الكتب',
            onPressed: openDownloads,
            icon: const Icon(Icons.library_add_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          LibraryBanner(
            title: 'رفّ كتبك',
            subtitle:
                '${books.length + legacy.length} كتاب على جهازك\nرحلتك مع القراءة تبدأ من هنا، ومتاحة دون إنترنت.',
            icon: Icons.local_library_outlined,
            action: 'اكتشف كتبًا جديدة',
            onTap: openDownloads,
          ),
          librarySearchDecoration(
            context,
            TextField(
              onChanged: (s) => setState(() => query = s),
              decoration: librarySearchInput(context, 'ابحث عن كتاب أو مؤلف'),
            ),
          ),
          Row(
            children: [
              ChoiceChip(
                label: const Text('كل الكتب'),
                selected: !onlyFavorites,
                onSelected: (_) => setState(() => onlyFavorites = false),
              ),
              const SizedBox(width: 10),
              ChoiceChip(
                avatar: const Icon(Icons.favorite_border_rounded, size: 17),
                label: const Text('المفضلة'),
                selected: onlyFavorites,
                onSelected: (_) => setState(() => onlyFavorites = true),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            onlyFavorites ? 'كتبك المفضلة' : 'الكتب المحمّلة',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty && old.isEmpty)
            LibraryEmpty(
              title: query.isNotEmpty
                  ? 'لم نجد كتابًا مطابقًا'
                  : onlyFavorites
                  ? 'لم تُضف كتبًا للمفضلة'
                  : 'مكتبتك بانتظار أول كتاب',
              message: query.isNotEmpty
                  ? 'جرّب عنوانًا آخر أو اسم المؤلف.'
                  : onlyFavorites
                  ? 'أضف الكتب المفضلة من القارئ أو بالضغط المطول على الكتاب.'
                  : 'اضغط «اكتشف كتبًا جديدة» واختر ما تحب قراءته.',
            ),
          for (final b in shown)
            LibraryBookCard(
              plainIcon: true,
              title: b['title_ar'] ?? '',
              author: b['main_author_name_ar'] ?? '',
              details:
                  '${b['page_count']} صفحة • ${(positions[store.key(b['path'])] ?? 1) > 1 ? 'استكمال من صفحة ${positions[store.key(b['path'])]}' : 'جاهز للقراءة'}',
              trailing: IconButton(
                tooltip: 'إدارة الكتاب',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: () => manage(b),
              ),
              onLongPress: () => manage(b),
              onTap: () async {
                await Navigator.push(
                  context,
                  FastPageRoute(builder: (_) => IslamicBookReader(book: b)),
                );
                await load();
              },
            ),
          for (final b in old)
            LibraryBookCard(
              plainIcon: true,
              title: b.title,
              author: b.author,
              details: 'متاح دون إنترنت',
              trailing: IconButton(
                tooltip: 'حذف الكتاب',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: () => deleteLegacy(b),
              ),
              onLongPress: () => deleteLegacy(b),
              onTap: () => Navigator.push(
                context,
                FastPageRoute(builder: (_) => HadithChaptersPage(book: b)),
              ),
            ),
        ],
      ),
    );
  }
}
