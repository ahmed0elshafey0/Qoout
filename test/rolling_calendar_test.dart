import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;
import 'package:qoout/reminder_schedule.dart';

void main() {
  setUpAll(data.initializeTimeZones);

  test('conflicting evening is deferred each day including renewal during quiet', () {
    final zone = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime(zone, 2026, 11, 20, 16, 42);
    final until = now.add(const Duration(days: 7));
    final windows = [
      for (var day = 20; day <= 27; day++)
        (start: tz.TZDateTime(zone, 2026, 11, day, 16, 30),
         end: tz.TZDateTime(zone, 2026, 11, day, 17))
    ];
    final candidates = buildReminderOccurrences(now: now.subtract(const Duration(days: 1)),
        until: until, firstMinute: 990, intervalMinutes: 1440, windowStartMinute: 421,
        windowEndMinute: 1200);
    final moved = applyPrayerQuietTimes(candidates, windows, defer: true, now: now,
        until: until, windowStart: 421, windowEnd: 1200);
    expect(moved.length, 7);
    expect(moved.first.when, tz.TZDateTime(zone, 2026, 11, 20, 17));
    expect(moved.map((e) => e.when.hour), everyElement(17));
    final at = moved.first.when;
    final later = applyPrayerQuietTimes(candidates, windows, defer: true,
        now: now.add(const Duration(days: 1)), until: until, windowStart: 421, windowEnd: 1200);
    expect(reminderMinuteId(1030000, later.first.when),
        reminderMinuteId(1030000, moved[1].when));
    expect(reminderMinuteId(1030000, moved.last.when), isNot(reminderMinuteId(1030000, at)));
  });

  test('last eligible minute is used if quiet extends past window end', () {
    final zone = tz.getLocation('Africa/Cairo');
    final at = tz.TZDateTime(zone, 2026, 11, 20, 16, 30);
    final rows = applyPrayerQuietTimes([
      ReminderOccurrence(when: at, maxDelay: const Duration(minutes: 30)),
    ], [(start: at, end: at.add(const Duration(minutes: 30)))],
      defer: true, now: at.subtract(const Duration(hours: 1)),
      until: at.add(const Duration(days: 1)), windowStart: 421, windowEnd: 995);
    expect(rows.single.when, at.subtract(const Duration(minutes: 1)));
  });

  test('full-day recurrence respects the 24h end across midnight', () {
    final zone = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime(zone, 2026, 11, 20, 12);
    final until = now.add(const Duration(hours: 24));
    final rows = buildReminderOccurrences(now: now, until: until, firstMinute: 0,
        intervalMinutes: 20, windowStartMinute: 0, windowEndMinute: 0);
    expect(rows.length, 72);
    expect(rows.first.when, now.add(const Duration(minutes: 20)));
    expect(rows.last.when, until);
  });
}
