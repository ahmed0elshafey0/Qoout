import 'package:timezone/timezone.dart' as tz;

class ReminderOccurrence {
  const ReminderOccurrence({required this.when, required this.maxDelay});
  final tz.TZDateTime when;
  final Duration maxDelay;
}

/// Build civil clock times rather than adding durations to midnight. The latter
/// shifts a 07:00 reminder when a day contains a daylight-saving transition.
List<ReminderOccurrence> buildReminderOccurrences({
  required tz.TZDateTime now,
  required int firstMinute,
  required int intervalMinutes,
  required int windowStartMinute,
  required int windowEndMinute,
  int budget = 80,
  tz.TZDateTime? until,
  bool includeWindowEnd = true,
}) {
  if (intervalMinutes <= 0 || budget <= 0) return const [];
  if (firstMinute < 0 || firstMinute >= 1440 ||
      windowStartMinute < 0 || windowStartMinute >= 1440 ||
      windowEndMinute < 0 || windowEndMinute >= 1440) {
    throw ArgumentError('Reminder clock minutes must be between 0 and 1439.');
  }
  final crossesMidnight = windowEndMinute <= windowStartMinute;
  final exclusiveEnd = windowEndMinute == windowStartMinute || !includeWindowEnd;
  final endMinute = windowEndMinute + (crossesMidnight ? 1440 : 0);
  var startMinute = firstMinute;
  if (crossesMidnight && startMinute < windowStartMinute) {
    startMinute += 1440;
  } else if (!crossesMidnight && startMinute < windowStartMinute) {
    startMinute = windowStartMinute;
  }
  final result = <ReminderOccurrence>[];
  // Include the previous day's overnight window when now is after midnight.
  for (var day = crossesMidnight ? -1 : 0; day < 300 && result.length < budget; day++) {
    final date = DateTime.utc(now.year, now.month, now.day + day);
    if (until != null && date.isAfter(DateTime.utc(until.year, until.month, until.day))) break;
    final windowEnd = tz.TZDateTime(
      now.location, date.year, date.month, date.day,
      endMinute ~/ 60, endMinute % 60,
    ).add(Duration(minutes: exclusiveEnd ? 0 : 1));
    for (var clockMinute = startMinute;
        exclusiveEnd ? clockMinute < endMinute : clockMinute <= endMinute;
        clockMinute += intervalMinutes) {
      final when = tz.TZDateTime(
        now.location, date.year, date.month, date.day,
        clockMinute ~/ 60, clockMinute % 60,
      );
      // A nonexistent DST clock time must not become a different hour.
      if (when.hour != (clockMinute ~/ 60) % 24 || when.minute != clockMinute % 60) continue;
      if (!when.isAfter(now) || (until != null && when.isAfter(until))) continue;
      var delay = windowEnd.difference(when);
      if (delay > const Duration(minutes: 30)) delay = const Duration(minutes: 30);
      if (delay <= Duration.zero) continue;
      result.add(ReminderOccurrence(when: when, maxDelay: delay));
      if (result.length >= budget) break;
    }
  }
  return result;
}

/// The native planner keeps predictions on disk. Only the near part of these
/// predictions is registered with AlarmManager. A slot repeats after 16 civil days.
int reminderDaySlot(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay % 16;

int reminderMinuteId(int base, DateTime when) =>
    base + reminderDaySlot(when) * 1440 + when.hour * 60 + when.minute;

/// A daily remembrance that meets a prayer moves to the end of quiet time.
/// Merge overlapping quiet windows and coalesce repeats moved to the same minute.
List<ReminderOccurrence> applyPrayerQuietTimes(
  List<ReminderOccurrence> occurrences,
  List<({DateTime start, DateTime end})> windows, {
  required bool defer,
  required tz.TZDateTime now,
  required tz.TZDateTime until,
  required int windowStart,
  required int windowEnd,
}) {
  bool allowed(tz.TZDateTime time) {
    final minute = time.hour * 60 + time.minute;
    return windowStart == windowEnd || (windowStart < windowEnd
        ? minute >= windowStart && minute <= windowEnd
        : minute >= windowStart || minute <= windowEnd);
  }

  // Merge adjacent/overlapping prayer windows once, including custom long iqamas.
  final merged = <({DateTime start, DateTime end})>[];
  for (final w in windows.toList()..sort((a, b) => a.start.compareTo(b.start))) {
    if (merged.isEmpty || w.start.isAfter(merged.last.end)) {
      merged.add(w);
    } else if (w.end.isAfter(merged.last.end)) {
      merged[merged.length - 1] = (start: merged.last.start, end: w.end);
    }
  }
  final byTime = <int, ReminderOccurrence>{};
  for (final occurrence in occurrences) {
    var when = occurrence.when;
    var excluded = false;
    for (final window in merged) {
      if (window.start.isAfter(when)) break;
      if (!when.isBefore(window.end)) continue;
      if (!defer) { excluded = true; break; }
      // Prefer the first eligible minute after quiet time. If this crosses the
      // window end, use the last eligible minute before this quiet period.
      final after = tz.TZDateTime.from(window.end, now.location);
      final before = tz.TZDateTime.from(window.start, now.location)
          .subtract(const Duration(minutes: 1));
      when = allowed(after) ? after : before;
      excluded = !allowed(when) || merged.any((w) => !when.isBefore(w.start) && when.isBefore(w.end));
      break;
    }
    if (excluded || !when.isAfter(now) || when.isAfter(until)) continue;
    final clockMinute = when.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    byTime[clockMinute] = ReminderOccurrence(when: when, maxDelay: occurrence.maxDelay);
  }
  return byTime.values.toList()..sort((a, b) => a.when.compareTo(b.when));
}
