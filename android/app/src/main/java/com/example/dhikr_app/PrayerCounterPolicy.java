package com.example.dhikr_app;

import java.util.Calendar;

public final class PrayerCounterPolicy {
    private PrayerCounterPolicy() {}

    public static boolean hasIqama(int prayerIndex, long prayerAt) {
        Calendar date = Calendar.getInstance();
        date.setTimeInMillis(prayerAt);
        return prayerIndex != 1 || date.get(Calendar.DAY_OF_WEEK) != Calendar.FRIDAY;
    }

    public static boolean showAfterPlayback(long prayerAt, long iqamaAt, long now,
            boolean completedNaturally) {
        return prayerAt > 0 && now >= prayerAt && now < iqamaAt
                && (completedNaturally || now - prayerAt >= 5 * 60_000L);
    }
}
