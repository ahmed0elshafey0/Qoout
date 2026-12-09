part of '../main.dart';

class PrayerPage extends StatefulWidget {
  const PrayerPage({super.key});
  @override
  State<PrayerPage> createState() => _PrayerPageState();
}

class _PrayerPageState extends State<PrayerPage> {
  double? _latitude;
  double? _longitude;
  String? _cityName;
  bool _loading = true;
  String? _error;
  DateTime _now = DateTime.now();
  final _countdownClock = ValueNotifier<DateTime>(DateTime.now());
  Timer? _clock;
  DateTime? _nextPrayerAt;

  @override
  void initState() {
    super.initState();
    appLanguage.addListener(_onAppLanguageChanged);
    appPrayerCoordinates.addListener(_onPrayerCoordinatesChanged);
    PrayerTimeAdjustments.offsets.addListener(_onPrayerOffsetsChanged);
    PrayerTimeAdjustments.globalOffsetMinutes.addListener(_onPrayerOffsetsChanged);
    _loadSavedLocation();
    _loadIqama();
    iqamaSettingsChanged.addListener(_loadIqama);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.of(context)) {
      if (_clock == null) {
        _now = DateTime.now();
        _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      }
    } else {
      _clock?.cancel();
      _clock = null;
    }
  }

  void _tick() {
    final now = DateTime.now();
    final next = _nextPrayerAt;
    if (now.year != _now.year || now.month != _now.month ||
        now.day != _now.day || now.timeZoneOffset != _now.timeZoneOffset ||
        now.isBefore(_countdownClock.value) || (next != null && !now.isBefore(next))) {
      setState(() => _now = now);
    }
    _countdownClock.value = now;
  }

  @override
  void dispose() {
    appLanguage.removeListener(_onAppLanguageChanged);
    appPrayerCoordinates.removeListener(_onPrayerCoordinatesChanged);
    iqamaSettingsChanged.removeListener(_loadIqama);
    PrayerTimeAdjustments.offsets.removeListener(_onPrayerOffsetsChanged);
    PrayerTimeAdjustments.globalOffsetMinutes.removeListener(_onPrayerOffsetsChanged);
    _clock?.cancel();
    _countdownClock.dispose();
    super.dispose();
  }

  void _onPrayerOffsetsChanged() => setState(() {});

  void _onPrayerCoordinatesChanged() {
    final coordinates = appPrayerCoordinates.value;
    if (!mounted || coordinates == null) return;
    if (coordinates.latitude == _latitude && coordinates.longitude == _longitude) return;
    setState(() {
      _latitude = coordinates.latitude;
      _longitude = coordinates.longitude;
      _error = null;
    });
    unawaited(_resolveCity(coordinates.latitude, coordinates.longitude));
  }

  void _onAppLanguageChanged() {
    if (!mounted) return;
    setState(() {});
    final latitude = _latitude;
    final longitude = _longitude;
    if (latitude != null && longitude != null) {
      unawaited(_resolveCity(latitude, longitude));
    }
  }

  Future<void> _loadSavedLocation() async {
    await _ensureInitialPrayerLocation(context);
    final prefs = await QoootPrefs.instance();
    final lat = prefs.getDouble('prayer_latitude');
    final lon = prefs.getDouble('prayer_longitude');
    if (!mounted) return;
    setState(() { _latitude = lat; _longitude = lon; _loading = false; });
    if (lat != null && lon != null) await _resolveCity(lat, lon);
  }

  Future<void> _refreshLocation({bool showMessages = true}) async {
    setState(() { _loading = true; _error = null; });
    try {
      final serviceEnabled = await ensureDeviceLocationEnabled(openSettings: showMessages);
      if (!mounted) return;
      if (!serviceEnabled) {
        setState(() { _loading = false; _error = tr('يرجى تفعيل خدمة الموقع من إعدادات الهاتف.'); });
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw Exception(tr('لم يتم السماح للتطبيق بالوصول إلى الموقع.'));
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception(tr('تم رفض إذن الموقع نهائيًا. يُرجى فتح إعدادات التطبيق والسماح بالوصول إلى الموقع.'));
      }
      final position = await _readPrayerPosition();
      await _savePrayerPlace(
        position.latitude, position.longitude,
        source: 'gps', nameAr: '', nameEn: '',
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _loading = false;
        _error = null;
      });
      unawaited(_resolveCity(position.latitude, position.longitude));
      if (showMessages) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم تحديث الموقع ومواقيت الصلاة بنجاح.'))));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
      if (showMessages) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_error ?? tr('تعذر تحديد الموقع.'))));
      }
    }
  }

  Future<void> _resolveCity(double latitude, double longitude) async {
    final label = await _prayerPlaceLabel(latitude, longitude);
    if (mounted && _latitude == latitude && _longitude == longitude) {
      setState(() => _cityName = label);
    }
  }

  PrayerTimes _timesFor(DateTime date) {
    final coordinates = Coordinates(_latitude!, _longitude!);
    final params = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
    return PrayerTimes(coordinates, DateComponents.from(date), params);
  }

  List<_PrayerTimeItem> _todayItems() {
    final times = _timesFor(_now);
    return [
      _PrayerTimeItem(tr('الفجر'), PrayerTimeAdjustments.apply(times.fajr, 'fajr'), Icons.nights_stay_outlined, prayerKey: 'fajr'),
      _PrayerTimeItem(tr('الشروق'), times.sunrise, Icons.wb_twilight_outlined, isSunrise: true),
      _PrayerTimeItem(_now.weekday == DateTime.friday ? tr('الجمعة', 'Friday') : tr('الظهر'), PrayerTimeAdjustments.apply(times.dhuhr, 'dhuhr'), Icons.wb_sunny_outlined, prayerKey: 'dhuhr'),
      _PrayerTimeItem(tr('العصر'), PrayerTimeAdjustments.apply(times.asr, 'asr'), Icons.sunny_snowing, prayerKey: 'asr'),
      _PrayerTimeItem(tr('المغرب'), PrayerTimeAdjustments.apply(times.maghrib, 'maghrib'), Icons.wb_twilight, prayerKey: 'maghrib'),
      _PrayerTimeItem(tr('العشاء'), PrayerTimeAdjustments.apply(times.isha, 'isha'), Icons.nightlight_round, prayerKey: 'isha'),
    ];
  }

  _PrayerTimeItem? _nextPrayer(List<_PrayerTimeItem> items) {
    for (final item in items.where((e) => !e.isSunrise)) {
      if (item.time.isAfter(_now)) return item;
    }
    final tomorrow = _timesFor(_now.add(const Duration(days: 1)));
    return _PrayerTimeItem(tr('الفجر'), PrayerTimeAdjustments.apply(tomorrow.fajr, 'fajr'), Icons.nights_stay_outlined, prayerKey: 'fajr');
  }

  String _formatTime(DateTime date) {
    final h24 = date.hour;
    final h = h24 % 12 == 0 ? 12 : h24 % 12;
    final m = date.minute.toString().padLeft(2, '0');
    return isEnglish ? '${(h == 0 ? 12 : h).toString().padLeft(2, '0')}:$m ${h24 < 12 ? 'AM' : 'PM'}' : '${h.toString().padLeft(2, '0')}:$m ${h24 < 12 ? 'ص' : 'م'}';
  }

  final _iqamaMinutes = <String, int>{};
  Future<void> _loadIqama() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    setState(() {
      for (final key in ['fajr','dhuhr','asr','maghrib','isha']) {
        _iqamaMinutes[key] = prefs.getInt('iqama_minutes_$key') ?? defaultIqamaMinutes[key]!;
      }
    });
  }
  int _estimatedIqamaDelay(String? key) => _iqamaMinutes[key] ?? defaultIqamaMinutes[key] ?? 10;

  String _adhanIqamaLine(_PrayerTimeItem prayer) {
    if (!hasIqamaOn(prayer.prayerKey, prayer.time)) {
      return isEnglish ? 'Adhan ${_formatTime(prayer.time)}' : 'الأذان ${_formatTime(prayer.time)}';
    }
    final iqama = prayer.time.add(Duration(minutes: _estimatedIqamaDelay(prayer.prayerKey)));
    return isEnglish
        ? 'Adhan ${_formatTime(prayer.time)}  |  Iqama ${_formatTime(iqama)}'
        : 'الأذان ${_formatTime(prayer.time)}  |  الإقامة ${_formatTime(iqama)}';
  }

  String _countdown(DateTime target, DateTime now) {
    final diff = target.difference(now);
    final safe = diff.isNegative ? Duration.zero : diff;
    final hours = safe.inHours.toString().padLeft(2, '0');
    final minutes = (safe.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (safe.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    _now = DateTime.now();
    final hasLocation = _latitude != null && _longitude != null;
    final items = hasLocation ? _todayItems() : <_PrayerTimeItem>[];
    final next = hasLocation ? _nextPrayer(items) : null;
    _nextPrayerAt = next?.time;
    final locality = _cityName?.split(RegExp('[،,]')).first.trim();
    return ListView(padding: const EdgeInsets.all(20), children: [
      PageTitle(title: tr('مواقيت الصلاة'), subtitle: tr('صلاتك أولويتك في كل يوم')),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        decoration: BoxDecoration(
          gradient: appPalette.featureCardGradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .08),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.location_on_outlined, color: AppPalette.featureCardGold, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(hasLocation ? ((locality?.isNotEmpty ?? false) ? locality! : tr('الموقع المحدد · GPS')) : tr('لم يتم تحديد الموقع'), style: TextStyle(color: Colors.white70, fontSize: 12))),
            IconButton(
              onPressed: _loading ? null : () => _refreshLocation(),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.my_location, color: AppPalette.featureCardGold, size: 21),
              tooltip: tr('تحديث الموقع'),
            ),
          ]),
          const SizedBox(height: 2),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(color: AppPalette.featureCardGold)))
          else if (next != null) ...[
            Row(children: [
              const QooutIslamIcon('prayer-times-mihrab', color: AppPalette.featureCardGold, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(tr('الصلاة القادمة'),
                style: const TextStyle(color: AppPalette.featureCardGold, fontSize: 13))),
            ]),
            const SizedBox(height: 4),
            Text(tr('صلاة ${next.name}', '${next.name} prayer'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 27)),
            const SizedBox(height: 5),
            ValueListenableBuilder<DateTime>(
              valueListenable: _countdownClock,
              builder: (context, _, child) => Text(
                isEnglish ? 'Remaining ${_countdown(next.time, DateTime.now())}'
                    : 'متبقي ${_countdown(next.time, DateTime.now())}',
                style: const TextStyle(
                  color: AppPalette.featureCardGold,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(_adhanIqamaLine(next), style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            if (hasIqamaOn(next.prayerKey, next.time))
              Text(isEnglish ? 'Estimated time; actual iqama varies by mosque.' : 'وقت تقديري، ويختلف موعد الإقامة حسب المسجد.', style: TextStyle(color: Colors.white54, fontSize: 9)),
          ] else ...[
            Text(tr('حدد موقعك لعرض المواقيت الدقيقة'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Colors.white70, fontSize: 12)),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => _refreshLocation(), icon: Icon(Icons.my_location), label: Text(tr('تحديد موقعي')), style: FilledButton.styleFrom(backgroundColor: AppPalette.featureCardGold, foregroundColor: darkGreen)),
          ],
        ]),
      ),
      const SizedBox(height: 20),
      if (hasLocation) ...[
        Row(children: [
          Expanded(child: Text(tr('مواقيت اليوم'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface))),
          Text('${_now.day}/${_now.month}/${_now.year}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
        ]),
        const SizedBox(height: 12),
        ...items.map((p) {
          final isNext = next?.name == p.name && !p.isSunrise;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            decoration: BoxDecoration(
              color: isNext
                  ? Color.alphaBlend(
                      appPalette.icon.withValues(alpha: .14),
                      Theme.of(context).colorScheme.surface,
                    )
                  : Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .10 : .025), blurRadius: 9, offset: const Offset(0, 2))],
            ),
            child: Row(children: [
              Icon(p.icon, color: appPalette.icon), const SizedBox(width: 13),
              Expanded(child: Text(p.name, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w700))),
              if (isNext) SizedBox(width: 58, height: 28, child: Center(child: Text(tr('القادمة'), textAlign: TextAlign.center, style: TextStyle(color: appPalette.icon, fontSize: 10, fontWeight: FontWeight.bold)))),
              Text(_formatTime(p.time), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold)),
            ]),
          );
        }),
        const SizedBox(height: 8),
        Text(tr('تم حساب المواقيت وفقًا للهيئة المصرية العامة للمساحة', 'Prayer times calculated using the Egyptian General Authority for Survey'), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
      ] else if (!_loading) ...[
        const SizedBox(height: 28),
        Icon(Icons.location_off_outlined, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 42),
        const SizedBox(height: 10),
        Text(tr('المواقيت غير متاحة بدون موقع'), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold)),
        const SizedBox(height: 5),
        Text(tr('اسمح للتطبيق بالوصول إلى الموقع، أو فعّل خدمة الموقع ثم اختر تحديث الموقع.'), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
      ],
    ]);
  }
}

class _PrayerTimeItem {
  final String name;
  final DateTime time;
  final IconData icon;
  final bool isSunrise;
  final String? prayerKey;
  const _PrayerTimeItem(this.name, this.time, this.icon, {this.isSunrise = false, this.prayerKey});
}
