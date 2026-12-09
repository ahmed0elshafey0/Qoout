part of '../quran_home_page.dart';

class QuranSettingsPage extends StatefulWidget {
  const QuranSettingsPage({
    super.key,
    this.onOpenSurah,
    required this.initialTheme,
    required this.initialPureBlackBackground,
    required this.pageTheme,
    required this.isDark,
    required this.onThemeChanged,
    required this.onPureBlackChanged,
    required this.onScrollChanged,
  });

  final ValueChanged<int>? onOpenSurah;
  final String initialTheme;
  final bool initialPureBlackBackground;
  final QcfThemeData pageTheme;
  final bool isDark;
  final ValueChanged<String> onThemeChanged;
  final ValueChanged<bool> onPureBlackChanged;
  final ValueChanged<bool> onScrollChanged;

  @override
  State<QuranSettingsPage> createState() => _QuranSettingsPageState();
}

class _QuranSettingsPageState extends State<QuranSettingsPage> {
  late String _selectedTheme = widget.initialTheme == 'black' ? 'dark' : widget.initialTheme;
  late bool _pureBlackBackground = widget.initialPureBlackBackground;
  bool _verticalScroll = false;

  @override
  void initState() {
    super.initState();
    _loadScrollDirection();
  }

  Future<void> _loadScrollDirection() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    setState(() => _verticalScroll = prefs.getBool(_quranVerticalScrollKey) ?? false);
  }

  Future<void> _setVerticalScroll(bool value) async {
    setState(() => _verticalScroll = value);
    widget.onScrollChanged(value);
    final prefs = await QoootPrefs.instance();
    await prefs.setBool(_quranVerticalScrollKey, value);
  }

  void _selectTheme(String? value) {
    if (value == null || value == _selectedTheme) return;
    setState(() => _selectedTheme = value);
    widget.onThemeChanged(value);
    // Persist immediately. No save button, and no need to leave this page.
    unawaited(_persistTheme(value));
  }

  Future<void> _persistTheme(String value) async {
    final prefs = await QoootPrefs.instance();
    await prefs.setString(_quranThemeKey, value);
  }

  @override
  Widget build(BuildContext context) {
    // Update the settings screen's own palette immediately too.
    final readerDark = _selectedTheme == 'dark' ||
        (_selectedTheme == 'auto' && Theme.of(context).brightness == Brightness.dark);
    final blackBackground = readerDark && _pureBlackBackground;
    final readerPalette = QuranReaderPalette(readerDark, blackBackground: blackBackground);
    final pageBg = readerPalette.background;
    final textColor = readerPalette.text;
    final accent = readerPalette.accent;
    final base = Theme.of(context);
    final baseScheme = base.colorScheme.copyWith(
      brightness: readerDark ? Brightness.dark : Brightness.light,
      primary: accent,
      secondary: accent,
      surface: pageBg,
      onSurface: textColor,
      onSurfaceVariant: textColor.withValues(alpha: .72),
    );
    final themed = base.copyWith(
      brightness: readerDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: pageBg,
      canvasColor: pageBg,
      colorScheme: baseScheme,
      textTheme: base.textTheme.apply(
        bodyColor: textColor,
        displayColor: textColor,
      ),
      cardTheme: CardThemeData(color: QuranReaderPalette(readerDark, blackBackground: blackBackground).card,
        surfaceTintColor: Colors.transparent, elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      listTileTheme: ListTileThemeData(iconColor: accent, textColor: textColor),
      switchTheme: cleanSwitchTheme(accent),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : textColor.withValues(alpha: .55),
        ),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: QuranReaderPalette(readerDark, blackBackground: blackBackground).toolbar,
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
            RadioGroup<String>(
              groupValue: _selectedTheme,
              onChanged: _selectTheme,
              child: Column(
                children: [
                  RadioListTile<String>(
                    value: 'auto',
                    activeColor: accent,
                    title: Text(tr('تلقائي حسب مظهر التطبيق', 'Follow app theme')),
                    subtitle: Text(
                      tr(
                        'يتغير تلقائيًا مع الوضع الفاتح والداكن',
                        'Follows the app light and dark modes',
                      ),
                    ),
                    secondary: Icon(Icons.brightness_auto_rounded, color: accent),
                  ),
                  RadioListTile<String>(
                    value: 'light',
                    activeColor: accent,
                    title: Text(tr('فاتح', 'Light')),
                    secondary: Icon(Icons.light_mode_rounded, color: accent),
                  ),
                  RadioListTile<String>(
                    value: 'dark',
                    activeColor: accent,
                    title: Text(tr('داكن', 'Dark')),
                    secondary: Icon(Icons.dark_mode_rounded, color: accent),
                  ),
                  RadioListTile<String>(
                    value: 'sepia',
                    activeColor: accent,
                    title: Text(tr('ورقي', 'Paper')),
                    secondary: Icon(Icons.menu_book_outlined, color: accent),
                  ),
                ],
              ),
            ),
            if (readerDark)
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.trailing,
                value: blackBackground,
                secondary: Icon(Icons.contrast_rounded, color: accent),
                title: Text(tr('خلفية سوداء بالكامل', 'Pure black background')),
                onChanged: (enabled) {
                  setState(() => _pureBlackBackground = enabled);
                  widget.onPureBlackChanged(enabled);
                },
              ),
            const SizedBox(height: 10),
            SwitchListTile(
              controlAffinity: ListTileControlAffinity.trailing,
              key: const ValueKey('quran_vertical_scroll'),
              value: _verticalScroll,
              secondary: Icon(Icons.swap_vert_rounded, color: accent),
              title: Text(tr('التصفح العمودي', 'Vertical browsing')),
              onChanged: _setVerticalScroll,
            ),
            const SizedBox(height: 16),
            Card(child: ListTile(
              leading: Icon(Icons.menu_book_outlined, color: accent),
              title: Text(tr('التلاوات المحملة', 'Downloaded recitations')),
              subtitle: Text(tr('إدارة السور المحملة حسب القارئ', 'Manage downloaded surahs by reciter')),
              trailing: Icon(Icons.chevron_right_rounded, color: accent),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => QuranAudioDownloadsPage(
                    onOpenSurah: widget.onOpenSurah,
                    palette: QuranReaderPalette(readerDark),
                  ),
                ),
              ),
            )),
            Card(child: ListTile(
              key: const ValueKey('quran_tafsir_downloads'),
              leading: QooutIslamIcon('tafsir', color: accent, size: 24),
              title: Text(tr('تحميل التفاسير', 'Download tafsirs')),
              subtitle: Text(
                tr(
                  'إدارة التحميل والعرض والترتيب دون إنترنت',
                  'Manage offline downloads, visibility and order',
                ),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: accent),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => TafsirDownloadsPage(
                    palette: QuranReaderPalette(readerDark),
                  ),
                ),
              ),
            )),
            // All controls save and apply immediately when selected.
          ],
        ),
      ),
    );
  }
}
