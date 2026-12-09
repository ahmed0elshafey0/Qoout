import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:qoout/post_adhan_notification_policy.dart';

void main() {
  setUpAll(tz_data.initializeTimeZones);

  test('backup post-adhan notification starts at 05:00', () {
    final cairo = tz.getLocation('Africa/Cairo');
    final adhan = tz.TZDateTime(cairo, 2026, 11, 20, 12, 30);
    final firstVisible = PostAdhanNotificationPolicy.firstVisibleAt(adhan, 15);
    expect(firstVisible, isNotNull);
    expect(firstVisible!.difference(adhan), const Duration(minutes: 5));
    expect(firstVisible, tz.TZDateTime(cairo, 2026, 11, 20, 12, 35));
    // Native Chronometer is based on 'adhan', not 'firstVisible'.
    expect(firstVisible.difference(adhan).inSeconds, 300);
  });

  test('no backup alarm when iqama is within five minutes', () {
    final cairo = tz.getLocation('Africa/Cairo');
    final adhan = tz.TZDateTime(cairo, 2026, 11, 20, 5);
    for (final minutes in [1, 3, 5]) {
      expect(PostAdhanNotificationPolicy.firstVisibleAt(adhan, minutes), isNull);
    }
    expect(PostAdhanNotificationPolicy.firstVisibleAt(adhan, 6), isNotNull);
  });
  test('Friday removes Dhuhr iqama only', () {
    final thursday = DateTime(2026, 11, 19);
    final friday = DateTime(2026, 11, 20);
    final saturday = DateTime(2026, 11, 21);

    expect(hasIqamaOn('dhuhr', thursday), isTrue);
    expect(hasIqamaOn('dhuhr', friday), isFalse);
    expect(hasIqamaOn('dhuhr', saturday), isTrue);
    for (final key in ['fajr', 'asr', 'maghrib', 'isha']) {
      expect(hasIqamaOn(key, friday), isTrue);
    }
  });

  test('approach and per-prayer defaults', () {
    expect(defaultPrayerApproachMinutes, 10);
    expect(defaultIqamaMinutes, {
      'fajr': 20, 'dhuhr': 15, 'asr': 15, 'maghrib': 10, 'isha': 15,
    });
  });
}
