part of '../main.dart';

Future<void>? _initialPrayerLocationTask;
Future<void> _ensureInitialPrayerLocation(BuildContext context) =>
    _initialPrayerLocationTask ??= _askInitialPrayerLocation(
      context,
    ).whenComplete(() => _initialPrayerLocationTask = null);

Future<Position> _readPrayerPosition() async {
  try {
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 12),
      ),
    );
  } on TimeoutException {
    if (!Platform.isAndroid) rethrow;
    return Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        forceLocationManager: true,
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 45),
      ),
    );
  }
}

Future<String> _prayerPlaceLabel(double latitude, double longitude) async {
  final saved = await _savedPrayerPlaceName(latitude, longitude);
  if (saved != null && saved.trim().isNotEmpty) return saved;
  final language = isEnglish ? 'en' : 'ar';
  final key = 'prayer_gps_label_$language';
  final fallback = '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';
  final prefs = await QoootPrefs.instance();
  try {
    final cached = jsonDecode(prefs.getString(key) ?? 'null');
    if (cached is List && cached.length == 3 &&
        cached[0] == latitude && cached[1] == longitude &&
        cached[2] is String && (cached[2] as String).isNotEmpty) {
      return cached[2] as String;
    }
  } catch (_) {
    // An unreadable cache does not affect the saved coordinates.
  }
  try {
    final marks = await _placemarksInAppLanguage(latitude, longitude)
        .timeout(const Duration(seconds: 3));
    if (marks.isEmpty) return fallback;
    final place = marks.first;
    final name = [place.locality, place.subAdministrativeArea, place.administrativeArea]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toSet()
        .join(language == 'en' ? ', ' : '، ');
    if (name.isEmpty) return fallback;
    if (prefs.getDouble('prayer_latitude') == latitude &&
        prefs.getDouble('prayer_longitude') == longitude &&
        prefs.getString('prayer_location_source') == 'gps') {
      await prefs.setString(key, jsonEncode([latitude, longitude, name]));
      unawaited(QooutHomeWidgetService.refreshPrayerTimes());
    }
    return name;
  } catch (_) {
    return fallback;
  }
}

Future<void> _savePrayerPlace(
  double latitude,
  double longitude, {
  required String source,
  required String nameAr,
  required String nameEn,
}) async {
  final prefs = await QoootPrefs.instance();
  await prefs.setDouble('prayer_latitude', latitude);
  await prefs.setDouble('prayer_longitude', longitude);
  await prefs.setString('prayer_location_source', source);
  await prefs.setString('prayer_location_name_ar', nameAr);
  await prefs.setString('prayer_location_name_en', nameEn);
  appPrayerCoordinates.value = (latitude: latitude, longitude: longitude);
  try {
    await DhikrNotifications.instance.schedulePrayerReminders(
      latitude,
      longitude,
    );
  } catch (error) {
    // A valid saved location remains usable even if scheduling needs a retry.
    debugPrint('Location saved; prayer scheduling failed: $error');
    await prefs.remove('notify_schedule_refresh_due_ms');
  }
}

Future<String?> _savedPrayerPlaceName(double latitude, double longitude) async {
  final prefs = await QoootPrefs.instance();
  if (prefs.getDouble('prayer_latitude') != latitude ||
      prefs.getDouble('prayer_longitude') != longitude) {
    return null;
  }
  final source = prefs.getString('prayer_location_source');
  if (source != 'manual' && source != 'cairo_default') return null;
  final name = prefs.getString(
    isEnglish ? 'prayer_location_name_en' : 'prayer_location_name_ar',
  );
  if (source == 'cairo_default') {
    return isEnglish
        ? 'Cairo · default location'
        : 'القاهرة · الموقع الافتراضي';
  }
  return name;
}

Future<void> _askInitialPrayerLocation(BuildContext context) async {
  final prefs = await QoootPrefs.instance();
  if (prefs.getDouble('prayer_latitude') != null &&
      prefs.getDouble('prayer_longitude') != null) {
    return;
  }
  if (!context.mounted) return;
  final allowed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(tr('تحديد موقع مواقيت الصلاة', 'Prayer location')),
      content: Text(
        tr(
          'نستخدم موقعك لحساب مواقيت الصلاة. إذا لم تسمح بتحديده، سنعرض مواقيت القاهرة مؤقتًا، ويمكنك اختيار موقعك يدويًا من المزيد ← إعدادات الموقع.',
          'Allow location for prayer times. Otherwise Cairo will be used; you can select a location manually in More → Location settings.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(tr('ليس الآن', 'Not now')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(tr('تحديد موقعي', 'Use my location')),
        ),
      ],
    ),
  );
  if (allowed == true && context.mounted) {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.denied &&
          permission != LocationPermission.deniedForever &&
          await ensureDeviceLocationEnabled()) {
        final position = await _readPrayerPosition();
        await _savePrayerPlace(
          position.latitude,
          position.longitude,
          source: 'gps',
          nameAr: '',
          nameEn: '',
        );
        return;
      }
    } catch (error) {
      debugPrint('Initial location unavailable: $error');
    }
  }
  // Do not replace a manual selection made while the permission dialog was open.
  final latest = await QoootPrefs.instance();
  if (latest.getDouble('prayer_latitude') == null ||
      latest.getDouble('prayer_longitude') == null) {
    await _savePrayerPlace(
      30.0444,
      31.2357,
      source: 'cairo_default',
      nameAr: 'القاهرة',
      nameEn: 'Cairo',
    );
  }
}

class _ManualPrayerLocationPage extends StatefulWidget {
  const _ManualPrayerLocationPage();
  @override
  State<_ManualPrayerLocationPage> createState() =>
      _ManualPrayerLocationState();
}

class _ManualPrayerLocationState extends State<_ManualPrayerLocationPage> {
  List<Map<String, dynamic>>? countries;
  Map<String, dynamic>? country;
  String query = '';
  String? error;
  bool saving = false;
  final search = TextEditingController();
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final rows =
          (jsonDecode(
                    await rootBundle.loadString(
                      'assets/locations/regions.json',
                    ),
                  )
                  as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
      if (mounted) setState(() => countries = rows);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = tr('تعذر فتح قائمة المواقع', 'Could not load locations'),
        );
      }
    }
  }

  String label(Map<String, dynamic> row) =>
      '${row[isEnglish ? 'name' : 'ar'] ?? row['name']}';
  String normalized(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp('[ً-ْ]'), '');
  Future<void> select(Map<String, dynamic> region) async {
    if (saving) return;
    final selectedCountry = country!;
    setState(() => saving = true);
    try {
      await _savePrayerPlace(
        (region['lat'] as num).toDouble(),
        (region['lon'] as num).toDouble(),
        source: 'manual',
        nameAr: '${region['ar']}، ${selectedCountry['ar']}',
        nameEn: '${region['name']}, ${selectedCountry['name']}',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('تعذر حفظ الموقع', 'Could not save location')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = country == null
        ? countries ?? <Map<String, dynamic>>[]
        : (country!['regions'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
    final filtered =
        rows
            .where(
              (row) => normalized(
                '${row['name']} ${row['ar']}',
              ).contains(normalized(query)),
            )
            .toList()
          ..sort((a, b) => label(a).compareTo(label(b)));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          country == null
              ? tr('اختر الدولة', 'Choose country')
              : label(country!),
        ),
        leading: BackButton(
          onPressed: saving
              ? null
              : () {
                  if (country == null) {
                    Navigator.pop(context);
                  } else {
                    setState(() {
                      country = null;
                      query = '';
                      search.clear();
                    });
                  }
                },
        ),
      ),
      body: saving
          ? const Center(child: CircularProgressIndicator())
          : countries == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Text(error!),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: search,
                    cursorColor: appPalette.icon,
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search, color: appPalette.icon),
                      hintText: country == null
                          ? tr('ابحث عن دولة', 'Search countries')
                          : tr('ابحث عن محافظة أو منطقة', 'Search regions'),
                    ),
                    onChanged: (value) => setState(() => query = value),
                  ),
                ),
                if (country != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      tr(
                        'اختر المحافظة أو المنطقة. المواقيت تقديرية حسب إحداثيات المنطقة؛ استخدم GPS لدقة موقعك. تعرض الأوقات حسب توقيت هاتفك.',
                        'Choose a region. Times use representative region coordinates; GPS gives a more precise location. Times follow your phone timezone.',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(child: Text(tr('لا توجد نتائج', 'No results')))
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final row = filtered[index];
                            return ListTile(
                              leading: Icon(
                                country == null
                                    ? Icons.public
                                    : Icons.location_on_outlined,
                                color: appPalette.icon,
                              ),
                              title: Text(label(row)),
                              subtitle: !isEnglish && row['name'] != label(row)
                                  ? Text('${row['name']}')
                                  : null,
                              trailing: Icon(
                                Icons.chevron_right,
                                color: appPalette.icon,
                              ),
                              onTap: () {
                                if (country == null) {
                                  setState(() {
                                    country = row;
                                    query = '';
                                    search.clear();
                                  });
                                } else {
                                  select(row);
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
