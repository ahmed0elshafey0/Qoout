part of '../main.dart';

String _dailyHadithSourceLabel(String source) {
  if (!isEnglish) return source;
  final simpleNumber = RegExp(r'^حديث رقم\s*\(([^)]+)\)$').firstMatch(source.trim());
  if (simpleNumber != null) return 'Hadith No. ${simpleNumber.group(1)}';
  final match = RegExp(r'^(.*?)\s*[—–-]\s*حديث رقم\s*\(([^)]+)\)$').firstMatch(source.trim());
  if (match == null) return tr(source);
  final bookName = tr(match.group(1)!.trim());
  return '$bookName — Hadith No. ${match.group(2)}';
}

String _dailyHadithReference(DailyHadith hadith) {
  final parts = <String>[
    if (hadith.gradeDetails.trim().isNotEmpty) hadith.gradeDetails.trim(),
    if (hadith.source.trim().isNotEmpty) _dailyHadithSourceLabel(hadith.source),
  ];
  return parts.join(' — ');
}

String _dailyHadithScholarLine(
  DailyHadith hadith,
  DailyHadithCommentary commentary,
) {
  if (hadith.scholar.trim().isNotEmpty) {
    return isEnglish ? 'Commentary: ${hadith.scholar}' : 'الشارح: ${hadith.scholar}';
  }
  return commentary.attributionLine(english: isEnglish);
}

Color _dailyHadithMatnColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? appPalette.tone(Color(0xFF9BD7B0))
        : green;

class DailyHadithCard extends StatefulWidget {
  const DailyHadithCard({super.key});

  @override
  State<DailyHadithCard> createState() => _DailyHadithCardState();
}

class _DailyHadithCardState extends State<DailyHadithCard>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin<DailyHadithCard> {
  @override
  bool get wantKeepAlive => true;
  static const _manualSelectionPreferenceKey = 'daily_hadith_manual_selection';

  DateTime _today = DateTime.now();
  Timer? _midnightTimer;
  int? _manualHadithIndex;
  List<DailyHadith> _hadiths = dailyHadiths;

  int get _dateHadithIndex =>
      _today.difference(DateTime(_today.year, 1, 1)).inDays % _hadiths.length;
  int get _currentHadithIndex => _manualHadithIndex ?? _dateHadithIndex;

  Future<void> _loadHadithLibraryPool() async {
    try {
      final loaded = await loadDailyHadiths();
      if (!mounted || loaded.isEmpty) return;
      setState(() {
        _hadiths = loaded;
        if (_manualHadithIndex != null && _manualHadithIndex! >= loaded.length) {
          _manualHadithIndex = null;
        }
      });
      await _restoreManualHadithSelection();
      unawaited(_syncCurrentHadithWidget());
      debugPrint('Qoout daily hadith pool loaded: ${loaded.length} records.');
    } catch (error, stackTrace) {
      debugPrint('Qoout daily hadith pool could not be loaded: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  String _dateStorageKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  DailyHadithCommentary _commentaryForIndex(int index) {
    return dailyHadithCommentary(_hadiths[index].source);
  }

  Future<void> _syncCurrentHadithWidget() async {
    if (_hadiths.isEmpty) return;
    final hadith = _hadiths[_currentHadithIndex];
    final commentary = _commentaryForIndex(_currentHadithIndex);
    final explanation = hadith.lesson.trim().isNotEmpty
        ? hadith.lesson.trim()
        : commentary.explanation;
    await QooutHomeWidgetService.updateDailyHadith(
      text: hadith.text,
      explanation: explanation,
      reference: _dailyHadithReference(hadith),
      grade: tr(hadith.grade),
    );
  }

  Future<void> _restoreManualHadithSelection() async {
    final prefs = await QoootPrefs.instance();
    final saved = prefs.getString(_manualSelectionPreferenceKey);
    if (saved == null) return;

    final parts = saved.split('|');
    final savedDate = parts.isNotEmpty ? parts.first : '';
    final savedIndex = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (savedDate != _dateStorageKey(DateTime.now()) ||
        savedIndex == null ||
        savedIndex < 0 ||
        savedIndex >= _hadiths.length) {
      await prefs.remove(_manualSelectionPreferenceKey);
      return;
    }

    if (!mounted || savedDate != _dateStorageKey(_today)) return;
    setState(() => _manualHadithIndex = savedIndex);
  }

  Future<void> _persistManualHadithSelection(int index) async {
    final prefs = await QoootPrefs.instance();
    // One preference value keeps the selected index and its day together. A
    // selection expires automatically at the next local calendar day.
    await prefs.setString(
      _manualSelectionPreferenceKey,
      '${_dateStorageKey(_today)}|$index',
    );
  }

  void _showNextHadith() {
    final nextIndex = (_currentHadithIndex + 1) % _hadiths.length;
    setState(() => _manualHadithIndex = nextIndex);
    unawaited(_persistManualHadithSelection(nextIndex));
    unawaited(_syncCurrentHadithWidget());
  }

  Future<void> _copyHadith(DailyHadith hadith) async {
    final attribution = hadith.attribution.trim().isNotEmpty
        ? '${hadith.attribution.trim()}\n'
        : '';
    final text =
        '$attribution${hadith.text}\n\n${_dailyHadithReference(hadith)}\n${tr(hadith.grade)}';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('تم نسخ الحديث.', 'Hadith copied.'))),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadHadithLibraryPool());
    _scheduleMidnightRefresh();
  }

  Future<void> _clearManualHadithSelection() async {
    final prefs = await QoootPrefs.instance();
    await prefs.remove(_manualSelectionPreferenceKey);
  }

  void _refreshForCurrentDate() {
    final now = DateTime.now();
    final dateChanged = now.year != _today.year ||
        now.month != _today.month ||
        now.day != _today.day;
    if (!dateChanged || !mounted) return;

    setState(() {
      _today = now;
      _manualHadithIndex = null;
    });
    unawaited(_clearManualHadithSelection());
    _scheduleMidnightRefresh();
    unawaited(_syncCurrentHadithWidget());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshForCurrentDate();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (!mounted) return;
      _refreshForCurrentDate();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  void _showFullHadith(
    DailyHadith hadith,
    DailyHadithCommentary commentary,
    String explanation,
  ) {
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .78,
          minChildSize: .45,
          maxChildSize: .95,
          builder: (context, scrollController) => ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
            children: [
              Center(
                child: Container(
                  width: 42, height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: .35),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(children: [
                Icon(Icons.menu_book_rounded, color: appPalette.icon, size: 25),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('حديث اليوم'),
                  style: TextStyle(color: scheme.onSurface, fontSize: 18, fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 20),
              if (hadith.attribution.trim().isNotEmpty) ...[
                Text(
                  hadith.attribution,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.justify,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 14,
                    height: 1.75,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text('«${hadith.text}»',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(color: _dailyHadithMatnColor(context), fontSize: 20, height: 2.0, fontWeight: FontWeight.w600)),
              const SizedBox(height: 18),
              Text(tr('شرح الحديث', 'Hadith commentary'),
                style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 7),
              Text(explanation,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.start,
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.85, fontSize: 13)),
              const SizedBox(height: 10),
              Text(_dailyHadithScholarLine(hadith, commentary),
                textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
                style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700, fontSize: 11.5, height: 1.6)),
              if (hadith.scholar.isEmpty) ...[
                const SizedBox(height: 4),
                Text(isEnglish ? commentary.referenceEn : commentary.referenceAr,
                  textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
                  style: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: .85), fontSize: 10.5, height: 1.5)),
                const SizedBox(height: 5),
                Text(tr('هذا تلخيص بالمعنى لمباحث الشرح، وليس اقتباسًا حرفيًا.', 'This is a meaning-based summary of the commentary, not a verbatim quotation.'),
                  style: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: .75), fontSize: 10)),
              ],
              if (hadith.narrator.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('${tr('الراوي')}: ${hadith.narrator}',
                  textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, height: 1.7)),
              ],
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.library_books_outlined, color: appPalette.icon, size: 19),
                const SizedBox(width: 8),
                Expanded(child: Text(_dailyHadithReference(hadith),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, height: 1.7))),
                const SizedBox(width: 8),
                _hadithGradeBadge(context, hadith.grade),
                IconButton(
                  tooltip: tr('نسخ الحديث', 'Copy hadith'),
                  onPressed: () => _copyHadith(hadith),
                  icon: Icon(Icons.copy_all_rounded, color: scheme.onSurfaceVariant, size: 18),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hadithGradeBadge(BuildContext context, String grade) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? appPalette.tone(Color(0xFF244B38)) : const Color(0xFFE9F2EC),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(tr(grade), style: TextStyle(
        color: dark ? appPalette.tone(Color(0xFFBCE8CB)) : green,
        fontSize: 11, fontWeight: FontWeight.bold,
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final hadith = _hadiths[_currentHadithIndex];
    final commentary = _commentaryForIndex(_currentHadithIndex);
    final explanation = hadith.lesson.trim().isNotEmpty
        ? hadith.lesson.trim()
        : commentary.explanation;
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _showFullHadith(hadith, commentary, explanation),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: dark ? .18 : .28), width: .6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .10 : .035),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: dark ? appPalette.tone(Color(0xFF263C30)) : const Color(0xFFE9F2EC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.menu_book_rounded,
                    color: appPalette.icon, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('حديث اليوم'), style: TextStyle(
                      color: scheme.onSurface, fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(tr('من هدي النبي ﷺ'), style: TextStyle(
                      color: scheme.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                )),
                IconButton(
                  tooltip: tr('حديث آخر', 'Another hadith'),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                  padding: EdgeInsets.zero,
                  onPressed: _showNextHadith,
                  icon: Icon(Icons.refresh_rounded, color: appPalette.icon, size: 23),
                ),
              ]),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text('«${hadith.text}»',
                  key: ValueKey('daily_hadith_text_$_currentHadithIndex'),
                  textDirection: TextDirection.rtl,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.justify,
                  style: TextStyle(
                    color: _dailyHadithMatnColor(context),
                    fontSize: 14,
                    height: 1.65,
                    fontWeight: FontWeight.w600,
                  )),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: isEnglish ? Alignment.centerLeft : Alignment.centerRight,
                child: Text(tr('شرح الحديث', 'Hadith commentary'),
                  style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w800, fontSize: 11)),
              ),
              const SizedBox(height: 3),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  explanation,
                  key: ValueKey('daily_hadith_explanation_$_currentHadithIndex'),
                  textDirection: TextDirection.rtl,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.justify,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5, height: 1.55),
                ),
              ),
              const SizedBox(height: 4),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Align(
                  key: ValueKey('daily_hadith_scholar_$_currentHadithIndex'),
                  alignment: isEnglish ? Alignment.centerLeft : Alignment.centerRight,
                  child: Text(
                    _dailyHadithScholarLine(hadith, commentary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
                    style: TextStyle(color: scheme.primary, fontSize: 9.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Row(children: [
                  Icon(Icons.library_books_outlined, size: 15, color: appPalette.icon),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_dailyHadithReference(hadith),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10.5))),
                ])),
                const SizedBox(width: 6),
                _hadithGradeBadge(context, hadith.grade),
                IconButton(
                  tooltip: tr('نسخ الحديث', 'Copy hadith'),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  onPressed: () => _copyHadith(hadith),
                  icon: Icon(Icons.copy_all_rounded, size: 16, color: scheme.onSurfaceVariant),
                ),
                Icon(Icons.open_in_full_rounded, size: 14, color: scheme.onSurfaceVariant),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
