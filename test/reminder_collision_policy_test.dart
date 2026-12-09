import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:qoout/reminder_collision_policy.dart';

void main() {
  late tz.Location location;
  setUpAll(() {
    tz_data.initializeTimeZones();
    location = tz.getLocation('Africa/Cairo');
  });

  test('morning/evening collisions still get 30 seconds', () {
    final at = tz.TZDateTime(location, 2026, 11, 20, 7, 1);
    final result = separateSalawatFromAdhkar(
      at, {at.millisecondsSinceEpoch},
      floatingEnabled: true,
      floatingWindowStartMinute: 7 * 60 + 1,
      floatingWindowEndMinute: 20 * 60,
      floatingIntervalMinutes: 20,
    );
    expect(result.difference(at), const Duration(seconds: 30));
  });

  test('same-second general adhkar and salawat are 5 seconds apart', () {
    // A 20-minute choice actually runs every 21 minutes from 06:00.
    // 07:24 is 84 minutes later and coincides with salawat's clock minute.
    final at = tz.TZDateTime(location, 2026, 11, 19, 7, 24);
    final result = separateSalawatFromAdhkar(
      at, {},
      floatingEnabled: true,
      floatingWindowStartMinute: 6 * 60,
      floatingWindowEndMinute: 23 * 60,
      floatingIntervalMinutes: 20,
    );
    expect(result.difference(at), const Duration(seconds: 5));
    expect(result.second, 5);
  });

  test('salawat is unchanged if the general adhkar is not due', () {
    final at = tz.TZDateTime(location, 2026, 11, 20, 7, 11);
    expect(separateSalawatFromAdhkar(
      at, {},
      floatingEnabled: true,
      floatingWindowStartMinute: 7 * 60 + 1,
      floatingWindowEndMinute: 20 * 60,
      floatingIntervalMinutes: 60,
    ), at);
  });

  test('disabled floating adhkar does not postpone salawat', () {
    final at = tz.TZDateTime(location, 2026, 11, 19, 20);
    expect(separateSalawatFromAdhkar(
      at, {},
      floatingEnabled: false,
      floatingWindowStartMinute: 6 * 60,
      floatingWindowEndMinute: 23 * 60,
      floatingIntervalMinutes: 20,
    ), at);
  });

  test('general adhkar schedule excludes the window end', () {
    final at = tz.TZDateTime(location, 2026, 11, 20, 20);
    expect(floatingAdhkarMatchesClock(
      at,
      windowStartMinute: 7 * 60,
      windowEndMinute: 20 * 60,
      intervalMinutes: 60,
    ), isFalse);
  });

  test('the same collision check works across midnight', () {
    final beforeMidnight = tz.TZDateTime(location, 2026, 11, 20, 23, 1);
    final afterMidnight = tz.TZDateTime(location, 2026, 11, 21, 0, 2);
    for (final at in [beforeMidnight, afterMidnight]) {
      expect(floatingAdhkarMatchesClock(
        at,
        windowStartMinute: 22 * 60,
        windowEndMinute: 2 * 60,
        intervalMinutes: 60,
      ), isTrue);
    }
  });

  test('general adhkar uses selected interval plus one minute', () {
    expect(effectiveGeneralDhikrIntervalMinutes(10), 21);
    expect(effectiveGeneralDhikrIntervalMinutes(30), 31);
    expect(effectiveGeneralDhikrIntervalMinutes(60), 61);
    final at = tz.TZDateTime(location, 2026, 11, 19, 7, 1);
    expect(floatingAdhkarMatchesClock(at,
      windowStartMinute: 7 * 60 + 1,
      windowEndMinute: 20 * 60,
      intervalMinutes: 10), isTrue);
    expect(floatingAdhkarMatchesClock(at.add(const Duration(minutes: 10)),
      windowStartMinute: 7 * 60 + 1,
      windowEndMinute: 20 * 60,
      intervalMinutes: 10), isFalse);
    expect(floatingAdhkarMatchesClock(at.add(const Duration(minutes: 21)),
      windowStartMinute: 7 * 60 + 1,
      windowEndMinute: 20 * 60,
      intervalMinutes: 10), isTrue);
  });

  test('no general collision when its shared window has zero length', () {
    final at = tz.TZDateTime(location, 2026, 11, 20, 7, 1);
    expect(floatingAdhkarMatchesClock(
      at, windowStartMinute: 421, windowEndMinute: 421,
      intervalMinutes: 20,
    ), isFalse);
  });
}
