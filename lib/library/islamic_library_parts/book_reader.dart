part of '../islamic_library.dart';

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
  ThemeMode appearance = ThemeMode.system;
  bool chrome = true;
  final _readingMarkKey = GlobalKey();
  Offset? _readingTapStart;
  Duration _readingTapTime = Duration.zero;
  List<int> marks = [];
  Map<String, dynamic>? page;
  String _pageText = '';
  static final _htmlTag = RegExp(r'<[^>]*>');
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
      appearance = switch (p.getBool('book_dark')) {
        true => ThemeMode.dark,
        false => ThemeMode.light,
        null => ThemeMode.system,
      };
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
        _pageText = '${rows.first['body']}'
            .replaceAll(_htmlTag, '')
            .replaceAll('&nbsp;', ' ')
            .replaceAll('&amp;', '&')
            .replaceAll('\r', '\n');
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

  bool get isDark => switch (appearance) {
    ThemeMode.system => Theme.of(context).brightness == Brightness.dark,
    ThemeMode.light => false,
    ThemeMode.dark => true,
  };

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await QoootPrefs.instance();
    if (mode == ThemeMode.system) {
      await prefs.remove('book_dark');
    } else {
      await prefs.setBool('book_dark', mode == ThemeMode.dark);
    }
  }
  double? seek;
  Future<void> saveAppearance() async {
    final prefs = await QoootPrefs.instance();
    await prefs.setDouble('book_text_size', size);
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
                  if (themed.mounted && request == searchRequest) {
                    update(() {
                      rows = result;
                      searched = true;
                      searchError = null;
                    });
                  }
                } catch (_) {
                  if (themed.mounted && request == searchRequest) {
                    update(() => searchError = 'تعذّر البحث. جرّب كلمة أخرى.');
                  }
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
                                                      if (themed.mounted) {
                                                        update(
                                                          () =>
                                                              rows.removeAt(i),
                                                        );
                                                      }
                                                    },
                                                  )
                                                : const Icon(
                                                    Icons.chevron_right_rounded,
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
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: InputDecorator(
                                      decoration: InputDecoration(
                                        labelText: tr('مظهر القارئ', 'Reader appearance'),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<ThemeMode>(
                                          isExpanded: true,
                                          isDense: true,
                                          value: appearance,
                                          items: [
                                            DropdownMenuItem(
                                              value: ThemeMode.system,
                                              child: Text(tr('اتباع مظهر التطبيق', 'Follow app appearance')),
                                            ),
                                            DropdownMenuItem(
                                              value: ThemeMode.light,
                                              child: Text(tr('فاتح', 'Light')),
                                            ),
                                            DropdownMenuItem(
                                              value: ThemeMode.dark,
                                              child: Text(tr('داكن', 'Dark')),
                                            ),
                                          ],
                                          onChanged: (mode) {
                                            if (mode == null || mode == appearance) return;
                                            setState(() => appearance = mode);
                                            update(() {});
                                            unawaited(saveThemeMode(mode));
                                          },
                                        ),
                                      ),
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
                          d.primaryVelocity!.abs() > 100) {
                        jump(n + (d.primaryVelocity! > 0 ? 1 : -1));
                      }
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
                              (e.position - _readingTapStart!).distance > 12) {
                            _readingTapStart = null;
                          }
                        },
                        onPointerCancel: (_) {
                          _readingTapStart = null;
                        },
                        onPointerUp: (e) {
                          final start = _readingTapStart;
                          _readingTapStart = null;
                          if (start == null ||
                              e.timeStamp - _readingTapTime >
                                  const Duration(milliseconds: 250)) {
                            return;
                          }
                          final box = _readingMarkKey.currentContext
                              ?.findRenderObject();
                          if (box is RenderBox &&
                              (box.localToGlobal(Offset.zero) & box.size)
                                  .contains(e.position)) {
                            return;
                          }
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
                                  QooutSelectableText(
                                    _pageText,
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
