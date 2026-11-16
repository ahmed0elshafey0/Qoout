import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;
import 'package:qoout/notification_policy.dart';
import 'package:qoout/timed_reminders.dart';

void main() {
  setUpAll(data.initializeTimeZones);
  test('turning off a system-sound prayer persists off', () {
    expect(savedAdhanMode(enabled: false, systemSound: true), 'off');
    expect(savedAdhanMode(enabled: false, systemSound: false), 'off');
    expect(savedAdhanMode(enabled: true, systemSound: true), 'system');
    expect(savedAdhanMode(enabled: true, systemSound: false), 'adhan');
  });
  test('prayer content cannot postpone short salawat queue renewal', () {
    const shortQueue = 13 * 60 * 60 * 1000;
    const fiveDays = 5 * 24 * 60 * 60 * 1000;
    expect(earlierRefresh(shortQueue, fiveDays), shortQueue);
    expect(earlierRefresh(fiveDays, shortQueue), shortQueue);
    expect(earlierRefresh(0, fiveDays), fiveDays);
  });
  test('weekly Kahf and floating window retain wall time across Cairo DST', () {
    final cairo = tz.getLocation('Africa/Cairo');
    final anchor = tz.TZDateTime(cairo, 2026, 4, 17, 9);
    final friday = reminderCivilDay(anchor, 7, hour: 9, minute: 0);
    expect(friday.weekday, DateTime.friday);
    expect(friday.hour, 9);
    expect(friday.difference(anchor).inHours, 167);
    final midnight = tz.TZDateTime(cairo, 2026, 4, 23);
    final window = reminderCivilDay(midnight, 1, hour: 6, minute: 30);
    expect(window.day, 24);
    expect(window.hour, 6);
    expect(window.minute, 30);
  });
  test('native reminder carries civil time, destination and bounded expiry',
      () {
    final when =
        tz.TZDateTime(tz.getLocation('Asia/Kolkata'), 2026, 11, 15, 7, 15);
    final row = TimedReminders.event(
        id: 190000,
        when: when,
        title: 'ورد',
        body: 'تذكير',
        channelId: 'khatma',
        channelName: 'ختمة',
        payload: 'quran_khatma');
    expect(row['hour'], 7);
    expect(row['minute'], 15);
    expect(row['payload'], 'quran_khatma');
    expect(row['maxDelayMs'], 600000);
  });
}
