import 'package:flutter/material.dart';
import 'package:qcf_quran/qcf_quran.dart';
import 'quran_font_download.dart';

class QcfVerseText extends StatelessWidget {
  const QcfVerseText({super.key, required this.surah, required this.ayah,
    required this.child, required this.fallbackStyle});
  final int surah, ayah;
  final Widget child;
  final TextStyle fallbackStyle;

  @override
  Widget build(BuildContext context) {
    final page = getPageNumber(surah, ayah);
    if (QuranFontDownload.ready(page)) return child;
    return FutureBuilder<void>(
      future: QuranFontDownload.loadPage(page),
      builder: (context, snapshot) => QuranFontDownload.ready(page)
        ? child
        : Text(getVerse(surah, ayah, verseEndSymbol: true),
            textDirection: TextDirection.rtl, style: fallbackStyle),
    );
  }
}

final _qcfWordSpacing = RegExp(r'[\s\u2000-\u200B\u2028\u2029\u202F]+');

/// QCF stores word glyphs, and several can appear without a space in the
/// page data. Give the layout engine break opportunities inside those runs
/// without adding visible spacing or inheriting the Mushaf's page breaks.
String reflowQcfVerse(String glyphs) => glyphs
    .split(_qcfWordSpacing)
    .where((run) => run.isNotEmpty)
    .map((run) => run.runes.map(String.fromCharCode).join('\u200B'))
    .join(' ');

