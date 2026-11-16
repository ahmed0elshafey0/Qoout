part of '../main.dart';

String _arabicDate(DateTime date) {
  if (isEnglish) {
    const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}, ${date.year}';
  }
  const weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  const months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
  return '${weekdays[date.weekday - 1]}، ${date.day} ${months[date.month - 1]} ${date.year}';
}

String _hijriDate(DateTime date) {
  const hijriMonthsAr = ['محرّم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوّال', 'ذو القعدة', 'ذو الحجة'];
  const hijriMonthsEn = ['Muharram', 'Safar', 'Rabi al-Awwal', 'Rabi al-Thani', 'Jumada al-Awwal', 'Jumada al-Thani', 'Rajab', 'Sha’ban', 'Ramadan', 'Shawwal', 'Dhu al-Qi’dah', 'Dhu al-Hijjah'];
  final hijri = HijriCalendar.fromDate(DateTime(date.year, date.month, date.day));
  final monthName = (isEnglish ? hijriMonthsEn : hijriMonthsAr)[hijri.hMonth - 1];
  return isEnglish ? '${hijri.hDay} $monthName ${hijri.hYear} AH' : '${hijri.hDay} $monthName ${hijri.hYear} هـ';
}

Color _dhikrProgressColor(double progress) {
  if (progress <= 1 / 3) return const Color(0xFFD64545);
  if (progress <= 2 / 3) return appPalette.cyan ? const Color(0xFFE58A2D) : gold;
  return appPalette.cyan ? appPalette.icon : green;
}


class HomeDateLabel extends StatefulWidget {
  const HomeDateLabel({super.key});

  @override
  State<HomeDateLabel> createState() => _HomeDateLabelState();
}

class _HomeDateLabelState extends State<HomeDateLabel> {
  DateTime _now = DateTime.now();
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    _scheduleMidnightRefresh();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () async {
      if (!mounted) return;
      final currentDate = DateTime.now();
      final prefs = await QoootPrefs.instance();
      if (!mounted) return;
      setState(() => _now = currentDate);
      appDailyDhikrCount.value = prefs.getInt(_dailyDhikrKey(currentDate)) ?? 0;
      _scheduleMidnightRefresh();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.wb_sunny_outlined, color: Color(0xFFE8D7B8), size: 19),
      const SizedBox(width: 8),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_arabicDate(_now), style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 12)),
          const SizedBox(height: 4),
          Row(children: [
            Icon(Icons.nightlight_round, color: Colors.white.withValues(alpha: .82), size: 14),
            const SizedBox(width: 5),
            Flexible(child: Text(_hijriDate(_now), overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 12))),
          ]),
        ],
      )),
    ],
  );
}

String _dateStamp(DateTime date) => '${date.year}_${date.month}_${date.day}';

String _afterPrayerCycleStamp(SharedPreferences prefs, DateTime now) {
  final latitude = prefs.getDouble('prayer_latitude');
  final longitude = prefs.getDouble('prayer_longitude');
  if (latitude == null || longitude == null) {
    return 'no_location_${_dateStamp(now)}';
  }

  final coordinates = Coordinates(latitude, longitude);
  final parameters = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
  final offsets = PrayerTimeAdjustments.read(prefs);
  DateTime? latestAdhan;
  String? latestPrayer;
  for (var offset = 1; offset >= 0; offset--) {
    final date = DateTime(now.year, now.month, now.day).subtract(Duration(days: offset));
    final times = PrayerTimes(coordinates, DateComponents.from(date), parameters);
    final prayers = <(String, DateTime)>[
      ('fajr', PrayerTimeAdjustments.apply(times.fajr, 'fajr', offsets)),
      ('dhuhr', PrayerTimeAdjustments.apply(times.dhuhr, 'dhuhr', offsets)),
      ('asr', PrayerTimeAdjustments.apply(times.asr, 'asr', offsets)),
      ('maghrib', PrayerTimeAdjustments.apply(times.maghrib, 'maghrib', offsets)),
      ('isha', PrayerTimeAdjustments.apply(times.isha, 'isha', offsets)),
    ];
    for (final prayer in prayers) {
      if (!prayer.$2.isAfter(now) &&
          (latestAdhan == null || prayer.$2.isAfter(latestAdhan))) {
        latestAdhan = prayer.$2;
        latestPrayer = prayer.$1;
      }
    }
  }
  if (latestAdhan == null || latestPrayer == null) {
    return 'no_adhan_${_dateStamp(now)}';
  }
  return '${_dateStamp(latestAdhan)}_$latestPrayer';
}

String _dailyDhikrKey(DateTime date) => 'dhikr_daily_count_${_dateStamp(date)}';

class DailyDhikrMetric extends StatelessWidget {
  const DailyDhikrMetric({super.key});

  @override
  Widget build(BuildContext context) => Expanded(
        child: ValueListenableBuilder<int>(
          valueListenable: appDailyDhikrCount,
          builder: (context, count, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('أذكار اليوم'),
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: .72),
                      fontSize: 11)),
              const SizedBox(height: 5),
              Text('$count / 30',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
            ],
          ),
        ),
      );
}

class DailyDhikrProgress extends StatelessWidget {
  const DailyDhikrProgress({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: appDailyDhikrCount,
        builder: (context, count, _) => ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: (count / 30).clamp(0.0, 1.0).toDouble(),
            minHeight: 7,
            backgroundColor: Colors.white.withValues(alpha: .2),
            color: const Color(0xFFE7D3AD),
          ),
        ),
      );
}

class PrayerSummaryMetric extends StatefulWidget {
  const PrayerSummaryMetric({super.key});

  @override
  State<PrayerSummaryMetric> createState() => _PrayerSummaryMetricState();
}

class _PrayerSummaryMetricState extends State<PrayerSummaryMetric> {
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    AppTicker.instance.addListener(_onTick);
  }

  // The shared ticker fires every 30 s; this label only changes per minute.
  void _onTick(DateTime now) {
    if (!mounted) return;
    if (now.minute == _now.minute &&
        now.hour == _now.hour &&
        now.day == _now.day) {
      return;
    }
    setState(() => _now = now);
  }

  @override
  void dispose() {
    AppTicker.instance.removeListener(_onTick);
    super.dispose();
  }

  String _nextPrayerLabel(({double latitude, double longitude})? coordinates) {
    if (coordinates == null) return isEnglish ? 'Not set' : 'غير محددة';

    final coords = Coordinates(coordinates.latitude, coordinates.longitude);
    final params = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
    final today = PrayerTimes(coords, DateComponents.from(_now), params);
    final prayers = <(String, DateTime)>[
      (tr('الفجر'), PrayerTimeAdjustments.apply(today.fajr, 'fajr')),
      (_now.weekday == DateTime.friday ? tr('الجمعة', 'Friday') : tr('الظهر'), PrayerTimeAdjustments.apply(today.dhuhr, 'dhuhr')),
      (tr('العصر'), PrayerTimeAdjustments.apply(today.asr, 'asr')),
      (tr('المغرب'), PrayerTimeAdjustments.apply(today.maghrib, 'maghrib')),
      (tr('العشاء'), PrayerTimeAdjustments.apply(today.isha, 'isha')),
    ];
    (String, DateTime)? next;
    for (final prayer in prayers) {
      if (prayer.$2.isAfter(_now)) {
        next = prayer;
        break;
      }
    }
    next ??= (
      tr('الفجر'),
      PrayerTimeAdjustments.apply(
        PrayerTimes(
          coords,
          DateComponents.from(_now.add(const Duration(days: 1))),
          params,
        ).fajr,
        'fajr',
      ),
    );
    final time = next.$2;
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final formattedHour = hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    final period = isEnglish ? (time.hour < 12 ? 'AM' : 'PM') : (time.hour < 12 ? 'ص' : 'م');
    return '${next.$1} · $formattedHour:$minute $period';
  }

  @override
  Widget build(BuildContext context) => Expanded(
        child: AnimatedBuilder(
          animation: PrayerTimeAdjustments.offsets,
          builder: (context, _) => ValueListenableBuilder<({double latitude, double longitude})?>(
            valueListenable: appPrayerCoordinates,
            builder: (context, coordinates, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('الصلاة القادمة'),
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: .72),
                        fontSize: 11)),
                const SizedBox(height: 5),
                Text(_nextPrayerLabel(coordinates),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
              ],
            ),
          ),
        ),
      );
}

class SectionHeading extends StatelessWidget {
  final String title, subtitle;
  const SectionHeading({super.key, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface)),
    const SizedBox(height: 4), Text(subtitle, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
  ]);
}

class FeatureCard extends StatelessWidget {
  final IconData icon; final String title, detail; final Color color; final VoidCallback onTap; final bool horizontal;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final bool showIconBackground;
  final double iconSize;
  final bool showShadow;
  const FeatureCard({super.key, required this.icon, required this.title, required this.detail, required this.color, required this.onTap, this.horizontal = false, this.iconColor, this.iconBackgroundColor, this.showIconBackground = true, this.iconSize = 25, this.showShadow = true});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final effectiveIconColor = iconColor ?? (Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF79C596)) : green);
    final iconBox = showIconBackground
        ? Container(width: 48, height: 48, decoration: BoxDecoration(color: iconBackgroundColor ?? (Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF263D30)) : color), borderRadius: BorderRadius.circular(15)), child: Icon(icon, color: appPalette.icon, size: iconSize))
        : Icon(icon, color: appPalette.icon, size: iconSize);
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
          maxLines: horizontal ? 2 : null,
          overflow: horizontal ? TextOverflow.ellipsis : TextOverflow.visible,
          style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w900, fontSize: 15.5, height: 1.2)),
        const SizedBox(height: 5),
        Text(detail,
          maxLines: horizontal ? 2 : null,
          overflow: horizontal ? TextOverflow.ellipsis : TextOverflow.visible,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.3)),
      ],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(18), onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(horizontal ? 14 : 13),
        decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(18), boxShadow: showShadow ? [BoxShadow(color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .12 : .035), blurRadius: 12, offset: const Offset(0, 3))] : const []),
        child: horizontal
            ? Row(children: [iconBox, const SizedBox(width: 13), Expanded(child: labels)])
            : Align(
                alignment: AlignmentDirectional.topStart,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    iconBox,
                    const SizedBox(height: 10),
                    labels,
                  ],
                ),
              ),
      ),
    );
  }
}
