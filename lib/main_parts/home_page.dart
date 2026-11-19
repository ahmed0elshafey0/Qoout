part of '../main.dart';

class _DailyDhikrQuote {
  final String ar;
  final String en;
  final String sourceAr;
  final String sourceEn;
  const _DailyDhikrQuote(this.ar, this.en, this.sourceAr, this.sourceEn);
}

const List<_DailyDhikrQuote> _dailyDhikrQuotes = [
  _DailyDhikrQuote('فَاذْكُرُونِي أَذْكُرْكُمْ', 'So remember Me; I will remember you.', 'البقرة: 152', 'Al-Baqarah 2:152'),
  _DailyDhikrQuote('أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ', 'Surely in the remembrance of Allah do hearts find comfort.', 'الرعد: 28', 'Ar-Ra’d 13:28'),
  _DailyDhikrQuote('وَاذْكُرُوا اللَّهَ كَثِيرًا لَعَلَّكُمْ تُفْلِحُونَ', 'Remember Allah often so that you may succeed.', 'الجمعة: 10', 'Al-Jumu‘ah 62:10'),
  _DailyDhikrQuote('وَالذَّاكِرِينَ اللَّهَ كَثِيرًا وَالذَّاكِرَاتِ أَعَدَّ اللَّهُ لَهُم مَّغْفِرَةً وَأَجْرًا عَظِيمًا', 'For men and women who remember Allah often, He has prepared forgiveness and a great reward.', 'الأحزاب: 35', 'Al-Ahzab 33:35'),
  _DailyDhikrQuote('وَسَبِّحُوهُ بُكْرَةً وَأَصِيلًا', 'Glorify Him morning and evening.', 'الأحزاب: 42', 'Al-Ahzab 33:42'),
  _DailyDhikrQuote('وَاذْكُر رَّبَّكَ كَثِيرًا وَسَبِّحْ بِالْعَشِيِّ وَالْإِبْكَارِ', 'Remember your Lord often and glorify Him morning and evening.', 'آل عمران: 41', 'Aal Imran 3:41'),
  _DailyDhikrQuote('مَثَلُ الَّذِي يَذْكُرُ رَبَّهُ وَالَّذِي لَا يَذْكُرُ رَبَّهُ مَثَلُ الْحَيِّ وَالْمَيِّتِ', 'The one who remembers his Lord and the one who does not are like the living and the dead.', 'صحيح البخاري', 'Sahih al-Bukhari'),
  _DailyDhikrQuote('سَبَقَ الْمُفَرِّدُونَ', 'The devoted ones have gone ahead.', 'صحيح مسلم · في فضل الإكثار من ذكر الله', 'Sahih Muslim · On abundant remembrance'),
  _DailyDhikrQuote('كَلِمَتَانِ خَفِيفَتَانِ عَلَى اللِّسَانِ، ثَقِيلَتَانِ فِي الْمِيزَانِ', 'Two phrases are light on the tongue and heavy on the scales.', 'متفق عليه', 'Agreed upon'),
  _DailyDhikrQuote('لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ', 'There is no power and no might except through Allah.', 'كنز من كنوز الجنة · متفق عليه', 'A treasure of Paradise · Agreed upon'),
  _DailyDhikrQuote('فَسَبِّحْ بِحَمْدِ رَبِّكَ وَكُن مِّنَ السَّاجِدِينَ', 'Glorify your Lord with praise and be among those who prostrate.', 'الحجر: 98', 'Al-Hijr 15:98'),
  _DailyDhikrQuote('وَسَبِّحْهُ لَيْلًا طَوِيلًا', 'Glorify Him through a long part of the night.', 'الإنسان: 26', 'Al-Insan 76:26'),
];

_DailyDhikrQuote _todayDhikrQuote() {
  final today = DateUtils.dateOnly(DateTime.now());
  final index = today.difference(DateTime(2024, 1, 1)).inDays % _dailyDhikrQuotes.length;
  return _dailyDhikrQuotes[index < 0 ? index + _dailyDhikrQuotes.length : index];
}


class _DailyDhikrPromptWidget extends StatefulWidget {
  const _DailyDhikrPromptWidget();
  @override
  State<_DailyDhikrPromptWidget> createState() => _DailyDhikrPromptWidgetState();
}

class _DailyDhikrPromptWidgetState extends State<_DailyDhikrPromptWidget> with WidgetsBindingObserver {
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _scheduleMidnightRefresh();
    }
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleMidnightRefresh();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quote = _todayDhikrQuote();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(homeAsciiDigits(isEnglish ? quote.en : quote.ar), style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.4, fontWeight: FontWeight.bold)),
      const SizedBox(height: 3),
      Text(homeAsciiDigits(isEnglish ? quote.sourceEn : quote.sourceAr), style: TextStyle(color: Colors.white.withValues(alpha: .78), fontSize: 11.5, fontWeight: FontWeight.w600)),
    ]);
  }
}

class HomePage extends StatefulWidget {
  final ValueChanged<int> onNavigate;
  const HomePage({super.key, required this.onNavigate});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Timer? _widgetMidnightTimer;
  Future<List<DailyHadith>>? _widgetHadithPool;
  List<String> _homeOrder = List<String>.of(HomeLayoutPreferences.defaultOrder);
  Set<String> _hiddenHomeSections = <String>{};

  Future<void> _loadHomeLayout() async {
    try {
      final layout = await HomeLayoutPreferences.load();
      if (!mounted) return;
      setState(() {
        _homeOrder = layout.order;
        _hiddenHomeSections = layout.hidden;
      });
    } catch (error) {
      debugPrint('Could not read Qoout home layout: $error');
    }
  }

  Future<void> _saveHomeLayout(List<String> order, Set<String> hidden) async {
    try {
      await HomeLayoutPreferences.save(order, hidden);
    } catch (error) {
      debugPrint('Could not save Qoout home layout: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('تعذر حفظ ترتيب الرئيسية', 'Could not save home layout')),
        ));
      }
    }
  }

  String _sectionTitle(String id) {
    switch (id) {
      case 'hadith': return tr('حديث اليوم', 'Daily hadith');
      case 'library': return tr('المكتبة', 'Library');
      case 'dua': return tr('الأدعية', 'Supplications');
      case 'asma': return tr('أسماء الله الحسنى', 'Names of Allah');
      case 'tools': return tr('أدوات تهمك', 'Useful tools');
      default: return id;
    }
  }

  IconData _sectionIcon(String id) {
    switch (id) {
      case 'hadith': return Icons.book_outlined;
      case 'library': return Icons.library_books_outlined;
      case 'dua': return Icons.volunteer_activism_outlined;
      case 'asma': return Icons.auto_awesome_outlined;
      case 'tools': return Icons.grid_view_rounded;
      default: return Icons.widgets_outlined;
    }
  }

  void _showHomeLayoutEditor() {
    final draftOrder = List<String>.of(_homeOrder);
    final draftHidden = Set<String>.of(_hiddenHomeSections);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('تخصيص الصفحة الرئيسية', 'Customize home'),
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text(tr('اسحب لترتيب الأقسام، وأخفِ ما لا تحتاجه. ملخص اليوم واختصارا القرآن والأذكار ثابتة بالأعلى.',
                      'Drag to reorder sections or hide them. Today’s summary and Quran/Dhikr shortcuts always stay at the top.'),
                  style: TextStyle(fontSize: 12, height: 1.5, color: Theme.of(sheetContext).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 10),
              SizedBox(
                height: 272,
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: draftOrder.length,
                  onReorder: (oldIndex, newIndex) => updateSheet(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final moved = draftOrder.removeAt(oldIndex);
                    draftOrder.insert(newIndex, moved);
                  }),
                  itemBuilder: (context, index) {
                    final section = draftOrder[index];
                    return ListTile(
                      key: ValueKey<String>('home_layout_$section'),
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: ReorderableDragStartListener(
                        index: index,
                        child: const Icon(Icons.drag_handle_rounded, size: 23),
                      ),
                      title: Row(children: [
                        Icon(_sectionIcon(section), color: appPalette.icon, size: 19),
                        const SizedBox(width: 9),
                        Expanded(child: Text(_sectionTitle(section),
                            style: const TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                      subtitle: Text(draftHidden.contains(section)
                          ? tr('مخفي', 'Hidden') : tr('ظاهر', 'Visible')),
                      trailing: Switch.adaptive(
                        value: !draftHidden.contains(section),
                        onChanged: (visible) => updateSheet(() {
                          if (visible) {
                            draftHidden.remove(section);
                          } else {
                            draftHidden.add(section);
                          }
                        }),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                TextButton.icon(
                  onPressed: () => updateSheet(() {
                    draftOrder..clear()..addAll(HomeLayoutPreferences.defaultOrder);
                    draftHidden.clear();
                  }),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(tr('استعادة الافتراضي', 'Reset')),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _homeOrder = List<String>.of(draftOrder);
                      _hiddenHomeSections = Set<String>.of(draftHidden);
                    });
                    Navigator.of(sheetContext).pop();
                    unawaited(_saveHomeLayout(_homeOrder, _hiddenHomeSections));
                  },
                  child: Text(tr('حفظ', 'Save')),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadHomeLayout());
    appDailyDhikrCount.addListener(_queueWidgetRefresh);
    appPrayerCoordinates.addListener(_queueWidgetRefresh);
    appLanguage.addListener(_queueWidgetRefresh);
    PrayerTimeAdjustments.offsets.addListener(_queueWidgetRefresh);
    PrayerTimeAdjustments.globalOffsetMinutes.addListener(_queueWidgetRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncHomeWidgets());
    _scheduleWidgetMidnightRefresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appDailyDhikrCount.removeListener(_queueWidgetRefresh);
    appPrayerCoordinates.removeListener(_queueWidgetRefresh);
    appLanguage.removeListener(_queueWidgetRefresh);
    PrayerTimeAdjustments.offsets.removeListener(_queueWidgetRefresh);
    PrayerTimeAdjustments.globalOffsetMinutes.removeListener(_queueWidgetRefresh);
    _widgetMidnightTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _queueWidgetRefresh();
  }

  void _queueWidgetRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_syncHomeWidgets());
    });
  }

  void _scheduleWidgetMidnightRefresh() {
    _widgetMidnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _widgetMidnightTimer = Timer(nextMidnight.difference(now), () {
      if (!mounted) return;
      _queueWidgetRefresh();
      _scheduleWidgetMidnightRefresh();
    });
  }

  String _widgetTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final displayHour = hour.toString().padLeft(2, '0');
    if (isEnglish) return '$displayHour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
    return '$displayHour:$minute ${time.hour < 12 ? 'ص' : 'م'}';
  }

  String _widgetDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _syncDailyHadithWidget(SharedPreferences prefs) async {
    try {
      // Do not depend on DailyHadithCard being visible in the scrolling list.
      // ListView builds distant cards lazily, so the launcher widget must load
      // the same daily record independently from the supplied local JSON.
      _widgetHadithPool ??= loadDailyHadiths();
      final hadiths = await _widgetHadithPool!;
      if (hadiths.isEmpty) return;

      final today = DateTime.now();
      final savedSelection = prefs.getString('daily_hadith_manual_selection');
      int? manualIndex;
      if (savedSelection != null) {
        final parts = savedSelection.split('|');
        if (parts.length == 2 && parts.first == _widgetDateKey(today)) {
          final parsedIndex = int.tryParse(parts[1]);
          if (parsedIndex != null && parsedIndex >= 0 && parsedIndex < hadiths.length) {
            manualIndex = parsedIndex;
          }
        }
      }

      final dayIndex = today.difference(DateTime(today.year, 1, 1)).inDays % hadiths.length;
      final index = manualIndex ?? dayIndex;
      final hadith = hadiths[index];
      final commentary = dailyHadithCommentary(hadith.source);
      final explanation = hadith.lesson.trim().isNotEmpty
          ? hadith.lesson.trim()
          : commentary.explanation;

      await QooutHomeWidgetService.updateDailyHadith(
        text: hadith.text,
        explanation: explanation,
        reference: _dailyHadithReference(hadith),
        grade: tr(hadith.grade),
      );
    } catch (error, stackTrace) {
      debugPrint('Qoout daily hadith widget sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      // Allow a later resume/rebuild to retry if the asset could not be read.
      _widgetHadithPool = null;
    }
  }

  Future<void> _syncHomeWidgets() async {
    try {
      final prefs = await QoootPrefs.instance();
      final now = DateTime.now();
      final quote = _todayDhikrQuote();

      var coordinates = appPrayerCoordinates.value;
      // Read the persisted coordinates as a safety net. It avoids rendering
      // an empty prayer widget if the notifier has not been hydrated yet.
      if (coordinates == null) {
        final latitude = prefs.getDouble('prayer_latitude');
        final longitude = prefs.getDouble('prayer_longitude');
        if (latitude != null && longitude != null) {
          coordinates = (latitude: latitude, longitude: longitude);
          appPrayerCoordinates.value = coordinates;
        }
      }

      var nextPrayer = isEnglish ? 'Location not set' : 'الموقع غير محدد';
      String fajr = '—', dhuhr = '—', asr = '—', maghrib = '—', isha = '—';

      if (coordinates != null) {
        try {
          final coords = Coordinates(coordinates.latitude, coordinates.longitude);
          final params = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
          final today = PrayerTimes(coords, DateComponents.from(now), params);
          final prayers = <(String, DateTime)>[
            (tr('الفجر', 'Fajr'), PrayerTimeAdjustments.apply(today.fajr, 'fajr')),
            (tr('الظهر', 'Dhuhr'), PrayerTimeAdjustments.apply(today.dhuhr, 'dhuhr')),
            (tr('العصر', 'Asr'), PrayerTimeAdjustments.apply(today.asr, 'asr')),
            (tr('المغرب', 'Maghrib'), PrayerTimeAdjustments.apply(today.maghrib, 'maghrib')),
            (tr('العشاء', 'Isha'), PrayerTimeAdjustments.apply(today.isha, 'isha')),
          ];
          fajr = _widgetTime(prayers[0].$2);
          dhuhr = _widgetTime(prayers[1].$2);
          asr = _widgetTime(prayers[2].$2);
          maghrib = _widgetTime(prayers[3].$2);
          isha = _widgetTime(prayers[4].$2);

          (String, DateTime)? next;
          for (final prayer in prayers) {
            if (prayer.$2.isAfter(now)) {
              next = prayer;
              break;
            }
          }
          if (next == null) {
            final tomorrow = PrayerTimes(
              coords,
              DateComponents.from(now.add(const Duration(days: 1))),
              params,
            );
            next = (tr('الفجر', 'Fajr'), PrayerTimeAdjustments.apply(tomorrow.fajr, 'fajr'));
          }
          nextPrayer = '${next.$1} · ${_widgetTime(next.$2)}';
        } catch (error) {
          debugPrint('Qoout prayer widget calculation failed: $error');
        }
      }

      final date = _arabicDate(now);
      final hijri = _hijriDate(now);
      await QooutHomeWidgetService.updateDashboard(
        date: date,
        hijriDate: hijri,
        dailyQuote: isEnglish ? quote.en : quote.ar,
        quoteSource: isEnglish ? quote.sourceEn : quote.sourceAr,
        dhikrCount: appDailyDhikrCount.value,
        nextPrayer: nextPrayer,
      );
      await QooutHomeWidgetService.updatePrayerTimes(
        date: date,
        fajr: fajr,
        dhuhr: dhuhr,
        asr: asr,
        maghrib: maghrib,
        isha: isha,
        nextPrayer: nextPrayer,
      );
      await _syncDailyHadithWidget(prefs);
    } catch (error, stackTrace) {
      debugPrint('Qoout home-screen widget sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLanguage,
    builder: (context, _, __) => _buildLocalizedHome(context),
  );

  // Keep this shortcut in sync with the appearance switch in Settings.
  Future<void> _toggleHomeTheme() async {
    final nextDarkMode = !appDarkMode.value;
    appPalette.setDark(nextDarkMode);
    appDarkMode.value = nextDarkMode;
    try {
      final prefs = await QoootPrefs.instance();
      await prefs.setBool('dark_mode', nextDarkMode);
    } catch (error) {
      debugPrint('Could not save Qoout appearance from home: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('تعذر حفظ إعداد المظهر', 'Could not save appearance')),
        ));
      }
    }
  }

  // The same light hairline border used by the Daily Hadith card.
  Border _homeCardBorder(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Border.all(
      color: theme.colorScheme.outlineVariant.withValues(alpha: isDark ? .16 : .24),
      width: 1.2,
    );
  }

  Widget _buildLocalizedHome(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      children: [
        Row(children: [
          const ProfileAvatar(size: 48),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isEnglish ? 'Qoout' : 'قُوت',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface)),
            Text(tr('طمأنينة لقلبك في كل يوم', 'Peace for your heart every day'),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ])),
          IconButton(
            tooltip: tr('تخصيص الرئيسية', 'Customize home'),
            onPressed: _showHomeLayoutEditor,
            icon: Icon(Icons.tune_rounded, color: appPalette.icon),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: appDarkMode,
            builder: (context, dark, _) => IconButton(
              tooltip: dark
                  ? tr('الوضع الداكن — التبديل إلى الفاتح', 'Dark mode — switch to light')
                  : tr('الوضع الفاتح — التبديل إلى الداكن', 'Light mode — switch to dark'),
              onPressed: _toggleHomeTheme,
              icon: Icon(
                dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                color: appPalette.icon,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(17, 15, 17, 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [darkGreen, green],
                begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(23),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const HomeDateLabel(),
            const SizedBox(height: 11),
            const _DailyDhikrPromptWidget(),
            const SizedBox(height: 3),
            Text(tr('اجعل لسانك رطبًا بذكر الله تعالى',
                    'Keep your tongue moist with the remembrance of Allah'),
                style: TextStyle(color: Colors.white.withValues(alpha: .82), fontSize: 12)),
            const SizedBox(height: 12),
            Row(children: [
              DailyDhikrMetric(onTap: () => widget.onNavigate(1)),
              const SizedBox(width: 12),
              const PrayerSummaryMetric(),
            ]),
            const SizedBox(height: 11),
            const DailyDhikrProgress(),
          ]),
        ),
        const SizedBox(height: 13),
        _homeQuickAccessRow(context),
        for (final section in _homeOrder)
          if (!_hiddenHomeSections.contains(section))
            Padding(
              key: ValueKey<String>('dashboard_section_$section'),
              padding: const EdgeInsets.only(top: 13),
              child: _buildHomeSection(context, section),
            ),
      ],
    );
  }

  Widget _homeQuickAccessRow(BuildContext context) => Row(children: [
    Expanded(
      flex: 6,
      child: _homeQuickCard(
        context: context,
        icon: Icons.menu_book_rounded,
        customIcon: QooutAyahIcon(color: appPalette.icon, size: 27),
        title: tr('القرآن الكريم', 'Holy Quran'),
        subtitle: tr('تابع من آخر موضع', 'Continue reading'),
        onTap: () => Navigator.of(context).push<QuranReaderExit>(
            FastPageRoute<QuranReaderExit>(builder: (_) => const QuranHomePage())),
      ),
    ),
    const SizedBox(width: 11),
    Expanded(
      flex: 4,
      child: _homeQuickCard(
        context: context,
        icon: Icons.fingerprint_rounded,
        customIcon: SvgPicture.asset('assets/icons/prayer_beads.svg',
          width: 28, height: 28,
          colorFilter: ColorFilter.mode(appPalette.icon, BlendMode.srcIn)),
        title: tr('الأذكار', 'Adhkar'),
        subtitle: tr('جميع الأذكار', 'All adhkar'),
        onTap: () => widget.onNavigate(1),
      ),
    ),
  ]);

  Widget _homeQuickCard({
    required BuildContext context,
    required IconData icon,
    Widget? customIcon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 111),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: _homeCardBorder(context),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center, children: [
            customIcon ?? Icon(icon, color: appPalette.icon, size: 28),
            const SizedBox(height: 7),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: theme.colorScheme.onSurface,
                    fontSize: 15, fontWeight: FontWeight.w900)),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 11)),
          ]),
        ),
      ),
    );
  }

  Widget _buildHomeSection(BuildContext context, String section) {
    switch (section) {
      case 'hadith':
        return const RepaintBoundary(
          child: DailyHadithCard(key: PageStorageKey<String>('qoout-home-daily-hadith')),
        );
      case 'library': return _hadithLibraryButton(context);
      case 'dua': return const DuaLibraryShortcut();
      case 'asma': return _allahNamesShortcut(context);
      case 'tools': return _homeToolsSection(context);
      default: return const SizedBox.shrink();
    }
  }

  Widget _allahNamesShortcut(BuildContext context) => InkWell(
    onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const AsmaUlHusnaPage())),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: _homeCardBorder(context),
      ),
      child: Row(children: [
        Container(width: 46, height: 46,
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? appPalette.tone(const Color(0xFF263C30)) : const Color(0xFFE9F2EC),
            borderRadius: BorderRadius.circular(14)),
          child: Center(child: QooutAllahNamesIcon(color: appPalette.icon, size: 29))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('أسماء الله الحسنى', 'Names of Allah'),
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface)),
          const SizedBox(height: 4),
          Text(tr('تعرّف على الأسماء ومعانيها', 'Explore the names and their meanings'),
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ])),
        Icon(isEnglish ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
          color: Theme.of(context).colorScheme.onSurfaceVariant),
      ]),
    ),
  );

  Widget _homeToolsSection(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      SectionHeading(title: tr('أدوات تهمك', 'Useful tools'),
          subtitle: tr('كل ما تحتاجه في مكان واحد', 'Everything in one place')),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _smallTool(context, Icons.explore_outlined,
            'اتجاه القبلة', 'تعرّف على اتجاه الكعبة المشرفة', () => openQiblaScreen(context))),
        const SizedBox(width: 12),
        Expanded(child: _smallTool(context, Icons.mosque_outlined,
            'مواقيت الصلاة', 'اطّلع على مواقيت الصلوات', () => widget.onNavigate(3))),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _smallTool(context, Icons.radio_rounded,
            'الراديو الإسلامي', 'استمع إلى الإذاعات مباشر', () =>
                Navigator.push(context, FastPageRoute(builder: (_) => const IslamicRadioPage())))),
        const SizedBox(width: 12),
        Expanded(child: _smallTool(context, Icons.calendar_month_rounded,
            'التقويم الهجري والميلادي', 'تابع التواريخ والأعياد والمناسبات', () =>
                Navigator.push(context, FastPageRoute(builder: (_) => const CalendarPage())))),
      ]),
      const SizedBox(height: 12),
      FeatureCard(
        horizontal: true,
        icon: Icons.account_balance_wallet_outlined,
        title: tr('حاسبة الزكاة', 'Zakat calculator'),
        detail: tr('احسب زكاة أموالك ومدخراتك', 'Calculate zakat on your savings'),
        color: const Color(0xFFF1EEE8),
        iconColor: gold,
        iconSize: 25,
        showIconBackground: false,
        showShadow: false,
        subtleHomeBorder: true,
        onTap: () => Navigator.push(context,
            FastPageRoute(builder: (_) => const ZakatCalculatorPage())),
      ),
    ],
  );

  Widget _hadithLibraryButton(BuildContext context) => InkWell(
    onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const IslamicLibraryPage())),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18), border: _homeCardBorder(context)),
      child: Row(children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF263C30)) : const Color(0xFFE9F2EC), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.library_books_outlined, color: appPalette.icon, size: 25)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(tr('المكتبة', 'Library'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface, fontSize: 15.5)), const SizedBox(height: 4), Text(tr('حمّل كتب الحديث واقرأها دون اتصال'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12, height: 1.35))])),
        Icon(isEnglish ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ]),
    ),
  );

  Widget _smallTool(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) => SizedBox(
    height: 112,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: _homeCardBorder(context),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, color: appPalette.icon, size: 25),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr(title), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface, fontSize: 13)),
                  const SizedBox(height: 3),
                  Text(tr(subtitle), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

}
