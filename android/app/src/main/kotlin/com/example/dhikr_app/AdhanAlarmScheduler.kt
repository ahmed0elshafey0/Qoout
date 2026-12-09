package com.example.dhikr_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/** Durable queue: validate first, journal before touching Android, rollback on failure. */
internal object AdhanAlarmScheduler {
    private const val PREFS = "qoout_adhan_native_schedule"
    private const val KEY = "alarms_json"
    private const val JOURNAL = "replacement_json"
    private const val LAST_EXACT = "last_exact_allowed"
    private const val MAX_DELAY = 15 * 60_000L

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(c: Context) = JSONArray(prefs(c).getString(KEY, "[]") ?: "[]")

    private fun rows(a: JSONArray) = (0 until a.length()).map { a.getJSONObject(it) }

    private fun exactAvailable(c: Context): Boolean {
        val manager = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
    }

    private fun save(c: Context, a: JSONArray, scheduled: Boolean = false, consumed: JSONObject? = null) {
        val editor = prefs(c).edit().putString(KEY, a.toString()).remove(JOURNAL)
        consumed?.let { editor.putLong("settled_${it.getInt("id")}", it.getLong("atMillis")) }
        // Receiving one alarm only shrinks the journal. It must not mark all
        // the other pending intents as upgraded to an exact permission state.
        if (scheduled) editor.putBoolean(LAST_EXACT, exactAvailable(c))
        check(editor.commit()) { "Cannot save adhan queue" }
    }

    @Synchronized
    fun hasMissed(c: Context, now: Long) = rows(load(c)).any {
        RollingAlarmPolicy.missed(now, it.getLong("atMillis"), MAX_DELAY)
    }

    @Synchronized
    fun savedRows(c: Context): List<JSONObject> = rows(load(c))

    @Synchronized
    fun reconcileStart(c: Context, lost: Boolean) {
        if (lost) restoreSchedules(c) else {
            recover(c)
            if (rows(load(c)).any { it.getLong("atMillis") < System.currentTimeMillis() - 120_000L })
                restoreUpcoming(c, 1)
        }
    }

    @Synchronized
    fun replaceSchedules(c: Context, alarms: List<Map<String, Any?>>, graceIds: Map<Int, Long> = emptyMap()): Int {
        recover(c)
        val now = System.currentTimeMillis()
        val incoming =
            alarms
                .map { JSONObject(it) }
                .onEach {
                    require(it.getInt("id") in 310000..310179)
                    require(
                        it.getString("voice").isNotBlank() && it.getString("prayer").isNotBlank()
                    )
                    it.getLong("atMillis")
                }
                .filter { it.getLong("atMillis") > now &&
                    prefs(c).getLong("settled_${it.getInt("id")}", -1L) != it.getLong("atMillis") }
        require(incoming.map { it.getInt("id") }.toSet().size == incoming.size)
        val old = load(c)
        // Previously inexact alarms must be re-registered once exact access
        // is granted, even when their times and voice preferences are unchanged.
        val permissionChanged = prefs(c).getInt("alarmPolicy", 0) != 2 ||
            prefs(c).getBoolean(LAST_EXACT, false) != exactAvailable(c)
        val kept = rows(old).filter { row ->
            graceIds[row.getInt("id")] == row.getLong("atMillis") &&
                incoming.none { it.getInt("id") == row.getInt("id") }
        }
        val next = JSONArray(kept + incoming)
        val priorById = rows(old).associateBy { it.getInt("id") }
        val nextIds = rows(next).map { it.getInt("id") }.toSet()
        val obsolete = rows(old).filter { it.getInt("id") !in nextIds }
        val gap = rows(old).any { RollingAlarmPolicy.missed(now, it.getLong("atMillis"), MAX_DELAY) }
        val failures = AlarmHealth.failedRegistrations(c)
        val changes = incoming.filter { row ->
            val previous = priorById[row.getInt("id")]
            permissionChanged || previous == null || failures["failed.adhan.${row.getInt("id")}"] == row.getLong("atMillis") || gap ||
                previous.getLong("atMillis") != row.getLong("atMillis") ||
                previous.getString("voice") != row.getString("voice") ||
                previous.getString("prayer") != row.getString("prayer")
        }
        if (changes.isEmpty() && obsolete.isEmpty()) return incoming.size
        check(prefs(c).edit().putString(JOURNAL, next.toString()).commit())
        try {
            obsolete.forEach { cancelOne(c, it.getInt("id")) }
            changes.forEach { scheduleOne(c, it) }
            save(c, next, scheduled = true)
            prefs(c).edit().putInt("alarmPolicy", 2).apply()
            rows(old).filter { it.getInt("id") !in graceIds && it.getLong("atMillis") <= now }
                .forEach { AlarmHealth.recordUnconfirmedDelivery(c, "adhan", it.getInt("id"), it.getLong("atMillis")) }
        } catch (error: Exception) {
            // Keep the last known good snapshot and remove partially installed alarms.
            recover(c)
            throw error
        }
        return incoming.size
    }

    private fun recover(c: Context) {
        val staged = prefs(c).getString(JOURNAL, null) ?: return
        val old = rows(load(c))
        val oldIds = old.map { it.getInt("id") }.toSet()
        rows(JSONArray(staged)).filter { it.getInt("id") !in oldIds }
            .forEach { cancelOne(c, it.getInt("id")) }
        // Keep the journal if recovery fails so another invocation can retry.
        old.filter { it.getLong("atMillis") > System.currentTimeMillis() }.forEach { scheduleOne(c, it) }
        check(prefs(c).edit().remove(JOURNAL).commit())
    }

    @Synchronized
    fun rearmNext(c: Context) {
        recover(c)
        val now = System.currentTimeMillis()
        rows(load(c)).filter { it.getLong("atMillis") > now }
            .minByOrNull { it.getLong("atMillis") }?.let { scheduleOne(c, it) }
    }

    /** A system-wide next alarm later than our nearest exact prayer (or absent)
     * is evidence that our earlier alarm-clock registration needs repairing.
     * An earlier system alarm cannot establish which app owns it.
     */
    @Synchronized
    fun checkNextAlarmClock(c: Context) {
        if (!exactAvailable(c)) return
        val now = System.currentTimeMillis()
        val row = rows(load(c)).filter { it.getLong("atMillis") > now }
            .minByOrNull { it.getLong("atMillis") } ?: return
        val due = row.getLong("atMillis")
        val manager = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val systemNext = manager.nextAlarmClock?.triggerTime
        if (RollingAlarmPolicy.missingEarlierPrayer(due, systemNext)) {
            scheduleOne(c, row)
            AlarmHealth.logEvent(c, "ADHAN_REARM id=${row.getInt("id")} due=$due systemNext=$systemNext")
        }
    }

    /** Restore near-term adhan alarms on boot without blocking the boot receiver. */
    @Synchronized
    fun restoreUpcoming(c: Context, limit: Int = 5): Int {
        val now = System.currentTimeMillis()
        val saved = rows(load(c)).filter { it.getLong("atMillis") > now }
        val near = saved.sortedBy { it.getLong("atMillis") }.take(limit)
        var scheduled = 0
        for (row in near) {
            try {
                scheduleOne(c, row)
                scheduled++
            } catch (error: Exception) {
                Log.w("QooutAdhan", "Fast boot restore failed", error)
            }
        }
        return scheduled
    }

    @Synchronized
    fun restoreSchedules(c: Context) {
        recover(c)
        var restoredAll = true
        val now = System.currentTimeMillis()
        val old = rows(load(c))
        val bounded = old.filter { it.getLong("atMillis") <= now + RollingAlarmPolicy.horizon("adhan") }
        if (old.size != bounded.size) {
            (old - bounded.toSet()).forEach { cancelOne(c, it.getInt("id")) }
            save(c, JSONArray(bounded))
        }
        bounded.filter { it.getLong("atMillis") > now }
            .forEach {
                try {
                    scheduleOne(c, it)
                } catch (e: Exception) {
                    restoredAll = false
                    Log.e("QooutAdhan", "Could not restore alarm", e)
                }
            }
        val exact = exactAvailable(c)
        // If a restore failed, make the next replacement try again even if
        // the saved time and voice are unchanged.
        prefs(c).edit().putBoolean(LAST_EXACT, if (restoredAll) exact else !exact).apply()
        check(restoredAll) { "One or more adhan registrations failed" }
    }

    @Synchronized
    fun cancelStored(c: Context) {
        val old = load(c)
        save(c, JSONArray()) // In-flight receivers see the disabled queue first.
        rows(old).forEach { cancelOne(c, it.getInt("id")) }
    }

    @Synchronized
    fun receive(c: Context, id: Int, expected: Long) {
        recover(c)
        val all = load(c)
        val row = rows(all).firstOrNull { it.getInt("id") == id }
        if (row == null) { AlarmHealth.ignored(c, "adhan", "unknownId"); return }
        val at = row.getLong("atMillis")
        if (expected != at) { AlarmHealth.ignored(c, "adhan", "superseded"); return }
        AlarmHealth.received(c, "adhan", at)
        val now = System.currentTimeMillis()
        if (now < at) {
            scheduleOne(c, row)
            return
        }
        AlarmHealth.logEvent(c, "ADHAN id=$id late=${now - at}ms")
        save(c, JSONArray(rows(all).filter { it.getInt("id") != id }), consumed = row)
        // The "prayer is approaching" countdown (id + 10000) ends the moment the adhan is due.
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager)
            .cancel(id + 10_000)
        val prayerKey = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")[(id - 310000) % 5]
        if (
            c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.azan_mode_$prayerKey", "off") == "off"
        ) { AlarmHealth.ignored(c, "adhan", "disabled"); return }
        val prayer = row.getString("prayer")
        if (
            ReminderTimingPolicy.delivery(now, at, MAX_DELAY) ==
                ReminderTimingPolicy.Delivery.EXPIRED
        ) {
            AlarmHealth.recordExpired(c, "adhan", now - at)
            AdhanNotificationController.showSilentNotification(
                c,
                id,
                prayer,
                "تأخر وصول التنبيه؛ لن يتم تشغيل الأذان بعد موعده",
                missed = true,
            )
        } else AdhanNotificationController.showScheduled(c, id, row.getString("voice"), prayer, at)
    }

    private fun intent(c: Context, id: Int) =
        Intent(c, AdhanAlarmReceiver::class.java).apply {
            action = "${c.packageName}.ACTION_PLAY_ADHAN_$id"
        }

    /** (saved future alarms, how many of them have no live PendingIntent). Read-only. */
    @Synchronized
    fun pendingHealth(c: Context): Pair<Int, Int> {
        val now = System.currentTimeMillis()
        val future = rows(load(c)).filter { it.getLong("atMillis") > now }
        val missing = future.count {
            val id = it.getInt("id")
            PendingIntent.getBroadcast(
                c, id, intent(c, id),
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            ) == null
        }
        return future.size to missing
    }

    /** Read-only native journal snapshot. This does not claim Android delivered the alarm. */
    @Synchronized
    fun scheduleStatus(c: Context): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val future = rows(load(c)).filter { it.getLong("atMillis") > now }
        val next = future.minByOrNull { it.getLong("atMillis") }
        val exact = exactAvailable(c)
        val failures = AlarmHealth.failedRegistrations(c)
        val audio = c.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        return mapOf(
            "scheduledCount" to future.size,
            "successfulFutureRegistrations" to future.count {
                failures["failed.adhan.${it.getInt("id")}"] != it.getLong("atMillis")
            },
            "upcomingMillis" to future.sortedBy { it.getLong("atMillis") }.map { it.getLong("atMillis") },
            "nextFajrMillis" to future.filter { (it.getInt("id") - 310000) % 5 == 0 }.minOfOrNull { it.getLong("atMillis") },
            "overdueAwaitingReceipt" to rows(load(c)).count { it.getLong("atMillis") < now - 120_000L },
            "nextAdhanMillis" to next?.getLong("atMillis"),
            "exactAlarmsAllowed" to exact,
            "ringerNormal" to (audio.ringerMode == android.media.AudioManager.RINGER_MODE_NORMAL),
        )
    }

    private fun scheduleOne(c: Context, row: JSONObject) =
        AlarmHealth.register(c, "adhan", row.getLong("atMillis"), row.getInt("id")) { registerOne(c, row) }

    private fun registerOne(c: Context, row: JSONObject): String {
        val id = row.getInt("id")
        val at = row.getLong("atMillis")
        val i =
            intent(c, id)
                .putExtra("expectedAt", at)
                .putExtra(AdhanNotificationController.EXTRA_NOTIFICATION_ID, id)
        val pending =
            PendingIntent.getBroadcast(
                c,
                id,
                i,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val manager = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return try {
            // The firing intent is independent of the optional clock-face shortcut.
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(at, null), pending)
            "alarmClock"
        } catch (error: SecurityException) {
            if (Build.VERSION.SDK_INT >= 23)
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            else manager.set(AlarmManager.RTC_WAKEUP, at, pending)
            "inexactFallback"
        }
    }

    private fun cancelOne(c: Context, id: Int) {
        val pending =
            PendingIntent.getBroadcast(
                c,
                id,
                intent(c, id),
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            ) ?: return
        (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pending)
        pending.cancel()
    }
}
