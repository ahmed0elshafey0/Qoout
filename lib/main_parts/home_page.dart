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
      Text(isEnglish ? quote.en : quote.ar, style: const TextStyle(color: Colors.white, fontSize: 18, height: 1.55, fontWeight: FontWeight.bold)),
      const SizedBox(height: 5),
      Text(isEnglish ? quote.sourceEn : quote.sourceAr, style: TextStyle(color: Colors.white.withValues(alpha: .78), fontSize: 11.5, fontWeight: FontWeight.w600)),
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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

  Widget _buildLocalizedHome(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dhikrIconBackground = isDark ? const Color(0xFF263C30) : const Color(0xFFE9F2EC);
    final dhikrIconForeground = isDark ? const Color(0xFFD9C49A) : green;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      children: [
        Row(
          children: [
            const ProfileAvatar(size: 50),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(isEnglish ? 'Qoout' : 'قُوت', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
              Text(tr('طمأنينة لقلبك في كل يوم', 'Peace for your heart every day'), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ])),
            IconButton(
              tooltip: tr('إعدادات التنبيهات'),
              onPressed: () => Navigator.push(context, FastPageRoute(builder: (_) => const NotificationSettingsPage())),
              icon: Icon(Icons.notifications_none_rounded, color: Theme.of(context).colorScheme.onSurface),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [darkGreen, green], begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const HomeDateLabel(),
            const SizedBox(height: 18),
            const _DailyDhikrPromptWidget(),
            const SizedBox(height: 6),
            Text(tr('اجعل لسانك رطبًا بذكر الله تعالى'), style: TextStyle(color: Colors.white.withValues(alpha: .82), fontSize: 13)),
            const SizedBox(height: 20),
            Row(children: [
              const DailyDhikrMetric(),
              const SizedBox(width: 24),
              const PrayerSummaryMetric(),
            ]),
            const SizedBox(height: 16),
            const DailyDhikrProgress(),
          ]),
        ),
        const SizedBox(height: 20),
        const RepaintBoundary(child: DailyHadithCard(key: PageStorageKey<String>('qoout-home-daily-hadith'))),
        const SizedBox(height: 14),
        _quranLibraryButton(context),
        const SizedBox(height: 14),
        _hadithLibraryButton(context),
        const SizedBox(height: 12),
        const DuaLibraryShortcut(),
        const SizedBox(height: 25),
        SectionHeading(title: tr('ابدأ يومك بالذكر'), subtitle: tr('اختر القسم الذي ترغب في البدء به')),
        const SizedBox(height: 13),
        LayoutBuilder(
          builder: (context, constraints) {
            final sharedCardHeight = _featureGridExtent(context, constraints.maxWidth);
            return GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              // All four cards share the measured height of the tallest card.
              // The height follows the selected app text scale and language.
              mainAxisExtent: sharedCardHeight,
              children: [
                FeatureCard(icon: Icons.wb_sunny_outlined, title: tr('أذكار الصباح'), detail: tr('ابدأ يومك بذكر الله تعالى'), color: const Color(0xFFE9F2EC), iconBackgroundColor: dhikrIconBackground, iconColor: dhikrIconForeground, onTap: () => _open(context, 'أذكار الصباح')),
                FeatureCard(icon: Icons.nightlight_outlined, title: tr('أذكار المساء'), detail: tr('اختم يومك بالذكر والسكينة'), color: const Color(0xFFE9F2EC), iconBackgroundColor: dhikrIconBackground, iconColor: dhikrIconForeground, onTap: () => _open(context, 'أذكار المساء')),
                FeatureCard(icon: Icons.auto_stories_outlined, title: tr('أذكار من السنة'), detail: tr('أذكار مأثورة عن النبي ﷺ'), color: const Color(0xFFE9F2EC), iconBackgroundColor: dhikrIconBackground, iconColor: dhikrIconForeground, onTap: () => _open(context, 'أذكار من السنة')),
                FeatureCard(icon: Icons.mosque_outlined, title: tr('أذكار وأدعية بعد الصلاة'), detail: tr('ورد ما بعد الصلاة ويتجدد عند الأذان التالي'), color: const Color(0xFFE9F2EC), iconBackgroundColor: dhikrIconBackground, iconColor: dhikrIconForeground, onTap: () => _open(context, 'أذكار وأدعية بعد الصلاة')),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        FeatureCard(
          horizontal: true,
          icon: Icons.edit_note_rounded,
          title: tr('أذكاري الخاصة'),
          detail: tr('أضف أذكارك المفضلة'),
          color: const Color(0xFFE9F2EC),
          iconBackgroundColor: dhikrIconBackground,
          iconColor: dhikrIconForeground,
          onTap: () => _open(context, 'أذكاري الخاصة'),
        ),
        const SizedBox(height: 24),
        SectionHeading(title: tr('أدوات تهمك'), subtitle: tr('كل ما تحتاجه في مكان واحد')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _smallTool(context, Icons.explore_outlined, 'اتجاه القبلة', 'تعرّف على اتجاه الكعبة المشرفة', () => widget.onNavigate(2))),
          const SizedBox(width: 12),
          Expanded(child: _smallTool(context, Icons.mosque_outlined, 'مواقيت الصلاة', 'اطّلع على مواقيت الصلوات', () => widget.onNavigate(3))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _smallTool(context, Icons.format_list_numbered_rounded, 'أسماء الله الحسنى', 'تعرّف على الأسماء ومعانيها', () => Navigator.push(context, FastPageRoute(builder: (_) => const AsmaUlHusnaPage())))),
          const SizedBox(width: 12),
          Expanded(child: _smallTool(context, Icons.calendar_month_rounded, 'التقويم الهجري والميلادي', 'تابع التواريخ والأعياد والمناسبات', () => Navigator.push(context, FastPageRoute(builder: (_) => const CalendarPage())))),
        ]),
        const SizedBox(height: 12),
        FeatureCard(
          horizontal: true,
          icon: Icons.account_balance_wallet_outlined,
          title: tr('حاسبة الزكاة'),
          detail: tr('احسب زكاة أموالك ومدخراتك'),
          color: const Color(0xFFF1EEE8),
          iconColor: gold,
          iconSize: 25,
          showIconBackground: false,
          showShadow: false,
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const ZakatCalculatorPage())),
        ),
        const SizedBox(height: 12),
        FeatureCard(
          horizontal: true,
          icon: Icons.menu_book_rounded,
          title: tr('الختمة'),
          detail: tr('تابع تقدمك في قراءة القرآن الكريم'),
          color: const Color(0xFFF1EEE8),
          iconColor: gold,
          iconSize: 25,
          showIconBackground: false,
          showShadow: false,
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const KhatmaPage())),
        ),
      ],
    );
  }

  double _featureGridExtent(BuildContext context, double availableWidth) {
    const cardGap = 12.0;
    const horizontalPadding = 13.0;
    final cardWidth = (availableWidth - cardGap) / 2;
    final textWidth = (cardWidth - horizontalPadding * 2).clamp(80.0, 1000.0).toDouble();
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    const titleStyle = TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, height: 1.2);
    const detailStyle = TextStyle(fontSize: 12, height: 1.3);
    const content = <(String, String)>[
      ('أذكار الصباح', 'ابدأ يومك بذكر الله تعالى'),
      ('أذكار المساء', 'اختم يومك بالذكر والسكينة'),
      ('أذكار من السنة', 'أذكار مأثورة عن النبي ﷺ'),
      ('أذكار وأدعية بعد الصلاة', 'ورد ما بعد الصلاة ويتجدد عند الأذان التالي'),
    ];
    var tallestContent = 0.0;
    for (final item in content) {
      final titlePainter = TextPainter(
        text: TextSpan(text: tr(item.$1), style: titleStyle),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: textWidth);
      final detailPainter = TextPainter(
        text: TextSpan(text: tr(item.$2), style: detailStyle),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: textWidth);
      final requiredHeight = 48 + 10 + titlePainter.height + 5 + detailPainter.height;
      if (requiredHeight > tallestContent) tallestContent = requiredHeight;
    }
    // 26px vertical card padding plus content. A tiny safety allowance avoids
    // fractional-pixel overflow on devices with non-integer display scaling.
    return (tallestContent + 28).ceilToDouble();
  }

  Widget _quranLibraryButton(BuildContext context) => InkWell(
    onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const QuranHomePage())),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .45), width: .7),
      ),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF263C30) : const Color(0xFFE9F2EC),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.auto_stories_outlined,
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFFD9C49A)
                : green,
            size: 25,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('القرآن الكريم', 'The Holy Quran'), maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface, fontSize: 15.5)),
          const SizedBox(height: 4),
          Text(tr('تابع القراءة من آخر موضع وصلت إليه', 'Continue reading from your last position'), maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12, height: 1.35)),
        ])),
        Icon(isEnglish ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ]),
    ),
  );

  Widget _hadithLibraryButton(BuildContext context) => InkWell(
    onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const HadithLibraryPage())),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .45), width: .7)),
      child: Row(children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF263C30) : const Color(0xFFE9F2EC), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.menu_book_rounded, color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFFD9C49A) : green, size: 25)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(tr('الكتب', 'Books'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface, fontSize: 15.5)), const SizedBox(height: 4), Text(tr('حمّل كتب الحديث واقرأها دون اتصال'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12, height: 1.35))])),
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
          border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .45), width: .7),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, color: gold, size: 25),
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

  void _open(BuildContext context, String title) => openDhikrCollection(context, title);
}
