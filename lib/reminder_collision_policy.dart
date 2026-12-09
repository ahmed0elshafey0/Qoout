import 'package:timezone/timezone.dart' as tz;

/// Actual recurrence for general adhkar. The UI continues to show the saved
/// value, but the native delivery clock uses one extra minute.
int effectiveGeneralDhikrIntervalMinutes(int selectedMinutes) =>
    selectedMinutes.clamp(20, 1440).toInt() + 1;

/// The general/floating adhkar queue is anchored to the shared notification
/// window and fires on whole-minute boundaries. Its alarms can be
/// renewed independently of salawat, so calculate overlaps from the *saved
/// recurrence*, not only from a snapshot of alarms owned by another queue.
/// This also covers reminders that were already scheduled before an upgrade.
bool floatingAdhkarMatchesClock(
  tz.TZDateTime when, {
  required int windowStartMinute,
  required int windowEndMinute,
  required int intervalMinutes,
}) {
  if (intervalMinutes <= 0 || windowStartMinute == windowEndMinute) {
    return false;
  }
  final minute = when.hour * 60 + when.minute;
  final int elapsed;
  if (windowStartMinute < windowEndMinute) {
    // Floating adhkar treats the end of the window as exclusive.
    if (minute < windowStartMinute || minute >= windowEndMinute) return false;
    elapsed = minute - windowStartMinute;
  } else {
    // The window runs across midnight, e.g. 22:00 to 02:00.
    if (minute >= windowStartMinute) {
      elapsed = minute - windowStartMinute;
    } else if (minute < windowEndMinute) {
      elapsed = 1440 - windowStartMinute + minute;
    } else {
      return false;
    }
  }
  return elapsed % effectiveGeneralDhikrIntervalMinutes(intervalMinutes) == 0;
}

/// Keep the salawat alarm distinct from all types of dhikr. The previous
/// 30-second separation for morning/evening adhkar stays unchanged. When a
/// general/floating dhikr would fire at the same time, delay salawat by five
/// seconds. Native scheduling preserves this second-level precision across
/// restarts, unlike a foreground-only Dart timer.
tz.TZDateTime separateSalawatFromAdhkar(
  tz.TZDateTime when,
  Set<int> morningEveningDueMillis, {
  bool floatingEnabled = false,
  int floatingWindowStartMinute = 7 * 60,
  int floatingWindowEndMinute = 21 * 60,
  int floatingIntervalMinutes = 60,
}) {
  if (morningEveningDueMillis.contains(when.millisecondsSinceEpoch)) {
    return when.add(const Duration(seconds: 30));
  }
  if (floatingEnabled &&
      floatingAdhkarMatchesClock(
        when,
        windowStartMinute: floatingWindowStartMinute,
        windowEndMinute: floatingWindowEndMinute,
        intervalMinutes: floatingIntervalMinutes,
      )) {
    return when.add(const Duration(seconds: 5));
  }
  return when;
}
