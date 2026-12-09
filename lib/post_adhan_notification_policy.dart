import 'package:timezone/timezone.dart' as tz;

const defaultPrayerApproachMinutes = 10;

const defaultIqamaMinutes = <String, int>{
  'fajr': 20,
  'dhuhr': 15,
  'asr': 15,
  'maghrib': 10,
  'isha': 15,
};

bool hasIqamaOn(String? prayerKey, DateTime prayerDate) =>
    prayerKey != 'dhuhr' || prayerDate.weekday != DateTime.friday;

/// Backup visibility for adhan modes where Android provides no completion
/// callback. Native playback can show the counter earlier or later.
class PostAdhanNotificationPolicy {
  static const appearAfter = Duration(minutes: 5);

  static tz.TZDateTime? firstVisibleAt(
      tz.TZDateTime adhanTime, int iqamaAfterMinutes) {
    if (iqamaAfterMinutes <= appearAfter.inMinutes) return null;
    return adhanTime.add(appearAfter);
  }
}
