import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qcf_quran/qcf_quran.dart';

import '../app_localizations.dart';
import '../fast_page_route.dart';
import '../qoout_prefs.dart';

const _quranLastPageKey = 'qoout_quran_last_page_v1';
const _quranBookmarksKey = 'qoout_quran_bookmarked_pages_v1';
const _quranFavoritesKey = 'qoout_quran_favorite_verses_v1';
const _quranThemeKey = 'qoout_quran_reader_theme_v1';
const _quranVerseBookmarksKey = 'qoout_quran_verse_bookmarks_v1';
const MethodChannel _quranShareChannel = MethodChannel('com.qoout/share');
const Color _quranBrandGold = Color(0xFFB59675);

const Map<String, Color> _quranBookmarkPalette = {
  'red': Color(0xFFE53935),
  'yellow': Color(0xFFFFC107),
  'green': Color(0xFF43A047),
  'blue': Color(0xFF1E88E5),
};

String _bookmarkColorLabel(String color) => switch (color) {
  'red' => tr('أحمر', 'Red'),
  'yellow' => tr('أصفر', 'Yellow'),
  'green' => tr('أخضر', 'Green'),
  'blue' => tr('أزرق', 'Blue'),
  _ => tr('أحمر', 'Red'),
};

class _QuranVerseBookmark {
  const _QuranVerseBookmark({required this.surah, required this.ayah, required this.color});
  final int surah;
  final int ayah;
  final String color;

  Map<String, Object> toJson() => {'surah': surah, 'ayah': ayah, 'color': color};

  static _QuranVerseBookmark? fromJson(Object? value) {
    if (value is! Map) return null;
    final surah = value['surah'];
    final ayah = value['ayah'];
    final color = value['color']?.toString() ?? 'red';
    if (surah is! num || ayah is! num) return null;
    if (surah < 1 || surah > 114 || ayah < 1 || !_quranBookmarkPalette.containsKey(color)) return null;
    return _QuranVerseBookmark(surah: surah.toInt(), ayah: ayah.toInt(), color: color);
  }

  String get key => '$surah:$ayah';
}

/// Standard Madani Mushaf juz starting points (surah, ayah).
/// QCF maps these points to their page numbers, keeping page navigation
/// consistent with the 604-page layout used by the renderer.
const List<(int surah, int ayah)> _juzStarts = [
  (1, 1),
  (2, 142),
  (2, 253),
  (3, 93),
  (4, 24),
  (4, 148),
  (5, 82),
  (6, 111),
  (7, 88),
  (8, 41),
  (9, 93),
  (11, 6),
  (12, 53),
  (15, 1),
  (17, 1),
  (18, 75),
  (21, 1),
  (23, 1),
  (25, 21),
  (27, 56),
  (29, 46),
  (33, 31),
  (36, 28),
  (39, 32),
  (41, 47),
  (46, 1),
  (51, 31),
  (58, 1),
  (67, 1),
  (78, 1),
];

String _surahName(int number) => isEnglish
    ? getSurahNameEnglish(number)
    : getSurahNameArabic(number);

String _pageSurahLabel(int page) {
  final ranges = getPageData(page);
  if (ranges.isEmpty) return isEnglish ? 'Quran' : 'القرآن الكريم';
  final first = ranges.first;
  final surahNumber = (first['surah'] as num).toInt();
  return _surahName(surahNumber);
}

class QuranHomePage extends StatefulWidget {
  const QuranHomePage({super.key});

  @override
  State<QuranHomePage> createState() => _QuranHomePageState();
}

class _QuranHomePageState extends State<QuranHomePage> {
  int _lastPage = 1;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadLocalState();
  }

  Future<void> _loadLocalState() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    setState(() {
      _lastPage = (prefs.getInt(_quranLastPageKey) ?? 1).clamp(1, 604).toInt();
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Open directly at the last page. Indexes, search, bookmarks and favorites
    // are now available from the reader's side panel instead of a landing page.
    return QuranReaderPage(initialPage: _lastPage);
  }
}


class QuranReaderPage extends StatefulWidget {
  const QuranReaderPage({super.key, required this.initialPage});
  final int initialPage;

  @override
  State<QuranReaderPage> createState() => _QuranReaderPageState();
}

class _QuranReaderPageState extends State<QuranReaderPage> {
  late final PageController _pageController;
  late int _currentPage;
  late final ValueNotifier<int> _currentPageListenable;
  late final ValueNotifier<double> _pageSliderValue;
  late final ValueNotifier<bool> _showReaderChromeListenable;
  Timer? _saveTimer;
  String _readerTheme = 'auto';
  bool _busy = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  List<int> _savedPageBookmarks = const [];
  List<Map<String, int>> _readerFavorites = const [];
  List<_QuranVerseBookmark> _verseBookmarks = const [];
  Map<String, Color> _bookmarkColorsByVerse = const {};
  int? _readerPointerId;
  Offset? _readerPointerDownPosition;
  Duration? _readerPointerDownAt;
  bool _readerPointerStartedAtEdge = false;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 604).toInt();
    _currentPageListenable = ValueNotifier<int>(_currentPage);
    _pageSliderValue = ValueNotifier<double>(_currentPage.toDouble());
    _showReaderChromeListenable = ValueNotifier<bool>(false);
    // Page position is persisted by this screen, so PageStorage does not need
    // to maintain a second copy of the same position.
    _pageController = PageController(initialPage: _currentPage - 1, keepPage: false);
    _loadReaderTheme();
    _loadReaderCollections();
    // Give the Mushaf the full display area; the reader's own controls are
    // overlaid on demand. Restore the app's normal system UI when leaving.
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
  }

  Future<void> _loadReaderTheme() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    final savedTheme = prefs.getString(_quranThemeKey) ?? 'auto';
    // The old paper/sepia option was removed. Migrate existing installations
    // to the normal light Mushaf theme without changing auto/dark preferences.
    final normalizedTheme = savedTheme == 'sepia' ? 'light' : savedTheme;
    if (normalizedTheme != savedTheme) {
      await prefs.setString(_quranThemeKey, normalizedTheme);
    }
    if (!mounted) return;
    setState(() => _readerTheme = normalizedTheme);
  }

  bool get _isDarkReaderTheme =>
      _readerTheme == 'dark' ||
      (_readerTheme == 'auto' && Theme.of(context).brightness == Brightness.dark);

  // _theme is read dozens of times per build. Rebuilding QcfThemeData (and its
  // header-builder closure) on every read handed the Mushaf pager a new theme
  // object each time, so it is memoised on the only inputs that change its
  // content: dark/light mode and the bookmark-colour map (replaced, never
  // mutated, so identity comparison is sufficient).
  QcfThemeData? _cachedTheme;
  bool? _cachedThemeIsDark;
  Map<String, Color>? _cachedThemeBookmarks;

  QcfThemeData get _theme {
    final isDark = _isDarkReaderTheme;
    final cached = _cachedTheme;
    if (cached != null &&
        _cachedThemeIsDark == isDark &&
        identical(_cachedThemeBookmarks, _bookmarkColorsByVerse)) {
      return cached;
    }
    final built = _buildTheme(isDark);
    _cachedTheme = built;
    _cachedThemeIsDark = isDark;
    _cachedThemeBookmarks = _bookmarkColorsByVerse;
    return built;
  }

  QcfThemeData _buildTheme(bool isDark) {
    final QcfThemeData base;
    if (isDark) {
      // The ornate surah-header panel is cream even in dark mode; keep the
      // surah lettering black so it remains legible inside that panel.
      base = QcfThemeData.dark().copyWith(
        verseTextColor: const Color(0xFFFFFFFF),
        verseNumberColor: const Color(0xFFFFB64E),
        headerTextColor: const Color(0xFF000000),
        customHeaderBuilder: (surahNumber) => _DarkSurahHeader(surahNumber: surahNumber),
      );
    } else {
      base = const QcfThemeData(
        verseTextColor: Color(0xFF000000),
        verseNumberColor: Color(0xFFAA8B64),
        basmalaColor: Color(0xFF000000),
        headerTextColor: Color(0xFF000000),
        pageBackgroundColor: Color(0xFFFFF9F1),
        horizontalPadding: 12,
        verticalPadding: 12,
      );
    }
    return base.copyWith(verseBackgroundColor: _verseBookmarkBackground);
  }

  Color? _verseBookmarkBackground(int surah, int ayah) {
    final color = _bookmarkColorsByVerse['$surah:$ayah'];
    return color?.withValues(alpha: .24);
  }

  String _pageJuzLabel(int page) {
    final ranges = getPageData(page);
    for (final range in ranges) {
      final surah = (range['surah'] as num).toInt();
      final startAyah = (range['start'] as num).toInt();
      final juz = getJuzNumber(surah, startAyah);
      if (juz > 0) return tr('الجزء $juz', 'Juz $juz');
    }
    return tr('الجزء —', 'Juz —');
  }

  Future<void> _loadReaderCollections() async {
    final prefs = await QoootPrefs.instance();
    final rawPages = prefs.getStringList(_quranBookmarksKey) ?? const <String>[];
    final rawBookmarks = prefs.getString(_quranVerseBookmarksKey);
    final rawFavorites = prefs.getString(_quranFavoritesKey);

    final pages = rawPages
        .map((value) => int.tryParse(value))
        .whereType<int>()
        .where((page) => page >= 1 && page <= 604)
        .toSet()
        .toList()
      ..sort();

    final bookmarks = <_QuranVerseBookmark>[];
    if (rawBookmarks != null && rawBookmarks.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBookmarks);
        if (decoded is List) {
          for (final entry in decoded) {
            final bookmark = _QuranVerseBookmark.fromJson(entry);
            if (bookmark != null) bookmarks.add(bookmark);
          }
        }
      } catch (error) {
        debugPrint('Could not read colored Quran bookmarks: $error');
      }
    }

    final favorites = <Map<String, int>>[];
    if (rawFavorites != null && rawFavorites.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFavorites);
        if (decoded is List) {
          for (final entry in decoded.whereType<Map>()) {
            final surah = entry['surah'];
            final ayah = entry['ayah'];
            if (surah is num && ayah is num) {
              favorites.add({'surah': surah.toInt(), 'ayah': ayah.toInt()});
            }
          }
        }
      } catch (error) {
        debugPrint('Could not read Quran favorites: $error');
      }
    }

    final normalizedBookmarks = <_QuranVerseBookmark>[];
    for (final bookmark in bookmarks) {
      normalizedBookmarks.removeWhere((item) =>
          item.color == bookmark.color || item.key == bookmark.key);
      normalizedBookmarks.add(bookmark);
    }
    if (normalizedBookmarks.length != bookmarks.length) {
      await prefs.setString(
        _quranVerseBookmarksKey,
        jsonEncode(normalizedBookmarks.map((item) => item.toJson()).toList()),
      );
    }

    if (!mounted) return;
    setState(() {
      _savedPageBookmarks = pages;
      _verseBookmarks = normalizedBookmarks;
      _readerFavorites = favorites;
      _bookmarkColorsByVerse = {
        for (final bookmark in normalizedBookmarks)
          bookmark.key: _quranBookmarkPalette[bookmark.color]!,
      };
    });
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    // Persist the most recent page even when the user leaves before the
    // debounce timer fires.
    unawaited(_persistLastPage(_currentPage));
    _pageController.dispose();
    _currentPageListenable.dispose();
    _pageSliderValue.dispose();
    _showReaderChromeListenable.dispose();
    super.dispose();
  }

  Future<void> _persistLastPage(int page) async {
    final prefs = await QoootPrefs.instance();
    await prefs.setInt(_quranLastPageKey, page);
  }

  void _onPageChanged(int page) {
    if (_currentPage == page) return;
    _currentPage = page;
    // Update only the small page labels. Rebuilding the entire reader here
    // forced QCF to recreate every verse span/gesture recognizer after each
    // swipe, which made page turns feel slow on mid-range devices.
    _currentPageListenable.value = page;
    _pageSliderValue.value = page.toDouble();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () {
      unawaited(_persistLastPage(page));
    });
  }

  Future<void> _saveCurrentPageBookmark() async {
    final prefs = await QoootPrefs.instance();
    final pages = (prefs.getStringList(_quranBookmarksKey) ?? <String>[])
        .map((value) => int.tryParse(value))
        .whereType<int>()
        .toSet();
    pages.add(_currentPage);
    final sorted = pages.toList()..sort();
    await prefs.setStringList(_quranBookmarksKey, sorted.map((e) => e.toString()).toList());
    if (!mounted) return;
    setState(() => _savedPageBookmarks = sorted);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم حفظ الصفحة', 'Page saved'))));
  }

  Future<void> _choosePage() async {
    final controller = TextEditingController(text: _currentPage.toString());
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('الانتقال إلى صفحة', 'Go to page')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: tr('رقم الصفحة من 1 إلى 604', 'Page number 1–604')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value != null && value >= 1 && value <= 604) Navigator.pop(dialogContext, value);
            },
            child: Text(tr('انتقال', 'Go')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (page != null) _jumpToPage(page);
  }

  void _jumpToPage(int page) {
    if (page < 1 || page > totalPagesCount || !_pageController.hasClients) return;
    _pageController.jumpToPage(page - 1);
    _onPageChanged(page);
    _pageSliderValue.value = page.toDouble();
  }

  _QuranVerseBookmark? _bookmarkForVerse(int surah, int ayah) {
    for (final bookmark in _verseBookmarks) {
      if (bookmark.surah == surah && bookmark.ayah == ayah) return bookmark;
    }
    return null;
  }

  Future<void> _showVerseActions(int surah, int ayah) async {
    final isFavorite = _readerFavorites.any(
      (item) => item['surah'] == surah && item['ayah'] == ayah,
    );
    final currentBookmark = _bookmarkForVerse(surah, ayah);
    final pageBg = _theme.pageBackgroundColor;
    final textColor = _theme.verseTextColor;
    final isDarkMushaf = _readerTheme == 'dark' ||
        (_readerTheme == 'auto' && Theme.of(context).brightness == Brightness.dark);
    final softGold = isDarkMushaf ? const Color(0xFFD9C49A) : _quranBrandGold;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: pageBg,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            surface: pageBg,
            onSurface: textColor,
          ),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: textColor.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_surahName(surah)}: $ayah',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('إضافة للمفضلة', 'Add to favorites'),
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          await _toggleFavorite(surah, ayah);
                        },
                        icon: Icon(
                          isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: isFavorite ? const Color(0xFFB94B52) : const Color(0xFF167447),
                          size: 27,
                        ),
                      ),
                      IconButton(
                        tooltip: tr('مشاركة الآية كصورة', 'Share verse as image'),
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          await Future<void>.delayed(const Duration(milliseconds: 180));
                          if (mounted) await _showVerseShareOptions(surah, ayah);
                        },
                        icon: const Icon(Icons.share_rounded, color: Color(0xFF167447), size: 24),
                      ),
                    ],
                  ),
                  Divider(color: softGold.withValues(alpha: .22), height: 16),
                  _VerseMenuTile(
                    icon: Icons.bookmark_rounded,
                    iconColor: _quranBookmarkPalette['red']!,
                    title: currentBookmark?.color == 'red'
                        ? tr('إلغاء الفاصل الأحمر', 'Remove red bookmark')
                        : tr('الفاصل الأحمر', 'Red bookmark'),
                    onTap: () async {
                      if (currentBookmark?.color == 'red') {
                        await _removeVerseBookmark(currentBookmark!);
                      } else {
                        await _saveVerseBookmark(surah, ayah, 'red');
                      }
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                    },
                  ),
                  _VerseMenuTile(
                    icon: Icons.bookmarks_outlined,
                    iconColor: const Color(0xFF167447),
                    title: tr('فاصل آخر...', 'Another bookmark...'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await Future<void>.delayed(const Duration(milliseconds: 180));
                      if (mounted) await _showOtherBookmarkOptions(surah, ayah);
                    },
                  ),
                  _VerseMenuTile(
                    icon: Icons.play_arrow_rounded,
                    iconColor: const Color(0xFF167447),
                    title: tr('تلاوة', 'Recitation'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('ميزة التلاوة قيد الإعداد', 'Recitation is being prepared'))),
                      );
                    },
                  ),
                  _VerseMenuTile(
                    icon: Icons.skip_next_rounded,
                    iconColor: const Color(0xFF167447),
                    title: tr('تشغيل إلى...', 'Play until...'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('ميزة تحديد نهاية التلاوة قيد الإعداد', 'Play-to-verse is being prepared'))),
                      );
                    },
                  ),
                  _VerseMenuTile(
                    icon: Icons.menu_book_rounded,
                    iconColor: const Color(0xFF167447),
                    title: tr('التفسير', 'Tafsir'),
                    subtitle: tr('لا يوجد محتوى حاليًا', 'No content yet'),
                    onTap: null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showOtherBookmarkOptions(int surah, int ayah) async {
    final current = _bookmarkForVerse(surah, ayah);
    final pageBg = _theme.pageBackgroundColor;
    final textColor = _theme.verseTextColor;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      backgroundColor: pageBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            surface: pageBg,
            onSurface: textColor,
          ),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      '${_surahName(surah)}: $ayah',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final colorId in const ['red', 'yellow', 'green', 'blue'])
                    _VerseMenuTile(
                      icon: current?.color == colorId
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      iconColor: _quranBookmarkPalette[colorId]!,
                      title: _bookmarkColorLabel(colorId),
                      onTap: () async {
                        if (current?.color == colorId) {
                          await _removeVerseBookmark(current!);
                        } else {
                          await _saveVerseBookmark(surah, ayah, colorId);
                        }
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showVerseShareOptions(int surah, int ayah) async {
    final pageBg = _theme.pageBackgroundColor;
    final textColor = _theme.verseTextColor;
    final accent = _readerChromeAccent;
    final isDark = _isDarkReaderTheme;

    final selectedMode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: pageBg,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            surface: pageBg,
            onSurface: textColor,
            primary: accent,
          ),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr('ماذا تريد أن تشارك؟', 'What would you like to share?'),
                    style: TextStyle(color: textColor, fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 14),
                  _VerseMenuTile(
                    icon: Icons.text_fields_rounded,
                    iconColor: accent,
                    title: tr('نص الآية مكتوبًا', 'Verse as text'),
                    subtitle: tr('مشاركة الآية كنص قابل للنسخ', 'Share the verse as selectable text'),
                    onTap: () => Navigator.pop(sheetContext, 'text'),
                  ),
                  _VerseMenuTile(
                    icon: Icons.image_outlined,
                    iconColor: accent,
                    title: tr('صورة للآية', 'Verse image'),
                    subtitle: tr('إنشاء صورة بتصميم المصحف', 'Create an image using the Mushaf theme'),
                    onTap: () => Navigator.pop(sheetContext, 'image'),
                  ),
                  _VerseMenuTile(
                    icon: Icons.library_add_check_rounded,
                    iconColor: accent,
                    title: tr('نص وصورة معًا', 'Text and image'),
                    subtitle: tr('مشاركة الصورة ومعها نص الآية', 'Share the image together with the verse text'),
                    onTap: () => Navigator.pop(sheetContext, 'both'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark ? const Color(0xFF3A3C3F) : const Color(0xFFE9DDCF),
                        foregroundColor: textColor,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () => Navigator.pop(sheetContext),
                      child: Text(tr('إلغاء', 'Cancel')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!mounted || selectedMode == null) return;
    if (selectedMode == 'text') {
      await _shareVerseAsText(surah, ayah);
    } else {
      await _shareVerseAsImage(surah, ayah, includeText: selectedMode == 'both');
    }
  }

  String _verseShareText(int surah, int ayah) {
    final fullVerse = getVerse(surah, ayah, verseEndSymbol: true);
    return '${tr('سورة', 'Surah')} ${_surahName(surah)} · ${tr('الآية', 'Ayah')} $ayah\n'
        '$fullVerse\n\n${tr('تطبيق قُوت', 'Qoout App')}';
  }

  Future<void> _shareVerseAsText(int surah, int ayah) async {
    try {
      await _quranShareChannel.invokeMethod<void>('shareText', {
        'title': tr('مشاركة آية من القرآن الكريم', 'Share a Quran verse'),
        'text': _verseShareText(surah, ayah),
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('تعذرت مشاركة النص: $error', 'Could not share text: $error'))),
      );
    }
  }

  Future<void> _shareVerseAsImage(
    int surah,
    int ayah, {
    required bool includeText,
  }) async {
    final cardKey = GlobalKey();
    final shareTheme = _theme;
    final isDark = _isDarkReaderTheme;
    final accent = _readerChromeAccent;
    final pageText = shareTheme.verseTextColor;
    final cancelFill = isDark ? const Color(0xFF3A3C3F) : const Color(0xFFE9DDCF);

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        backgroundColor: shareTheme.pageBackgroundColor,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              surface: shareTheme.pageBackgroundColor,
              onSurface: pageText,
              primary: accent,
            ),
          ),
          child: StatefulBuilder(
            builder: (context, setDialogState) => SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RepaintBoundary(
                      key: cardKey,
                      child: _QuranVerseShareCard(
                        surah: surah,
                        ayah: ayah,
                        pageTheme: shareTheme,
                        isDark: isDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: cancelFill,
                            foregroundColor: pageText,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(tr('إلغاء', 'Cancel')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: isDark ? const Color(0xFF27282A) : Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          onPressed: () async {
                            setDialogState(() {});
                            try {
                              await WidgetsBinding.instance.endOfFrame;
                              final renderObject = cardKey.currentContext?.findRenderObject();
                              if (renderObject is! RenderRepaintBoundary) {
                                throw StateError('Share card was not rendered.');
                              }
                              final image = await renderObject.toImage(pixelRatio: 2);
                              final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
                              image.dispose();
                              if (byteData == null) throw StateError('Could not encode share image.');
                              final temp = await getTemporaryDirectory();
                              final shareDirectory = Directory('${temp.path}/qoout_share');
                              await shareDirectory.create(recursive: true);
                              final file = File('${shareDirectory.path}/quran_${surah}_${ayah}_${DateTime.now().microsecondsSinceEpoch}.png');
                              await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
                              if (dialogContext.mounted) Navigator.pop(dialogContext);
                              await Future<void>.delayed(const Duration(milliseconds: 120));
                              await _quranShareChannel.invokeMethod<void>('shareImage', {
                                'path': file.path,
                                'title': tr('مشاركة آية من القرآن الكريم', 'Share a Quran verse'),
                                'text': includeText ? _verseShareText(surah, ayah) : '',
                              });
                            } catch (error) {
                              if (dialogContext.mounted) Navigator.pop(dialogContext);
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(content: Text(tr('تعذرت مشاركة الصورة: $error', 'Could not share image: $error'))),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.share_rounded),
                          label: Text(tr('مشاركة الصورة', 'Share image')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveVerseBookmark(int surah, int ayah, String color) async {
    if (!_quranBookmarkPalette.containsKey(color)) return;
    // Each color is a single movable bookmark across the entire Mushaf, and
    // each verse can carry at most one color. Reusing a color moves it from
    // its old verse instead of creating duplicates.
    final items = List<_QuranVerseBookmark>.from(_verseBookmarks)
      ..removeWhere((item) => item.color == color || (item.surah == surah && item.ayah == ayah));
    items.add(_QuranVerseBookmark(surah: surah, ayah: ayah, color: color));
    final prefs = await QoootPrefs.instance();
    await prefs.setString(_quranVerseBookmarksKey, jsonEncode(items.map((item) => item.toJson()).toList()));
    if (!mounted) return;
    setState(() {
      _verseBookmarks = items;
      _bookmarkColorsByVerse = {
        for (final item in items) item.key: _quranBookmarkPalette[item.color]!,
      };
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('تم حفظ فاصل ${_bookmarkColorLabel(color)} وتلوين الآية', 'Saved ${_bookmarkColorLabel(color).toLowerCase()} bookmark and highlighted the verse'))),
    );
  }

  Future<void> _removeVerseBookmark(_QuranVerseBookmark bookmark) async {
    final items = _verseBookmarks.where((item) => item.key != bookmark.key).toList();
    final prefs = await QoootPrefs.instance();
    await prefs.setString(_quranVerseBookmarksKey, jsonEncode(items.map((item) => item.toJson()).toList()));
    if (!mounted) return;
    setState(() {
      _verseBookmarks = items;
      _bookmarkColorsByVerse = {
        for (final item in items) item.key: _quranBookmarkPalette[item.color]!,
      };
    });
  }

  Future<void> _removeSavedPage(int page) async {
    final pages = _savedPageBookmarks.where((value) => value != page).toList();
    final prefs = await QoootPrefs.instance();
    await prefs.setStringList(_quranBookmarksKey, pages.map((value) => value.toString()).toList());
    if (mounted) setState(() => _savedPageBookmarks = pages);
  }

  Future<void> _toggleFavorite(int surah, int ayah) async {
    if (_busy) return;
    _busy = true;
    try {
      final items = _readerFavorites.map((item) => Map<String, int>.from(item)).toList();
      final exists = items.any((item) => item['surah'] == surah && item['ayah'] == ayah);
      if (exists) {
        items.removeWhere((item) => item['surah'] == surah && item['ayah'] == ayah);
      } else {
        items.add({'surah': surah, 'ayah': ayah});
      }
      final prefs = await QoootPrefs.instance();
      await prefs.setString(_quranFavoritesKey, jsonEncode(items));
      if (!mounted) return;
      setState(() => _readerFavorites = items);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(exists
            ? tr('تمت إزالة الآية من المفضلة', 'Removed from favorites')
            : tr('تمت إضافة الآية للمفضلة', 'Added to favorites'))),
      );
    } catch (error) {
      debugPrint('Could not update Quran favorites: $error');
    } finally {
      _busy = false;
    }
  }

  Future<void> _openSettingsPage() async {
    final selected = await Navigator.push<String>(
      context,
      FastPageRoute(
        builder: (_) => QuranSettingsPage(
          initialTheme: _readerTheme,
          pageTheme: _theme,
          isDark: _isDarkReaderTheme,
        ),
      ),
    );
    if (selected == null || selected == _readerTheme) return;
    final prefs = await QoootPrefs.instance();
    await prefs.setString(_quranThemeKey, selected);
    if (mounted) setState(() => _readerTheme = selected);
  }

  void _openSearchPage() {
    Navigator.push(
      context,
      FastPageRoute(
        builder: (_) => QuranSearchPage(theme: _theme, onOpenVerse: (surah, ayah) {
          Navigator.pop(context);
          _jumpToPage(getPageNumber(surah, ayah));
        }),
      ),
    );
  }

  void _closeDrawerAndJump(int page) {
    _scaffoldKey.currentState?.closeDrawer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToPage(page));
  }

  Widget _buildReaderEndDrawer() {
    final pageBg = _theme.pageBackgroundColor;
    final textColor = _theme.verseTextColor;
    final orderedBookmarks = List<_QuranVerseBookmark>.from(_verseBookmarks)
      ..sort((a, b) {
        final colorOrder = const ['red', 'yellow', 'green', 'blue'];
        final byColor = colorOrder.indexOf(a.color).compareTo(colorOrder.indexOf(b.color));
        if (byColor != 0) return byColor;
        final pageA = getPageNumber(a.surah, a.ayah);
        final pageB = getPageNumber(b.surah, b.ayah);
        return pageA.compareTo(pageB);
      });

    return Drawer(
      width: (MediaQuery.sizeOf(context).width * .86).clamp(260.0, 380.0).toDouble(),
      backgroundColor: pageBg,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
              child: Row(
                children: [
                  Icon(Icons.menu_book_rounded, color: _theme.verseNumberColor, size: 25),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr('قائمة المصحف', 'Mushaf menu'),
                      style: TextStyle(color: textColor, fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('إغلاق', 'Close'),
                    onPressed: () => _scaffoldKey.currentState?.closeDrawer(),
                    icon: Icon(Icons.close_rounded, color: textColor),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: _theme.verseNumberColor.withValues(alpha: .22)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 22),
                children: [
                  _drawerSectionTitle(tr('الفهارس', 'Indexes'), textColor),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.find_in_page_rounded, color: _theme.verseNumberColor),
                    title: Text(tr('الانتقال إلى صفحة', 'Go to page'), style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w700)),
                    onTap: () {
                      _scaffoldKey.currentState?.closeDrawer();
                      WidgetsBinding.instance.addPostFrameCallback((_) => _choosePage());
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.bookmark_add_outlined, color: _theme.verseNumberColor),
                    title: Text(tr('حفظ الصفحة الحالية', 'Save current page'), style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w700)),
                    onTap: () {
                      _scaffoldKey.currentState?.closeDrawer();
                      WidgetsBinding.instance.addPostFrameCallback((_) => _saveCurrentPageBookmark());
                    },
                  ),
                  ExpansionTile(
                    leading: Icon(Icons.list_alt_rounded, color: _theme.verseNumberColor),
                    title: Text(tr('فهرس السور', 'Surah index'), style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
                    iconColor: _theme.verseNumberColor,
                    collapsedIconColor: _theme.verseNumberColor,
                    children: List.generate(114, (index) {
                      final surah = index + 1;
                      final page = getPageNumber(surah, 1);
                      return ListTile(
                        dense: true,
                        leading: SizedBox(width: 26, child: Text('$surah', textAlign: TextAlign.center, style: TextStyle(color: _theme.verseNumberColor, fontWeight: FontWeight.w800))),
                        title: Text(_surahName(surah), style: TextStyle(color: textColor, fontSize: 13)),
                        trailing: Text('$page', style: TextStyle(color: textColor.withValues(alpha: .55), fontSize: 11)),
                        onTap: () => _closeDrawerAndJump(page),
                      );
                    }),
                  ),
                  ExpansionTile(
                    leading: Icon(Icons.view_agenda_rounded, color: _theme.verseNumberColor),
                    title: Text(tr('فهرس الأجزاء', 'Juz index'), style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
                    iconColor: _theme.verseNumberColor,
                    collapsedIconColor: _theme.verseNumberColor,
                    children: List.generate(30, (index) {
                      final start = _juzStarts[index];
                      final page = getPageNumber(start.$1, start.$2);
                      return ListTile(
                        dense: true,
                        leading: SizedBox(width: 26, child: Text('${index + 1}', textAlign: TextAlign.center, style: TextStyle(color: _theme.verseNumberColor, fontWeight: FontWeight.w800))),
                        title: Text('${tr('الجزء', 'Juz')} ${index + 1}', style: TextStyle(color: textColor, fontSize: 13)),
                        subtitle: Text(_surahName(start.$1), style: TextStyle(color: textColor.withValues(alpha: .6), fontSize: 11)),
                        trailing: Text('$page', style: TextStyle(color: textColor.withValues(alpha: .55), fontSize: 11)),
                        onTap: () => _closeDrawerAndJump(page),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  _drawerSectionTitle(tr('المحفوظات', 'Saved items'), textColor),
                  ExpansionTile(
                    leading: Icon(Icons.bookmarks_rounded, color: _theme.verseNumberColor),
                    title: Text(tr('الفواصل الملونة', 'Colored bookmarks'), style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
                    subtitle: Text('${_verseBookmarks.length}', style: TextStyle(color: textColor.withValues(alpha: .55), fontSize: 11)),
                    iconColor: _theme.verseNumberColor,
                    collapsedIconColor: _theme.verseNumberColor,
                    children: orderedBookmarks.isEmpty
                        ? [_drawerEmptyHint(tr('لم تضف فواصل بعد', 'No bookmarks yet'), textColor)]
                        : orderedBookmarks.map((bookmark) {
                            final color = _quranBookmarkPalette[bookmark.color]!;
                            final page = getPageNumber(bookmark.surah, bookmark.ayah);
                            return ListTile(
                              dense: true,
                              leading: Icon(Icons.bookmark_rounded, color: color),
                              title: Text('${_surahName(bookmark.surah)} · ${tr('آية', 'Ayah')} ${bookmark.ayah}', style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w700)),
                              subtitle: Text('${_bookmarkColorLabel(bookmark.color)} · ${tr('صفحة', 'Page')} $page', style: TextStyle(color: textColor.withValues(alpha: .6), fontSize: 10)),
                              onTap: () => _closeDrawerAndJump(page),
                              trailing: IconButton(
                                tooltip: tr('حذف الفاصل', 'Remove bookmark'),
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.close_rounded, size: 18, color: textColor.withValues(alpha: .55)),
                                onPressed: () => _removeVerseBookmark(bookmark),
                              ),
                            );
                          }).toList(),
                  ),
                  ExpansionTile(
                    leading: Icon(Icons.favorite_rounded, color: _theme.verseNumberColor),
                    title: Text(tr('الآيات المفضلة', 'Favorite verses'), style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
                    subtitle: Text('${_readerFavorites.length}', style: TextStyle(color: textColor.withValues(alpha: .55), fontSize: 11)),
                    iconColor: _theme.verseNumberColor,
                    collapsedIconColor: _theme.verseNumberColor,
                    children: _readerFavorites.isEmpty
                        ? [_drawerEmptyHint(tr('لم تضف آيات للمفضلة بعد', 'No favorite verses yet'), textColor)]
                        : _readerFavorites.map((favorite) {
                            final surah = favorite['surah']!;
                            final ayah = favorite['ayah']!;
                            final page = getPageNumber(surah, ayah);
                            return ListTile(
                              dense: true,
                              leading: Icon(Icons.favorite_rounded, color: Colors.pink.shade400),
                              title: Text('${_surahName(surah)} · ${tr('آية', 'Ayah')} $ayah', style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w700)),
                              subtitle: Text('${tr('صفحة', 'Page')} $page', style: TextStyle(color: textColor.withValues(alpha: .6), fontSize: 10)),
                              onTap: () => _closeDrawerAndJump(page),
                            );
                          }).toList(),
                  ),
                  if (_savedPageBookmarks.isNotEmpty)
                    ExpansionTile(
                      leading: Icon(Icons.bookmark_border_rounded, color: _theme.verseNumberColor),
                      title: Text(tr('صفحات محفوظة', 'Saved pages'), style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
                      subtitle: Text('${_savedPageBookmarks.length}', style: TextStyle(color: textColor.withValues(alpha: .55), fontSize: 11)),
                      iconColor: _theme.verseNumberColor,
                      collapsedIconColor: _theme.verseNumberColor,
                      children: _savedPageBookmarks.map((page) => ListTile(
                        dense: true,
                        leading: Icon(Icons.bookmark_border_rounded, color: _theme.verseNumberColor),
                        title: Text('${tr('صفحة', 'Page')} $page', style: TextStyle(color: textColor, fontSize: 12)),
                        subtitle: Text(_pageSurahLabel(page), style: TextStyle(color: textColor.withValues(alpha: .6), fontSize: 10)),
                        onTap: () => _closeDrawerAndJump(page),
                        trailing: IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: tr('حذف', 'Remove'),
                          onPressed: () => _removeSavedPage(page),
                          icon: Icon(Icons.close_rounded, size: 18, color: textColor.withValues(alpha: .55)),
                        ),
                      )).toList(),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerSectionTitle(String title, Color color) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    child: Text(title, style: TextStyle(color: color.withValues(alpha: .56), fontSize: 11, fontWeight: FontWeight.w900)),
  );

  Widget _drawerEmptyHint(String text, Color color) => Padding(
    padding: const EdgeInsets.all(16),
    child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: color.withValues(alpha: .55), fontSize: 12)),
  );

  Color get _readerChromeAccent =>
      _isDarkReaderTheme ? const Color(0xFFFFB64D) : const Color(0xFF166A45);

  Future<void> _setReaderSystemUi(bool chromeVisible) async {
    await SystemChrome.setEnabledSystemUIMode(
      chromeVisible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
  }

  void _toggleReaderChrome() {
    if (!mounted) return;
    final next = !_showReaderChromeListenable.value;
    _showReaderChromeListenable.value = next;
    unawaited(_setReaderSystemUi(next));
  }

  void _handleReaderPop(bool didPop) {
    if (didPop || !mounted) return;
    // First back from immersive reading reveals both reader controls and
    // Android system bars. The next back is then allowed to pop the route.
    if (!_showReaderChromeListenable.value) {
      _showReaderChromeListenable.value = true;
      unawaited(_setReaderSystemUi(true));
    }
  }

  void _handleReaderPointerDown(PointerDownEvent event) {
    if (_readerPointerId != null) return;
    final width = MediaQuery.sizeOf(context).width;
    _readerPointerStartedAtEdge = event.position.dx <= 40 || event.position.dx >= width - 40;
    _readerPointerId = event.pointer;
    _readerPointerDownPosition = event.position;
    _readerPointerDownAt = event.timeStamp;
  }

  void _handleReaderPointerUp(PointerUpEvent event) {
    if (_readerPointerId != event.pointer) return;
    final startPosition = _readerPointerDownPosition;
    final startTime = _readerPointerDownAt;
    _readerPointerId = null;
    _readerPointerDownPosition = null;
    _readerPointerDownAt = null;
    final startedAtEdge = _readerPointerStartedAtEdge;
    _readerPointerStartedAtEdge = false;
    if (startedAtEdge || startPosition == null || startTime == null) return;

    final movement = (event.position - startPosition).distance;
    final duration = event.timeStamp - startTime;
    if (movement <= 18 && duration <= const Duration(milliseconds: 350)) {
      _toggleReaderChrome();
    }
  }

  void _handleReaderPointerCancel(PointerCancelEvent event) {
    if (_readerPointerId != event.pointer) return;
    _readerPointerId = null;
    _readerPointerDownPosition = null;
    _readerPointerDownAt = null;
    _readerPointerStartedAtEdge = false;
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = _theme.pageBackgroundColor;
    final textColor = _theme.verseTextColor;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ValueListenableBuilder<bool>(
      valueListenable: _showReaderChromeListenable,
      child: Scaffold(
      key: _scaffoldKey,
      backgroundColor: pageBg,
      drawer: _buildReaderEndDrawer(),
      drawerEnableOpenDragGesture: false,
      drawerScrimColor: Colors.black54,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Use the package author's complete Mushaf pager rather than
          // recreating its PageView around individual QcfPage widgets. This
          // keeps page direction, page layout, QCF font selection and gesture
          // handling on the same implementation used by the package demo.
          // The external controller is retained for surah/juz/page navigation
          // and restoring the last-read position in Qoout.
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _handleReaderPointerDown,
              onPointerUp: _handleReaderPointerUp,
              onPointerCancel: _handleReaderPointerCancel,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: ColoredBox(
                  color: pageBg,
                  child: PageviewQuran(
                    controller: _pageController,
                    initialPageNumber: _currentPage,
                    onPageChanged: _onPageChanged,
                    onLongPress: _showVerseActions,
                    theme: _theme,
                  ),
                ),
              ),
            ),
          ),

          // Keep the first 40 px on each physical edge outside the Quran
          // PageView hit region so Android's system-back edge gesture wins on
          // the very first swipe instead of turning the Mushaf page.
          Positioned(left: 0, top: topInset + 54, bottom: bottomInset + 50, width: 40,
            child: const AbsorbPointer(child: SizedBox.expand())),
          Positioned(right: 0, top: topInset + 54, bottom: bottomInset + 50, width: 40,
            child: const AbsorbPointer(child: SizedBox.expand())),

          // Minimal page metadata remains visible in reading mode, without a bar or frame.
          ValueListenableBuilder<bool>(
            valueListenable: _showReaderChromeListenable,
            builder: (context, showChrome, _) {
              if (showChrome) return const SizedBox.shrink();
              return Positioned(
                top: topInset + 5,
                left: 14,
                right: 14,
                child: IgnorePointer(
                  child: SizedBox(
                    height: 14,
                    child: ValueListenableBuilder<int>(
                      valueListenable: _currentPageListenable,
                      builder: (context, currentPage, _) => Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _pageSurahLabel(currentPage),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: _theme.verseTextColor.withValues(alpha: .58), fontSize: 10, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              _pageJuzLabel(currentPage),
                              maxLines: 1,
                              style: TextStyle(color: _theme.verseTextColor.withValues(alpha: .58), fontSize: 10, fontWeight: FontWeight.w600),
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

          // Top controls are rebuilt independently from the Quran PageView.
          ValueListenableBuilder<bool>(
            valueListenable: _showReaderChromeListenable,
            builder: (context, showChrome, _) => AnimatedPositioned(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              top: showChrome ? 0 : -(74 + topInset),
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !showChrome,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 120),
                  opacity: showChrome ? 1 : 0,
                  child: Material(
                    color: _isDarkReaderTheme
                        ? const Color(0xFF27282A)
                        : const Color(0xFFF5E9DD),
                    elevation: 3,
                    child: SafeArea(
                      bottom: false,
                      child: SizedBox(
                        height: 58,
                        child: ValueListenableBuilder<int>(
                          valueListenable: _currentPageListenable,
                          builder: (context, currentPage, _) => Stack(
                            alignment: Alignment.center,
                            children: [
                              PositionedDirectional(
                                start: 2,
                                child: IconButton(
                                  tooltip: tr('الفهارس والفواصل والمفضلة', 'Indexes, bookmarks and favorites'),
                                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                                  icon: Icon(Icons.menu_open_rounded, color: _readerChromeAccent),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 104),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _pageSurahLabel(currentPage),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: _readerChromeAccent, fontSize: 15, fontWeight: FontWeight.w900),
                                    ),
                                    Text(
                                      '${tr('صفحة', 'Page')} $currentPage ${tr('من', 'of')} 604',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: _readerChromeAccent, fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                              PositionedDirectional(
                                end: 2,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: tr('بحث في القرآن', 'Search the Quran'),
                                      onPressed: _openSearchPage,
                                      icon: Icon(Icons.search_rounded, color: _readerChromeAccent),
                                    ),
                                    IconButton(
                                      tooltip: tr('إعدادات المصحف', 'Mushaf settings'),
                                      onPressed: _openSettingsPage,
                                      icon: Icon(Icons.settings_rounded, color: _readerChromeAccent),
                                    ),
                                  ],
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
            ),
          ),

          // Small Madani-style page number ornament at the bottom center.
          ValueListenableBuilder<bool>(
            valueListenable: _showReaderChromeListenable,
            builder: (context, showChrome, _) {
              if (showChrome) return const SizedBox.shrink();
              return ValueListenableBuilder<int>(
                valueListenable: _currentPageListenable,
                builder: (context, currentPage, _) => Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottomInset + 22,
                  child: IgnorePointer(
                    child: Center(
                      child: _MushafPageNumberBadge(
                        page: currentPage,
                        color: _theme.verseTextColor.withValues(alpha: .58),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          // Bottom controls are also isolated from the page renderer.
          ValueListenableBuilder<bool>(
            valueListenable: _showReaderChromeListenable,
            builder: (context, showChrome, _) => AnimatedPositioned(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              bottom: showChrome ? 0 : -(62 + bottomInset),
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !showChrome,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 120),
                  opacity: showChrome ? 1 : 0,
                  child: Material(
                    color: _isDarkReaderTheme
                        ? const Color(0xFF27282A)
                        : const Color(0xFFF5E9DD),
                    elevation: 3,
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        height: 54,
                        child: ValueListenableBuilder<int>(
                          valueListenable: _currentPageListenable,
                          builder: (context, currentPage, _) => Row(
                            children: [
                              IconButton(
                                tooltip: tr('الصفحة السابقة', 'Previous page'),
                                onPressed: currentPage > 1 ? () => _jumpToPage(currentPage - 1) : null,
                                icon: Icon(Icons.chevron_left_rounded, color: _readerChromeAccent),
                              ),
                              Expanded(
                                child: ValueListenableBuilder<double>(
                                  valueListenable: _pageSliderValue,
                                  builder: (context, sliderPage, _) => SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      activeTrackColor: _readerChromeAccent,
                                      inactiveTrackColor: _readerChromeAccent.withValues(alpha: .24),
                                      thumbColor: _readerChromeAccent,
                                      overlayColor: _readerChromeAccent.withValues(alpha: .16),
                                      trackHeight: 10,
                                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                                      showValueIndicator: ShowValueIndicator.always,
                                      valueIndicatorColor: _readerChromeAccent,
                                      valueIndicatorTextStyle: TextStyle(
                                        color: _isDarkReaderTheme ? const Color(0xFF27282A) : Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    child: Slider(
                                      value: sliderPage.clamp(1, 604).toDouble(),
                                      min: 1,
                                      max: 604,
                                      divisions: 603,
                                      label: sliderPage.round().toString(),
                                      onChanged: (value) => _pageSliderValue.value = value,
                                      onChangeEnd: (value) => _jumpToPage(value.round()),
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: tr('الصفحة التالية', 'Next page'),
                                onPressed: currentPage < 604 ? () => _jumpToPage(currentPage + 1) : null,
                                icon: Icon(Icons.chevron_right_rounded, color: _readerChromeAccent),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
      builder: (context, chromeVisible, scaffold) => PopScope<Object?>(
        canPop: chromeVisible,
        onPopInvokedWithResult: (didPop, result) => _handleReaderPop(didPop),
        child: scaffold!,
      ),
    );
  }
}

class QuranSettingsPage extends StatefulWidget {
  const QuranSettingsPage({
    super.key,
    required this.initialTheme,
    required this.pageTheme,
    required this.isDark,
  });

  final String initialTheme;
  final QcfThemeData pageTheme;
  final bool isDark;

  @override
  State<QuranSettingsPage> createState() => _QuranSettingsPageState();
}

class _QuranSettingsPageState extends State<QuranSettingsPage> {
  late String _selectedTheme = widget.initialTheme == 'sepia' ? 'light' : widget.initialTheme;

  @override
  Widget build(BuildContext context) {
    final pageBg = widget.pageTheme.pageBackgroundColor;
    final textColor = widget.pageTheme.verseTextColor;
    final accent = widget.pageTheme.verseNumberColor;
    final base = Theme.of(context);
    final onAccent = widget.isDark ? const Color(0xFF242424) : Colors.white;
    final baseScheme = base.colorScheme.copyWith(
      brightness: widget.isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      secondary: accent,
      surface: pageBg,
      onSurface: textColor,
      onSurfaceVariant: textColor.withValues(alpha: .72),
    );
    final themed = base.copyWith(
      brightness: widget.isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: pageBg,
      canvasColor: pageBg,
      colorScheme: baseScheme,
      textTheme: base.textTheme.apply(bodyColor: textColor, displayColor: textColor),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? accent : textColor.withValues(alpha: .55)),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: pageBg,
        foregroundColor: textColor,
        iconTheme: IconThemeData(color: accent),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
    );

    return Theme(
      data: themed,
      child: Scaffold(
        backgroundColor: pageBg,
        appBar: AppBar(title: Text(tr('إعدادات المصحف', 'Mushaf settings'))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: widget.isDark ? .13 : .10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: .35)),
              ),
              child: Row(children: [
                Icon(Icons.tune_rounded, color: accent, size: 23),
                const SizedBox(width: 10),
                Expanded(child: Text(
                  tr('مظهر صفحات المصحف', 'Mushaf page appearance'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: textColor),
                )),
              ]),
            ),
            const SizedBox(height: 10),
            RadioListTile<String>(
              value: 'auto', groupValue: _selectedTheme,
              activeColor: accent,
              title: Text(tr('تلقائي حسب مظهر التطبيق', 'Follow app theme')),
              subtitle: Text(tr('يتغير تلقائيًا مع الوضع الفاتح والداكن', 'Follows the app light and dark modes')),
              secondary: Icon(Icons.brightness_auto_rounded, color: accent),
              onChanged: (value) => setState(() => _selectedTheme = value!),
            ),
            RadioListTile<String>(
              value: 'light', groupValue: _selectedTheme,
              activeColor: accent,
              title: Text(tr('فاتح', 'Light')),
              secondary: Icon(Icons.light_mode_rounded, color: accent),
              onChanged: (value) => setState(() => _selectedTheme = value!),
            ),
            RadioListTile<String>(
              value: 'dark', groupValue: _selectedTheme,
              activeColor: accent,
              title: Text(tr('داكن', 'Dark')),
              secondary: Icon(Icons.dark_mode_rounded, color: accent),
              onChanged: (value) => setState(() => _selectedTheme = value!),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: onAccent),
              onPressed: () => Navigator.pop(context, _selectedTheme),
              icon: const Icon(Icons.check_rounded),
              label: Text(tr('حفظ الإعدادات', 'Save settings')),
            ),
          ],
        ),
      ),
    );
  }
}

class _VerseMenuTile extends StatelessWidget {
  const _VerseMenuTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: .82),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 23),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(color: textColor, fontSize: 15, fontWeight: FontWeight.w800)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(subtitle!, style: TextStyle(color: textColor.withValues(alpha: .55), fontSize: 11)),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) Icon(Icons.chevron_left_rounded, color: textColor.withValues(alpha: .42)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DarkSurahHeader extends StatelessWidget {
  const _DarkSurahHeader({required this.surahNumber});

  final int surahNumber;

  static const ColorFilter _mutedFrameFilter = ColorFilter.matrix(<double>[
    .153072, .514944, .051984, 0, 35,
    .153072, .514944, .051984, 0, 35,
    .153072, .514944, .051984, 0, 35,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final isPortrait = MediaQuery.of(context).orientation == Orientation.portrait;
    final screen = MediaQuery.sizeOf(context);
    final width = isPortrait
        ? (getScreenType(context) == ScreenType.large ? 250.0 : 372.0)
        : screen.width * .8;
    return Container(
      width: double.infinity,
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ColorFiltered(
            colorFilter: _mutedFrameFilter,
            child: Image.asset(
              'assets/mainframe.png',
              package: 'qcf_quran',
              width: width,
              fit: BoxFit.contain,
            ),
          ),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              text: 'surah${surahNumber.toString().padLeft(3, '0')}',
              style: TextStyle(
                fontFamily: SurahFontHelper.fontFamily,
                package: 'qcf_quran',
                fontSize: isPortrait
                    ? (getScreenType(context) == ScreenType.large ? 16 : 29)
                    : screen.width * .05,
                color: const Color(0xFF000000),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuranVerseShareCard extends StatelessWidget {
  const _QuranVerseShareCard({
    required this.surah,
    required this.ayah,
    required this.pageTheme,
    required this.isDark,
  });

  final int surah;
  final int ayah;
  final QcfThemeData pageTheme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final page = getPageNumber(surah, ayah);
    final fontFamily = 'QCF_P${page.toString().padLeft(3, '0')}';
    final verseText = getVerseQCF(surah, ayah, verseEndSymbol: false)
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final verseNumber = getVerseNumberQCF(surah, ayah);
    // Match the page's QCF font size; do not shrink a long ayah to force it
    // into one line. The verse should wrap naturally just as it does in the
    // Mushaf, while preserving its original page-specific font.
    final fontSize = getFontSize(page, context);
    final ink = isDark ? Colors.white : pageTheme.verseTextColor;
    final accent = pageTheme.verseNumberColor;
    final background = pageTheme.pageBackgroundColor;
    const cardWidth = 520.0;

    final verseStyle = TextStyle(
      color: ink,
      fontFamily: fontFamily,
      package: 'qcf_quran',
      fontSize: fontSize,
      height: 1.75,
    );

    return Container(
      width: cardWidth,
      padding: const EdgeInsets.fromLTRB(30, 26, 30, 22),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: .72), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .15),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: accent.withValues(alpha: .72), width: 1),
              ),
            ),
            child: Text(
              '${tr('سورة', 'Surah')} ${_surahName(surah)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink,
                fontSize: 21,
                fontWeight: FontWeight.w900,
                fontFamily: 'Cairo',
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: Text.rich(
              TextSpan(
                style: verseStyle,
                children: [
                  TextSpan(text: verseText),
                  TextSpan(
                    text: verseNumber,
                    style: TextStyle(color: accent, backgroundColor: Colors.transparent),
                  ),
                ],
              ),
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.justify,
              softWrap: true,
              maxLines: null,
            ),
          ),
          const SizedBox(height: 24),
          Divider(color: accent.withValues(alpha: .55), height: 1),
          const SizedBox(height: 15),
          Text(
            tr('تطبيق قُوت', 'Qoout App'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: accent,
              fontFamily: 'Cairo',
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _MushafPageNumberBadge extends StatelessWidget {
  const _MushafPageNumberBadge({required this.page, required this.color});
  final int page;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    page.toString(),
    textDirection: TextDirection.ltr,
    style: TextStyle(
      color: color,
      fontSize: 10,
      fontWeight: FontWeight.w600,
      height: 1,
    ),
  );
}

class _VerseActionButton extends StatelessWidget {
  const _VerseActionButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 18),
    label: Text(label, style: const TextStyle(fontSize: 11)),
  );
}

class QuranSurahIndexPage extends StatefulWidget {
  const QuranSurahIndexPage({super.key, required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  State<QuranSurahIndexPage> createState() => _QuranSurahIndexPageState();
}

class _QuranSurahIndexPageState extends State<QuranSurahIndexPage> {
  final _searchController = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surahs = List<int>.generate(114, (index) => index + 1).where((number) {
      if (_filter.isEmpty) return true;
      return getSurahNameArabic(number).toLowerCase().contains(_filter.toLowerCase()) ||
          getSurahNameEnglish(number).toLowerCase().contains(_filter.toLowerCase()) ||
          number.toString() == _filter;
    }).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('فهرس السور', 'Surah index'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _filter = value.trim()),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('ابحث عن سورة...', 'Search surah...'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: surahs.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 70),
              itemBuilder: (context, index) {
                final number = surahs[index];
                final page = getPageNumber(number, 1);
                final place = getPlaceOfRevelation(number);
                return ListTile(
                  leading: _SurahNumberBadge(number: number),
                  title: Text(_surahName(number), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${getVerseCount(number)} ${tr('آية', 'verses')} · ${isEnglish ? place : (place.toLowerCase().contains('mad') ? 'مدنية' : 'مكية')}'),
                  trailing: Text('${tr('ص', 'P.')} $page', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                  onTap: () => widget.onSelect(page),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class QuranJuzIndexPage extends StatelessWidget {
  const QuranJuzIndexPage({super.key, required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('فهرس الأجزاء', 'Juz index'))),
    body: ListView.separated(
      itemCount: 30,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, index) {
        final start = _juzStarts[index];
        final page = getPageNumber(start.$1, start.$2);
        return ListTile(
          leading: _SurahNumberBadge(number: index + 1),
          title: Text('${tr('الجزء', 'Juz')} ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${_surahName(start.$1)} · ${tr('الآية', 'Ayah')} ${start.$2}'),
          trailing: Text('${tr('ص', 'P.')} $page'),
          onTap: () => onSelect(page),
        );
      },
    ),
  );
}

class QuranSurahPickerSheet extends StatelessWidget {
  const QuranSurahPickerSheet({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.of(context).size.height * .7,
      child: ListView.builder(
        itemCount: 114,
        itemBuilder: (context, index) {
          final surah = index + 1;
          return ListTile(
            leading: _SurahNumberBadge(number: surah),
            title: Text(_surahName(surah)),
            subtitle: Text('${getVerseCount(surah)} ${tr('آية', 'verses')}'),
            onTap: () => Navigator.pop(context, surah),
          );
        },
      ),
    ),
  );
}

class QuranJuzPickerSheet extends StatelessWidget {
  const QuranJuzPickerSheet({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.of(context).size.height * .65,
      child: ListView.builder(
        itemCount: 30,
        itemBuilder: (context, index) {
          final start = _juzStarts[index];
          return ListTile(
            leading: _SurahNumberBadge(number: index + 1),
            title: Text('${tr('الجزء', 'Juz')} ${index + 1}'),
            subtitle: Text(_surahName(start.$1)),
            onTap: () => Navigator.pop(context, index + 1),
          );
        },
      ),
    ),
  );
}

class QuranSearchPage extends StatefulWidget {
  const QuranSearchPage({
    super.key,
    required this.onOpenVerse,
    required this.theme,
  });
  final void Function(int surah, int ayah) onOpenVerse;
  final QcfThemeData theme;

  @override
  State<QuranSearchPage> createState() => _QuranSearchPageState();
}

class _QuranSearchPageState extends State<QuranSearchPage> {
  final _controller = TextEditingController();
  List<(int surah, int ayah)> _results = const [];
  bool _searched = false;
  bool _searching = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() { _searching = true; _searched = true; });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    try {
      // qcf_quran.normalise removes tashkeel and unifies hamza/alif forms.
      final response = searchWords(normalise(query));
      final items = (response['result'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => (
                (item['suraNumber'] as num).toInt(),
                (item['verseNumber'] as num).toInt(),
              ))
          .toList();
      if (mounted) setState(() => _results = items);
    } catch (error) {
      debugPrint('Quran search failed: $error');
      if (mounted) setState(() => _results = const []);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Widget _qcfResultText(BuildContext context, int surah, int ayah) {
    final page = getPageNumber(surah, ayah);
    final family = 'QCF_P${page.toString().padLeft(3, '0')}';
    final full = getVerseQCF(surah, ayah, verseEndSymbol: true);
    final text = getVerseQCF(surah, ayah, verseEndSymbol: false);
    final hasTrailingNewline = full.endsWith('\n');
    final fontSize = (getFontSize(page, context) * .82).clamp(17.0, 30.0).toDouble();
    return Text.rich(
      TextSpan(
        style: TextStyle(
          color: widget.theme.verseTextColor,
          fontFamily: family,
          package: 'qcf_quran',
          fontSize: fontSize,
          height: 1.8,
        ),
        children: [
          TextSpan(text: text),
          TextSpan(
            text: getVerseNumberQCF(surah, ayah),
            style: TextStyle(
              fontFamily: family,
              package: 'qcf_quran',
              color: widget.theme.verseNumberColor,
              backgroundColor: Colors.transparent,
            ),
          ),
          if (hasTrailingNewline) const TextSpan(text: '\n'),
        ],
      ),
      locale: const Locale('ar'),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = widget.theme.pageBackgroundColor;
    final textColor = widget.theme.verseTextColor;
    final gold = widget.theme.verseNumberColor;
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: pageBg,
        appBarTheme: Theme.of(context).appBarTheme.copyWith(
          backgroundColor: pageBg,
          foregroundColor: textColor,
          iconTheme: IconThemeData(color: gold),
          elevation: 0,
        ),
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: gold,
          surface: pageBg,
          onSurface: textColor,
        ),
      ),
      child: Scaffold(
        backgroundColor: pageBg,
        appBar: AppBar(title: Text(tr('البحث في القرآن', 'Search the Quran'))),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _controller,
                textDirection: TextDirection.rtl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                style: TextStyle(color: textColor),
                decoration: InputDecoration(
                  hintText: tr('اكتب كلمة أو جزءًا من آية...', 'Enter a word or phrase...'),
                  hintStyle: TextStyle(color: textColor.withValues(alpha: .55)),
                  prefixIcon: Icon(Icons.search_rounded, color: gold),
                  suffixIcon: IconButton(
                    icon: Icon(Icons.arrow_forward_rounded, color: gold),
                    onPressed: _search,
                  ),
                  filled: true,
                  fillColor: pageBg.withValues(alpha: .92),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide(color: gold.withValues(alpha: .35)),
                  ),
                ),
              ),
            ),
            if (_searching) LinearProgressIndicator(minHeight: 2, color: gold, backgroundColor: pageBg),
            Expanded(
              child: !_searched
                  ? Center(child: Text(
                      tr('ابحث عن كلمة في آيات القرآن الكريم', 'Search for a word in the Quran'),
                      style: TextStyle(color: textColor.withValues(alpha: .7)),
                    ))
                  : _results.isEmpty
                      ? Center(child: Text(
                          tr('لا توجد نتائج مطابقة', 'No matching verses found'),
                          style: TextStyle(color: textColor.withValues(alpha: .7)),
                        ))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 22),
                          itemCount: _results.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: gold.withValues(alpha: .25)),
                          itemBuilder: (context, index) {
                            final result = _results[index];
                            return InkWell(
                              onTap: () => widget.onOpenVerse(result.$1, result.$2),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _qcfResultText(context, result.$1, result.$2),
                                    const SizedBox(height: 9),
                                    Text(
                                      '${_surahName(result.$1)} · ${tr('الآية', 'Ayah')} ${result.$2} · ${tr('صفحة', 'Page')} ${getPageNumber(result.$1, result.$2)}',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(color: gold, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class QuranSavedItemsPage extends StatefulWidget {
  const QuranSavedItemsPage({
    super.key,
    required this.title,
    required this.emptyText,
    required this.pages,
    required this.favorites,
    required this.onOpenPage,
    required this.onRemovePage,
    required this.onRemoveFavorite,
  });

  final String title;
  final String emptyText;
  final List<int> pages;
  final List<Map<String, int>> favorites;
  final ValueChanged<int> onOpenPage;
  final Future<void> Function(int page) onRemovePage;
  final Future<void> Function(int surah, int ayah) onRemoveFavorite;

  @override
  State<QuranSavedItemsPage> createState() => _QuranSavedItemsPageState();
}

class _QuranSavedItemsPageState extends State<QuranSavedItemsPage> {
  late final List<int> _pages = List<int>.from(widget.pages);
  late final List<Map<String, int>> _favorites =
      widget.favorites.map((item) => Map<String, int>.from(item)).toList();

  Future<void> _deletePage(int page) async {
    await widget.onRemovePage(page);
    if (!mounted) return;
    setState(() => _pages.remove(page));
  }

  Future<void> _deleteFavorite(int surah, int ayah) async {
    await widget.onRemoveFavorite(surah, ayah);
    if (!mounted) return;
    setState(() => _favorites.removeWhere(
      (item) => item['surah'] == surah && item['ayah'] == ayah,
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: _pages.isEmpty && _favorites.isEmpty
        ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(widget.emptyText, textAlign: TextAlign.center)))
        : ListView.separated(
            itemCount: _pages.length + _favorites.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
            itemBuilder: (context, index) {
              if (index < _pages.length) {
                final page = _pages[index];
                return ListTile(
                  leading: const Icon(Icons.bookmark_rounded),
                  title: Text('${tr('صفحة', 'Page')} $page'),
                  subtitle: Text(_pageSurahLabel(page)),
                  onTap: () => widget.onOpenPage(page),
                  trailing: IconButton(
                    tooltip: tr('إزالة العلامة', 'Remove bookmark'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _deletePage(page),
                  ),
                );
              }
              final favorite = _favorites[index - _pages.length];
              final surah = favorite['surah']!;
              final ayah = favorite['ayah']!;
              final page = getPageNumber(surah, ayah);
              return ListTile(
                leading: const Icon(Icons.favorite_rounded),
                title: Text('${_surahName(surah)} · ${tr('الآية', 'Ayah')} $ayah'),
                subtitle: Text(getVerse(surah, ayah, verseEndSymbol: true), maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: TextDirection.rtl),
                onTap: () => widget.onOpenPage(page),
                trailing: IconButton(
                  tooltip: tr('إزالة من المفضلة', 'Remove from favorites'),
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => _deleteFavorite(surah, ayah),
                ),
              );
            },
          ),
  );
}

class _SurahNumberBadge extends StatelessWidget {
  const _SurahNumberBadge({required this.number});
  final int number;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: .2)),
      ),
      alignment: Alignment.center,
      child: Text('$number', style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 13)),
    );
  }
}
