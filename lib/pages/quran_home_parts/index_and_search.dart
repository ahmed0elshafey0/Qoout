part of '../quran_home_page.dart';

String _surahSearchKey(String input) {
  final query = normalise(
    input,
  ).trim().toLowerCase().replaceFirst(RegExp(r'^(?:سورة|سوره|surah)\s+'), '');
  return query.replaceAll(RegExp(r'[^a-z0-9\u0621-\u063A\u0641-\u064A]'), '');
}

final _surahSearchNames = [
  for (var n = 1; n <= 114; n++)
    (
      number: n,
      arabic: _surahSearchKey(getSurahNameArabic(n)),
      english: _surahSearchKey(getSurahNameEnglish(n)),
    ),
];

List<int> _matchingSurahs(String input) {
  final key = _surahSearchKey(input);
  if (key.isEmpty) return const [];
  final exact = <int>[], partial = <int>[];
  for (final entry in _surahSearchNames) {
    if (key == entry.arabic ||
        key == entry.english ||
        key == entry.number.toString()) {
      exact.add(entry.number);
    } else if (entry.arabic.contains(key) || entry.english.contains(key)) {
      partial.add(entry.number);
    }
  }
  return [...exact, ...partial];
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
    final surahs = _filter.isEmpty
        ? List<int>.generate(114, (index) => index + 1)
        : _matchingSurahs(_filter);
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
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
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
                  title: Text(
                    _surahName(number),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    '${getVerseCount(number)} ${tr('آية', 'verses')} · ${isEnglish ? place : (place.toLowerCase().contains('mad') ? 'مدنية' : 'مكية')}',
                  ),
                  trailing: Text(
                    '${tr('ص', 'P.')} $page',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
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

class QuranHizbIndexPage extends StatelessWidget {
  const QuranHizbIndexPage({super.key, required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('فهرس الأحزاب', 'Hizb index'))),
    body: ListView.separated(
      itemCount: quranHizbStarts.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, index) {
        final start = quranHizbStarts[index];
        final page = getPageNumber(start.$1, start.$2);
        return ListTile(
          leading: _SurahNumberBadge(number: index + 1),
          title: Text(
            '${tr('الحزب', 'Hizb')} ${index + 1}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            '${_surahName(start.$1)} · ${tr('الآية', 'Ayah')} ${start.$2}',
          ),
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

class QuranHizbPickerSheet extends StatelessWidget {
  const QuranHizbPickerSheet({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.of(context).size.height * .65,
      child: ListView.builder(
        itemCount: quranHizbStarts.length,
        itemBuilder: (context, index) {
          final start = quranHizbStarts[index];
          return ListTile(
            leading: _SurahNumberBadge(number: index + 1),
            title: Text('${tr('الحزب', 'Hizb')} ${index + 1}'),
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
  Timer? _searchTimer;
  List<int> _surahResults = const [];
  int _selectedSurah = 0; // 0 = entire Quran.

  void _updateQuery(String value, {bool immediate = false}) {
    _searchTimer?.cancel();
    final query = normalise(value.trim()).trim();
    final selectedSurah = _selectedSurah;
    setState(() {
      _results = const [];
      _searched = query.isNotEmpty;
      _searching = query.isNotEmpty;
      _surahResults = _matchingSurahs(value);
    });
    if (query.isEmpty) return;

    // Give typing and paint a chance before scanning the whole Quran.
    _searchTimer = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 220),
      () => _findVerses(query, selectedSurah),
    );
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _findVerses(String query, int selectedSurah) {
    if (!mounted) return;
    var matches = const <(int, int)>[];
    try {
      final response = searchWords(query);
      matches = (response['result'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => (
              (item['suraNumber'] as num).toInt(),
              (item['verseNumber'] as num).toInt(),
            ),
          )
          .where((verse) => selectedSurah == 0 || verse.$1 == selectedSurah)
          .toList();
    } catch (error) {
      debugPrint('Quran search failed: $error');
    }
    setState(() {
      _results = matches;
      _searching = false;
    });
  }

  Widget _qcfResultText(BuildContext context, int surah, int ayah) {
    final page = getPageNumber(surah, ayah);
    final family = 'QCF_P${page.toString().padLeft(3, '0')}';
    final text = reflowQcfVerse(
      getVerseQCF(surah, ayah, verseEndSymbol: false),
    );
    final fontSize = (getFontSize(page, context) * .82)
        .clamp(17.0, 30.0)
        .toDouble();
    return QcfVerseText(surah: surah, ayah: ayah,
      fallbackStyle: TextStyle(fontSize: fontSize, color: widget.theme.verseTextColor, height: 1.8),
      child: Text.rich(
      TextSpan(
        style: TextStyle(
          color: widget.theme.verseTextColor,
          fontFamily: family,
          fontSize: fontSize,
          height: 1.8,
        ),
        children: [
          TextSpan(text: '$text\u2060'),
          TextSpan(
            text: getVerseNumberQCF(surah, ayah),
            style: TextStyle(
              fontFamily: family,
              color: widget.theme.verseNumberColor,
              backgroundColor: Colors.transparent,
            ),
          ),
        ],
      ),
      formatNumerals: false,
      locale: const Locale('ar'),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = widget.theme.pageBackgroundColor;
    final textColor = widget.theme.verseTextColor;
    final blackBackground = pageBg == Colors.black;
    final palette = QuranReaderPalette(
      blackBackground || pageBg == QuranReaderPalette.darkBackground,
      blackBackground: blackBackground,
    );
    final accent = palette.accent;
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: pageBg,
        appBarTheme: Theme.of(context).appBarTheme.copyWith(
          backgroundColor: palette.toolbar,
          surfaceTintColor: Colors.transparent,
          foregroundColor: textColor,
          iconTheme: IconThemeData(color: accent),
          elevation: 0,
        ),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: accent,
          selectionColor: accent.withValues(alpha: .25),
          selectionHandleColor: accent,
        ),
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: accent,
          surface: pageBg,
          onSurface: textColor,
        ),
      ),
      child: Scaffold(
        backgroundColor: pageBg,
        appBar: AppBar(title: Text(tr('البحث في القرآن', 'Search the Quran'))),
        body: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      cursorColor: accent,
                      controller: _controller,
                      textDirection: TextDirection.rtl,
                      textInputAction: TextInputAction.search,
                      onChanged: _updateQuery,
                      onSubmitted: (value) =>
                          _updateQuery(value, immediate: true),
                      style: TextStyle(color: textColor),
                      decoration: InputDecoration(
                        hintText: tr(
                          'اكتب اسم سورة أو جزءًا من آية…',
                          'Enter a surah name or part of a verse…',
                        ),
                        hintStyle: TextStyle(
                          color: textColor.withValues(alpha: .55),
                        ),
                        prefixIcon: Icon(Icons.search_rounded, color: accent),
                        suffixIcon: IconButton(
                          icon: Icon(
                            Icons.arrow_forward_rounded,
                            color: accent,
                          ),
                          onPressed: () =>
                              _updateQuery(_controller.text, immediate: true),
                        ),
                        filled: true,
                        fillColor: pageBg.withValues(alpha: .92),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(
                            color: accent.withValues(alpha: .35),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedSurah,
                      isExpanded: true,
                      dropdownColor: palette.toolbar,
                      decoration: InputDecoration(
                        labelText: tr(
                          'تصفية الآيات حسب السورة',
                          'Filter verses by surah',
                        ),
                        labelStyle: TextStyle(color: accent),
                        prefixIcon: Icon(
                          Icons.filter_list_rounded,
                          color: accent,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      items: [
                        DropdownMenuItem<int>(
                          value: 0,
                          child: Text(tr('القرآن كاملًا', 'Entire Quran')),
                        ),
                        for (var number = 1; number <= 114; number++)
                          DropdownMenuItem<int>(
                            value: number,
                            child: Text(
                              '${number.toString().padLeft(3, '0')} - '
                              '${isEnglish ? getSurahNameEnglish(number) : getSurahNameArabic(number)}',
                            ),
                          ),
                      ],
                      onChanged: (surah) {
                        _selectedSurah = surah ?? 0;
                        _updateQuery(_controller.text, immediate: true);
                      },
                    ),
                  ),
                  if (_searched && !_searching)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 3,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '${tr('نتائج الآيات', 'Verse results')}: ${_results.length}',
                          style: TextStyle(color: accent, fontSize: 12),
                        ),
                      ),
                    ),
                  if (_searching)
                    LinearProgressIndicator(
                      minHeight: 2,
                      color: accent,
                      backgroundColor: pageBg,
                    ),
                ],
              ),
            ),
            if (_surahResults.isNotEmpty)
              SliverList.builder(
                itemCount: _surahResults.length,
                itemBuilder: (_, index) {
                  final surah = _surahResults[index];
                  return ListTile(
                    key: ValueKey('surah_search_result_$surah'),
                    leading: _SurahNumberBadge(number: surah),
                    title: Text(_surahName(surah)),
                    subtitle: Text(
                      '${tr('بداية السورة · صفحة', 'Start of surah · page')} ${getPageNumber(surah, 1)}',
                    ),
                    onTap: () => widget.onOpenVerse(surah, 1),
                  );
                },
              ),
            if (!_searching && _results.isEmpty && _surahResults.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    _searched
                        ? tr('لا توجد نتائج مطابقة', 'No matches found')
                        : tr(
                            'ابحث باسم السورة أو بنص آية',
                            'Search by surah name or verse text',
                          ),
                    style: TextStyle(color: textColor.withValues(alpha: .7)),
                  ),
                ),
              ),
            if (!_searching && _results.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 22),
                sliver: SliverList.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: accent.withValues(alpha: .25)),
                  itemBuilder: (context, index) {
                    final result = _results[index];
                    return InkWell(
                      onTap: () => widget.onOpenVerse(result.$1, result.$2),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 4,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _qcfResultText(context, result.$1, result.$2),
                            const SizedBox(height: 9),
                            Text(
                              '${_surahName(result.$1)} · ${tr('الآية', 'Ayah')} ${result.$2} · ${tr('صفحة', 'Page')} ${getPageNumber(result.$1, result.$2)}',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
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
      child: Text(
        '$number',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _MushafPageSliderThumb extends SliderComponentShape {
  const _MushafPageSliderThumb();
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(48, 24);
  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 48, height: 24),
      const Radius.circular(12),
    );
    context.canvas.drawRRect(
      rect,
      Paint()..color = sliderTheme.thumbColor ?? Colors.teal,
    );
  }
}
