import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/prayer_time_adjustments.dart';

void main() {
  test('headless initialization must recover the saved global Fajr offset', () async {
    SharedPreferences.setMockInitialValues({
      'prayer_global_offset_minutes': 60,
      'prayer_offset_fajr': -10,
    });
    // A fresh FlutterEngine does not inherit the main UI engine's notifiers.
    PrayerTimeAdjustments.globalOffsetMinutes.value = 0;
    PrayerTimeAdjustments.offsets.value = {
      for (final key in prayerOffsetKeys) key: 0,
    };
    final prefs = await SharedPreferences.getInstance();
    await PrayerTimeAdjustments.load(prefs);
    final rawFajr = DateTime(2026, 11, 18, 5, 0);
    expect(PrayerTimeAdjustments.apply(rawFajr, 'fajr'),
        DateTime(2026, 11, 18, 5, 50));
    // The other prayers must not inherit Fajr's individual adjustment.
    expect(PrayerTimeAdjustments.apply(rawFajr, 'dhuhr'),
        DateTime(2026, 11, 18, 6, 0));
    PrayerTimeAdjustments.globalOffsetMinutes.value = 0;
  });
}
