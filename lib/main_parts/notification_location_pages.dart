part of '../main.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({super.key});
  @override
  State<NotificationSettingsPage> createState() => _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  static const MethodChannel _backgroundChannel = MethodChannel('com.qoout/background');
  bool morning = false, evening = false, salawat = false, fridayKahf = false;
  bool prePrayerHadith = false;
  TimeOfDay morningTime = const TimeOfDay(hour: 7, minute: 0);
  TimeOfDay eveningTime = const TimeOfDay(hour: 17, minute: 0);
  TimeOfDay fridayKahfTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay activeStart = const TimeOfDay(hour: 6, minute: 0);
  TimeOfDay activeEnd = const TimeOfDay(hour: 23, minute: 0);
  int prayerLead = 1;
  int morningIntervalMinutes = 1440;
  int eveningIntervalMinutes = 1440;
  int salawatIntervalMinutes = 60;
  bool floatingAdhkar = false;
  int floatingIntervalMinutes = 60;
  bool loading = true;
  bool _flushingSchedules = false;
  Timer? _scheduleTimer;
  final Set<String> _pendingGroups = <String>{};
  final Set<String> _pendingWindowedKeys = <String>{};
  bool _rebuildAllWindowed = false;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _scheduleTimer?.cancel();
    if (_pendingGroups.isNotEmpty) unawaited(_flushSchedules());
    super.dispose();
  }

  Future<void> _load() async {
    final p = await QoootPrefs.instance();
    if (!mounted) return;
    setState(() {
      morning = p.getBool('notify_morning_enabled') ?? false;
      evening = p.getBool('notify_evening_enabled') ?? false;
      fridayKahf = p.getBool('notify_friday_kahf_enabled') ?? false;
      fridayKahfTime = TimeOfDay(hour: p.getInt('notify_friday_kahf_hour') ?? 9, minute: p.getInt('notify_friday_kahf_minute') ?? 0);
      salawat = p.getBool('notify_salawat_enabled') ?? false;
      prePrayerHadith = p.getBool('notify_pre_prayer_hadith_enabled') ?? false;
      morningTime = TimeOfDay(hour: p.getInt('notify_morning_hour') ?? 7, minute: p.getInt('notify_morning_minute') ?? 0);
      eveningTime = TimeOfDay(hour: p.getInt('notify_evening_hour') ?? 17, minute: p.getInt('notify_evening_minute') ?? 0);
      activeStart = TimeOfDay(
        hour: p.getInt('notify_window_start_hour') ?? p.getInt('notify_salawat_start_hour') ?? 6,
        minute: p.getInt('notify_window_start_minute') ?? p.getInt('notify_salawat_start_minute') ?? 0,
      );
      activeEnd = TimeOfDay(
        hour: p.getInt('notify_window_end_hour') ?? p.getInt('notify_salawat_end_hour') ?? 23,
        minute: p.getInt('notify_window_end_minute') ?? p.getInt('notify_salawat_end_minute') ?? 0,
      );
      prayerLead = p.getInt('notify_prayer_lead_minutes') ?? 1;
      morningIntervalMinutes = p.getInt('notify_morning_interval_minutes') ?? 1440;
      eveningIntervalMinutes = p.getInt('notify_evening_interval_minutes') ?? 1440;
      salawatIntervalMinutes = p.getInt('notify_salawat_interval_minutes') ?? 60;
      floatingAdhkar = p.getBool(FloatingAdhkarService.boolKey) ?? false;
      floatingIntervalMinutes = p.getInt(FloatingAdhkarService.intervalKey) ?? 60;
      loading = false;
    });
  }

  Future<TimeOfDay?> _pick(TimeOfDay initial) => showTimePicker(
    context: context,
    initialTime: initial,
    builder: (context, child) => Directionality(
      textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: child!,
    ),
  );

  String _timeLabel(TimeOfDay t) => isEnglish
      ? '${(t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod).toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} ${t.period == DayPeriod.am ? 'AM' : 'PM'}'
      : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static const List<int> _intervalOptions = [10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 360, 480, 720, 1440];

  String _intervalLabel(int minutes) {
    if (minutes == 1440) return isEnglish ? 'Once a day' : 'مرة يوميًا';
    if (isEnglish) {
      if (minutes == 60) return 'Every hour';
      if (minutes == 90) return 'Every 1.5 hours';
      return minutes < 60 ? 'Every $minutes minutes' : 'Every ${minutes ~/ 60} hours';
    }
    switch (minutes) {
      case 10: return 'كل 10 دقائق';
      case 15: return 'كل 15 دقيقة';
      case 20: return 'كل 20 دقيقة';
      case 30: return 'كل 30 دقيقة';
      case 45: return 'كل 45 دقيقة';
      case 60: return 'كل ساعة';
      case 90: return 'كل ساعة ونصف';
      case 120: return 'كل ساعتين';
      case 180: return 'كل 3 ساعات';
      case 240: return 'كل 4 ساعات';
      case 360: return 'كل 6 ساعات';
      case 480: return 'كل 8 ساعات';
      case 720: return 'كل 12 ساعة';
      default: return 'كل $minutes دقيقة';
    }
  }

  Future<void> _store(String key, Object value) async {
    await DhikrNotifications.instance.saveReminderValue(key, value);
  }

  Future<bool> _ensureNotificationPermission() async {
    try {
      final status = await _backgroundChannel.invokeMapMethod<String, dynamic>('getBackgroundStatus');
      if (status?['notificationsEnabled'] == true) return true;
    } catch (_) {}
    try {
      return await DhikrNotifications.instance.requestPermission();
    } catch (_) {
      return false;
    }
  }

  void _queueSchedule(String group, {String? windowedKey, bool rebuildAllWindowed = false}) {
    _pendingGroups.add(group);
    if (windowedKey != null) _pendingWindowedKeys.add(windowedKey);
    _rebuildAllWindowed = _rebuildAllWindowed || rebuildAllWindowed;
    _scheduleTimer?.cancel();
    _scheduleTimer = Timer(const Duration(milliseconds: 450), _flushSchedules);
  }

  Future<void> _flushSchedules() async {
    if (_flushingSchedules || _pendingGroups.isEmpty) return;
    _flushingSchedules = true;
    try {
      // Drain any changes that arrive while a platform schedule update is in
      // progress. The queue is serialized so the same notification group is
      // never cancelled/recreated concurrently.
      while (_pendingGroups.isNotEmpty) {
        final groups = Set<String>.from(_pendingGroups);
        final keys = Set<String>.from(_pendingWindowedKeys);
        final rebuildAll = _rebuildAllWindowed;
        _pendingGroups.clear();
        _pendingWindowedKeys.clear();
        _rebuildAllWindowed = false;

        for (final group in groups) {
          if (group == 'windowed') {
            if (rebuildAll) {
              await DhikrNotifications.instance.scheduleReminderGroup(
                'windowed',
                rebuildAllWindowed: true,
              );
            } else {
              for (final key in keys) {
                await DhikrNotifications.instance.scheduleReminderGroup(
                  'windowed',
                  windowedKey: key,
                );
              }
            }
          } else {
            await DhikrNotifications.instance.scheduleReminderGroup(group);
          }
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(isEnglish
              ? 'Settings were saved, but scheduling needs attention: $error'
              : 'تم حفظ الإعدادات، لكن تعذر تحديث جدول التنبيهات: $error'),
        ));
      }
    } finally {
      _flushingSchedules = false;
      // A change can arrive immediately after the drain loop checks empty.
      if (_pendingGroups.isNotEmpty) {
        _scheduleTimer?.cancel();
        _scheduleTimer = Timer(const Duration(milliseconds: 100), _flushSchedules);
      }
    }
  }

  Future<void> _setToggle({
    required String key,
    required bool value,
    required VoidCallback updateUi,
    required String group,
    String? windowedKey,
    bool rebuildAllWindowed = false,
  }) async {
    updateUi();
    await _store(key, value);
    if (value) {
      final granted = await _ensureNotificationPermission();
      if (!granted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('يرجى السماح بإشعارات قُوت من إعدادات الهاتف.'))));
      }
    }
    _queueSchedule(group, windowedKey: windowedKey, rebuildAllWindowed: rebuildAllWindowed);
  }

  Future<void> _pickDaily(String key) async {
    final initial = key == 'morning' ? morningTime : key == 'evening' ? eveningTime : fridayKahfTime;
    final picked = await _pick(initial);
    if (picked == null || !mounted) return;
    setState(() {
      if (key == 'morning') morningTime = picked;
      else if (key == 'evening') eveningTime = picked;
      else fridayKahfTime = picked;
    });
    final prefix = key == 'morning' ? 'notify_morning' : key == 'evening' ? 'notify_evening' : 'notify_friday_kahf';
    await _store('${prefix}_hour', picked.hour);
    await _store('${prefix}_minute', picked.minute);
    _queueSchedule(key == 'friday' ? 'friday' : 'windowed', windowedKey: key == 'friday' ? null : key);
  }

  Future<void> _pickWindow(bool isStart) async {
    final picked = await _pick(isStart ? activeStart : activeEnd);
    if (picked == null || !mounted) return;
    setState(() { if (isStart) activeStart = picked; else activeEnd = picked; });
    final prefix = isStart ? 'notify_window_start' : 'notify_window_end';
    await _store('${prefix}_hour', picked.hour);
    await _store('${prefix}_minute', picked.minute);
    _queueSchedule('windowed', rebuildAllWindowed: true);
    await _refreshFloatingSchedule();
  }

  Future<void> _refreshFloatingSchedule() async {
    try {
      await FloatingAdhkarService.reschedule();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(isEnglish
              ? 'Could not update the floating-adhkar schedule: $error'
              : 'تعذر تحديث جدول الأذكار العائمة: $error'),
        ));
      }
    }
  }

  Future<void> _toggleFloatingAdhkar(bool value) async {
    setState(() => floatingAdhkar = value);
    await _store(FloatingAdhkarService.boolKey, value);
    if (value) {
      final granted = await _ensureNotificationPermission();
      if (!granted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('يرجى السماح بإشعارات قُوت من إعدادات الهاتف.')),
        ));
      }
    }
    await _refreshFloatingSchedule();
  }

  Future<void> _setFloatingInterval(int value) async {
    setState(() => floatingIntervalMinutes = value);
    await _store(FloatingAdhkarService.intervalKey, value);
    await _refreshFloatingSchedule();
  }

  Future<void> _setInterval(String key, int value, String windowedKey) async {
    setState(() {
      if (key == 'notify_morning_interval_minutes') morningIntervalMinutes = value;
      else if (key == 'notify_evening_interval_minutes') eveningIntervalMinutes = value;
      else salawatIntervalMinutes = value;
    });
    await _store(key, value);
    _queueSchedule('windowed', windowedKey: windowedKey);
  }

  Widget _intervalPicker({required int value, required ValueChanged<int> onChanged}) {
    final safeValue = _intervalOptions.contains(value) ? value : 60;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, end: 8, bottom: 8),
      child: Row(children: [
        Expanded(child: Text(isEnglish ? 'Repeat every' : 'تكرار التنبيه كل', style: const TextStyle(fontSize: 13))),
        DropdownButton<int>(
          value: safeValue,
          items: _intervalOptions.map((minutes) => DropdownMenuItem<int>(value: minutes, child: Text(_intervalLabel(minutes)))).toList(),
          onChanged: (newValue) { if (newValue != null) onChanged(newValue); },
        ),
      ]),
    );
  }

  Widget _tile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    Widget? extra,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .3)),
      ),
      child: Column(children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr(title), style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(tr(subtitle), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          value: value,
          onChanged: onChanged,
        ),
        if (value && extra != null) extra,
      ]),
    );
  }

  Widget _timeButton(String label, TimeOfDay time, VoidCallback onTap) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(onPressed: onTap, icon: const Icon(Icons.schedule), label: Text('$label: ${_timeLabel(time)}')),
  );

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('إعدادات التنبيهات'))),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const BackgroundReliabilityCard(),
        const SizedBox(height: 8),
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isEnglish ? 'Shared reminder window' : 'الفترة المشتركة للتنبيهات', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(isEnglish ? 'Applies to morning adhkar, evening adhkar and salawat.' : 'تُطبَّق على أذكار الصباح والمساء والصلاة على النبي ﷺ.', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
            const SizedBox(height: 8),
            _timeButton(isEnglish ? 'Starts at' : 'يبدأ من', activeStart, () => _pickWindow(true)),
            _timeButton(isEnglish ? 'Ends at' : 'ينتهي عند', activeEnd, () => _pickWindow(false)),
            Text(isEnglish ? 'If the end time is earlier than the start time, the window continues overnight.' : 'إذا كان وقت النهاية قبل البداية، تمتد الفترة إلى اليوم التالي.', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.5)),
          ]),
        ),
        _tile(
          title: tr('أذكار الصباح'),
          subtitle: isEnglish ? 'Repeat within the shared time window' : 'يتكرر داخل الفترة المشتركة التي حددتها',
          value: morning,
          onChanged: (value) => _setToggle(
            key: 'notify_morning_enabled', value: value,
            updateUi: () => setState(() => morning = value),
            group: 'windowed', windowedKey: 'morning',
          ),
          extra: Column(children: [
            _timeButton(isEnglish ? 'First reminder' : 'أول تنبيه', morningTime, () => _pickDaily('morning')),
            _intervalPicker(value: morningIntervalMinutes, onChanged: (value) => _setInterval('notify_morning_interval_minutes', value, 'morning')),
          ]),
        ),
        _tile(
          title: tr('أذكار المساء'),
          subtitle: isEnglish ? 'Repeat within the shared time window' : 'يتكرر داخل الفترة المشتركة التي حددتها',
          value: evening,
          onChanged: (value) => _setToggle(
            key: 'notify_evening_enabled', value: value,
            updateUi: () => setState(() => evening = value),
            group: 'windowed', windowedKey: 'evening',
          ),
          extra: Column(children: [
            _timeButton(isEnglish ? 'First reminder' : 'أول تنبيه', eveningTime, () => _pickDaily('evening')),
            _intervalPicker(value: eveningIntervalMinutes, onChanged: (value) => _setInterval('notify_evening_interval_minutes', value, 'evening')),
          ]),
        ),
        _tile(
          title: tr('الصلاة على النبي ﷺ'),
          subtitle: isEnglish ? 'Repeat from the start of the shared window' : 'يتكرر من بداية الفترة المشتركة',
          value: salawat,
          onChanged: (value) => _setToggle(
            key: 'notify_salawat_enabled', value: value,
            updateUi: () => setState(() => salawat = value),
            group: 'windowed', windowedKey: 'salawat',
          ),
          extra: _intervalPicker(value: salawatIntervalMinutes, onChanged: (value) => _setInterval('notify_salawat_interval_minutes', value, 'salawat')),
        ),
        _tile(
          title: tr('الأذكار العائمة', 'Floating adhkar'),
          subtitle: isEnglish
              ? 'Short remembrance notifications within the shared notification window selected above.'
              : 'إشعارات قصيرة بأذكار متنوعة داخل الفترة المشتركة للتنبيهات التي حددتها أعلى الصفحة.',
          value: floatingAdhkar,
          onChanged: _toggleFloatingAdhkar,
          extra: _intervalPicker(
            value: floatingIntervalMinutes,
            onChanged: _setFloatingInterval,
          ),
        ),
        _tile(
          title: tr('تذكير قراءة سورة الكهف يوم الجمعة'),
          subtitle: isEnglish ? 'A weekly reminder every Friday' : 'تنبيه أسبوعي يوم الجمعة لتذكيرك بقراءة سورة الكهف',
          value: fridayKahf,
          onChanged: (value) => _setToggle(
            key: 'notify_friday_kahf_enabled', value: value,
            updateUi: () => setState(() => fridayKahf = value),
            group: 'friday',
          ),
          extra: _timeButton(isEnglish ? 'Reminder time' : 'موعد التذكير', fridayKahfTime, () => _pickDaily('friday')),
        ),
        const SizedBox(height: 6),
        Text(isEnglish ? 'Prayer-related hadith' : 'أحاديث مرتبطة بمواقيت الصلاة', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 8),
        _tile(
          title: tr('حديث قبل كل صلاة'),
          subtitle: isEnglish ? 'A hadith reminder before each prayer' : 'تنبيه بحديث نبوي قبل كل صلاة حسب موعدها',
          value: prePrayerHadith,
          onChanged: (value) => _setToggle(
            key: 'notify_pre_prayer_hadith_enabled', value: value,
            updateUi: () => setState(() => prePrayerHadith = value),
            group: 'prayer_content',
          ),
        ),
        if (prePrayerHadith)
          Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .3))),
            child: Row(children: [
              Expanded(child: Text(tr('موعد تنبيه الحديث قبل الصلاة'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
              DropdownButton<int>(
                value: prayerLead,
                items: const [1, 5, 10, 15, 20, 30].map((value) => DropdownMenuItem(value: value, child: Text(isEnglish ? '$value min' : '$value دقيقة'))).toList(),
                onChanged: (value) async {
                  if (value == null) return;
                  setState(() => prayerLead = value);
                  await _store('notify_prayer_lead_minutes', value);
                  _queueSchedule('prayer_content');
                },
              ),
            ]),
          ),
        const SizedBox(height: 8),
        Text(
          isEnglish
              ? 'Prayer-related hadith reminders require a saved location. Notifications and background restrictions can be reviewed above.'
              : 'تحتاج تنبيهات الأحاديث المرتبطة بمواقيت الصلاة إلى تحديد موقعك. يمكنك مراجعة أذونات الإشعارات والعمل في الخلفية بالأعلى.',
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.6),
        ),
      ]),
    );
  }
}

class LocationSettingsPage extends StatefulWidget {
  const LocationSettingsPage({super.key});
  @override
  State<LocationSettingsPage> createState() => _LocationSettingsPageState();
}
class _LocationSettingsPageState extends State<LocationSettingsPage> {
  double? lat, lon;
  String place = isEnglish ? 'Location has not been set yet' : 'لم يتم تحديد الموقع بعد';
  bool loading = false;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final p = await QoootPrefs.instance();
    lat = p.getDouble('prayer_latitude'); lon = p.getDouble('prayer_longitude');
    if (lat != null && lon != null) await _resolve(lat!, lon!);
    if (mounted) setState(() {});
  }
  Future<void> _resolve(double a, double b) async {
    try {
      final marks = await _placemarksInAppLanguage(a, b);
      if (marks.isNotEmpty) {
        final m = marks.first;
        place = [m.locality, m.subAdministrativeArea, m.country]
            .whereType<String>()
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .join(isEnglish ? ', ' : '، ');
      }
    } catch (_) { place = tr('الموقع محفوظ'); }
  }
  Future<void> _update() async {
    setState(() => loading = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception(tr('فعّل خدمة الموقع في الهاتف أولًا.'));
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception(tr('لم يُسمح للتطبيق بالوصول إلى الموقع.'));
      final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 20)));
      final updatedLatitude = position.latitude;
      final updatedLongitude = position.longitude;
      final p = await QoootPrefs.instance();
      await p.setDouble('prayer_latitude', updatedLatitude);
      await p.setDouble('prayer_longitude', updatedLongitude);
      appPrayerCoordinates.value = (
        latitude: updatedLatitude,
        longitude: updatedLongitude,
      );
      lat = updatedLatitude;
      lon = updatedLongitude;
      // Use the non-null coordinates returned by Geolocator directly.
      // The nullable UI fields above are only for displaying saved values.
      await _resolve(updatedLatitude, updatedLongitude);
      await DhikrNotifications.instance.schedulePrayerReminders(
        updatedLatitude,
        updatedLongitude,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم تحديث الموقع بنجاح.'))));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')))); }
    finally { if (mounted) setState(() => loading = false); }
  }
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(appBar: AppBar(title: Text(tr('إعدادات الموقع'))), body: ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .35))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(Icons.location_on_outlined, color: colors.primary), const SizedBox(width: 10), Text(tr('الموقع الحالي'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))]),
          const SizedBox(height: 12), Text(place, style: TextStyle(color: colors.onSurface, fontSize: 15)),
          if (lat != null && lon != null) ...[const SizedBox(height: 8), SelectableText(isEnglish ? 'Latitude: ${lat!.toStringAsFixed(5)}\nLongitude: ${lon!.toStringAsFixed(5)}' : 'خط العرض: ${lat!.toStringAsFixed(5)}\nخط الطول: ${lon!.toStringAsFixed(5)}', style: TextStyle(color: colors.onSurfaceVariant, height: 1.6))],
          const SizedBox(height: 15), SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: loading ? null : _update, icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.my_location), label: Text(loading ? tr('جارٍ تحديد الموقع...') : tr('تحديث موقعي')))),
        ])),
      const SizedBox(height: 14), Text(tr('يُستخدم الموقع لحساب مواقيت الصلاة وجدولة التنبيهات قبل الصلاة. لا يعرض التطبيق موقعك للآخرين.'), style: TextStyle(color: colors.onSurfaceVariant, height: 1.6)),
    ]));
  }
}

class AboutAppPage extends StatelessWidget {
  const AboutAppPage({super.key});
  Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم النسخ.'))));
  }
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(appBar: AppBar(title: Text(tr('عن التطبيق'))), body: ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .35))),
        child: Column(children: [Container(width: 76, height: 76, decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(24)), child: ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/branding/qoout_icon.png', fit: BoxFit.cover, cacheWidth: 228, cacheHeight: 228))),
          const SizedBox(height: 14), Text(isEnglish ? 'Qoout' : 'قُوت', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: colors.onSurface)),
          const SizedBox(height: 7), Text(isEnglish ? 'Nourishment for the soul and mind' : 'غذاء الروح والعقل', style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 18), Text(isEnglish ? 'Qoout helps you maintain daily remembrance, read Prophetic hadiths and duas, follow prayer times and find the Qibla, with helpful reminders in a calm and simple experience.' : 'تطبيق قُوت يعينك على المحافظة على الأذكار اليومية، وقراءة الأحاديث النبوية والأدعية، ومعرفة مواقيت الصلاة واتجاه القبلة، مع أدوات للتذكير والتنظيم.', textAlign: TextAlign.center, style: TextStyle(height: 1.8, color: colors.onSurface)),
        ])),
      const SizedBox(height: 16),
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .35))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('عن المطوّر', 'About the developer'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)), const SizedBox(height: 12),
          Text(isEnglish ? 'Ahmed Elshafey' : 'أحمد الشافعي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: colors.primary)),
          const SizedBox(height: 4), Text(isEnglish ? 'Oracle APEX & Fusion Developer' : 'مطور Oracle APEX وFusion', style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 14),
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.email_outlined), title: Text(tr('البريد الإلكتروني', 'Email')), subtitle: const SelectableText('ahmed0elshafey0@gmail.com'), trailing: IconButton(onPressed: () => _copy(context, 'ahmed0elshafey0@gmail.com'), icon: const Icon(Icons.copy))),
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.link), title: const Text('LinkedIn'), subtitle: const SelectableText('linkedin.com/in/ahmed0elshafey0'), trailing: IconButton(onPressed: () => _copy(context, 'https://www.linkedin.com/in/ahmed0elshafey0'), icon: const Icon(Icons.copy))),
        ])),
      const SizedBox(height: 14), Center(child: Text(tr('صُنع بعناية لخدمة الذكر اليومي', 'Made with care for daily remembrance'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12))),
    ]));
  }
}
