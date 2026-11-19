part of '../quran_home_page.dart';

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
    final surahs = List<int>.generate(114, (index) => index + 1).where((
      number,
    ) {
      if (_filter.isEmpty) return true;
      return getSurahNameArabic(
            number,
          ).toLowerCase().contains(_filter.toLowerCase()) ||
          getSurahNameEnglish(
            number,
          ).toLowerCase().contains(_filter.toLowerCase()) ||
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
          title: Text(
            '${tr('الجزء', 'Juz')} ${index + 1}',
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
  int _selectedSurah = 0; // 0 = entire Quran.

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _searched = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    try {
      // qcf_quran.normalise removes tashkeel and unifies hamza/alif forms.
      final response = searchWords(normalise(query));
      final items = (response['result'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => (
              (item['suraNumber'] as num).toInt(),
              (item['verseNumber'] as num).toInt(),
            ),
          )
          .where((verse) => _selectedSurah == 0 || verse.$1 == _selectedSurah)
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
    final fontSize = (getFontSize(page, context) * .82)
        .clamp(17.0, 30.0)
        .toDouble();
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
    final palette = QuranReaderPalette(pageBg == const Color(0xFF19191B));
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
        textSelectionTheme: TextSelectionThemeData(cursorColor: accent,
          selectionColor: accent.withValues(alpha: .25), selectionHandleColor: accent),
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: accent,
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
                cursorColor: accent,
                controller: _controller,
                textDirection: TextDirection.rtl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                style: TextStyle(color: textColor),
                decoration: InputDecoration(
                  hintText: tr(
                    'اكتب كلمة أو جزءًا من آية...',
                    'Enter a word or phrase...',
                  ),
                  hintStyle: TextStyle(color: textColor.withValues(alpha: .55)),
                  prefixIcon: Icon(Icons.search_rounded, color: accent),
                  suffixIcon: IconButton(
                    icon: Icon(Icons.arrow_forward_rounded, color: accent),
                    onPressed: _search,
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
                value: _selectedSurah,
                isExpanded: true,
                dropdownColor: palette.toolbar,
                decoration: InputDecoration(
                  labelText: tr('تصفية البحث حسب السورة', 'Filter by surah'),
                  labelStyle: TextStyle(color: accent),
                  prefixIcon: Icon(Icons.filter_list_rounded, color: accent),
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
                      child: Text('${number.toString().padLeft(3, '0')} - '
                          '${isEnglish ? getSurahNameEnglish(number) : getSurahNameArabic(number)}'),
                    ),
                ],
                onChanged: (surah) {
                  setState(() => _selectedSurah = surah ?? 0);
                  if (_searched && _controller.text.trim().isNotEmpty) {
                    _search();
                  }
                },
              ),
            ),
            if (_searched && !_searching)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${tr('عدد النتائج', 'Results')}: ${_results.length}',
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
            Expanded(
              child: !_searched
                  ? Center(
                      child: Text(
                        tr(
                          'ابحث عن كلمة في آيات القرآن الكريم',
                          'Search for a word in the Quran',
                        ),
                        style: TextStyle(
                          color: textColor.withValues(alpha: .7),
                        ),
                      ),
                    )
                  : _results.isEmpty
                  ? Center(
                      child: Text(
                        tr('لا توجد نتائج مطابقة', 'No matching verses found'),
                        style: TextStyle(
                          color: textColor.withValues(alpha: .7),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 22),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: accent.withValues(alpha: .25),
                      ),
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
  void paint(PaintingContext context, Offset center, {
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
    final rect = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: 48, height: 24), const Radius.circular(12));
    context.canvas.drawRRect(rect, Paint()..color = sliderTheme.thumbColor ?? Colors.teal);
  }
}
