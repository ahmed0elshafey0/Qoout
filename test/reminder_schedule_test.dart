import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:qoout/reminder_schedule.dart';

void main() {
  setUpAll(tz_data.initializeTimeZones);

  test('07:00 morning reminders stay at 07:00 on every queued day', () {
    final zone = tz.getLocation('Africa/Cairo');
    final events = buildReminderOccurrences(
      now: tz.TZDateTime(zone, 2026, 11, 13, 6, 50),
      firstMinute: 7 * 60, intervalMinutes: 1440,
      windowStartMinute: 6 * 60, windowEndMinute: 23 * 60,
    );
    expect(events, hasLength(80));
    expect(events.first.when.day, 13);
    for (final event in events) {
      expect(event.when.hour, 7);
      expect(event.when.minute, 0);
      expect(event.maxDelay, const Duration(minutes: 30));
    }
  });

  test('morning wall-clock time survives both DST transitions', () {
    final zone = tz.getLocation('America/New_York');
    for (final date in [DateTime(2026, 3, 7), DateTime(2026, 10, 31)]) {
      final events = buildReminderOccurrences(
        now: tz.TZDateTime(zone, date.year, date.month, date.day, 6),
        firstMinute: 7 * 60, intervalMinutes: 1440,
        windowStartMinute: 6 * 60, windowEndMinute: 23 * 60, budget: 4,
      );
      expect(events, hasLength(4));
      expect(events.map((event) => event.when.hour), everyElement(7));
      expect(events.map((event) => event.when.day).toSet(), hasLength(4));
    }
  });

  test('overnight windows include their remaining events after midnight', () {
    final zone = tz.getLocation('Africa/Cairo');
    final events = buildReminderOccurrences(
      now: tz.TZDateTime(zone, 2026, 11, 13, 2, 10),
      firstMinute: 23 * 60, intervalMinutes: 60,
      windowStartMinute: 22 * 60, windowEndMinute: 8 * 60,
      budget: 10,
    );
    expect(events.first.when, tz.TZDateTime(zone, 2026, 11, 13, 3));
    for (var i = 1; i < events.length; i++) {
      expect(events[i].when.isAfter(events[i - 1].when), isTrue);
    }
  });

  test('a reminder at the inclusive window end has a bounded expiry', () {
    final zone = tz.getLocation('Africa/Cairo');
    final events = buildReminderOccurrences(
      now: tz.TZDateTime(zone, 2026, 11, 13, 22, 50),
      firstMinute: 23 * 60, intervalMinutes: 1440,
      windowStartMinute: 6 * 60, windowEndMinute: 23 * 60, budget: 1,
    );
    expect(events.single.maxDelay, const Duration(minutes: 1));
  });
}
