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

class BookDownloadPage extends StatefulWidget {
  const BookDownloadPage({
    super.key,
    this.path = _base,
    this.title = 'تحميل الكتب',
  });
  final String path, title;
  @override
  State<BookDownloadPage> createState() => _DownloadsState();
}

class _DownloadsState extends State<BookDownloadPage> {
  final store = IslamicBookStore.instance;
  List<Map<String, dynamic>> rows = [];
  final Map<String, Map<String, dynamic>> metadata = {};
  Set<String> installed = {};
  List<Map<String, dynamic>> cachedBooks = [];
  String query = '';
  String? error;
  bool busy = true;
  MetadataLoadQueue? _metadataQueue;
  int _loadGeneration = 0;
  @override
  void initState() {
    super.initState();
    store.addListener(changed);
    load();
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _metadataQueue?.dispose();
    store.removeListener(changed);
    super.dispose();
  }

  Future<void> load({bool refresh = false}) async {
    _metadataQueue?.dispose();
    final generation = ++_loadGeneration;
    cachedBooks.clear();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = (await store.cached(widget.path, refresh: refresh) as List)
          .whereType<Map>()
          .where((r) => r['type'] == 'directory')
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      final local = await store.installed();
      if (widget.path == _base) {
        cachedBooks = await (await store.cache).catalog();
      }
      if (!mounted || generation != _loadGeneration) return;
      if (mounted)
        setState(() {
          rows = r;
          installed = local.map((b) => b['path'] as String).toSet();
          busy = false;
        });
      if (widget.path != _base && mounted && generation == _loadGeneration) {
        _metadataQueue = MetadataLoadQueue(
          (path) => _loadBookMetadata(path, generation, refresh),
          onChanged: () {
            if (mounted && generation == _loadGeneration) setState(() {});
          },
        );
        _metadataQueue!.prioritize(_matchesQuery);
        _metadataQueue!.start(r.map((b) => b['path'] as String));
      }
    } catch (e) {
      if (mounted && generation == _loadGeneration)
        setState(() {
          error = '$e';
          busy = false;
        });
    }
  }

  bool _matchesQuery(String path, [String? searchQuery]) {
    final words = normalizeBookSearch(
      searchQuery ?? query,
    ).split(' ').where((s) => s.isNotEmpty).toList();
    if (words.isEmpty) return false;
    final m = metadata[path];
    final text = normalizeBookSearch(
      '${path.split('/').last.replaceAll('-', ' ')} ${m?['title_ar'] ?? ''} ${m?['main_author_name_ar'] ?? ''}',
    );
    return words.every(text.contains);
  }

  void _onQueryChanged(String value) {
    setState(() => query = value);
    _metadataQueue?.prioritize((path) => _matchesQuery(path, value));
  }

  Future<void> _loadBookMetadata(
    String path,
    int generation,
    bool refresh,
  ) async {
    final m = Map<String, dynamic>.from(
      await store.cached('$path/book_metadata.json', refresh: refresh),
    );
    if (!mounted || generation != _loadGeneration) return;
    // Publish the author as soon as it arrives; do not hide it behind the manifest.
    metadata[path] = m;
    setState(() {});
    final manifest = Map<String, dynamic>.from(
      await store.cached('$path/manifest.json', refresh: refresh),
    );
    if (!mounted || generation != _loadGeneration) return;
    m['page_count'] = manifest['page_count'];
    m['bytes'] = (manifest['files'] as List).fold<int>(
      0,
      (n, f) => n + (f['bytes'] as num).toInt(),
    );
    setState(() => metadata[path] = m);
  }

  Future<void> details(String path, Map<String, dynamic> m) async {
    final colors = Theme.of(context).colorScheme;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(c).height * .8,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .07),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(
                    Icons.auto_stories_outlined,
                    size: 42,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  m['title_ar'] ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  m['main_author_name_ar'] ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(
                        Icons.description_outlined,
                        color: colors.primary,
                        size: 17,
                      ),
                      label: Text('${m['page_count'] ?? '—'} صفحة'),
                    ),
                    if (m['bytes'] != null)
                      Chip(
                        avatar: Icon(
                          Icons.download_outlined,
                          color: colors.primary,
                          size: 17,
                        ),
                        label: Text(
                          '${(m['bytes'] / 1048576).toStringAsFixed(1)} MiB',
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  m['betaka_text'] ?? '',
                  style: TextStyle(
                    height: 1.8,
                    fontSize: 14,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: installed.contains(path)
                      ? null
                      : () {
                          Navigator.pop(c);
                          download(path, m);
                        },
                  icon: Icon(
                    installed.contains(path)
                        ? Icons.check_circle_outline
                        : Icons.download_rounded,
                  ),
                  label: Text(
                    installed.contains(path)
                        ? 'الكتاب موجود في مكتبتك'
                        : 'تحميل للقراءة دون إنترنت',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> download(String path, Map<String, dynamic> m) async {
    try {
      await store.install(path, m);
      installed.add(path);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذّر تحميل الكتاب. تحقق من الاتصال والمساحة المتاحة ثم حاول مرة أخرى.',
            ),
          ),
        );
      debugPrint('Book download failed: $e');
    }
  }

  List<Map<String, dynamic>> get visibleRows =>
      widget.path == _base && query.isNotEmpty
      ? cachedBooks
            .map(
              (m) => <String, dynamic>{
                'path': m['_catalog_path'],
                'type': 'book',
                ...m,
              },
            )
            .toList()
      : rows;
  @override
  Widget build(BuildContext context) {
    final categories = widget.path == _base && query.isEmpty;
    final filtered = visibleRows.where((row) {
      final m = metadata[row['path']] ?? row;
      final title =
          m['title_ar'] ??
          row['path']
              .toString()
              .split('/')
              .last
              .replaceFirst(RegExp(r'^\d+__'), '')
              .replaceAll('-', ' ');
      return normalizeBookSearch(
        '$title ${m['main_author_name_ar'] ?? ''}',
      ).contains(normalizeBookSearch(query));
    }).toList();
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث القائمة',
            onPressed: busy ? null : () => load(refresh: true),
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? ListView(
              children: [
                const LibraryEmpty(
                  title: 'تعذّر فتح القائمة',
                  message: 'تحقق من الاتصال ثم حاول مرة أخرى.',
                  icon: Icons.cloud_off_outlined,
                ),
                Center(
                  child: FilledButton.tonalIcon(
                    onPressed: () => load(),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('إعادة المحاولة'),
                  ),
                ),
              ],
            )
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LibraryBanner(
                          title: widget.path == _base
                              ? 'اكتشف مكتبتك'
                              : '${widget.title}',
                          subtitle: widget.path == _base
                              ? 'اختر مجالًا يهمك، وحمّل الكتب لتقرأها أينما كنت.'
                              : '${rows.length} كتاب في هذا التصنيف • اختر كتابًا لعرض تفاصيله',
                          icon: widget.path == _base
                              ? Icons.explore_outlined
                              : Icons.folder_copy_outlined,
                        ),
                        librarySearchDecoration(
                          context,
                          TextField(
                            onChanged: _onQueryChanged,
                            decoration: librarySearchInput(
                              context,
                              widget.path == _base
                                  ? 'بحث في بيانات الكتب المحفوظة'
                                  : 'اسم الكتاب أو المؤلف',
                            ),
                          ),
                        ),
                        if (widget.path == _base && query.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              'البحث يشمل الكتب التي سبق تحميل بياناتها من التصنيفات.',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Text(
                            categories
                                ? 'تصفّح التصنيفات'
                                : '${filtered.length} كتاب',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  const SliverToBoxAdapter(
                    child: LibraryEmpty(
                      title: 'لا توجد نتائج مطابقة',
                      message: 'جرّب اسمًا آخر أو تصفّح أحد التصنيفات.',
                      icon: Icons.search_rounded,
                    ),
                  )
                else if (categories)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((c, i) {
                        final row = filtered[i];
                        final path = row['path'] as String;
                        final name = path
                            .split('/')
                            .last
                            .replaceFirst(RegExp(r'^\d+__'), '')
                            .replaceAll('-', ' ');
                        return Material(
                          color: colors.primary.withValues(alpha: .055),
                          borderRadius: BorderRadius.circular(22),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(22),
                            onTap: () => Navigator.push(
                              context,
                              FastPageRoute(
                                builder: (_) =>
                                    BookDownloadPage(path: path, title: name),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    shamelaCategoryIcon(path),
                                    color: colors.primary,
                                    size: 28,
                                  ),
                                  const Spacer(),
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 14,
                                      height: 1.6,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'تصفّح الكتب',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }, childCount: filtered.length),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 250,
                            mainAxisExtent: 170,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((c, i) {
                        final row = filtered[i];
                        final path = row['path'] as String;
                        final m =
                            metadata[path] ??
                            (row['type'] == 'book' ? row : null);
                        final title =
                            m?['title_ar'] ??
                            path
                                .split('/')
                                .last
                                .replaceFirst(RegExp(r'^\d+__'), '')
                                .replaceAll('-', ' ');
                        final p = store.progress[path];
                        final failed = _metadataQueue?.hasFailed(path) ?? false;
                        return LibraryBookCard(
                          plainIcon: true,
                          title: title,
                          author: m?['main_author_name_ar'] ?? '',
                          details: failed
                              ? 'تعذر تحميل البيانات • اضغط لإعادة المحاولة'
                              : m == null
                              ? 'جارٍ تجهيز بيانات الكتاب…'
                              : '${m['page_count'] ?? '—'} صفحة • ${m['bytes'] == null ? '' : '${(m['bytes'] / 1048576).toStringAsFixed(1)} MiB • '}${installed.contains(path) ? 'محمّل' : 'متاح للتحميل'}',
                          trailing: SizedBox(
                            width: 44,
                            height: 44,
                            child: failed && p == null
                                ? IconButton(
                                    tooltip: 'إعادة تحميل البيانات',
                                    onPressed: () =>
                                        _metadataQueue?.retry(path),
                                    icon: Icon(
                                      Icons.refresh_rounded,
                                      color: colors.primary,
                                    ),
                                  )
                                : p != null
                                ? IconButton(
                                    tooltip: 'إلغاء التحميل',
                                    onPressed: () => store.cancel(path),
                                    icon: SizedBox(
                                      width: 26,
                                      height: 26,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: colors.primary,
                                      ),
                                    ),
                                  )
                                : Icon(
                                    installed.contains(path)
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.download_rounded,
                                    color: colors.primary,
                                  ),
                          ),
                          onTap: failed
                              ? () => _metadataQueue?.retry(path)
                              : m == null
                              ? null
                              : () => details(path, m),
                        );
                      }, childCount: filtered.length),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            ),
    );
  }
}

class IslamicBookReader extends StatefulWidget {
  const IslamicBookReader({super.key, required this.book});
  final Map<String, dynamic> book;
  @override
  State<IslamicBookReader> createState() => _ReaderState();
}

class _ReaderState extends State<IslamicBookReader>
    with WidgetsBindingObserver {
  Database? db;
  int n = 1;
  double size = 23;
  bool? dark;
  bool chrome = true;
  final _readingMarkKey = GlobalKey();
  Offset? _readingTapStart;
  Duration _readingTapTime = Duration.zero;
  List<int> marks = [];
  Map<String, dynamic>? page;
  String? error;
  late String key;
  bool favorite = false;
  String font = 'KFGQPC Uthman Taha Naskh';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    key = IslamicBookStore.instance.key(widget.book['path']);
    load();
  }

  Future<void> load() async {
    try {
      final p = await QoootPrefs.instance();
      favorite = (p.getStringList('book_favorites_v1') ?? []).contains(key);
      n = p.getInt('book_position_$key') ?? 1;
      size = (p.getDouble('book_text_size') ?? 23).clamp(14, 44);
      dark = p.getBool('book_dark');
      final savedFont = p.getString('book_font');
      if (bookFonts.containsKey(savedFont)) font = savedFont!;
      marks = (p.getStringList('book_marks_$key') ?? [])
          .map(int.parse)
          .toList();
      final opened = await openDatabase(
        (await IslamicBookStore.instance.file('$key.db')).path,
        readOnly: true,
      );
      if (!mounted) {
        await opened.close();
        return;
      }
      db = opened;
      await jump(n);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> save() async {
    final p = await QoootPrefs.instance();
    await p.setInt('book_position_$key', n);
    await p.setStringList('book_marks_$key', marks.map((m) => '$m').toList());
  }

  Future<void> jump(int next) async {
    final rows = await db!.query(
      'pages',
      where: 'n=?',
      whereArgs: [next],
      limit: 1,
    );
    if (rows.isNotEmpty && mounted) {
      setState(() {
        n = next;
        page = rows.first;
      });
      await save();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(save());
    } else if (!chrome) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(save());
    db?.close();
    super.dispose();
  }

  void toggleChrome() {
    setState(() => chrome = !chrome);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        chrome ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
  }

  bool get isDark => dark ?? Theme.of(context).brightness == Brightness.dark;
  double? seek;
  Future<void> saveAppearance() async {
    final prefs = await QoootPrefs.instance();
    await prefs.setDouble('book_text_size', size);
    if (dark != null) await prefs.setBool('book_dark', dark!);
    await prefs.setString('book_font', font);
  }

  Widget panelHeader(
    BuildContext c,
    String title,
    IconData icon, {
    String? subtitle,
  }) {
    final colors = Theme.of(c).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: () => Navigator.pop(c),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Future<void> index({bool bookmarks = false, bool search = false}) async {
    final controller = TextEditingController();
    List<Map<String, Object?>> rows = bookmarks
        ? ([...marks]..sort())
              .map((m) => <String, Object?>{'title': 'فاصل القراءة', 'n': m})
              .toList()
        : search
        ? []
        : await db!.query('toc');
    if (!mounted) return;
    String? searchError;
    bool searched = false;
    var searchRequest = 0;
    final parent = Theme.of(context);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (outer) => StatefulBuilder(
        builder: (c, update) => Theme(
          data: bookReaderTheme(parent, isDark),
          child: Builder(
            builder: (themed) {
              final colors = Theme.of(themed).colorScheme;
              Future<void> runSearch(String q) async {
                final request = ++searchRequest;
                final terms = normalizeBookSearch(q)
                    .split(' ')
                    .where((s) => s.isNotEmpty)
                    .map((s) => '"${s.replaceAll('"', '')}"')
                    .join(' AND ');
                if (terms.isEmpty) {
                  update(() {
                    rows = [];
                    searched = false;
                    searchError = null;
                  });
                  return;
                }
                try {
                  final result = await db!.rawQuery(
                    "SELECT rowid AS n, snippet(search,0,'','','…',20) AS title FROM search WHERE search MATCH ? LIMIT 100",
                    [terms],
                  );
                  if (themed.mounted && request == searchRequest)
                    update(() {
                      rows = result;
                      searched = true;
                      searchError = null;
                    });
                } catch (_) {
                  if (themed.mounted && request == searchRequest)
                    update(() => searchError = 'تعذّر البحث. جرّب كلمة أخرى.');
                }
              }

              return ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                child: Material(
                  color: colors.surface,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(themed).bottom,
                      ),
                      child: SizedBox(
                        height: MediaQuery.sizeOf(themed).height * .78,
                        child: Column(
                          children: [
                            panelHeader(
                              themed,
                              search
                                  ? 'البحث في الكتاب'
                                  : bookmarks
                                  ? 'الفواصل'
                                  : 'فهرس الكتاب',
                              search
                                  ? Icons.search_rounded
                                  : bookmarks
                                  ? Icons.bookmarks_outlined
                                  : Icons.format_list_bulleted_rounded,
                              subtitle: widget.book['title_ar'] ?? '',
                            ),
                            if (search)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  14,
                                ),
                                child: TextField(
                                  key: const ValueKey('book_content_search'),
                                  controller: controller,
                                  textInputAction: TextInputAction.search,
                                  onSubmitted: runSearch,
                                  decoration: InputDecoration(
                                    hintText: 'اكتب كلمة أو عبارة',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                    ),
                                    suffixIcon: IconButton(
                                      tooltip: 'بحث',
                                      onPressed: () =>
                                          runSearch(controller.text),
                                      icon: const Icon(
                                        Icons.arrow_back_rounded,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (searchError != null)
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(searchError!),
                              ),
                            Expanded(
                              child: rows.isEmpty
                                  ? SingleChildScrollView(
                                      child: LibraryEmpty(
                                        icon: search
                                            ? Icons.search_rounded
                                            : Icons.bookmark_border_rounded,
                                        title: search
                                            ? (searched
                                                  ? 'لا توجد نتائج'
                                                  : 'ابحث في صفحات كتابك')
                                            : bookmarks
                                            ? 'لم تُضف فواصل بعد'
                                            : 'الفهرس غير متاح',
                                        message: search
                                            ? 'البحث يتجاهل التشكيل واختلاف الهمزات.'
                                            : bookmarks
                                            ? 'اضغط علامة الفاصل أعلى الصفحة للرجوع إليها لاحقًا.'
                                            : 'يمكنك التنقل بين الصفحات من الشريط السفلي.',
                                      ),
                                    )
                                  : ListView.separated(
                                      padding: const EdgeInsets.fromLTRB(
                                        18,
                                        0,
                                        18,
                                        24,
                                      ),
                                      itemCount: rows.length,
                                      separatorBuilder: (_, i) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (_, i) {
                                        final row = rows[i];
                                        final pageNumber = (row['n'] as num)
                                            .toInt();
                                        return Material(
                                          color: colors.surfaceContainerHighest
                                              .withValues(alpha: .55),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          child: ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 14,
                                                  vertical: 6,
                                                ),
                                            title: Text(
                                              '${row['title']}',
                                              style: const TextStyle(
                                                fontSize: 14,
                                                height: 1.6,
                                              ),
                                            ),
                                            subtitle: Text('صفحة $pageNumber'),
                                            leading: bookmarks
                                                ? const Icon(
                                                    Icons.bookmark_rounded,
                                                  )
                                                : null,
                                            trailing: bookmarks
                                                ? IconButton(
                                                    tooltip: 'حذف الفاصل',
                                                    icon: const Icon(
                                                      Icons.close_rounded,
                                                    ),
                                                    onPressed: () async {
                                                      setState(
                                                        () => marks.remove(
                                                          pageNumber,
                                                        ),
                                                      );
                                                      await save();
                                                      if (themed.mounted)
                                                        update(
                                                          () =>
                                                              rows.removeAt(i),
                                                        );
                                                    },
                                                  )
                                                : const Icon(
                                                    Icons.chevron_left_rounded,
                                                  ),
                                            onTap: () {
                                              Navigator.pop(themed);
                                              jump(pageNumber);
                                            },
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    // The route exit animation can still reference the controller for one frame.
    Future<void>.delayed(const Duration(milliseconds: 350), controller.dispose);
  }

  Future<void> settings() async {
    final parent = Theme.of(context);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (outer) => StatefulBuilder(
        builder: (c, update) => Theme(
          data: bookReaderTheme(parent, isDark),
          child: Builder(
            builder: (themed) {
              final colors = Theme.of(themed).colorScheme;
              void changeSize(double value) {
                setState(() => size = value.clamp(14, 44));
                update(() {});
                unawaited(saveAppearance());
              }

              return ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                child: Material(
                  color: colors.surface,
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      height: MediaQuery.sizeOf(themed).height * .85,
                      child: Column(
                        children: [
                          panelHeader(
                            themed,
                            'إعدادات القراءة',
                            Icons.tune_rounded,
                          ),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                              children: [
                                Card(
                                  child: SwitchListTile(
                                    title: const Text(
                                      'الوضع الليلي',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: const Text('مظهر مريح للقراءة'),
                                    secondary: Icon(
                                      isDark
                                          ? Icons.dark_mode_outlined
                                          : Icons.light_mode_outlined,
                                    ),
                                    value: isDark,
                                    activeTrackColor: colors.primary,
                                    onChanged: (value) {
                                      setState(() => dark = value);
                                      update(() {});
                                      unawaited(saveAppearance());
                                    },
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'حجم النص',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            IconButton(
                                              key: const ValueKey(
                                                'book_font_decrease',
                                              ),
                                              tooltip: 'تصغير الخط',
                                              onPressed: size > 14
                                                  ? () => changeSize(size - 1)
                                                  : null,
                                              icon: const Icon(
                                                Icons.text_decrease_rounded,
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                '${size.round()}',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: colors.primary,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 22,
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              key: const ValueKey(
                                                'book_font_increase',
                                              ),
                                              tooltip: 'تكبير الخط',
                                              onPressed: size < 44
                                                  ? () => changeSize(size + 1)
                                                  : null,
                                              icon: const Icon(
                                                Icons.text_increase_rounded,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Slider(
                                          key: const ValueKey(
                                            'book_font_size_slider',
                                          ),
                                          min: 14,
                                          max: 44,
                                          divisions: 30,
                                          value: size,
                                          label: '${size.round()}',
                                          onChanged: (v) {
                                            setState(() => size = v);
                                            update(() {});
                                          },
                                          onChangeEnd: (_) => saveAppearance(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'نوع الخط',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        DropdownButtonFormField<String>(
                                          key: const ValueKey(
                                            'book_font_selector',
                                          ),
                                          initialValue: font,
                                          isExpanded: true,
                                          iconEnabledColor: colors.primary,
                                          iconDisabledColor: colors.primary,
                                          menuMaxHeight: 360,
                                          decoration: const InputDecoration(
                                            prefixIcon: Icon(
                                              Icons.font_download_outlined,
                                            ),
                                          ),
                                          items: bookFonts.entries
                                              .map(
                                                (f) => DropdownMenuItem(
                                                  value: f.key,
                                                  child: Text(
                                                    f.value,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontFamily: f.key,
                                                      fontSize: 16,
                                                    ),
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (value) {
                                            if (value == null) return;
                                            setState(() => font = value);
                                            update(() {});
                                            unawaited(saveAppearance());
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainerHighest
                                        .withValues(alpha: .55),
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        'معاينة الخط',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        'خيرُ جليسٍ في الزمانِ كتابُ',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: font,
                                          fontSize: size,
                                          height: 1.8,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> toggleFavorite() async {
    final prefs = await QoootPrefs.instance();
    final list = (prefs.getStringList('book_favorites_v1') ?? []).toSet();
    if (!mounted) return;
    setState(() => favorite = !favorite);
    favorite ? list.add(key) : list.remove(key);
    await prefs.setStringList('book_favorites_v1', list.toList());
  }

  Future<void> toggleMark() async {
    setState(() {
      marks.contains(n) ? marks.remove(n) : marks.add(n);
    });
    await save();
  }

  @override
  Widget build(BuildContext context) {
    final parent = Theme.of(context),
        p = QuranReaderPalette(isDark),
        accent = bookAccent(isDark);
    final count = (widget.book['page_count'] as num).toInt();
    return Theme(
      data: bookReaderTheme(parent, isDark),
      child: Builder(
        builder: (themed) => TweenAnimationBuilder<double>(
          key: ValueKey(chrome),
          tween: Tween(begin: .65, end: 1),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) =>
              Opacity(opacity: value, child: child),
          child: Scaffold(
            backgroundColor: p.background,
            appBar: chrome
                ? AppBar(
                    titleSpacing: 0,
                    title: Text(
                      widget.book['title_ar'] ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    actions: [
                      IconButton(
                        tooltip: favorite
                            ? 'إزالة من المفضلة'
                            : 'إضافة للمفضلة',
                        onPressed: toggleFavorite,
                        icon: Icon(
                          favorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: 'إعدادات القراءة',
                        onPressed: settings,
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ],
                  )
                : null,
            body: error != null
                ? LibraryEmpty(
                    title: 'تعذّر فتح الكتاب',
                    message: error!,
                    icon: Icons.error_outline_rounded,
                  )
                : page == null
                ? Center(child: CircularProgressIndicator(color: accent))
                : GestureDetector(
                    onHorizontalDragEnd: (d) {
                      if (d.primaryVelocity != null &&
                          d.primaryVelocity!.abs() > 100)
                        jump(n + (d.primaryVelocity! > 0 ? 1 : -1));
                    },
                    child: SafeArea(
                      top: chrome,
                      bottom: chrome,
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (e) {
                          _readingTapStart = e.position;
                          _readingTapTime = e.timeStamp;
                        },
                        onPointerMove: (e) {
                          if (_readingTapStart != null &&
                              (e.position - _readingTapStart!).distance > 12)
                            _readingTapStart = null;
                        },
                        onPointerCancel: (_) {
                          _readingTapStart = null;
                        },
                        onPointerUp: (e) {
                          final start = _readingTapStart;
                          _readingTapStart = null;
                          if (start == null ||
                              e.timeStamp - _readingTapTime >
                                  const Duration(milliseconds: 250))
                            return;
                          final box = _readingMarkKey.currentContext
                              ?.findRenderObject();
                          if (box is RenderBox &&
                              (box.localToGlobal(Offset.zero) & box.size)
                                  .contains(e.position))
                            return;
                          toggleChrome();
                        },
                        child: SingleChildScrollView(
                          key: ValueKey(n),
                          padding: EdgeInsets.fromLTRB(
                            24,
                            chrome ? 18 : 33,
                            24,
                            36,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 720),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (chrome)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            widget.book['main_author_name_ar'] ??
                                                '',
                                            style: TextStyle(
                                              color: p.muted,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          key: _readingMarkKey,
                                          tooltip: marks.contains(n)
                                              ? 'إزالة الفاصل'
                                              : 'إضافة فاصل',
                                          onPressed: toggleMark,
                                          icon: Icon(
                                            marks.contains(n)
                                                ? Icons.bookmark_rounded
                                                : Icons.bookmark_border_rounded,
                                          ),
                                        ),
                                      ],
                                    ),
                                  if (chrome) ...[
                                    const SizedBox(height: 6),
                                    Divider(
                                      color: p.text.withValues(alpha: .08),
                                    ),
                                    const SizedBox(height: 20),
                                  ],
                                  SelectableText(
                                    '${page!['body']}'
                                        .replaceAll(RegExp(r'<[^>]*>'), '')
                                        .replaceAll('&nbsp;', ' ')
                                        .replaceAll('&amp;', '&')
                                        .replaceAll('\r', '\n'),
                                    textDirection: TextDirection.rtl,
                                    textAlign: TextAlign.justify,
                                    style: TextStyle(
                                      fontFamily: font,
                                      fontSize: size,
                                      height: 1.85,
                                      color: p.text,
                                    ),
                                  ),
                                  if (chrome) const SizedBox(height: 28),
                                  if (chrome)
                                    Text(
                                      '${page!['part']}'.isEmpty
                                          ? 'صفحة ${page!['page']}'
                                          : 'الجزء ${page!['part']} • صفحة ${page!['page']}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: p.metadataText,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            bottomNavigationBar: chrome
                ? Container(
                    decoration: BoxDecoration(
                      color: p.toolbar,
                      border: Border(
                        top: BorderSide(color: p.text.withValues(alpha: .06)),
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  tooltip: 'الصفحة السابقة',
                                  onPressed: n > 1 ? () => jump(n - 1) : null,
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Expanded(
                                  child: Text(
                                    'صفحة $n من $count',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.metadataText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'الصفحة التالية',
                                  onPressed: n < count
                                      ? () => jump(n + 1)
                                      : null,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                            SizedBox(
                              height: 20,
                              child: Slider(
                                min: 1,
                                max: count.toDouble(),
                                value: (seek ?? n.toDouble()).clamp(
                                  1,
                                  count.toDouble(),
                                ),
                                onChanged: count > 1
                                    ? (v) => setState(() => seek = v)
                                    : null,
                                onChangeEnd: (v) {
                                  setState(() => seek = null);
                                  jump(v.round());
                                },
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: TextButton.icon(
                                    onPressed: () => index(),
                                    icon: const Icon(
                                      Icons.format_list_bulleted_rounded,
                                      size: 20,
                                    ),
                                    label: const Text(
                                      'الفهرس',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: TextButton.icon(
                                    onPressed: () => index(search: true),
                                    icon: const Icon(
                                      Icons.search_rounded,
                                      size: 20,
                                    ),
                                    label: const Text(
                                      'بحث',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: TextButton.icon(
                                    onPressed: () => index(bookmarks: true),
                                    icon: const Icon(
                                      Icons.bookmarks_outlined,
                                      size: 20,
                                    ),
                                    label: const Text(
                                      'الفواصل',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
