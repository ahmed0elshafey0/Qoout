package com.example.dhikr_app;

/** Physical registration window. Calendar predictions beyond it stay on disk. */
public final class RollingAlarmPolicy {
    private RollingAlarmPolicy() {}
    public static final long DAY = 86_400_000L;
    public static final long TOP_UP = 4 * 3_600_000L;

    /** A delayed broadcast can still arrive throughout the grace interval. */
    public static boolean missed(long now, long due, long grace) {
        return now > due && now - due > grace;
    }

    public static boolean inReportWindow(long now, long timestamp) {
        return timestamp > 0 && timestamp >= now - 2 * DAY && timestamp <= now;
    }

    public static boolean missingEarlierPrayer(long due, Long nextSystemAlarm) {
        return nextSystemAlarm == null || nextSystemAlarm > due;
    }

    public static long horizon(String group) {
        return ("salawat".equals(group) || "floating".equals(group)) ? DAY : 7 * DAY;
    }

    public static int capacity(String group) {
        // Short-interval daily adhkar can generate 1,000+ occurrences per week.
        // Keep the earliest 48 per group armed; the rest are promoted in order.
        return ("morning".equals(group) || "evening".equals(group)) ? 48 : 80;
    }

    /** The input is ordered by trigger instant. Never displace an imminent
     * alarm with a prediction beyond the physical registration window. */
    public static <T> java.util.List<T> select(String group, long now, java.util.List<T> ordered,
                                               java.util.function.ToLongFunction<T> trigger) {
        java.util.List<T> selected = new java.util.ArrayList<>();
        for (T event : ordered) {
            long due = trigger.applyAsLong(event);
            if (due <= now) continue;
            if (!inside(group, now, due)) break;
            selected.add(event);
            if (selected.size() == capacity(group)) break;
        }
        return selected;
    }

    public static boolean matchesDelivery(long incoming, long expected, boolean legacyRow) {
        return incoming == expected || (legacyRow && incoming == -1L);
    }

    public static boolean inside(String group, long now, long due) {
        return due > now && due - now <= horizon(group);
    }
}
