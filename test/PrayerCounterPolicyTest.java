import com.example.dhikr_app.PrayerCounterPolicy;
import java.time.Instant;
import java.util.TimeZone;

public class PrayerCounterPolicyTest {
    private static int checks;

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
        checks++;
    }

    public static void main(String[] args) {
        TimeZone.setDefault(TimeZone.getTimeZone("Africa/Cairo"));
        long friday = Instant.parse("2026-11-20T10:00:00Z").toEpochMilli();
        long saturday = friday + 86_400_000L;
        check(!PrayerCounterPolicy.hasIqama(1, friday), "Friday Dhuhr has no iqama");
        check(PrayerCounterPolicy.hasIqama(1, saturday), "Saturday Dhuhr has iqama");
        for (int prayer : new int[] {0, 2, 3, 4}) {
            check(PrayerCounterPolicy.hasIqama(prayer, friday), "Other Friday prayers keep iqama");
        }

        long deadline = saturday + 15 * 60_000L;
        check(PrayerCounterPolicy.showAfterPlayback(saturday, deadline, saturday + 190_000L, true),
                "3:10 completion before the five-minute fallback");
        check(PrayerCounterPolicy.showAfterPlayback(saturday, deadline, saturday + 310_000L, true),
                "5:10 completion after the five-minute fallback");
        check(PrayerCounterPolicy.showAfterPlayback(saturday, saturday + 240_000L, saturday + 190_000L, true),
                "A short iqama interval can show a counter after audio");
        check(!PrayerCounterPolicy.showAfterPlayback(saturday, deadline, deadline, true),
                "Never show a counter at or after iqama");
        check(!PrayerCounterPolicy.showAfterPlayback(saturday, deadline, saturday - 1, true),
                "Do not show a prayer counter early");
        check(!PrayerCounterPolicy.showAfterPlayback(saturday, deadline, saturday + 299_999L, false),
                "Interrupted playback leaves the backup pending");
        check(PrayerCounterPolicy.showAfterPlayback(saturday, deadline, saturday + 300_000L, false),
                "Interrupted playback after five minutes may show the counter");
        System.out.println(checks + " prayer-counter checks passed.");
    }
}
