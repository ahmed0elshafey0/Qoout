import '../qoout_svg_icons.dart';
import '../widgets/clean_switch_theme.dart';
import 'dart:math' as math;
import '../quran/mushaf_page_physics.dart';
import '../quran/page_viewport.dart';
import '../quran/audio/audio_downloads_page.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qcf_quran/qcf_quran.dart';
import '../quran/qcf_verse_text.dart';
import '../quran/ayah_sciences_store.dart';
import '../quran/quran_font_download.dart';
// This helper is emitted by apply_qcf_performance_patch.ps1.
// ignore: implementation_imports
import 'package:qcf_quran/src/quran_pageview.dart' show QooutMushafScroll;

import '../app_localizations.dart';
import '../fast_page_route.dart';
import '../qoout_prefs.dart';
import '../quran/reader_drawer.dart';
import '../quran/reader_palette.dart';
import '../quran/reader_typography.dart';
import '../tafsir/tafsir_page.dart';
import '../tafsir/tafsir_catalog.dart';
import '../tafsir/tafsir_downloads_page.dart';
import '../quran/frame_image.dart';
import '../quran/hizb_markers.dart';
import '../quran/audio/audio_engine.dart';
import '../quran/audio/audio_models.dart';
import '../quran/audio/audio_player_bar.dart';

part 'quran_home_parts/settings_page.dart';
part 'quran_home_parts/ayah_sciences.dart';
part 'quran_home_parts/mushaf_widgets.dart';
part 'quran_home_parts/index_and_search.dart';

enum QuranReaderExit { home }

const _quranLastPageKey = 'qoout_quran_last_page_v1';
final _lastReadPage = ValueNotifier<int?>(null);
ValueListenable<int?> get quranLastReadPage => _lastReadPage;

Future<int?> loadQuranLastReadPage() async {
  final prefs = await QoootPrefs.instance();
  final savedPage = prefs.getInt(_quranLastPageKey);
  if (savedPage != null) {
    _lastReadPage.value ??= savedPage.clamp(1, totalPagesCount).toInt();
  }
  return _lastReadPage.value;
}
const _quranFavoritesKey = 'qoout_quran_favorite_verses_v1';
const _quranThemeKey = 'qoout_quran_reader_theme_v1';
const _quranPureBlackBackgroundKey = 'qoout_quran_pure_black_background_v1';
const _quranPaperBackground = Color(0xFFF5E8CD);
const _quranVerticalScrollKey = 'qoout_quran_reader_vertical_v1';
const _quranVerseBookmarksKey = 'qoout_quran_verse_bookmarks_v1';
const MethodChannel _quranShareChannel = MethodChannel('com.qoout/share');
const Color _quranBrandGold = Color(0xFFB59675);

Map<String, Color> _quranBookmarkPalette = {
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
  const _QuranVerseBookmark({
    required this.surah,
    required this.ayah,
    required this.color,
  });
  final int surah;
  final int ayah;
  final String color;

  Map<String, Object> toJson() => {
    'surah': surah,
    'ayah': ayah,
    'color': color,
  };

  static _QuranVerseBookmark? fromJson(Object? value) {
    if (value is! Map) return null;
    final surah = value['surah'];
    final ayah = value['ayah'];
    final color = value['color']?.toString() ?? 'red';
    if (surah is! num || ayah is! num) return null;
    if (surah < 1 ||
        surah > 114 ||
        ayah < 1 ||
        !_quranBookmarkPalette.containsKey(color)) {
      return null;
    }
    return _QuranVerseBookmark(
      surah: surah.toInt(),
      ayah: ayah.toInt(),
      color: color,
    );
  }

  String get key => '$surah:$ayah';
}

String _surahName(int number) =>
    isEnglish ? getSurahNameEnglish(number) : getSurahNameArabic(number);

String quranPageSurahLabel(int page) {
  final ranges = getPageData(page);
  if (ranges.isEmpty) return isEnglish ? 'Quran' : 'القرآن الكريم';
  final first = ranges.first;
  final surahNumber = (first['surah'] as num).toInt();
  return _surahName(surahNumber);
}

class QuranHomePage extends StatefulWidget {
  const QuranHomePage({super.key, this.initialDrawerTab});
  final int? initialDrawerTab;

  @override
  State<QuranHomePage> createState() => _QuranHomePageState();
}

class _QuranHomePageState extends State<QuranHomePage> {
  int _lastPage = 1;
  bool _loading = true;
  bool _fontsInstalled = false;
  bool _importingFonts = false;
  String? _fontDownloadError;

  @override
  void initState() {
    super.initState();
    QuranFontDownload.needsRepair.addListener(_repairChanged);
    QuranFontDownload.status.addListener(_downloadChanged);
    _loadLocalState();
  }

  void _repairChanged() {
    if (!mounted || !QuranFontDownload.needsRepair.value) return;
    setState(() {
      _fontsInstalled = false;
      _fontDownloadError = tr('ملفات المصحف غير مكتملة. أعد تنزيلها لإصلاحها.', 'Mushaf files are incomplete. Download them again to repair.');
    });
  }

  void _downloadChanged() {
    if (mounted && !_fontsInstalled &&
        QuranFontDownload.status.value.phase == QuranFontDownloadPhase.complete) {
      unawaited(_loadLocalState());
    }
  }

  @override
  void dispose() {
    QuranFontDownload.needsRepair.removeListener(_repairChanged);
    QuranFontDownload.status.removeListener(_downloadChanged);
    super.dispose();
  }

  String _downloadMessage(Object error) {
    if (error is FileSystemException) {
      if (error.osError?.errorCode == 28) return tr('المساحة غير كافية. حرّر مساحة ثم أعد المحاولة.', 'Free up storage and retry.');
      return tr('تعذرت قراءة ملفات المصحف أو حفظها.', 'Could not read or save the Mushaf files.');
    }
    if (error is FormatException) return tr('ملفات المصحف غير سليمة. أعد التنزيل.', 'Mushaf files failed verification. Download again.');
    if (error is HttpException) return tr('تعذر الحصول على الحزمة من الخادم.', 'The download server could not provide the package.');
    if (error is SocketException || error is TimeoutException) return tr('انقطع الاتصال أو انتهت مهلته. تحقق من الإنترنت وأعد المحاولة.', 'Connection interrupted or timed out. Check your network and retry.');
    return tr('تعذر تجهيز ملفات المصحف. أعد المحاولة.', 'Could not prepare the Mushaf files. Please retry.');
  }

  Future<void> _loadLocalState() async {
    final lastPage = await loadQuranLastReadPage();
    bool installed = false;
    try {
      installed = await QuranFontDownload.isInstalled();
      if (!installed) await QuranFontDownload.restoreProgress();
    }
    catch (error) { _fontDownloadError = _downloadMessage(error); }
    if (!mounted) return;
    QcfDynamicFonts.ensurePageLoaded = QuranFontDownload.loadPage;
    QcfDynamicFonts.pageReady = QuranFontDownload.ready;
    setState(() {
      _lastPage = lastPage ?? 1;
      _fontsInstalled = installed;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_fontsInstalled) return _buildFontDownloadPrompt(context);
    // Open directly at the last page. Indexes, search, bookmarks and favorites
    // are now available from the reader's side panel instead of a landing page.
    return QuranReaderPage(
      initialPage: _lastPage,
      initialDrawerTab: widget.initialDrawerTab,
    );
  }

  Widget _buildFontDownloadPrompt(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('المصحف', 'Mushaf'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QooutAyahIcon(size: 64, color: theme.colorScheme.primary),
                const SizedBox(height: 18),
                Text(tr('خطوط المصحف تحتاج إلى تنزيل', 'Download Mushaf fonts'), textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Text(tr('نزّل خطوط الصفحات مرة واحدة لتقرأ المصحف دون إنترنت. الحجم حوالي 54 ميجابايت.', 'Download about 54 MB once to read offline.'),
                    textAlign: TextAlign.center),
                const SizedBox(height: 20),
                _buildFontDownloadActions(theme),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(tr('لاحقًا', 'Later')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFontDownloadActions(ThemeData theme) {
    return ValueListenableBuilder<QuranFontDownloadStatus>(
      valueListenable: QuranFontDownload.status,
      builder: (context, status, _) {
        final phase = status.phase;
        final downloading = phase == QuranFontDownloadPhase.downloading;
        final paused = phase == QuranFontDownloadPhase.paused;
        final failed = phase == QuranFontDownloadPhase.failed;
        final changing = phase == QuranFontDownloadPhase.pausing ||
            phase == QuranFontDownloadPhase.cancelling;
        final installing = phase == QuranFontDownloadPhase.installing || _importingFonts;
        final busy = downloading || changing || installing;
        final message = status.error == null ? _fontDownloadError : _downloadMessage(status.error!);
        final actionLabel = paused
            ? tr('استكمال التنزيل', 'Resume download')
            : message != null
                ? tr('إعادة المحاولة', 'Retry')
                : tr('تنزيل المصحف', 'Download Mushaf');
        final size = (status.bytes / (1024 * 1024)).toStringAsFixed(1);
        final total = (QuranFontDownload.archiveBytes / (1024 * 1024)).toStringAsFixed(1);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (installing) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(tr('جارٍ التحقق وتجهيز الخطوط…', 'Verifying and preparing fonts…')),
            ] else if (downloading || paused || changing || (failed && status.bytes > 0)) ...[
              LinearProgressIndicator(value: status.progress),
              const SizedBox(height: 8),
              Text(tr(
                '$size من $total ميجابايت · ${(status.progress * 100).floor()}%',
                '$size of $total MB · ${(status.progress * 100).floor()}%',
              )),
              if (paused) Text(tr('التنزيل متوقف مؤقتًا', 'Download paused')),
              if (changing) Text(phase == QuranFontDownloadPhase.pausing
                  ? tr('جارٍ إيقاف التنزيل مؤقتًا…', 'Pausing…')
                  : tr('جارٍ إلغاء التنزيل…', 'Cancelling…')),
            ],
            if (message != null && !busy) ...[
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!busy)
                  FilledButton.icon(
                    onPressed: () {
                      setState(() => _fontDownloadError = null);
                      unawaited(QuranFontDownload.download());
                    },
                    icon: Icon(paused ? Icons.play_arrow_rounded : Icons.download),
                    label: Text(actionLabel),
                  ),
                if (downloading)
                  OutlinedButton.icon(
                    onPressed: QuranFontDownload.pause,
                    icon: const Icon(Icons.pause_rounded),
                    label: Text(tr('إيقاف مؤقت', 'Pause')),
                  ),
                if (downloading || paused || (failed && status.bytes > 0))
                  TextButton(
                    onPressed: QuranFontDownload.cancel,
                    child: Text(tr('إلغاء التنزيل', 'Cancel download')),
                  ),
              ],
            ),
            if (Platform.isAndroid && !busy && !paused)
              TextButton(
                onPressed: _importMushaf,
                child: Text(tr('استيراد الخطوط من ملف APK قديم', 'Import fonts from an older APK')),
              ),
          ],
        );
      },
    );
  }

  Future<void> _importMushaf() async {
    setState(() { _importingFonts = true; _fontDownloadError = null; });
    try {
      await QuranFontDownload.importApk();
    } catch (error) {
      if (mounted) setState(() => _fontDownloadError = tr(
        'تعذر استيراد الخطوط. اختر ملف APK لقُوت يحتوي على خطوط المصحف وتأكد من توفر مساحة.',
        'Import failed. Choose a Qoout APK containing the Mushaf fonts and check free storage.',
      ));
    } finally {
      if (mounted) setState(() => _importingFonts = false);
    }
  }

}

class QuranReaderPage extends StatefulWidget {
  const QuranReaderPage({
    super.key,
    required this.initialPage,
    this.initialDrawerTab,
  });
  final int initialPage;
  final int? initialDrawerTab;

  @override
  State<QuranReaderPage> createState() => _QuranReaderPageState();
}

class _QuranReaderPageState extends State<QuranReaderPage>
    with WidgetsBindingObserver {
  late PageController _pageController;
  final _landscapePageStorage = PageStorageBucket();
  bool _verticalScroll = false;
  bool _controllerVertical = false;
  bool? _controllerLandscape;
  late int _currentPage;
  late final ValueNotifier<int> _currentPageListenable;
  late final ValueNotifier<double> _pageSliderValue;
  final _pageSliderDragging = ValueNotifier<bool>(false);
  late final ValueNotifier<bool> _showReaderChromeListenable;
  final _drawerOpen = ValueNotifier<bool>(false);
  int _drawerTab = 0;
  String? _pressedVerse;
  String? _pendingPress;
  Timer? _versePressTimer;
  bool _verseMenuOpen = false;
  Timer? _saveTimer;
  String _readerTheme = 'auto';
  bool _pureBlackBackground = false;
  bool _busy = false;
  bool _leavingReader = false;
  Future<void> _systemUiUpdates = Future<void>.value();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  List<Map<String, int>> _readerFavorites = const [];
  List<_QuranVerseBookmark> _verseBookmarks = const [];
  Map<String, Color> _bookmarkColorsByVerse = const {};
  int? _readerPointerId;
  Offset? _readerPointerDownPosition;
  Duration? _readerPointerDownAt;
  bool _readerPointerStartedAtEdge = false;
  final _audio = QuranAudioController.instance;
  AudioVerse? _lastAudioVerse;

  AudioVerse _pageFirstVerse(int page) {
    final first = getPageData(page).first;
    return AudioVerse(
      (first['surah'] as num).toInt(),
      (first['start'] as num).toInt(),
    );
  }

  void _onAudioChanged() {
    if (!mounted) return;
    final verse = _audio.active && _audio.error == null &&
            !_audio.mukhtasarWholeSurah
        ? _audio.current
        : null;
    if (verse == _lastAudioVerse) return;
    _lastAudioVerse = verse;
    setState(() => _cachedTheme = null);
    if (verse != null &&
        _audio.followVerse &&
        (_audio.playing || _audio.loading)) {
      final page = getPageNumber(verse.surah, verse.ayah);
      if (page != _currentPage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _jumpToPage(page);
        });
      }
    }
  }

  void _revealAudio() {
    _showReaderChromeListenable.value = true;
    unawaited(_setReaderSystemUi(true));
  }

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 604).toInt();
    WidgetsBinding.instance.addObserver(this);
    _currentPageListenable = ValueNotifier<int>(_currentPage);
    _pageSliderValue = ValueNotifier<double>(_currentPage.toDouble());
    _showReaderChromeListenable = ValueNotifier<bool>(false);
    // Page position is persisted by this screen, so PageStorage does not need
    // to maintain a second copy of the same position.
    _pageController = PageController(
      initialPage: _currentPage - 1,
      keepPage: false,
    );
    _schedulePageFonts();
    _audio.addListener(_onAudioChanged);
    _lastAudioVerse = _audio.active && !_audio.mukhtasarWholeSurah
        ? _audio.current : null;
    unawaited(_audio.prepare());
    _loadReaderTheme();
    _loadScrollDirection();
    _loadReaderCollections();
    // Give the Mushaf the full display area; the reader's own controls are
    // overlaid on demand. Restore the app's normal system UI when leaving.
    unawaited(_setReaderSystemUi(widget.initialDrawerTab != null));
    if (widget.initialDrawerTab != null) {
      _drawerTab = widget.initialDrawerTab!.clamp(0, 3).toInt();
      _showReaderChromeListenable.value = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scaffoldKey.currentState?.openDrawer();
      });
    }
  }

  Future<void> _loadReaderTheme() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    final savedTheme = prefs.getString(_quranThemeKey) ?? 'auto';
    final legacyBlack = savedTheme == 'black';
    final pureBlack = legacyBlack ||
        (prefs.getBool(_quranPureBlackBackgroundKey) ?? false);
    setState(() {
      _readerTheme = legacyBlack ? 'dark' : savedTheme;
      _pureBlackBackground = pureBlack;
    });
    if (legacyBlack) {
      await prefs.setBool(_quranPureBlackBackgroundKey, true);
      await prefs.setString(_quranThemeKey, 'dark');
    }
  }

  Future<void> _setPureBlackBackground(bool enabled) async {
    if (!mounted) return;
    setState(() => _pureBlackBackground = enabled);
    _cachedTheme = null;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool(_quranPureBlackBackgroundKey, enabled);
  }

  Future<void> _loadScrollDirection() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    _applyScrollDirection(prefs.getBool(_quranVerticalScrollKey) ?? false);
  }

  void _applyScrollDirection(bool vertical) {
    if (vertical == _verticalScroll || !mounted) return;
    setState(() => _verticalScroll = vertical);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _audio.active) {
      unawaited(_audio.refreshNotifications());
    }
  }

  bool get _isDarkReaderTheme =>
    _readerTheme == 'dark' ||
      (_readerTheme == 'auto' &&
          Theme.of(context).brightness == Brightness.dark);

  // _theme is read dozens of times per build. Rebuilding QcfThemeData (and its
  // header-builder closure) on every read handed the Mushaf pager a new theme
  // object each time, so it is memoised on the only inputs that change its
  // content: dark/light mode and the bookmark-colour map (replaced, never
  // mutated, so identity comparison is sufficient).
  QcfThemeData? _cachedTheme;
  bool? _cachedThemeIsDark;
  bool? _cachedThemeIsPaper;
  bool? _cachedThemeIsBlack;
  Map<String, Color>? _cachedThemeBookmarks;

  QcfThemeData get _theme {
    final isDark = _isDarkReaderTheme;
    final isPaper = _readerTheme == 'sepia';
    final isBlack = isDark && _pureBlackBackground;
    final cached = _cachedTheme;
    if (cached != null &&
        _cachedThemeIsDark == isDark &&
        _cachedThemeIsPaper == isPaper &&
        _cachedThemeIsBlack == isBlack &&
        identical(_cachedThemeBookmarks, _bookmarkColorsByVerse)) {
      return cached;
    }
    final built = _buildTheme(isDark, isPaper);
    _cachedTheme = built;
    _cachedThemeIsDark = isDark;
    _cachedThemeIsPaper = isPaper;
    _cachedThemeIsBlack = isBlack;
    _cachedThemeBookmarks = _bookmarkColorsByVerse;
    return built;
  }

  QcfThemeData _buildTheme(bool isDark, bool isPaper) {
    final palette = QuranReaderPalette(isDark, blackBackground: isDark && _pureBlackBackground);
    final base = QcfThemeData(
      verseTextColor: palette.text,
      verseNumberColor: palette.marker,
      basmalaColor: palette.text,
      headerTextColor: Colors.black,
      pageBackgroundColor: isPaper ? _quranPaperBackground : palette.background,
      horizontalPadding: 12,
      verticalPadding: 12,
      // Keep the original frame in light mode; dark paper is transparent.
      customHeaderBuilder: (surahNumber) =>
          _MushafSurahHeader(surahNumber: surahNumber, dark: isDark),
    );
    return base.copyWith(verseBackgroundColor: _verseBookmarkBackground);
  }

  Color? _verseBookmarkBackground(int surah, int ayah) {
    if (_pressedVerse == '$surah:$ayah') {
      return const Color(0xFFAD8B61).withValues(alpha: .36);
    }
    if (_lastAudioVerse?.surah == surah && _lastAudioVerse?.ayah == ayah) {
      return _palette.accent.withValues(alpha: .17);
    }
    final color = _bookmarkColorsByVerse['$surah:$ayah'];
    return color?.withValues(alpha: .24);
  }

  String _pageJuzLabel(int page) {
    final ranges = getPageData(page);
    for (final range in ranges) {
      final surah = (range['surah'] as num).toInt();
      final startAyah = (range['start'] as num).toInt();
      final juz = getJuzNumber(surah, startAyah);
      if (juz > 0) return tr(quranJuzName(juz), 'Juz $juz');
    }
    return tr('الجزء —', 'Juz —');
  }

  Future<void> _loadReaderCollections() async {
    final prefs = await QoootPrefs.instance();
    final rawBookmarks = prefs.getString(_quranVerseBookmarksKey);
    final rawFavorites = prefs.getString(_quranFavoritesKey);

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
      normalizedBookmarks.removeWhere(
        (item) => item.color == bookmark.color || item.key == bookmark.key,
      );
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
    WidgetsBinding.instance.removeObserver(this);
    _audio.removeListener(_onAudioChanged);
    _saveTimer?.cancel();
    _versePressTimer?.cancel();
    // Restore last, after any in-flight hide/show request, so leaving the
    // reader can never leave Home with hidden Android system bars.
    unawaited(
      _systemUiUpdates
          .catchError((Object _) {})
          .then<void>(
            (_) => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
          ),
    );

    // Persist the most recent page even when the user leaves before the
    // debounce timer fires.
    unawaited(_persistLastPage(_currentPage));
    _pageController.dispose();
    _currentPageListenable.dispose();
    _pageSliderValue.dispose();
    _pageSliderDragging.dispose();
    _showReaderChromeListenable.dispose();
    _drawerOpen.dispose();
    super.dispose();
  }

  Future<void> _persistLastPage(int page) async {
    final prefs = await QoootPrefs.instance();
    await prefs.setInt(_quranLastPageKey, page);
    _lastReadPage.value ??= page;
  }

  bool _pagerMoving = false;

  bool _onPagerScroll(ScrollNotification event) {
    if (event.depth != 0) return false;
    if (event is ScrollStartNotification) {
      _pagerMoving = true;
    } else if (event is ScrollEndNotification) {
      _pagerMoving = false;
      _schedulePageFonts();
    }
    return false;
  }

  int _readingDirection = 1;
  int _fontRequest = 0;
  bool _preparingFonts = false;

  void _schedulePageFonts() {
    _fontRequest++;
    if (_pagerMoving || _preparingFonts) return;
    _preparingFonts = true;
    unawaited(_prepareNearbyFonts());
  }

  Future<void> _prepareNearbyFonts() async {
    try {
      while (mounted && !_pagerMoving) {
        final request = _fontRequest;
        final page = _currentPage;
        final direction = _readingDirection;
        // Let the visible page paint before spending time on another font.
        await WidgetsBinding.instance.endOfFrame;
        for (final offset in [0, direction, 2 * direction, -direction, 3 * direction]) {
          if (!mounted || _pagerMoving || request != _fontRequest) break;
          final target = page + offset;
          if (target < 1 || target > 604 || QuranFontDownload.ready(target)) continue;
          try {
            await QuranFontDownload.preparePage(target);
          } catch (_) {
            // A visible page will retry and report a failed registration.
            break;
          }
          await WidgetsBinding.instance.endOfFrame;
        }
        if (request == _fontRequest) break;
      }
    } finally {
      _preparingFonts = false;
    }
  }

  void _onPageChanged(int page) {
    if (_currentPage == page) return;
    _cancelVersePress();
    _readingDirection = page > _currentPage ? 1 : -1;
    _currentPage = page;
    _lastReadPage.value = page;
    _schedulePageFonts();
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

  Future<void> _choosePage() async {
    var pageInput = _currentPage.toString();
    final palette = _palette;
    final onAccent = palette.dark ? Colors.black : Colors.white;
    final dialogTheme = Theme.of(context).copyWith(
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: palette.accent,
            brightness: palette.dark ? Brightness.dark : Brightness.light,
          ).copyWith(
            primary: palette.accent,
            onPrimary: onAccent,
            surface: palette.background,
            onSurface: palette.text,
            onSurfaceVariant: palette.muted,
          ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
      ),
    );
    String? pageError;
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, updateDialog) => Theme(
        data: dialogTheme,
        child: AlertDialog(
          title: Text(
            tr('الانتقال إلى صفحة', 'Go to page'),
            style: TextStyle(color: palette.text),
          ),
          content: TextFormField(
            initialValue: pageInput,
            onChanged: (value) => pageInput = value,
            autofocus: true,
            keyboardType: TextInputType.number,
            cursorColor: palette.accent,
            style: TextStyle(color: palette.text),
            decoration: InputDecoration(
              errorText: pageError,
              hintText: tr('رقم الصفحة من 1 إلى 604', 'Page number 1–604'),
              hintStyle: TextStyle(color: palette.muted),
              filled: true,
              fillColor: palette.card,
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: palette.muted),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: palette.accent),
              ),
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: palette.accent),
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: onAccent,
              ),
              onPressed: () {
                final normalized = pageInput.trim().replaceAllMapped(
                  RegExp('[٠-٩۰-۹]'),
                  (match) {
                    final code = match.group(0)!.codeUnitAt(0);
                    return '${code >= 0x06F0 ? code - 0x06F0 : code - 0x0660}';
                  },
                );
                final value = int.tryParse(normalized);
                if (value != null && value >= 1 && value <= 604) {
                  Navigator.pop(dialogContext, value);
                } else {
                  updateDialog(() => pageError = tr('أدخل رقم صفحة بين ١ و٦٠٤', 'Enter a page from 1 to 604'));
                }
              },
              child: Text(tr('انتقال', 'Go')),
            ),
          ],
        ),
      )),
    );
    if (mounted && page != null) _jumpToPage(page);
  }

  void _jumpToPage(int page) {
    if (page < 1 || page > totalPagesCount || !_pageController.hasClients) {
      return;
    }
    if (_controllerLandscape == true &&
        (page - _currentPage).abs() == 1 &&
        !MediaQuery.disableAnimationsOf(context)) {
      unawaited(_pageController.animateToPage(
        page - 1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      ));
      return;
    }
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

  void _beginVersePress(int surah, int ayah) {
    final key = '$surah:$ayah';
    if (_pendingPress == key || _verseMenuOpen) return;
    _versePressTimer?.cancel();
    _pendingPress = key;
    _versePressTimer = Timer(const Duration(milliseconds: 150), () {
      if (mounted && _pendingPress == key) _highlightVerse(surah, ayah);
    });
  }

  void _cancelVersePress() {
    _versePressTimer?.cancel();
    _pendingPress = null;
    if (!_verseMenuOpen && mounted && _pressedVerse != null) {
      _highlightVerse(null, null);
    }
  }

  void _highlightVerse(int? surah, int? ayah) {
    if (!mounted) return;
    setState(() {
      _pressedVerse = surah == null ? null : '$surah:$ayah';
      _cachedTheme = null;
    });
  }

  Future<void> _showVerseActions(int surah, int ayah) async {
    _versePressTimer?.cancel();
    _verseMenuOpen = true;
    _highlightVerse(surah, ayah);
    // Paint the selected ayah before animating the actions sheet.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final isFavorite = _readerFavorites.any(
      (item) => item['surah'] == surah && item['ayah'] == ayah,
    );
    final currentBookmark = _bookmarkForVerse(surah, ayah);
    final bookmarkColor = currentBookmark?.color ?? 'red';
    final bookmarkLabel = _bookmarkColorLabel(bookmarkColor);
    final pageBg = _palette.background;
    final textColor = _theme.verseTextColor;
    final isDarkMushaf = _isDarkReaderTheme;
    final softGold = isDarkMushaf ? const Color(0xFFD9C49A) : _quranBrandGold;

    final sciences = await AyahSciencesStore.availableFor(surah, ayah)
        .catchError((Object error) {
          debugPrint('Could not load ayah sciences index: $error');
          return <AyahScience>[];
        });
    if (!mounted) return;
    final openSciences = await showModalBottomSheet<bool>(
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
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(surface: pageBg, onSurface: textColor),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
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
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: isFavorite
                              ? const Color(0xFFB94B52)
                              : _readerChromeAccent,
                          size: 27,
                        ),
                      ),
                      IconButton(
                        tooltip: tr(
                          'مشاركة الآية كصورة',
                          'Share verse as image',
                        ),
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          await Future<void>.delayed(
                            const Duration(milliseconds: 180),
                          );
                          if (mounted) {
                            await _showVerseShareOptions(surah, ayah);
                          }
                        },
                        icon: Icon(
                          Icons.share_rounded,
                          color: _readerChromeAccent,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                  Divider(color: softGold.withValues(alpha: .22), height: 16),
                  Row(children: [
                    Expanded(child: _VerseMenuTile(
                        compact: true,
                        icon: currentBookmark != null
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        iconColor: _quranBookmarkPalette[bookmarkColor]!,
                        title: tr(
                          'الفاصل ال$bookmarkLabel',
                          '$bookmarkLabel bookmark',
                        ),
                        onTap: () async {
                          if (currentBookmark != null) {
                            await _removeVerseBookmark(currentBookmark);
                          } else {
                            await _saveVerseBookmark(surah, ayah, 'red');
                          }
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                        },
                      )),
                    const SizedBox(width: 8),
                    Expanded(child: _VerseMenuTile(
                        compact: true,
                        icon: Icons.bookmarks_outlined,
                        iconColor: _readerChromeAccent,
                        title: tr('فاصل آخر...', 'Another bookmark...'),
                        onTap: () async {
                          Navigator.pop(sheetContext);
                          await Future<void>.delayed(
                            const Duration(milliseconds: 180),
                          );
                          if (mounted) await _showOtherBookmarkOptions(surah, ayah);
                        },
                      )),
                  ]),
                  Row(children: [
                    Expanded(child: _VerseMenuTile(
                        compact: true,
                        icon: Icons.play_arrow_rounded,
                        islamIcon: 'tilawa',
                        iconColor: _readerChromeAccent,
                        title: tr('تلاوة', 'Recitation'),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _revealAudio();
                          unawaited(_audio.start(AudioVerse(surah, ayah)));
                        },
                      )),
                    const SizedBox(width: 8),
                    Expanded(child: _VerseMenuTile(
                        compact: true,
                        icon: Icons.play_circle_outline_rounded,
                        islamIcon: 'tilawa',
                        iconColor: _readerChromeAccent,
                        title: tr('الآية فقط', 'This ayah only'),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _revealAudio();
                          unawaited(_audio.startSingleAyah(AudioVerse(surah, ayah)));
                        },
                      )),
                  ]),
                  _VerseMenuTile(
                    compact: true,
                    icon: Icons.record_voice_over_outlined,
                    islamIcon: 'listening',
                    iconColor: _readerChromeAccent,
                    title: tr(
                      'المختصر الصوتي',
                      'Audio Mukhtasar',
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _revealAudio();
                      unawaited(_audio.startMukhtasar(AudioVerse(surah, ayah)));
                    },
                  ),
                  _VerseMenuTile(
                    compact: true,
                    icon: Icons.skip_next_rounded,
                    iconColor: _readerChromeAccent,
                    title: tr('تشغيل إلى...', 'Play until...'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _revealAudio();
                      unawaited(
                        _audio.playUntil(
                          AudioVerse(surah, ayah),
                          _pageFirstVerse(_currentPage),
                        ),
                      );
                    },
                  ),
                  if (sciences.isNotEmpty)
                    _VerseMenuTile(
                      compact: true,
                      icon: Icons.auto_stories_outlined,
                      islamIcon: 'dictionary',
                      iconColor: _readerChromeAccent,
                      title: tr('علوم الآية', 'Ayah sciences'),
                      onTap: () => Navigator.pop(sheetContext, true),
                    ),
                  _VerseMenuTile(
                    compact: true,
                    icon: Icons.auto_stories_outlined,
                    islamIcon: 'tafsir',
                    iconColor: _readerChromeAccent,
                    title: tr('التفسير', 'Tafsir'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await Future<void>.delayed(
                        const Duration(milliseconds: 180),
                      );
                      if (mounted) {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => TafsirPage(
                              surah: surah,
                              ayah: ayah,
                              palette: _palette,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    _verseMenuOpen = false;
    _pendingPress = null;
    _highlightVerse(null, null);
    if (openSciences == true && mounted) {
      await _showAyahSciences(surah, ayah, sciences);
    }
  }

  Future<void> _showOtherBookmarkOptions(int surah, int ayah) async {
    final current = _bookmarkForVerse(surah, ayah);
    final pageBg = _palette.background;
    final textColor = _theme.verseTextColor;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: pageBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(surface: pageBg, onSurface: textColor),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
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
                  for (final colorId in ['red', 'yellow', 'green', 'blue'])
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
    final pageBg = _palette.background;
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
                    style: TextStyle(
                      color: textColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _VerseMenuTile(
                    icon: Icons.text_fields_rounded,
                    iconColor: accent,
                    title: tr('نص الآية مكتوبًا', 'Verse as text'),
                    subtitle: tr(
                      'مشاركة الآية كنص قابل للنسخ',
                      'Share the verse as selectable text',
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'text'),
                  ),
                  _VerseMenuTile(
                    icon: Icons.image_outlined,
                    iconColor: accent,
                    title: tr('صورة للآية', 'Verse image'),
                    subtitle: tr(
                      'إنشاء صورة بتصميم المصحف',
                      'Create an image using the Mushaf theme',
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'image'),
                  ),
                  _VerseMenuTile(
                    icon: Icons.library_add_check_rounded,
                    iconColor: accent,
                    title: tr('نص وصورة معًا', 'Text and image'),
                    subtitle: tr(
                      'مشاركة الصورة ومعها نص الآية',
                      'Share the image together with the verse text',
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'both'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF3A3C3F)
                            : const Color(0xFFE9DDCF),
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
      await _shareVerseAsImage(
        surah,
        ayah,
        includeText: selectedMode == 'both',
      );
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
        SnackBar(
          content: Text(
            tr('تعذرت مشاركة النص: $error', 'Could not share text: $error'),
          ),
        ),
      );
    }
  }

  Future<void> _shareVerseAsImage(
    int surah,
    int ayah, {
    required bool includeText,
  }) async {
    final prefs = await QoootPrefs.instance();
    final appFont = prefs.getString('app_font_family') ?? 'Cairo';
    if (!mounted) return;
    try {
      await QuranFontDownload.loadPage(getPageNumber(surah, ayah));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تعذر تجهيز خط الآية للمشاركة.', 'Could not load the verse font for sharing.'))));
      return;
    }
    if (!mounted) return;
    final cardKey = GlobalKey();
    final shareTheme = _theme;
    final isDark = _isDarkReaderTheme;
    final accent = _readerChromeAccent;
    final pageText = shareTheme.verseTextColor;
    final cancelFill = isDark
        ? const Color(0xFF3A3C3F)
        : const Color(0xFFE9DDCF);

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
                        appFontFamily: appFont,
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
                            foregroundColor: isDark
                                ? const Color(0xFF27282A)
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          onPressed: () async {
                            setDialogState(() {});
                            try {
                              await WidgetsBinding.instance.endOfFrame;
                              final renderObject = cardKey.currentContext
                                  ?.findRenderObject();
                              if (renderObject is! RenderRepaintBoundary) {
                                throw StateError(
                                  'Share card was not rendered.',
                                );
                              }
                              final image = await renderObject.toImage(
                                pixelRatio: 2,
                              );
                              final byteData = await image.toByteData(
                                format: ui.ImageByteFormat.png,
                              );
                              image.dispose();
                              if (byteData == null) {
                                throw StateError(
                                  'Could not encode share image.',
                                );
                              }
                              final temp = await getTemporaryDirectory();
                              final shareDirectory = Directory(
                                '${temp.path}/qoout_share',
                              );
                              await shareDirectory.create(recursive: true);
                              final file = File(
                                '${shareDirectory.path}/quran_${surah}_${ayah}_${DateTime.now().microsecondsSinceEpoch}.png',
                              );
                              await file.writeAsBytes(
                                byteData.buffer.asUint8List(),
                                flush: true,
                              );
                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext);
                              }
                              await Future<void>.delayed(
                                const Duration(milliseconds: 120),
                              );
                              await _quranShareChannel
                                  .invokeMethod<void>('shareImage', {
                                    'path': file.path,
                                    'title': tr(
                                      'مشاركة آية من القرآن الكريم',
                                      'Share a Quran verse',
                                    ),
                                    'text': includeText
                                        ? _verseShareText(surah, ayah)
                                        : '',
                                  });
                            } catch (error) {
                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext);
                              }
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      tr(
                                        'تعذرت مشاركة الصورة: $error',
                                        'Could not share image: $error',
                                      ),
                                    ),
                                  ),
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
      ..removeWhere(
        (item) =>
            item.color == color || (item.surah == surah && item.ayah == ayah),
      );
    items.add(_QuranVerseBookmark(surah: surah, ayah: ayah, color: color));
    final prefs = await QoootPrefs.instance();
    await prefs.setString(
      _quranVerseBookmarksKey,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
    if (!mounted) return;
    setState(() {
      _verseBookmarks = items;
      _bookmarkColorsByVerse = {
        for (final item in items) item.key: _quranBookmarkPalette[item.color]!,
      };
    });
  }

  Future<void> _removeVerseBookmark(_QuranVerseBookmark bookmark) async {
    final items = _verseBookmarks
        .where((item) => item.key != bookmark.key)
        .toList();
    final prefs = await QoootPrefs.instance();
    await prefs.setString(
      _quranVerseBookmarksKey,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
    if (!mounted) return;
    setState(() {
      _verseBookmarks = items;
      _bookmarkColorsByVerse = {
        for (final item in items) item.key: _quranBookmarkPalette[item.color]!,
      };
    });
  }

  Future<void> _toggleFavorite(int surah, int ayah) async {
    if (_busy) return;
    _busy = true;
    try {
      final items = _readerFavorites
          .map((item) => Map<String, int>.from(item))
          .toList();
      final exists = items.any(
        (item) => item['surah'] == surah && item['ayah'] == ayah,
      );
      if (exists) {
        items.removeWhere(
          (item) => item['surah'] == surah && item['ayah'] == ayah,
        );
      } else {
        items.add({'surah': surah, 'ayah': ayah});
      }
      final prefs = await QoootPrefs.instance();
      await prefs.setString(_quranFavoritesKey, jsonEncode(items));
      if (!mounted) return;
      setState(() => _readerFavorites = items);
    } catch (error) {
      debugPrint('Could not update Quran favorites: $error');
    } finally {
      _busy = false;
    }
  }

  Future<void> _openSettingsPage() async {
    await Navigator.push<void>(
      context,
      FastPageRoute(
        builder: (_) => QuranSettingsPage(
          onOpenSurah: (surah) {
            Navigator.pop(context);
            _jumpToPage(getPageNumber(surah, 1));
          },
          initialTheme: _readerTheme,
          initialPureBlackBackground: _pureBlackBackground,
          pageTheme: _theme,
          isDark: _isDarkReaderTheme,
          onThemeChanged: (value) {
            if (mounted && value != _readerTheme) {
              setState(() => _readerTheme = value);
            }
          },
          onPureBlackChanged: _setPureBlackBackground,
          onScrollChanged: _applyScrollDirection,
        ),
      ),
    );
  }

  void _openSearchPage() {
    Navigator.push(
      context,
      FastPageRoute(
        builder: (_) => QuranSearchPage(
          theme: _theme,
          onOpenVerse: (surah, ayah) {
            Navigator.pop(context);
            _jumpToPage(getPageNumber(surah, ayah));
          },
        ),
      ),
    );
  }

  void _closeDrawerAndJump(int page) {
    _scaffoldKey.currentState?.closeDrawer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToPage(page));
  }

  Widget _buildReaderEndDrawer() => QuranReaderDrawer(
    palette: _palette,
    currentPage: _currentPageListenable,
    isOpen: _drawerOpen,
    bookmarks: {
      for (final item in _verseBookmarks)
        item.color: (surah: item.surah, ayah: item.ayah),
    },
    favorites: [
      for (final item in _readerFavorites)
        (surah: item['surah']!, ayah: item['ayah']!),
    ],
    initialTab: _drawerTab,
    onTabChanged: (tab) => _drawerTab = tab,
    onClose: () => _scaffoldKey.currentState?.closeDrawer(),
    onJump: _closeDrawerAndJump,
    onChoosePage: () {
      _scaffoldKey.currentState?.closeDrawer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _choosePage();
      });
    },
    onRemoveBookmark: (color) async {
      for (final item in _verseBookmarks) {
        if (item.color == color) {
          await _removeVerseBookmark(item);
          return;
        }
      }
    },
    onRemoveFavorite: _toggleFavorite,
  );

  QuranReaderPalette get _palette =>
      QuranReaderPalette(
        _isDarkReaderTheme,
        blackBackground: _isDarkReaderTheme && _pureBlackBackground,
      );
  Color get _readerChromeAccent => _palette.accent;

  SystemUiOverlayStyle get _readerSystemUiStyle => SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: _isDarkReaderTheme
        ? Brightness.light
        : Brightness.dark,
    statusBarBrightness: _isDarkReaderTheme
        ? Brightness.dark
        : Brightness.light,
    systemNavigationBarColor: _theme.pageBackgroundColor,
    systemNavigationBarIconBrightness: _isDarkReaderTheme
        ? Brightness.light
        : Brightness.dark,
  );

  Future<void> _setReaderSystemUi(bool chromeVisible) {
    _systemUiUpdates = _systemUiUpdates
        .catchError((Object _) {})
        .then<void>(
          (_) => SystemChrome.setEnabledSystemUIMode(
            chromeVisible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
          ),
        );
    return _systemUiUpdates.catchError((Object error) {
      debugPrint('Could not update Quran system bars: $error');
    });
  }

  void _toggleReaderChrome() {
    if (!mounted) return;
    final next = !_showReaderChromeListenable.value;
    _showReaderChromeListenable.value = next;
    unawaited(_setReaderSystemUi(next));
  }

  void _handleReaderPop(bool didPop) {
    if (didPop || !mounted || _leavingReader) return;
    if ((_scaffoldKey.currentState?.isDrawerOpen ?? false) ||
        (ModalRoute.of(context)?.willHandlePopInternally ?? false)) {
      _scaffoldKey.currentState?.closeDrawer();
      return;
    }
    if (!_showReaderChromeListenable.value) {
      _showReaderChromeListenable.value = true;
      unawaited(_setReaderSystemUi(true));
      return;
    }
    unawaited(_returnToAppHome());
  }

  Future<void> _returnToAppHome() async {
    if (_leavingReader) return;
    _leavingReader = true;
    await _setReaderSystemUi(true);
    if (!mounted) return;
    // Another navigation (for example a notification) may have removed this
    // route while the system-bar request was in flight. Never pop Home then.
    if (ModalRoute.of(context)?.isCurrent != true) {
      _leavingReader = false;
      return;
    }
    Navigator.of(context).pop<QuranReaderExit>(QuranReaderExit.home);
  }

  void _handleReaderPointerDown(
    PointerDownEvent event,
    double edgeGutter,
    double pageWidth,
  ) {
    if (_readerPointerId != null) return;
    final x = event.localPosition.dx;
    _readerPointerStartedAtEdge =
        x <= edgeGutter || x >= pageWidth - edgeGutter;
    _readerPointerId = event.pointer;
    _readerPointerDownPosition = event.position;
    _readerPointerDownAt = event.timeStamp;
  }

  void _handleReaderPointerMove(PointerMoveEvent event) {
    if (_readerPointerId != event.pointer) return;
    final start = _readerPointerDownPosition;
    if (start != null && (event.position - start).distance > 18) {
      _cancelVersePress();
    }
  }

  void _handleReaderPointerUp(PointerUpEvent event) {
    if (_readerPointerId != event.pointer) return;
    _cancelVersePress();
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
    if (movement <= 18 && duration < const Duration(milliseconds: 150)) {
      _toggleReaderChrome();
    }
  }

  void _handleReaderPointerCancel(PointerCancelEvent event) {
    if (_readerPointerId != event.pointer) return;
    _cancelVersePress();
    _readerPointerId = null;
    _readerPointerDownPosition = null;
    _readerPointerDownAt = null;
    _readerPointerStartedAtEdge = false;
  }

  Widget _buildLandscapePage(int page, Widget child) => QuranPageViewport(
    key: PageStorageKey<int>(page),
    page: page,
    header: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: _buildPageHeader(page),
    ),
    footer: Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: _MushafPageNumberBadge(page: page, dark: _isDarkReaderTheme),
      ),
    ),
    child: child,
  );

  Widget _buildPageHeader(int page) {
    final style = quranMetadataStyle.copyWith(
      color: _palette.metadataText,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              quranPageSurahLabel(page),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              _pageJuzLabel(page),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = _theme.pageBackgroundColor;
    final topInset = MediaQuery.paddingOf(context).top
        .clamp(MediaQuery.viewPaddingOf(context).top, double.infinity)
        .toDouble();
    final bottomInset = MediaQuery.paddingOf(context).bottom
        .clamp(MediaQuery.viewPaddingOf(context).bottom, double.infinity)
        .toDouble();

    final headerRegionHeight =
        (MediaQuery.textScalerOf(context).scale(14) * 1.5 + 12)
            .clamp(36.0, double.infinity)
            .toDouble();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _readerSystemUiStyle,
      child: ValueListenableBuilder<bool>(
        valueListenable: _showReaderChromeListenable,
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: pageBg,
          drawer: _buildReaderEndDrawer(),
          onDrawerChanged: (open) => _drawerOpen.value = open,
          drawerEnableOpenDragGesture: false,
          drawerScrimColor: Colors.black54,
          body: LayoutBuilder(
            builder: (context, bounds) {
              final safe = MediaQuery.viewPaddingOf(context);
              final height = bounds.maxHeight;
              final width = bounds.maxWidth;
              final landscape = width > height;
              // Landscape metadata scrolls with the page. Only system insets
              // need fixed space above and below the scroll view.
              final topSpace = topInset + (landscape ? 0.0 : headerRegionHeight);
              final bottomSpace = bottomInset + (landscape ? 0.0 : 58.0);
              final reserved = topSpace + bottomSpace;
              final reserveScale = reserved > 0
                  ? math.min(1.0, height * .42 / reserved)
                  : 1.0;
              final pageTop = topSpace * reserveScale;
              final pageBottom = bottomSpace * reserveScale;
              final horizontalInsets = safe.left + safe.right;
              final insetScale = horizontalInsets > 0
                  ? math.min(1.0, width * .35 / horizontalInsets)
                  : 1.0;
              final left = safe.left * insetScale;
              final right = safe.right * insetScale +
                  (landscape ? math.min(18.0, width * .025) : 0.0);
              final pageWidth = width - left - right;
              final edgeGutter = math.min(40.0, pageWidth * .1);
              final audioBarMargin = math.min(52.0, width * .13);
              return Stack(
                fit: StackFit.expand,
                children: [
                  // Use the package author's complete Mushaf pager rather than
                  // recreating its PageView around individual QcfPage widgets. This
                  // keeps page direction, page layout, QCF font selection and gesture
                  // handling on the same implementation used by the package demo.
                  // The external controller is retained for surah/juz/page navigation
                  // and restoring the last-read position in Qoout.
                  Positioned(
                    top: pageTop,
                    bottom: pageBottom,
                    left: left,
                    right: right,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) => _handleReaderPointerDown(
                        event,
                        edgeGutter,
                        pageWidth,
                      ),
                      onPointerMove: _handleReaderPointerMove,
                      onPointerUp: _handleReaderPointerUp,
                      onPointerCancel: _handleReaderPointerCancel,
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: ColoredBox(
                          color: pageBg,
                          child: Builder(
                            builder: (context) {
                              // Vertical browsing is portrait-only; landscape keeps
                              // the horizontal pager with its scrolling page canvas.
                              final vertical =
                                  !landscape &&
                                  _verticalScroll &&
                                  height - pageTop - pageBottom >=
                                      pageWidth * 1.2;
                              QooutMushafScroll.axis = vertical
                                  ? Axis.vertical
                                  : Axis.horizontal;
                              final orientationChanged =
                                  _controllerLandscape != null &&
                                  landscape != _controllerLandscape;
                              _controllerLandscape = landscape;
                              if (orientationChanged ||
                                  vertical != _controllerVertical) {
                                // Use the current logical page when replacing
                                // the pager, including horizontal-to-horizontal rotation.
                                final old = _pageController;
                                _pageController = PageController(
                                  initialPage: _currentPage - 1,
                                  keepPage: false,
                                );
                                _pagerMoving = false;
                                _controllerVertical = vertical;
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => old.dispose(),
                                );
                              }
                              final controller = _pageController;
                              final pager = NotificationListener<ScrollNotification>(
                                onNotification: _onPagerScroll,
                                child: PageviewQuran(
                                  key: ValueKey((landscape, vertical)),
                                  physics: QooutResponsivePagePhysics(
                                    landscape: landscape &&
                                        !MediaQuery.disableAnimationsOf(context),
                                  ),
                                  controller: controller,
                                  pageWrapper: landscape
                                      ? _buildLandscapePage
                                      : null,
                                  initialPageNumber: _currentPage,
                                  onPageChanged: (page) {
                                    if (identical(controller, _pageController)) {
                                      _onPageChanged(page);
                                    }
                                  },
                                  onLongPressDown: (surah, ayah, details) =>
                                      _beginVersePress(surah, ayah),
                                  onLongPressCancel: (surah, ayah) =>
                                      _cancelVersePress(),
                                  onLongPressUp: (surah, ayah) =>
                                      _cancelVersePress(),
                                  onLongPress: _showVerseActions,
                                  theme: _theme,
                                ),
                              );
                              if (landscape) {
                                return PageStorage(
                                  bucket: _landscapePageStorage,
                                  child: pager,
                                );
                              }
                              return ValueListenableBuilder<int>(
                                valueListenable: _currentPageListenable,
                                child: pager,
                                builder: (context, page, pager) => QuranPageViewport(
                                  page: page,
                                  child: pager!,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Leave the edges available to Android's back gesture.
                  for (final atLeft in [true, false])
                    Positioned(
                      left: atLeft ? left : null,
                      right: atLeft ? null : right,
                      top: pageTop,
                      bottom: pageBottom,
                      width: edgeGutter,
                      child: const AbsorbPointer(child: SizedBox.expand()),
                    ),

                  // Keep the portrait metadata in its fixed reader regions.
                  if (!landscape)
                    ValueListenableBuilder<bool>(
                      valueListenable: _showReaderChromeListenable,
                      builder: (context, showChrome, _) {
                        if (showChrome) return const SizedBox.shrink();
                        return Positioned(
                          top: (topInset - 5)
                              .clamp(0.0, double.infinity)
                              .toDouble(),
                          left: 14 + left,
                          right: 14 + right,
                          child: IgnorePointer(
                            child: SizedBox(
                              height:
                                  MediaQuery.textScalerOf(context).scale(14) *
                                  1.5,
                              child: ValueListenableBuilder<int>(
                                valueListenable: _currentPageListenable,
                                builder: (context, currentPage, _) =>
                                    _buildPageHeader(currentPage),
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
                            color: _palette.toolbar,
                            elevation: 3,
                            child: SafeArea(
                              bottom: false,
                              child: SizedBox(
                                height: 58,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    PositionedDirectional(
                                      start: 2,
                                      child: IconButton(
                                        tooltip: tr(
                                          'الفهارس والفواصل والمفضلة',
                                          'Indexes, bookmarks and favorites',
                                        ),
                                        onPressed: () => _scaffoldKey
                                            .currentState
                                            ?.openDrawer(),
                                        icon: SvgPicture.asset(
                                          'assets/icons/quran_sidebar.svg',
                                          width: 28,
                                          height: 28,
                                          colorFilter: ColorFilter.mode(
                                            _readerChromeAccent,
                                            BlendMode.srcIn,
                                          ),
                                        ),
                                      ),
                                    ),
                                    PositionedDirectional(
                                      end: 2,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: tr(
                                              'بحث في القرآن',
                                              'Search the Quran',
                                            ),
                                            onPressed: _openSearchPage,
                                            icon: Icon(
                                              Icons.search_rounded,
                                              color: _readerChromeAccent,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: tr(
                                              'إعدادات المصحف',
                                              'Mushaf settings',
                                            ),
                                            onPressed: _openSettingsPage,
                                            icon: Icon(
                                              Icons.settings_rounded,
                                              color: _readerChromeAccent,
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
                        ),
                      ),
                    ),
                  ),

                  // Small Madani-style page number ornament at the bottom center.
                  if (!landscape)
                    ValueListenableBuilder<bool>(
                      valueListenable: _showReaderChromeListenable,
                      builder: (context, showChrome, _) {
                        if (showChrome) return const SizedBox.shrink();
                        return ValueListenableBuilder<int>(
                          valueListenable: _currentPageListenable,
                          builder: (context, currentPage, _) => Positioned(
                            left: 0,
                            right: 0,
                            bottom: bottomInset + 9,
                            child: IgnorePointer(
                              child: Center(
                                child: _MushafPageNumberBadge(
                                  page: currentPage,
                                  dark: _isDarkReaderTheme,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                  // Audio updates rebuild only this small overlay, never Quran text.
                  ValueListenableBuilder<bool>(
                    valueListenable: _showReaderChromeListenable,
                    builder: (context, showChrome, _) => AnimatedBuilder(
                      animation: Listenable.merge([
                        _audio,
                        _pageSliderDragging,
                        _pageSliderValue,
                      ]),
                      builder: (context, _) => Positioned(
                        left: audioBarMargin,
                        right: audioBarMargin,
                        bottom: bottomInset + (showChrome ? 64 : 54),
                        child: showChrome
                            ? ValueListenableBuilder<int>(
                                valueListenable: _currentPageListenable,
                                builder: (context, page, _) {
                                  final dragging = _pageSliderDragging.value;
                                  final previewPage = _pageSliderValue.value
                                      .round()
                                      .clamp(1, 604)
                                      .toInt();
                                  final verse = _pageFirstVerse(previewPage);
                                  // The transparent player still sizes the Stack, so the preview
                                  // exactly matches both the collapsed and expanded player.
                                  return Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      IgnorePointer(
                                        ignoring: dragging,
                                        child: Opacity(
                                          opacity: dragging ? 0 : 1,
                                          child: QuranAudioPlayerBar(
                                            palette: _palette,
                                            pageStart: _pageFirstVerse(page),
                                          ),
                                        ),
                                      ),
                                      if (dragging)
                                        Positioned.fill(
                                          child: Material(
                                            color: _palette.toolbar,
                                            elevation: 6,
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: Center(
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                    ),
                                                child: Text(
                                                  '${_surahName(verse.surah)} - ${tr('الصفحة', 'Page')} $previewPage',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    color: _readerChromeAccent,
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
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
                            color: _palette.toolbar,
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
                                        tooltip: tr(
                                          'الصفحة السابقة',
                                          'Previous page',
                                        ),
                                        onPressed: currentPage > 1
                                            ? () => _jumpToPage(currentPage - 1)
                                            : null,
                                        icon: Icon(
                                          Icons.chevron_left_rounded,
                                          color: _readerChromeAccent,
                                        ),
                                      ),
                                      Expanded(
                                        child: ListenableBuilder(
                                          listenable: Listenable.merge([
                                            _pageSliderValue,
                                            _pageSliderDragging,
                                          ]),
                                          builder: (context, _) {
                                            final page = _pageSliderValue.value
                                                .round()
                                                .clamp(1, 604)
                                                .toInt();
                                            final verse = _pageFirstVerse(page);
                                            final label =
                                                '${_surahName(verse.surah)} - ${tr('الصفحة', 'Page')} $page';
                                            return SizedBox(
                                              height: 54,
                                              child: Center(
                                                child: SliderTheme(
                                                  data: SliderTheme.of(context)
                                                      .copyWith(
                                                        activeTrackColor:
                                                            _readerChromeAccent
                                                                .withValues(
                                                                  alpha: .24,
                                                                ),
                                                        inactiveTrackColor:
                                                            _readerChromeAccent
                                                                .withValues(
                                                                  alpha: .24,
                                                                ),
                                                        thumbColor:
                                                            _readerChromeAccent,
                                                        overlayColor:
                                                            Colors.transparent,
                                                        tickMarkShape:
                                                            SliderTickMarkShape
                                                                .noTickMark,
                                                        trackHeight: 20,
                                                        thumbShape:
                                                            const _MushafPageSliderThumb(),
                                                        showValueIndicator:
                                                            ShowValueIndicator
                                                                .never,
                                                      ),
                                                  child: Slider(
                                                    value: _pageSliderValue
                                                        .value
                                                        .clamp(1, 604)
                                                        .toDouble(),
                                                    min: 1,
                                                    max: 604,
                                                    divisions: 603,
                                                    semanticFormatterCallback:
                                                        (_) => label,
                                                    onChangeStart: (value) {
                                                      _pageSliderValue.value =
                                                          value;
                                                      _pageSliderDragging
                                                              .value =
                                                          true;
                                                    },
                                                    onChanged: (value) =>
                                                        _pageSliderValue.value =
                                                            value,
                                                    onChangeEnd: (value) {
                                                      _pageSliderDragging
                                                              .value =
                                                          false;
                                                      _jumpToPage(
                                                        value.round(),
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: tr(
                                          'الصفحة التالية',
                                          'Next page',
                                        ),
                                        onPressed: currentPage < 604
                                            ? () => _jumpToPage(currentPage + 1)
                                            : null,
                                        icon: Icon(
                                          Icons.chevron_right_rounded,
                                          color: _readerChromeAccent,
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
                ],
              );
            },
          ),
        ),
        builder: (context, chromeVisible, scaffold) => PopScope<Object?>(
          // Handle both stages explicitly so an exit can tell the app shell to
          // select Home even when the reader was opened from another tab.
          canPop: false,
          onPopInvokedWithResult: (didPop, result) => _handleReaderPop(didPop),
          child: scaffold!,
        ),
      ),
    );
  }
}
