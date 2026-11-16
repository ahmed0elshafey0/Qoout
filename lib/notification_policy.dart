import 'package:timezone/timezone.dart' as tz;

/// Disabling always wins, including when the selected voice is the system sound.
String savedAdhanMode({required bool enabled, required bool systemSound}) =>
    !enabled
        ? 'off'
        : systemSound
            ? 'system'
            : 'adhan';

/// No group may postpone a renewal already required by another group.
int earlierRefresh(int current, int candidate) =>
    current <= 0 || candidate < current ? candidate : current;

/// Civil date arithmetic preserves the chosen local hour across DST boundaries.
tz.TZDateTime reminderCivilDay(tz.TZDateTime anchor, int days,
        {required int hour, required int minute}) =>
    tz.TZDateTime(anchor.location, anchor.year, anchor.month, anchor.day + days,
        hour, minute);
