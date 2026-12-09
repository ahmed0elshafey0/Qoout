part of '../quran_home_page.dart';

class _VerseMenuTile extends StatelessWidget {
  const _VerseMenuTile({
    required this.icon,
    required this.iconColor,
    this.islamIcon,
    required this.title,
    this.subtitle,
    this.compact = false,
    this.onTap,
  });

  final IconData icon;
  final String? islamIcon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final bool compact;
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
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 17, vertical: 15),
            child: Row(
              children: [
                if (islamIcon case final name?)
                  QooutIslamIcon(name, color: iconColor, size: 23)
                else
                  Icon(icon, color: iconColor, size: 23),
                SizedBox(width: compact ? 8 : 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            color: textColor.withValues(alpha: .55),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!compact && onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: textColor.withValues(alpha: .42),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MushafSurahHeader extends StatelessWidget {
  const _MushafSurahHeader({required this.surahNumber, required this.dark, this.renderWidth});
  final double? renderWidth;
  final bool dark;

  final int surahNumber;

  @override
  Widget build(BuildContext context) {
    final isPortrait =
        MediaQuery.of(context).orientation == Orientation.portrait;
    final screen = MediaQuery.sizeOf(context);
    final width = renderWidth ?? (isPortrait
        ? (getScreenType(context) == ScreenType.large ? 250.0 : 372.0)
        : screen.width * .8);
    return Container(
      width: double.infinity,
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: width,
            height: width * 208 / 2000,
            child: QuranFrameImage(name: 'mainframe.png', dark: dark),
          ),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              text: 'surah${surahNumber.toString().padLeft(3, '0')}',
              style: TextStyle(
                fontFamily: SurahFontHelper.fontFamily,
                package: 'qcf_quran',
                fontSize: renderWidth != null ? width * 29 / 372 : isPortrait
                    ? (getScreenType(context) == ScreenType.large ? 16 : 29)
                    : screen.width * .05,
                color: dark ? Colors.white : Colors.black,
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
    required this.appFontFamily,
    required this.surah,
    required this.ayah,
    required this.pageTheme,
    required this.isDark,
  });

  final String appFontFamily;
  final int surah;
  final int ayah;
  final QcfThemeData pageTheme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final page = getPageNumber(surah, ayah);
    final fontFamily = 'QCF_P${page.toString().padLeft(3, '0')}';
    final verseText = reflowQcfVerse(
      getVerseQCF(surah, ayah, verseEndSymbol: false),
    );
    final verseNumber = getVerseNumberQCF(surah, ayah);
    // Enlarge the verse to use more of the share frame while allowing wrapping.
    final fontSize = getFontSize(page, context) * 1.23;
    final ink = isDark ? Colors.white : pageTheme.verseTextColor;
    final accent = pageTheme.verseNumberColor;
    final background = pageTheme.pageBackgroundColor;
    const cardWidth = 520.0;

    final verseStyle = TextStyle(
      color: ink,
      fontFamily: fontFamily,
      fontSize: fontSize,
      height: 1.75,
    );

    return Container(
      width: cardWidth,
      padding: const EdgeInsets.fromLTRB(30, 26, 30, 11),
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
          _MushafSurahHeader(surahNumber: surah, dark: isDark, renderWidth: cardWidth - 60),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: Text.rich(
              TextSpan(
                style: verseStyle,
                children: [
                  TextSpan(text: '$verseText\u2060'),
                  TextSpan(
                    text: verseNumber,
                    style: TextStyle(
                      color: accent,
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                ],
              ),
              formatNumerals: false,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              softWrap: true,
              maxLines: null,
            ),
          ),
          const SizedBox(height: 24),
          Divider(color: accent.withValues(alpha: .55), height: 1),
          const SizedBox(height: 7.5),
          Text(
            tr('تطبيق قُوت', 'Qoout App'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: accent,
              fontFamily: appFontFamily,
              fontFamilyFallback: const ['NotoSansArabic'],
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _MushafPageNumberBadge extends StatelessWidget {
  const _MushafPageNumberBadge({required this.page, required this.dark});
  final int page;
  final bool dark;
  static const scale = .70 * 1.20 * 1.20; // +20% frame size
  static const fontScale = 1.20; // +20% text size

  @override
  Widget build(BuildContext context) {
    final marker = quranHizbMarkersByPage[page];
    final textColor = QuranReaderPalette(dark).metadataText;
    final width = (marker == null ? 102 : 172) * scale;
    const height = 29 * scale;
    final frame = QuranFrameImage(
      name: marker == null ? 'mainpagenum_no.png' : 'mainpagenum.png',
      dark: dark,
    );
    final party = marker == null
        ? ''
        : tr(
            '${marker.fraction.isEmpty ? '' : '${marker.fraction} '}الحزب ${quranIndicDigits(marker.hizb)}',
            '${const ['', '1/4 ', '1/2 ', '3/4 '][marker.quarter]}Hizb ${marker.hizb}',
          );

    Widget cell(
      String key,
      Rect bounds,
      String text,
      double fontSize,
      TextDirection direction,
    ) => Positioned(
      left: bounds.left * width,
      top: bounds.top * height,
      width: bounds.width * width,
      height: bounds.height * height,
      child: Center(
        key: ValueKey(key),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 2 * scale),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Text(
              quranIndicDigits(text),
              formatNumerals: false,
              maxLines: 1,
              textAlign: TextAlign.center,
              textDirection: direction,
              textHeightBehavior: const TextHeightBehavior(
                applyHeightToFirstAscent: false,
                applyHeightToLastDescent: false,
              ),
              style: quranMetadataStyle.copyWith(
                color: textColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: marker == null
                ? frame
                : Transform.flip(flipX: true, child: frame),
          ),
          // Use the inner panel bounds of the original PNG, excluding ornament.
          // In the mirrored 664x113 frame, page is the small panel on the left.
          if (marker == null)
            cell(
              'quran_page_number_cell',
              const Rect.fromLTRB(49 / 397, 9 / 115, 349 / 397, 104 / 115),
              quranIndicDigits(page),
              15 * fontScale,
              TextDirection.ltr,
            )
          else ...[
            cell(
              'quran_page_number_cell',
              const Rect.fromLTRB(48 / 664, 9 / 113, 230 / 664, 104 / 113),
              quranIndicDigits(page),
              15 * fontScale,
              TextDirection.ltr,
            ),
            cell(
              'quran_hizb_cell',
              const Rect.fromLTRB(240 / 664, 9 / 113, 614 / 664, 104 / 113),
              party,
              15 * fontScale,
              isEnglish ? TextDirection.ltr : TextDirection.rtl,
            ),
          ],
        ],
      ),
    );
  }
}
