import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhikr_app/prayer_time_adjustments.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await PrayerTimeAdjustments.load(prefs);
  });

  test('global correction and individual prayer adjustment are combined', () async {
    final original = DateTime(2026, 11, 8, 12, 0);

    await PrayerTimeAdjustments.saveGlobalOffset(-60);
    await PrayerTimeAdjustments.saveOne('dhuhr', 12);

    expect(
      PrayerTimeAdjustments.apply(original, 'dhuhr'),
      original.add(const Duration(minutes: -48)),
    );
  });

  test('global correction does not change other prayer adjustments', () async {
    await PrayerTimeAdjustments.saveOne('asr', 7);
    await PrayerTimeAdjustments.saveGlobalOffset(60);

    expect(PrayerTimeAdjustments.offsets.value['asr'], 7);
    expect(PrayerTimeAdjustments.offsets.value['fajr'], 0);
    expect(PrayerTimeAdjustments.globalOffsetMinutes.value, 60);
  });
}
