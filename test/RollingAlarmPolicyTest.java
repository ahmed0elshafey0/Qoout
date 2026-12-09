import com.example.dhikr_app.ReminderTimingPolicy;
import com.example.dhikr_app.RollingAlarmPolicy;
import java.util.ArrayList;
import java.util.List;

public class RollingAlarmPolicyTest {
    private static final long MIN = 60_000L, DAY = RollingAlarmPolicy.DAY;
    private static final int[] PRAYERS = {300, 720, 900, 1000, 1140};
    private static int checks;
    private static void check(boolean condition, String name) {
        if (!condition) throw new AssertionError(name);
        checks++;
    }
    private static List<Long> select(String group, long now, List<Long> dates) {
        return RollingAlarmPolicy.select(group, now, dates, Long::longValue);
    }
    private static boolean quiet(int minute) {
        for (int prayer : PRAYERS) {
            if (ReminderTimingPolicy.isInQuietWindow(minute, prayer - 10, prayer + 20)) return true;
        }
        return false;
    }
    private static List<Long> reminders(int interval, int days) {
        List<Long> dates = new ArrayList<>();
        for (int d = 0; d < days; d++) {
            for (int m = 421; m < 1200; m += interval) {
                if (!quiet(m)) dates.add(d * DAY + m * MIN);
            }
        }
        return dates;
    }
    public static void main(String[] args) {
        check(RollingAlarmPolicy.inReportWindow(3 * DAY, DAY), "48-hour boundary included");
        check(!RollingAlarmPolicy.inReportWindow(3 * DAY, DAY - 1), "older evidence excluded");
        check(!RollingAlarmPolicy.inReportWindow(3 * DAY, 4 * DAY), "clock rollback excluded");
        check(RollingAlarmPolicy.missingEarlierPrayer(100, null), "missing system alarm");
        check(RollingAlarmPolicy.missingEarlierPrayer(100, 101L), "system skips next prayer");
        check(!RollingAlarmPolicy.missingEarlierPrayer(100, 99L), "another alarm is earlier");
        check(!RollingAlarmPolicy.missingEarlierPrayer(100, 100L), "same deadline");

        check(!RollingAlarmPolicy.missed(100, 101, 5), "future row is healthy");
        check(!RollingAlarmPolicy.missed(105, 100, 5), "keep last deliverable instant");
        check(RollingAlarmPolicy.missed(106, 100, 5), "repair after grace expires");
        check(!RollingAlarmPolicy.missed(106, 100, 10), "honour per-row grace");
        List<Long> salawat = reminders(20, 14), general = reminders(21, 14);
        List<Long> first = select("salawat", 0, salawat);
        check(first.get(0) == 421 * MIN, "first eligible salawat");
        check(select("salawat", DAY, salawat).get(0) == DAY + 421 * MIN, "offline next-day refill");
        check(select("floating", 0, general).get(1) == 442 * MIN, "21-minute general recurrence");
        check(select("floating", 4 * 3_600_000L, general).stream().allMatch(t -> t <= DAY + 4 * 3_600_000L), "rolling horizon");
        check(select("salawat", 0, List.of(-1L,0L,DAY,DAY+1)).equals(List.of(DAY)), "24-hour boundaries");
        check(select("adhan", 0, List.of(0L,7*DAY,7*DAY+1)).equals(List.of(7*DAY)), "7-day boundaries");
        List<Long> dense = new ArrayList<>();
        for (int i = 1; i <= 1008; i++) dense.add(i * 10 * MIN);
        List<Long> morning = select("morning", 0, dense);
        List<Long> next = select("morning", RollingAlarmPolicy.TOP_UP, dense);
        check(morning.size() == 48 && morning.get(47) == 480 * MIN, "dense daily reminders are bounded");
        check(next.get(0) == 250 * MIN && next.get(47) == 720 * MIN, "renew earliest first without gaps");
        check(next.equals(select("morning", RollingAlarmPolicy.TOP_UP, dense)), "same instant idempotence");
        check(RollingAlarmPolicy.matchesDelivery(-1, 500, true), "legacy broadcast allowed only for legacy row");
        check(!RollingAlarmPolicy.matchesDelivery(-1, 500, false), "unstamped stale broadcast rejected");
        check(!RollingAlarmPolicy.matchesDelivery(499, 500, true), "superseded timestamp rejected");
        check(RollingAlarmPolicy.matchesDelivery(500, 500, false), "current broadcast accepted");
        check(ReminderTimingPolicy.inActiveWindow(60, 1320, 120, false), "overnight");
        check(!ReminderTimingPolicy.inActiveWindow(120, 1320, 120, false), "exclusive floating end");
        check(ReminderTimingPolicy.inActiveWindow(120, 1320, 120, true), "inclusive salawat end");
        check(!ReminderTimingPolicy.inActiveWindow(42, 420, 420, false), "legacy empty general window");
        check(ReminderTimingPolicy.inActiveWindow(42, 420, 420, true), "legacy full-day salawat window");

        // Feed the production selector the same disk calendar after every
        // simulated process restart. Nothing calls Flutter or extends the calendar.
        java.util.Set<Long> covered = new java.util.HashSet<>();
        for (long tick = 0; tick < 8 * DAY; tick += RollingAlarmPolicy.TOP_UP) {
            List<Long> active = select("salawat", tick, salawat);
            check(active.stream().distinct().count() == active.size(), "unique active times");
            covered.addAll(active);
        }
        check(covered.containsAll(reminders(20, 8)), "all eight days covered with the job deferred");

        List<Long> prayers = new ArrayList<>();
        for (int d = 0; d < 14; d++) for (int m : PRAYERS) prayers.add(d * DAY + m * MIN);
        int prayerCount = select("adhan", 0, prayers).size();
        check(prayerCount == 35, "five prayers over seven days");
        int oldEligible = 0;
        for (int seen = 0; seen < 60;) {
            for (int m = 421; m <= 1200 && seen < 60; m += 20, seen++) if (!quiet(m)) oldEligible++;
        }
        // Daily morning is eligible; 16:30 evening coincides with Maghrib quiet
        // every fixture day. v1.5.73 discarded it; v1.5.74 defers to 17:00.
        int oldTotal = 140 + 3 * 35 + 21 + 0 + oldEligible + 24 + 12;
        int newTotal = 4 * prayerCount + 7 + 7 + first.size() + select("floating", 0, general).size() + 1;
        System.out.printf("fixture: oldSalawat=%d salawat=%d general=%d oldNative=%d newNative=%d newWithMaintenanceAndUpdate=%d%n",
            oldEligible, first.size(), select("floating", 0, general).size(), oldTotal, newTotal, newTotal + 2);
        System.out.println(checks + " rolling-alarm checks passed.");
    }
}
