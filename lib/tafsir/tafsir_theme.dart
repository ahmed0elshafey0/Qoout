import 'package:flutter/material.dart';
import '../app_localizations.dart';
import '../widgets/clean_switch_theme.dart';
import '../quran/reader_palette.dart';

class TafsirTheme extends StatelessWidget {
  const TafsirTheme({super.key, required this.palette, required this.child});
  final QuranReaderPalette palette;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = palette, base = Theme.of(context);
    final scheme = ColorScheme.fromSeed(seedColor: p.accent,
      brightness: p.dark ? Brightness.dark : Brightness.light).copyWith(
      primary: p.accent, onPrimary: p.dark ? Colors.black : Colors.white,
      surface: p.background, onSurface: p.text, onSurfaceVariant: p.muted);
    return Theme(data: base.copyWith(brightness: scheme.brightness, colorScheme: scheme,
      scaffoldBackgroundColor: p.background, canvasColor: p.background,
      textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text),
      textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionColor: p.accent.withValues(alpha: .25), selectionHandleColor: p.accent),
      iconTheme: IconThemeData(color: p.accent),
      switchTheme: cleanSwitchTheme(p.accent),
      dividerColor: p.text.withValues(alpha: .12),
      dialogTheme: DialogThemeData(backgroundColor: p.background, surfaceTintColor: Colors.transparent),
      appBarTheme: base.appBarTheme.copyWith(backgroundColor: p.toolbar, foregroundColor: p.text,
        iconTheme: IconThemeData(color: p.accent), elevation: 0, surfaceTintColor: Colors.transparent),
      cardTheme: CardThemeData(color: p.card, elevation: 0),
    ), child: Directionality(textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl, child: child));
  }
}

String tafsirBytes(num bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).toStringAsFixed(0)} KB';

String tafsirError(Object error) => tr(
  'تعذّر إكمال العملية. تحقق من الاتصال والمساحة المتاحة ثم أعد المحاولة؛ يُحتفظ بالأجزاء المكتملة.',
  'Could not finish. Check your connection and free space, then retry. Completed chapters are kept.');
