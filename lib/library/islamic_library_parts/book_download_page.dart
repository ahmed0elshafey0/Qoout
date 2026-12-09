part of '../islamic_library.dart';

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
  String _normalizedQuery = '';
  List<Map<String, dynamic>>? _filteredRows;
  final _searchText = <String, String>{};
  Timer? _metadataRefresh;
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
    _metadataRefresh?.cancel();
    store.removeListener(changed);
    super.dispose();
  }

  Future<void> load({bool refresh = false}) async {
    _metadataQueue?.dispose();
    _metadataRefresh?.cancel();
    _metadataRefresh = null;
    final generation = ++_loadGeneration;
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
      final catalog = widget.path == _base
          ? await (await store.cache).catalog()
          : <Map<String, dynamic>>[];
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        rows = r;
        cachedBooks = [
          for (final book in catalog)
            <String, dynamic>{
              ...book,
              'path': book['_catalog_path'],
              'type': 'book',
            },
        ];
        _searchText.clear();
        _filteredRows = null;
        installed = local.map((b) => b['path'] as String).toSet();
        busy = false;
      });
      if (widget.path != _base && mounted && generation == _loadGeneration) {
        _metadataQueue = MetadataLoadQueue(
          (path) => _loadBookMetadata(path, generation, refresh),
          onChanged: () {
            if (mounted && generation == _loadGeneration) {
              _queueMetadataRefresh();
            }
          },
        );
        _metadataQueue!.prioritize(_matchesQuery);
        _metadataQueue!.start(r.map((b) => b['path'] as String));
      }
    } catch (e) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          error = '$e';
          busy = false;
        });
      }
    }
  }

  bool _matchesQuery(String path) {
    final words = _normalizedQuery.split(' ').where((s) => s.isNotEmpty);
    if (words.isEmpty) return false;
    final m = metadata[path];
    final text = normalizeBookSearch(
      '${path.split('/').last.replaceAll('-', ' ')} ${m?['title_ar'] ?? ''} ${m?['main_author_name_ar'] ?? ''}',
    );
    return words.every(text.contains);
  }

  void _onQueryChanged(String value) {
    setState(() {
      query = value;
      _normalizedQuery = normalizeBookSearch(value);
      _filteredRows = null;
    });
    _metadataQueue?.prioritize(_matchesQuery);
  }

  void _queueMetadataRefresh() {
    _metadataRefresh ??= Timer(const Duration(milliseconds: 100), () {
      _metadataRefresh = null;
      if (mounted) setState(() {});
    });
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
    _searchText.remove(path);
    _filteredRows = null;
    _queueMetadataRefresh();
    final manifest = Map<String, dynamic>.from(
      await store.cached('$path/manifest.json', refresh: refresh),
    );
    if (!mounted || generation != _loadGeneration) return;
    m['page_count'] = manifest['page_count'];
    m['bytes'] = (manifest['files'] as List).fold<int>(
      0,
      (n, f) => n + (f['bytes'] as num).toInt(),
    );
    _queueMetadataRefresh();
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
                  child: shamelaBookCategoryGlyph(
                    path, color: colors.primary, size: 42,
                  ) ?? Icon(Icons.auto_stories_outlined, size: 42, color: colors.primary),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذّر تحميل الكتاب. تحقق من الاتصال والمساحة المتاحة ثم حاول مرة أخرى.',
            ),
          ),
        );
      }
      debugPrint('Book download failed: $e');
    }
  }

  List<Map<String, dynamic>> _filterRows() {
    final source = widget.path == _base && query.isNotEmpty ? cachedBooks : rows;
    if (_normalizedQuery.isEmpty) return source;
    return _filteredRows ??= source.where((row) {
      final path = row['path'] as String;
      final text = _searchText.putIfAbsent(path, () {
        final book = metadata[path] ?? row;
        final title = book['title_ar'] ??
            path
                .split('/')
                .last
                .replaceFirst(RegExp(r'^\d+__'), '')
                .replaceAll('-', ' ');
        return normalizeBookSearch('$title ${book['main_author_name_ar'] ?? ''}');
      });
      return text.contains(_normalizedQuery);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.path == _base && query.isEmpty;
    final filtered = _filterRows();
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
                              : widget.title,
                          subtitle: widget.path == _base
                              ? 'اختر مجالًا يهمك، وحمّل الكتب لتقرأها أينما كنت.'
                              : '${rows.length} كتاب في هذا التصنيف • اختر كتابًا لعرض تفاصيله',
                          islamIcon: shamelaCategoryIslamIcon(widget.path),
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
                                  shamelaCategoryGlyph(
                                    path,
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
                          bookPath: path,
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
