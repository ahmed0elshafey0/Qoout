package com.example.dhikr_app;

import java.util.Calendar;
import java.util.Locale;
import java.util.TimeZone;

/** Clock/expiry policy kept free of Android APIs for direct JVM verification. */
public final class ReminderTimingPolicy {
    private ReminderTimingPolicy() {}

    public enum Delivery { EARLY, DELIVER, EXPIRED }

    public static long wallTimeMillis(
            int year, int month, int day, int hour, int minute, TimeZone zone) {
        Calendar calendar = Calendar.getInstance(zone, Locale.ROOT);
        calendar.clear();
        calendar.setLenient(false);
        calendar.set(year, month - 1, day, hour, minute, 0);
        return calendar.getTimeInMillis();
    }

    public static Delivery delivery(long now, long scheduledAt, long maxDelayMillis) {
        if (now < scheduledAt) return Delivery.EARLY;
        if (maxDelayMillis <= 0 || now - scheduledAt > maxDelayMillis) {
            return Delivery.EXPIRED;
        }
        return Delivery.DELIVER;
    }
}
