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
}) {
  if (intervalMinutes <= 0 || budget <= 0) return const [];
  if (firstMinute < 0 || firstMinute >= 1440 ||
      windowStartMinute < 0 || windowStartMinute >= 1440 ||
      windowEndMinute < 0 || windowEndMinute >= 1440) {
    throw ArgumentError('Reminder clock minutes must be between 0 and 1439.');
  }
  final crossesMidnight = windowEndMinute <= windowStartMinute;
  final exclusiveEnd = windowEndMinute == windowStartMinute;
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
      if (!when.isAfter(now)) continue;
      var delay = windowEnd.difference(when);
      if (delay > const Duration(minutes: 30)) delay = const Duration(minutes: 30);
      if (delay <= Duration.zero) continue;
      result.add(ReminderOccurrence(when: when, maxDelay: delay));
      if (result.length >= budget) break;
    }
  }
  return result;
}
