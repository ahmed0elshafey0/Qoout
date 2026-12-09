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
      const Icon(Icons.wb_sunny_outlined, color: AppPalette.featureCardGold, size: 19),
      const SizedBox(width: 8),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(homeAsciiDigits(_arabicDate(_now)), style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 12)),
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.nightlight_round, color: AppPalette.featureCardGold, size: 14),
            const SizedBox(width: 5),
            Flexible(child: Text(homeAsciiDigits(_hijriDate(_now)), overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 12))),
          ]),
        ],
      )),
    ],
  );
}

String _dateStamp(DateTime date) => '${date.year}_${date.month}_${date.day}';

List<(String, DateTime)> _adjustedDhikrPrayerTimes(
  Coordinates coordinates,
  DateTime date, [
  Map<String, int>? offsets,
]) {
  final parameters = CalculationMethod.egyptian.getParameters()
    ..madhab = Madhab.shafi;
  final times = PrayerTimes(coordinates, DateComponents.from(date), parameters);
  return [
    ('fajr', PrayerTimeAdjustments.apply(times.fajr, 'fajr', offsets)),
    ('dhuhr', PrayerTimeAdjustments.apply(times.dhuhr, 'dhuhr', offsets)),
    ('asr', PrayerTimeAdjustments.apply(times.asr, 'asr', offsets)),
    ('maghrib', PrayerTimeAdjustments.apply(times.maghrib, 'maghrib', offsets)),
    ('isha', PrayerTimeAdjustments.apply(times.isha, 'isha', offsets)),
  ];
}

String _afterPrayerCycleStamp(SharedPreferences prefs, DateTime now) {
  final latitude = prefs.getDouble('prayer_latitude');
  final longitude = prefs.getDouble('prayer_longitude');
  if (latitude == null || longitude == null) {
    return 'no_location_${_dateStamp(now)}';
  }

  final coordinates = Coordinates(latitude, longitude);
  final offsets = PrayerTimeAdjustments.read(prefs);
  DateTime? latestAdhan;
  String? latestPrayer;
  for (var offset = 1; offset >= 0; offset--) {
    final date = DateTime(now.year, now.month, now.day - offset);
    final prayers = _adjustedDhikrPrayerTimes(coordinates, date, offsets);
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
  final VoidCallback? onTap;
  const DailyDhikrMetric({super.key, this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
    child: ValueListenableBuilder<int>(
      valueListenable: appDailyDhikrCount,
      builder: (context, count, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('أذكار اليوم', 'Today’s dhikr'),
            style: const TextStyle(color: AppPalette.featureCardGold, fontSize: 11)),
          const SizedBox(height: 3),
          Text(isEnglish ? '${count.clamp(0, 30)} of 30' : '${count.clamp(0, 30)} من 30',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
        ]),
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
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: .2),
            color: AppPalette.featureCardGold,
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

  (double, double, DateTime, Duration)? _scheduleKey;
  late PrayerTimes _todayTimes;
  late PrayerTimes _tomorrowTimes;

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

  ({String prayer, String time, String remaining}) _nextPrayerSummary(
      ({double latitude, double longitude})? coordinates) {
    if (coordinates == null) {
      return (
      prayer: isEnglish ? 'Not set' : 'غير محددة', time: '', remaining: '',
    );
    }

    final date = DateTime(_now.year, _now.month, _now.day);
    final key = (coordinates.latitude, coordinates.longitude, date, _now.timeZoneOffset);
    if (key != _scheduleKey) {
      final coords = Coordinates(coordinates.latitude, coordinates.longitude);
      final params = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
      _todayTimes = PrayerTimes(coords, DateComponents.from(date), params);
      final tomorrow = DateTime(date.year, date.month, date.day + 1);
      _tomorrowTimes = PrayerTimes(coords, DateComponents.from(tomorrow), params);
      _scheduleKey = key;
    }
    final today = _todayTimes;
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
        _tomorrowTimes.fajr,
        'fajr',
      ),
    );
    final time = next.$2;
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final formattedHour = hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    final period = isEnglish ? (time.hour < 12 ? 'AM' : 'PM') : (time.hour < 12 ? 'ص' : 'م');
    final remainingMinutes = (time.difference(_now).inSeconds / 60).ceil().clamp(1, 1440).toInt();
    final hoursLeft = remainingMinutes ~/ 60;
    final minutesLeft = remainingMinutes % 60;
    final countdown = isEnglish
        ? (hoursLeft == 0 ? 'In $remainingMinutes min' : 'In ${hoursLeft}h ${minutesLeft}m')
        : (hoursLeft == 0
            ? 'متبقي $remainingMinutes دقيقة'
            : 'متبقي $hoursLeft س $minutesLeft د');
    return (prayer: next.$1, time: '$formattedHour:$minute $period', remaining: countdown);
  }

  @override
  Widget build(BuildContext context) => Expanded(
    child: Align(
      // Paint inside the real Row bounds instead of translating -40 px beyond
      // them. This keeps the trailing AM/PM marker visible at large font sizes.
      alignment: Alignment.centerLeft,
      child: LayoutBuilder(builder: (context, limits) {
        return AnimatedBuilder(
          animation: PrayerTimeAdjustments.offsets,
          builder: (context, _) => ValueListenableBuilder<({double latitude, double longitude})?>(
            valueListenable: appPrayerCoordinates,
            builder: (context, coordinates, _) {
              final summary = _nextPrayerSummary(coordinates);
              final textScale = MediaQuery.textScalerOf(context).scale(1);
              final largeText = textScale >= 1.4 || appFontScale.value >= 1.4;
              // Leave a real 4px inset from the card edge; the apparent
              // leftward shift comes from aligning to this edge instead of
              // applying an unbounded Transform.translate.
              return Padding(
                padding: const EdgeInsets.only(left: 4, right: 1),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: isEnglish
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.end,
                  children: [
                    Text(tr('الصلاة القادمة', 'Next prayer'),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppPalette.featureCardGold, fontSize: 11)),
                    const SizedBox(height: 3),
                    // Split the name and the clock for accessibility sizes:
                    // never let the final صباحًا/مساءً marker be clipped.
                    Text(homeAsciiDigits(largeText && summary.time.isNotEmpty
                        ? summary.prayer
                        : '${summary.prayer}${summary.time.isEmpty ? '' : ' · ${summary.time}'}'),
                      maxLines: 2, softWrap: true, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 13)),
                    if (largeText && summary.time.isNotEmpty)
                      SizedBox(
                        width: (limits.maxWidth - 5).clamp(1.0, double.infinity).toDouble(),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(homeAsciiDigits(summary.time),
                            maxLines: 1,
                            style: const TextStyle(color: Colors.white,
                              fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                      ),
                    if (summary.remaining.isNotEmpty)
                      Text(homeAsciiDigits(summary.remaining),
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppPalette.featureCardGold, fontSize: 11)),
                  ],
                ),
              );
            },
          ),
        );
      }),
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

const _homeToolTitleStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.bold);
const _homeToolDetailStyle = TextStyle(fontSize: 10);

class FeatureCard extends StatelessWidget {
  final IconData icon; final String title, detail; final Color color; final VoidCallback onTap; final bool horizontal;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final bool showIconBackground;
  final double iconSize;
  final String? islamIcon;
  final bool showShadow;
  final bool compact;
  final bool subtleHomeBorder;
  final TextStyle? titleStyle, detailStyle;
  const FeatureCard({super.key, required this.icon, required this.title, required this.detail, required this.color, required this.onTap, this.horizontal = false, this.iconColor, this.iconBackgroundColor, this.showIconBackground = true, this.iconSize = 25, this.islamIcon, this.showShadow = true, this.compact = false, this.subtleHomeBorder = false, this.titleStyle, this.detailStyle});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final glyph = islamIcon == null
        ? Icon(icon, color: appPalette.icon, size: iconSize)
        : QooutIslamIcon(islamIcon!, color: appPalette.icon, size: iconSize);
    final iconBox = showIconBackground
        ? Container(width: compact ? 40 : 48, height: compact ? 40 : 48, decoration: BoxDecoration(color: iconBackgroundColor ?? (Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF263D30)) : color), borderRadius: BorderRadius.circular(15)), child: Center(child: glyph))
        : glyph;
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
          maxLines: horizontal ? 2 : null,
          overflow: horizontal ? TextOverflow.ellipsis : TextOverflow.visible,
          style: (titleStyle ?? TextStyle(fontWeight: FontWeight.w900, fontSize: compact ? 14 : 15.5, height: 1.2)).copyWith(color: colors.onSurface)),
        SizedBox(height: compact ? 2 : 5),
        Text(detail,
          maxLines: horizontal ? 2 : null,
          overflow: horizontal ? TextOverflow.ellipsis : TextOverflow.visible,
          style: (detailStyle ?? TextStyle(fontSize: compact ? 11 : 12, height: 1.3)).copyWith(color: colors.onSurfaceVariant)),
      ],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(18), onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(compact ? 10 : (horizontal ? 14 : 13)),
        decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(18), border: subtleHomeBorder ? Border.all(color: colors.outlineVariant.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .16 : .24), width: 1.2) : null, boxShadow: showShadow ? [BoxShadow(color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .12 : .035), blurRadius: 12, offset: const Offset(0, 3))] : const []),
        child: horizontal
            ? Row(children: [iconBox, SizedBox(width: compact ? 10 : 13), Expanded(child: labels)])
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
