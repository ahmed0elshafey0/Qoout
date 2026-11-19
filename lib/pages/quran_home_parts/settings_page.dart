part of '../quran_home_page.dart';

class QuranSettingsPage extends StatefulWidget {
  const QuranSettingsPage({
    super.key,
    this.onOpenSurah,
    required this.initialTheme,
    required this.pageTheme,
    required this.isDark,
    required this.onThemeChanged,
    required this.onScrollChanged,
  });

  final ValueChanged<int>? onOpenSurah;
  final String initialTheme;
  final QcfThemeData pageTheme;
  final bool isDark;
  final ValueChanged<String> onThemeChanged;
  final ValueChanged<bool> onScrollChanged;

  @override
  State<QuranSettingsPage> createState() => _QuranSettingsPageState();
}

class _QuranSettingsPageState extends State<QuranSettingsPage> {
  late String _selectedTheme = widget.initialTheme == 'sepia'
      ? 'light'
      : widget.initialTheme;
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
    final readerPalette = QuranReaderPalette(readerDark);
    final pageBg = readerPalette.background;
    final textColor = readerPalette.text;
    final accent = readerPalette.accent;
    final base = Theme.of(context);
    final onAccent = readerDark ? const Color(0xFF242424) : Colors.white;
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
      cardTheme: CardThemeData(color: QuranReaderPalette(readerDark).card,
        surfaceTintColor: Colors.transparent, elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      listTileTheme: ListTileThemeData(iconColor: accent, textColor: textColor),
      // Explicit colours: the default switch uses tinted surface colours that
      // looked like a translucent blue layer over the toggle.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? onAccent : textColor.withValues(alpha: .60)),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? accent : textColor.withValues(alpha: .14)),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.transparent : textColor.withValues(alpha: .38)),
        overlayColor: WidgetStateProperty.all(accent.withValues(alpha: .10)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : textColor.withValues(alpha: .55),
        ),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: QuranReaderPalette(readerDark).toolbar,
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
                color: accent.withValues(alpha: readerDark ? .13 : .10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: .35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: accent, size: 23),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr('مظهر صفحات المصحف', 'Mushaf page appearance'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: textColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            RadioListTile<String>(
              value: 'auto',
              groupValue: _selectedTheme,
              activeColor: accent,
              title: Text(tr('تلقائي حسب مظهر التطبيق', 'Follow app theme')),
              subtitle: Text(
                tr(
                  'يتغير تلقائيًا مع الوضع الفاتح والداكن',
                  'Follows the app light and dark modes',
                ),
              ),
              secondary: Icon(Icons.brightness_auto_rounded, color: accent),
              onChanged: _selectTheme,
            ),
            RadioListTile<String>(
              value: 'light',
              groupValue: _selectedTheme,
              activeColor: accent,
              title: Text(tr('فاتح', 'Light')),
              secondary: Icon(Icons.light_mode_rounded, color: accent),
              onChanged: _selectTheme,
            ),
            RadioListTile<String>(
              value: 'dark',
              groupValue: _selectedTheme,
              activeColor: accent,
              title: Text(tr('داكن', 'Dark')),
              secondary: Icon(Icons.dark_mode_rounded, color: accent),
              onChanged: _selectTheme,
            ),
            const SizedBox(height: 10),
            Card(child: SwitchListTile(
              key: const ValueKey('quran_vertical_scroll'),
              value: _verticalScroll,
              secondary: Icon(Icons.swap_vert_rounded, color: accent),
              title: Text(tr('التصفح العمودي', 'Vertical browsing')),
              subtitle: Text(
                tr(
                  'قلب الصفحات من أسفل لأعلى بدل التصفح الأفقي (في الوضع الرأسي للهاتف)',
                  'Turn pages up/down instead of left/right (phone portrait mode)',
                ),
              ),
              onChanged: _setVerticalScroll,
            )),
            const SizedBox(height: 16),
            Card(child: ListTile(
              leading: Icon(Icons.menu_book_outlined, color: accent),
              title: Text(tr('التلاوات المحملة', 'Downloaded recitations')),
              subtitle: Text(tr('إدارة السور المحملة حسب القارئ', 'Manage downloaded surahs by reciter')),
              trailing: Icon(Icons.chevron_left_rounded, color: accent),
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
              leading: Icon(Icons.download_for_offline_outlined, color: accent),
              title: Text(tr('تحميل التفاسير', 'Download tafsirs')),
              subtitle: Text(
                tr(
                  'إدارة التحميل والعرض والترتيب دون إنترنت',
                  'Manage offline downloads, visibility and order',
                ),
              ),
              trailing: Icon(Icons.chevron_left_rounded, color: accent),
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
