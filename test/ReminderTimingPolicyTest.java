import com.example.dhikr_app.ReminderTimingPolicy;
import java.util.Calendar;
import java.util.TimeZone;

public class ReminderTimingPolicyTest {
    private static int checks = 0;
    private static void check(boolean ok, String description) {
        checks++;
        if (!ok) throw new AssertionError(description);
    }

    public static void main(String[] args) {
        TimeZone cairo = TimeZone.getTimeZone("Africa/Cairo");
        long morning = ReminderTimingPolicy.wallTimeMillis(2026, 11, 13, 7, 0, cairo);
        long lateNight = ReminderTimingPolicy.wallTimeMillis(2026, 11, 13, 23, 30, cairo);
        long grace = 30L * 60_000L;
        check(ReminderTimingPolicy.delivery(morning, morning, grace) == ReminderTimingPolicy.Delivery.DELIVER, "07:00 delivered");
        check(ReminderTimingPolicy.delivery(morning + 5 * 60_000L, morning, grace) == ReminderTimingPolicy.Delivery.DELIVER, "small delay allowed");
        check(ReminderTimingPolicy.delivery(morning + grace + 1L, morning, grace) == ReminderTimingPolicy.Delivery.EXPIRED, "expired after grace");
        check(ReminderTimingPolicy.delivery(lateNight, morning, grace) == ReminderTimingPolicy.Delivery.EXPIRED, "07:00 cannot appear at 23:30");
        check(ReminderTimingPolicy.delivery(morning - 1L, morning, grace) == ReminderTimingPolicy.Delivery.EARLY, "early/stale broadcast is rearmed");
        check(ReminderTimingPolicy.delivery(morning, morning, 0L) == ReminderTimingPolicy.Delivery.EXPIRED, "invalid expiry rejected");
        long adhanGrace = 15L * 60_000L;
        check(ReminderTimingPolicy.delivery(morning + adhanGrace, morning, adhanGrace) == ReminderTimingPolicy.Delivery.DELIVER, "adhan grace boundary allowed");
        check(ReminderTimingPolicy.delivery(morning + adhanGrace + 1, morning, adhanGrace) == ReminderTimingPolicy.Delivery.EXPIRED, "late adhan must use silent missed notification");
        check(ReminderTimingPolicy.delivery(morning - 60_000, morning, adhanGrace) == ReminderTimingPolicy.Delivery.EARLY, "old adhan delivery cannot start a future replacement");
        TimeZone ny = TimeZone.getTimeZone("America/New_York");
        long beforeSpring = ReminderTimingPolicy.wallTimeMillis(2026, 3, 7, 7, 0, ny);
        long afterSpring = ReminderTimingPolicy.wallTimeMillis(2026, 3, 8, 7, 0, ny);
        check(afterSpring - beforeSpring == 23L * 3_600_000L, "07:00 stays 07:00 across spring DST");
        long beforeFall = ReminderTimingPolicy.wallTimeMillis(2026, 10, 31, 7, 0, ny);
        long afterFall = ReminderTimingPolicy.wallTimeMillis(2026, 11, 1, 7, 0, ny);
        check(afterFall - beforeFall == 25L * 3_600_000L, "07:00 stays 07:00 across autumn DST");
        TimeZone kolkata = TimeZone.getTimeZone("Asia/Kolkata");
        Calendar local = Calendar.getInstance(kolkata);
        local.setTimeInMillis(ReminderTimingPolicy.wallTimeMillis(2026, 11, 13, 7, 0, kolkata));
        check(local.get(Calendar.HOUR_OF_DAY) == 7 && local.get(Calendar.MINUTE) == 0, "half-hour time zone preserved");
        boolean invalid = false;
        try { ReminderTimingPolicy.wallTimeMillis(2026, 11, 13, 25, 0, cairo); }
        catch (IllegalArgumentException expected) { invalid = true; }
        check(invalid, "invalid wall clock rejected");
        long prayerAt = morning;
        long iqamaAt = prayerAt + 20 * 60_000L;
        long quietStart = prayerAt - 10 * 60_000L;
        long quietEnd = iqamaAt + 10 * 60_000L;
        check(!ReminderTimingPolicy.isInQuietWindow(quietStart - 1, quietStart, quietEnd), "before 10-minute silence allowed");
        check(ReminderTimingPolicy.isInQuietWindow(quietStart, quietStart, quietEnd), "quiet begins exactly 10 minutes before prayer");
        check(ReminderTimingPolicy.isInQuietWindow(prayerAt, quietStart, quietEnd), "adhan inside quiet window");
        check(ReminderTimingPolicy.isInQuietWindow(iqamaAt, quietStart, quietEnd), "iqama inside quiet window");
        check(ReminderTimingPolicy.isInQuietWindow(quietEnd - 1, quietStart, quietEnd), "quiet ends just after iqama");
        check(!ReminderTimingPolicy.isInQuietWindow(quietEnd, quietStart, quietEnd), "reminders resume 10 minutes after iqama");
        check(!ReminderTimingPolicy.isInQuietWindow(prayerAt, quietEnd, quietStart), "invalid window must never block reminders");
        System.out.println("Reminder timing policy: " + checks + " checks passed.");
    }
}
