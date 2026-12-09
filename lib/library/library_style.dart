import '../qoout_svg_icons.dart';
import '../widgets/clean_switch_theme.dart';
import 'category_icons.dart';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import '../app_palette.dart';
import '../quran/reader_palette.dart';

const bookFonts = <String, String>{
  'KFGQPC Uthman Taha Naskh': 'عثمان طه نسخ',
  'Roboto': 'روبوتو',
  'NotoSansArabic': 'نوتو العربي',
  'TS Hiba': 'تي إس هبة',
  'Amiri': 'أميري',
  'NotoNaskhArabic': 'نوتو نسخ العربي',
  'Tajawal': 'تجوال',
  'Cairo': 'كايرو',
  'IBMPlexSansArabic': 'آي بي إم بليكس العربي',
  'ReadexPro': 'ريدكس برو',
  'Alexandria': 'الإسكندرية',
  'Almarai': 'المراعي',
  'ElMessiri': 'المصري',
};
Color bookAccent(bool dark) => dark
    ? const Color(0xFF00B8B8)
    : appPalette.lightIcon;
ThemeData bookReaderTheme(ThemeData parent, bool dark) {
  final p = QuranReaderPalette(dark), accent = bookAccent(dark);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accent,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: accent,
        onPrimary: p.background,
        surface: p.background,
        onSurface: p.text,
        onSurfaceVariant: p.text.withValues(alpha: .62),
        surfaceContainerHighest: p.toolbar,
      );
  return parent.copyWith(
    switchTheme: cleanSwitchTheme(accent),
    brightness: scheme.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.card,
    dividerColor: p.text.withValues(alpha: .09),
    textTheme: parent.textTheme.apply(bodyColor: p.text, displayColor: p.text),
    iconTheme: IconThemeData(color: accent),
    primaryIconTheme: IconThemeData(color: accent),
    appBarTheme: parent.appBarTheme.copyWith(
      backgroundColor: p.background,
      foregroundColor: p.text,
      iconTheme: IconThemeData(color: accent),
      actionsIconTheme: IconThemeData(color: accent),
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: accent,
        disabledForegroundColor: accent,
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: accent,
      textColor: p.text,
      subtitleTextStyle: parent.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionHandleColor: accent,
      selectionColor: accent.withValues(alpha: .2),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      prefixIconColor: accent,
      suffixIconColor: accent,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: p.text.withValues(alpha: .08)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: accent),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      thumbColor: accent,
      inactiveTrackColor: accent.withValues(alpha: .15),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.background,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    cardTheme: CardThemeData(
      color: p.card,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.text.withValues(alpha: .06)),
      ),
    ),
  );
}

class LibraryBanner extends StatelessWidget {
  const LibraryBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.islamIcon,
    this.action,
    this.onTap,
  });
  final String title, subtitle;
  final IconData icon;
  final String? islamIcon;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            c.primary.withValues(alpha: .16),
            c.primary.withValues(alpha: .04),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: islamIcon == null
                    ? Icon(icon, color: c.primary, size: 28)
                    : QooutIslamIcon(islamIcon!, color: c.primary, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: c.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              height: 1.7,
              color: c.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: onTap,
              icon: const Icon(Icons.add_rounded),
              label: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}

class LibraryBookCard extends StatelessWidget {
  const LibraryBookCard({
    super.key,
    required this.title,
    this.author = '',
    this.details = '',
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.category = false,
    this.plainIcon = false,
    this.bookPath,
  });
  final String title, author, details;
  final Widget? trailing;
  final VoidCallback? onTap, onLongPress;
  final bool category, plainIcon;
  final String? bookPath;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.onSurface.withValues(alpha: .07)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (plainIcon || !category)
                SizedBox(
                  width: 42,
                  child: shamelaBookCategoryGlyph(bookPath, color: c.primary, size: 30) ??
                      QooutIslamIcon(
                        category ? 'islamic-library' : 'books',
                        color: c.primary,
                        size: 30,
                      ),
                )
              else
                Container(
                  width: 54,
                  height: 70,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      colors: [
                        c.primary.withValues(alpha: .18),
                        c.primary.withValues(alpha: .06),
                      ],
                    ),
                    border: BorderDirectional(
                      start: BorderSide(
                        color: c.primary.withValues(alpha: .4),
                        width: 3,
                      ),
                    ),
                  ),
                  child: Center(
                    child: QooutIslamIcon('islamic-library', color: c.primary, size: 26),
                  ),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                        color: c.onSurface,
                      ),
                    ),
                    if (author.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        author,
                        style: TextStyle(
                          fontSize: 12,
                          color: c.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        details,
                        style: TextStyle(
                          fontSize: 11,
                          color: c.primary,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ] else
                Icon(Icons.chevron_right_rounded, color: c.primary, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class LibraryEmpty extends StatelessWidget {
  const LibraryEmpty({
    super.key,
    required this.title,
    required this.message,
    this.icon,
  });
  final String title, message;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      child: Column(
        children: [
          if (icon == null)
            QooutIslamIcon('books-stack', size: 48, color: c.primary)
          else
            Icon(icon, size: 48, color: c.primary),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.onSurfaceVariant,
              height: 1.7,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

Widget librarySearchDecoration(BuildContext context, Widget child) =>
    Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: child);
InputDecoration librarySearchInput(BuildContext context, String hint) {
  final c = Theme.of(context).colorScheme;
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
    prefixIcon: Icon(Icons.search_rounded, color: c.primary),
    filled: true,
    fillColor: c.primary.withValues(alpha: .05),
    contentPadding: const EdgeInsets.all(16),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    ),
  );
}
