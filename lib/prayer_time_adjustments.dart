import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'qoout_prefs.dart';

const prayerOffsetKeys = <String>['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

const prayerArabicNames = <String, String>{
  'fajr': 'الفجر',
  'dhuhr': 'الظهر',
  'asr': 'العصر',
  'maghrib': 'المغرب',
  'isha': 'العشاء',
};

class PrayerTimeAdjustments {
  PrayerTimeAdjustments._();

  static final ValueNotifier<Map<String, int>> offsets =
      ValueNotifier<Map<String, int>>({for (final key in prayerOffsetKeys) key: 0});
  static final ValueNotifier<int> globalOffsetMinutes = ValueNotifier<int>(0);

  static const String globalOffsetPreferenceKey = 'prayer_global_offset_minutes';

  static Map<String, int> read(SharedPreferences prefs) => {
        for (final key in prayerOffsetKeys)
          key: (prefs.getInt('prayer_offset_$key') ?? 0).clamp(-60, 60).toInt(),
      };

  static Future<void> load(SharedPreferences prefs) async {
    offsets.value = read(prefs);
    globalOffsetMinutes.value =
        (prefs.getInt(globalOffsetPreferenceKey) ?? 0).clamp(-60, 60).toInt();
  }

  static DateTime apply(DateTime original, String prayerKey,
      [Map<String, int>? source]) {
    final individualMinutes = (source ?? offsets.value)[prayerKey] ?? 0;
    final totalMinutes = globalOffsetMinutes.value + individualMinutes;
    return original.add(Duration(minutes: totalMinutes));
  }


  /// Persists the shared one-hour correction without changing any per-prayer
  /// minute adjustment.
  static Future<void> saveGlobalOffset(int value) async {
    const allowed = {-60, 0, 60};
    if (!allowed.contains(value)) {
      throw ArgumentError.value(value, 'value', 'Global offset must be -60, 0 or 60 minutes.');
    }
    final prefs = await QoootPrefs.instance();
    await prefs.setInt(globalOffsetPreferenceKey, value);
    globalOffsetMinutes.value = value;
  }

  /// Persists and publishes one prayer adjustment without touching the other
  /// four preferences. This keeps a manual correction isolated to its prayer.
  static Future<void> saveOne(String prayerKey, int value) async {
    if (!prayerOffsetKeys.contains(prayerKey)) {
      throw ArgumentError.value(prayerKey, 'prayerKey');
    }
    final normalizedValue = value.clamp(-60, 60).toInt();
    final prefs = await QoootPrefs.instance();
    await prefs.setInt('prayer_offset_$prayerKey', normalizedValue);

    offsets.value = {
      ...offsets.value,
      prayerKey: normalizedValue,
    };
  }

  /// Bulk save retained for callers that intentionally reset or configure all
  /// prayer offsets together.
  static Future<void> save(Map<String, int> values) async {
    final prefs = await QoootPrefs.instance();
    final normalized = <String, int>{};
    for (final key in prayerOffsetKeys) {
      final value = (values[key] ?? 0).clamp(-60, 60).toInt();
      normalized[key] = value;
      await prefs.setInt('prayer_offset_$key', value);
    }
    offsets.value = normalized;
  }
}
