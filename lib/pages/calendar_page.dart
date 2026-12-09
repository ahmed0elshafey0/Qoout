import '../app_palette.dart';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:geocoding/geocoding.dart';
import '../app_localizations.dart';
import '../qoout_prefs.dart';

const _calendarGold = Color(0xFF846D4A);

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = DateTime.now();
  String? _countryCode;
  bool _countryLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCountry();
  }

  Future<void> _loadCountry() async {
    String? code;
    try {
      final prefs = await QoootPrefs.instance();
      final latitude = prefs.getDouble('prayer_latitude');
      final longitude = prefs.getDouble('prayer_longitude');
      code = prefs.getString('calendar_country_code')?.trim().toUpperCase();
      if (code != null && code.isEmpty) code = null;
      if (latitude != null && longitude != null) {
        try {
          await setLocaleIdentifier(isEnglish ? 'en_US' : 'ar_EG');
          final marks = await placemarkFromCoordinates(latitude, longitude);
          if (marks.isNotEmpty && (marks.first.isoCountryCode ?? '').trim().isNotEmpty) {
            code = marks.first.isoCountryCode!.trim().toUpperCase();
            await prefs.setString('calendar_country_code', code);
          }
        } catch (_) { /* keep the last known country if geocoding is unavailable */ }
      }
      // Egypt is the default national calendar when a device country cannot
      // be resolved; a valid saved GPS country always takes precedence.
      code ??= 'EG';
      await prefs.setString('calendar_country_code', code);
    } catch (_) {
      // Egypt is the default national calendar when a device country cannot
      // be resolved; a valid saved GPS country always takes precedence.
      code ??= 'EG';
    }
    if (mounted) setState(() { _countryCode = code; _countryLoading = false; });
  }

  static const _gregorianMonthsAr = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];
  static const _gregorianMonthsEn = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const _hijriMonthsAr = [
    'محرّم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة',
    'رجب', 'شعبان', 'رمضان', 'شوّال', 'ذو القعدة', 'ذو الحجة',
  ];
  static const _hijriMonthsEn = [
    'Muharram', 'Safar', 'Rabi al-Awwal', 'Rabi al-Thani', 'Jumada al-Awwal', 'Jumada al-Thani',
    'Rajab', 'Sha’ban', 'Ramadan', 'Shawwal', 'Dhu al-Qi’dah', 'Dhu al-Hijjah',
  ];
  static const _weekdaysAr = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
  static const _weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String _monthTitle() => isEnglish
      ? '${_gregorianMonthsEn[_month.month - 1]} ${_month.year}'
      : '${_gregorianMonthsAr[_month.month - 1]} ${_month.year}';

  String _hijriLabel(DateTime date) {
    final h = HijriCalendar.fromDate(DateTime(date.year, date.month, date.day));
    final months = isEnglish ? _hijriMonthsEn : _hijriMonthsAr;
    return isEnglish ? '${h.hDay} ${months[h.hMonth - 1]} ${h.hYear} AH' : '${h.hDay} ${months[h.hMonth - 1]} ${h.hYear} هـ';
  }

  List<_CalendarEvent> _eventsFor(DateTime date) {
    final h = HijriCalendar.fromDate(DateTime(date.year, date.month, date.day));
    final events = <_CalendarEvent>[];
    if (date.month == 1 && date.day == 1) {
      events.add(_CalendarEvent('رأس السنة الميلادية', 'New Year’s Day'));
    }
    if (h.hMonth == 1 && h.hDay == 1) events.add(_CalendarEvent('رأس السنة الهجرية', 'Islamic New Year'));
    if (h.hMonth == 1 && h.hDay == 10) events.add(_CalendarEvent('يوم عاشوراء', 'Day of Ashura'));
    if (h.hMonth == 3 && h.hDay == 12) events.add(_CalendarEvent('ذكرى المولد النبوي', 'Mawlid an-Nabi'));
    if (h.hMonth == 9 && h.hDay == 1) events.add(_CalendarEvent('بداية شهر رمضان', 'Start of Ramadan'));
    if (h.hMonth == 10 && h.hDay == 1) events.add(_CalendarEvent('عيد الفطر', 'Eid al-Fitr'));
    if (h.hMonth == 12 && h.hDay == 9) events.add(_CalendarEvent('يوم عرفة', 'Day of Arafah'));
    if (h.hMonth == 12 && h.hDay == 10) events.add(_CalendarEvent('عيد الأضحى', 'Eid al-Adha'));
    events.addAll(_nationalEventsFor(date));
    return events;
  }

  List<_CalendarEvent> _nationalEventsFor(DateTime date) {
    final events = <_CalendarEvent>[];
    void add(int month, int day, String ar, String en) {
      if (date.month == month && date.day == day) events.add(_CalendarEvent(ar, en));
    }
    switch (_countryCode) {
      case 'EG':
        add(1, 25, 'عيد الشرطة وذكرى ثورة 25 يناير', 'Police Day & January 25 Revolution');
        add(4, 25, 'عيد تحرير سيناء', 'Sinai Liberation Day');
        add(5, 1, 'عيد العمال', 'Labour Day');
        add(6, 30, 'ذكرى ثورة 30 يونيو', 'June 30 Revolution Anniversary');
        add(7, 23, 'ذكرى ثورة 23 يوليو', 'July 23 Revolution Day');
        add(10, 6, 'عيد القوات المسلحة (نصر أكتوبر)', 'Armed Forces Day (October Victory)');
        break;
      case 'SA':
        add(2, 22, 'يوم التأسيس السعودي', 'Saudi Founding Day');
        add(9, 23, 'اليوم الوطني السعودي', 'Saudi National Day');
        break;
      case 'AE':
        add(12, 1, 'يوم الذكرى', 'Commemoration Day');
        add(12, 2, 'عيد الاتحاد الإماراتي', 'UAE National Day (Eid Al Etihad)');
        add(12, 3, 'إجازة عيد الاتحاد', 'UAE National Day Holiday');
        break;
      case 'KW':
        add(2, 25, 'العيد الوطني الكويتي', 'Kuwait National Day');
        add(2, 26, 'يوم التحرير الكويتي', 'Kuwait Liberation Day');
        break;
      case 'QA':
        add(12, 18, 'اليوم الوطني القطري', 'Qatar National Day');
        break;
      case 'BH':
        add(12, 16, 'اليوم الوطني البحريني', 'Bahrain National Day');
        break;
      case 'OM':
        add(1, 11, 'ذكرى تولي السلطان مقاليد الحكم', 'Accession Day');
        add(11, 20, 'اليوم الوطني العُماني', 'Oman National Day');
        add(11, 21, 'اليوم الوطني العُماني', 'Oman National Day');
        break;
      case 'JO':
        add(5, 25, 'عيد الاستقلال الأردني', 'Jordan Independence Day');
        break;
      case 'IQ':
        add(10, 3, 'العيد الوطني العراقي', 'Iraqi National Day');
        break;
      case 'LB':
        add(11, 22, 'عيد الاستقلال اللبناني', 'Lebanese Independence Day');
        break;
      case 'MA':
        add(7, 30, 'عيد العرش المغربي', 'Throne Day');
        add(11, 18, 'عيد الاستقلال المغربي', 'Morocco Independence Day');
        break;
      case 'DZ':
        add(7, 5, 'عيد الاستقلال الجزائري', 'Algerian Independence Day');
        add(11, 1, 'ذكرى اندلاع الثورة الجزائرية', 'Algerian Revolution Day');
        break;
      case 'TN':
        add(3, 20, 'عيد الاستقلال التونسي', 'Tunisia Independence Day');
        add(7, 25, 'عيد الجمهورية التونسية', 'Republic Day');
        break;
      case 'PS':
        add(11, 15, 'ذكرى إعلان الاستقلال الفلسطيني', 'Palestinian Declaration of Independence');
        break;
      case 'TR':
        add(10, 29, 'عيد الجمهورية التركية', 'Republic Day');
        break;
      case 'US':
        add(7, 4, 'عيد الاستقلال الأمريكي', 'United States Independence Day');
        add(11, 11, 'يوم المحاربين القدامى', 'Veterans Day');
        break;
      case 'IN':
        add(1, 26, 'يوم الجمهورية الهندية', 'Republic Day');
        add(8, 15, 'عيد الاستقلال الهندي', 'Independence Day');
        break;
      case 'PK':
        add(3, 23, 'يوم باكستان', 'Pakistan Day');
        add(8, 14, 'عيد الاستقلال الباكستاني', 'Independence Day');
        break;
      case 'ID':
        add(8, 17, 'عيد استقلال إندونيسيا', 'Indonesian Independence Day');
        break;
    }
    return events;
  }

  String _countryName() {
    const names = <String, (String, String)>{
      'EG': ('مصر', 'Egypt'), 'SA': ('السعودية', 'Saudi Arabia'), 'AE': ('الإمارات', 'United Arab Emirates'),
      'KW': ('الكويت', 'Kuwait'), 'QA': ('قطر', 'Qatar'), 'BH': ('البحرين', 'Bahrain'), 'OM': ('عُمان', 'Oman'),
      'JO': ('الأردن', 'Jordan'), 'IQ': ('العراق', 'Iraq'), 'LB': ('لبنان', 'Lebanon'), 'MA': ('المغرب', 'Morocco'),
      'DZ': ('الجزائر', 'Algeria'), 'TN': ('تونس', 'Tunisia'), 'PS': ('فلسطين', 'Palestine'), 'TR': ('تركيا', 'Türkiye'),
      'US': ('الولايات المتحدة', 'United States'), 'IN': ('الهند', 'India'), 'PK': ('باكستان', 'Pakistan'), 'ID': ('إندونيسيا', 'Indonesia'),
    };
    final namesForCode = names[_countryCode];
    if (namesForCode != null) return isEnglish ? namesForCode.$2 : namesForCode.$1;
    return _countryCode ?? (isEnglish ? 'not detected' : 'غير محددة');
  }

  List<(DateTime, _CalendarEvent)> _monthEvents() {
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final result = <(DateTime, _CalendarEvent)>[];
    for (var day = 1; day <= days; day++) {
      final date = DateTime(_month.year, _month.month, day);
      for (final event in _eventsFor(date)) {
        result.add((date, event));
      }
    }
    return result;
  }

  void _changeMonth(int offset) {
    setState(() {
      _month = DateTime(_month.year, _month.month + offset);
      final maxDay = DateUtils.getDaysInMonth(_month.year, _month.month);
      final day = _selected.day > maxDay ? maxDay : _selected.day;
      _selected = DateTime(_month.year, _month.month, day);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final firstOffset = DateTime(_month.year, _month.month, 1).weekday - 1;
    final cellCount = ((firstOffset + daysInMonth + 6) ~/ 7) * 7;
    final selectedEvents = _eventsFor(_selected);
    final allEvents = _monthEvents();

    return Scaffold(
      appBar: AppBar(title: Text(tr('التقويم الهجري والميلادي', 'Hijri & Gregorian Calendar')), centerTitle: true),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: colors.outlineVariant.withValues(alpha: .45))),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(onPressed: () => _changeMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
                      Expanded(child: Text(_monthTitle(), textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: colors.onSurface))),
                      IconButton(onPressed: () => _changeMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
                    ],
                  ),
                  Text(
                    _hijriLabel(_selected),
                    key: const ValueKey('calendar-selected-hijri-header'),
                    style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _countryLoading
                        ? tr('جارٍ تحديد بلدك لعرض المناسبات الوطنية…', 'Detecting your country for national occasions…')
                        : tr('المناسبات الوطنية: ${_countryName()}', 'National occasions: ${_countryName()}'),
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10.5),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: List.generate(7, (i) => Expanded(child: Center(child: Text((isEnglish ? _weekdaysEn : _weekdaysAr)[i], style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10.5, fontWeight: FontWeight.w700))))),
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: cellCount,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, childAspectRatio: .78, crossAxisSpacing: 3, mainAxisSpacing: 5),
                    itemBuilder: (context, index) {
                      final day = index - firstOffset + 1;
                      if (day < 1 || day > daysInMonth) return const SizedBox.shrink();
                      final date = DateTime(_month.year, _month.month, day);
                      final h = HijriCalendar.fromDate(date);
                      final selected = DateUtils.isSameDay(date, _selected);
                      final today = DateUtils.isSameDay(date, DateTime.now());
                      final hasEvent = _eventsFor(date).isNotEmpty;
                      return InkWell(
                        onTap: () => setState(() => _selected = date),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected ? colors.primary.withValues(alpha: .13) : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: selected ? colors.primary : (today ? colors.secondary.withValues(alpha: .65) : Colors.transparent), width: selected || today ? 1.1 : 0),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('$day', style: TextStyle(color: selected ? colors.primary : colors.onSurface, fontWeight: selected || today ? FontWeight.w900 : FontWeight.w600, fontSize: 13)),
                              const SizedBox(height: 2),
                              Text('${h.hDay}', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10)),
                              if (hasEvent) Container(width: 4, height: 4, margin: const EdgeInsets.only(top: 2), decoration: BoxDecoration(color: _calendarGold, shape: BoxShape.circle)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(color: colors.primary.withValues(alpha: .07), borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('التاريخ المحدد', 'Selected date'), style: TextStyle(color: colors.primary, fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 6),
                Text('${_selected.day} ${(isEnglish ? _gregorianMonthsEn : _gregorianMonthsAr)[_selected.month - 1]} ${_selected.year}', style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w800, fontSize: 16)),
                Text(_hijriLabel(_selected), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13)),
                if (selectedEvents.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...selectedEvents.map((event) => Row(children: [Icon(Icons.celebration_outlined, color: appPalette.icon, size: 18), const SizedBox(width: 7), Expanded(child: Text(isEnglish ? event.en : event.ar, style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w700)))])),
                ],
              ]),
            ),
            const SizedBox(height: 20),
            Text(tr('الأعياد والمناسبات في هذا الشهر', 'Holidays and occasions this month'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.onSurface)),
            const SizedBox(height: 9),
            if (allEvents.isEmpty)
              Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(15)), child: Text(tr('لا توجد مناسبات مدرجة في هذا الشهر.', 'No listed occasions this month.'), style: TextStyle(color: colors.onSurfaceVariant)))
            else
              ...allEvents.map((entry) {
                final date = entry.$1;
                final event = entry.$2;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                  decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: colors.outlineVariant.withValues(alpha: .4))),
                  child: Row(children: [
                    Container(width: 38, height: 38, alignment: Alignment.center, decoration: BoxDecoration(color: colors.primary.withValues(alpha: .09), borderRadius: BorderRadius.circular(11)), child: Text('${date.day}', style: TextStyle(color: colors.primary, fontWeight: FontWeight.w900))),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(isEnglish ? event.en : event.ar, style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w800)),
                      Text('${date.day} ${(isEnglish ? _gregorianMonthsEn : _gregorianMonthsAr)[date.month - 1]} ${date.year} · ${_hijriLabel(date)}', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
                    ])),
                  ]),
                );
              }),
            const SizedBox(height: 8),
            Text(
              tr('التواريخ الهجرية المحسوبة قد تختلف يوماً بحسب ثبوت رؤية الهلال والبلد.', 'Calculated Hijri dates may differ by one day depending on local moon sighting and country.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10.5, height: 1.5),
            ),
            const SizedBox(height: 6),
            Text(
              tr('المناسبات الوطنية تُعرض في تاريخها السنوي المعروف؛ وقد تنقل الحكومات يوم الإجازة الفعلي إلى يوم عمل آخر.', 'National occasions are shown on their recurring calendar dates; governments may move the actual day off.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarEvent {
  final String ar;
  final String en;
  const _CalendarEvent(this.ar, this.en);
}
