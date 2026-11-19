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

    private fun save(c: Context, a: JSONArray, scheduled: Boolean = false) {
        val editor = prefs(c).edit().putString(KEY, a.toString()).remove(JOURNAL)
        // Receiving one alarm only shrinks the journal. It must not mark all
        // the other pending intents as upgraded to an exact permission state.
        if (scheduled) editor.putBoolean(LAST_EXACT, exactAvailable(c))
        check(editor.commit()) { "Cannot save adhan queue" }
    }

    @Synchronized
    fun replaceSchedules(c: Context, alarms: List<Map<String, Any?>>): Int =
        replace(c, alarms, null)

    @Synchronized
    fun updateSchedules(c: Context, alarms: List<Map<String, Any?>>, replaceIds: List<Int>): Int =
        replace(c, alarms, replaceIds.toSet())

    private fun replace(c: Context, alarms: List<Map<String, Any?>>, ids: Set<Int>?): Int {
        val now = System.currentTimeMillis()
        val incoming =
            alarms
                .map { JSONObject(it) }
                .onEach {
                    require(it.getInt("id") in 310000..310179)
                    require(
                        it.getString("voice").isNotBlank() && it.getString("prayer").isNotBlank()
                    )
                    require(ids == null || it.getInt("id") in ids)
                    it.getLong("atMillis")
                }
                .filter { it.getLong("atMillis") > now }
        require(incoming.map { it.getInt("id") }.toSet().size == incoming.size)
        val old = load(c)
        // Previously inexact alarms must be re-registered once exact access
        // is granted, even when their times and voice preferences are unchanged.
        val permissionChanged = prefs(c).getBoolean(LAST_EXACT, false) != exactAvailable(c)
        val kept =
            rows(old).filter {
                ids != null && it.getInt("id") !in ids && it.getLong("atMillis") > now
            }
        val next = JSONArray(kept + incoming)
        check(prefs(c).edit().putString(JOURNAL, next.toString()).commit())
        try {
            val priorById = rows(old).associateBy { it.getInt("id") }
            // AlarmManager work is expensive on some low-memory devices. Reuse
            // untouched pending intents; changes to time/voice are still applied.
            rows(next).forEach { row ->
                val previous = priorById[row.getInt("id")]
                if (permissionChanged || previous == null ||
                    previous.getLong("atMillis") != row.getLong("atMillis") ||
                    previous.getString("voice") != row.getString("voice") ||
                    previous.getString("prayer") != row.getString("prayer")) {
                    scheduleOne(c, row)
                }
            }
            val nextIds = rows(next).map { it.getInt("id") }.toSet()
            rows(old)
                .filter { it.getInt("id") !in nextIds }
                .forEach { cancelOne(c, it.getInt("id")) }
            save(c, next, scheduled = true)
        } catch (error: Exception) {
            // Keep the last known good snapshot and remove partially installed alarms.
            recover(c)
            throw error
        }
        return incoming.size
    }

    private fun recover(c: Context) {
        val staged = prefs(c).getString(JOURNAL, null) ?: return
        rows(JSONArray(staged)).forEach { cancelOne(c, it.getInt("id")) }
        val old = load(c)
        rows(old)
            .filter { it.getLong("atMillis") > System.currentTimeMillis() }
            .forEach {
                try {
                    scheduleOne(c, it)
                } catch (e: Exception) {
                    Log.e("QooutAdhan", "Restore failed", e)
                }
            }
        prefs(c).edit().remove(JOURNAL).commit()
    }

    @Synchronized
    fun restoreSchedules(c: Context) {
        recover(c)
        var restoredAll = true
        rows(load(c))
            .filter { it.getLong("atMillis") > System.currentTimeMillis() }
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
    }

    @Synchronized
    fun cancelStored(c: Context) {
        val old = load(c)
        save(c, JSONArray()) // In-flight receivers see the disabled queue first.
        rows(old).forEach { cancelOne(c, it.getInt("id")) }
    }

    @Synchronized
    fun receive(c: Context, id: Int, expected: Long) {
        val all = load(c)
        val row = rows(all).firstOrNull { it.getInt("id") == id } ?: return
        val at = row.getLong("atMillis")
        if (expected != at) return // An intent from a superseded queue.
        val now = System.currentTimeMillis()
        if (now < at) {
            scheduleOne(c, row)
            return
        }
        save(c, JSONArray(rows(all).filter { it.getInt("id") != id }))
        // The "prayer is approaching" countdown (id + 10000) ends the moment the adhan is due.
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager)
            .cancel(id + 10_000)
        val prayerKey = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")[(id - 310000) % 5]
        if (
            c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.azan_mode_$prayerKey", "off") == "off"
        )
            return
        val prayer = row.getString("prayer")
        if (
            ReminderTimingPolicy.delivery(now, at, MAX_DELAY) ==
                ReminderTimingPolicy.Delivery.EXPIRED
        ) {
            AdhanNotificationController.showSilentNotification(
                c,
                id,
                prayer,
                "تأخر وصول التنبيه؛ لن يتم تشغيل الأذان بعد موعده",
                missed = true,
            )
        } else AdhanNotificationController.showScheduled(c, id, row.getString("voice"), prayer)
    }

    private fun intent(c: Context, id: Int) =
        Intent(c, AdhanAlarmReceiver::class.java).apply {
            action = "${c.packageName}.ACTION_PLAY_ADHAN_$id"
        }

    /** Read-only native journal snapshot. This does not claim Android delivered the alarm. */
    @Synchronized
    fun scheduleStatus(c: Context): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val future = rows(load(c)).filter { it.getLong("atMillis") > now }
        val fajr = future.filter { (it.getInt("id") - 310000) % 5 == 0 }
            .minByOrNull { it.getLong("atMillis") }
        val exact = exactAvailable(c)
        val audio = c.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        return mapOf(
            "scheduledCount" to future.size,
            "fajrCount" to future.count { (it.getInt("id") - 310000) % 5 == 0 },
            "nextFajrMillis" to fajr?.getLong("atMillis"),
            "exactAlarmsAllowed" to exact,
            "ringerNormal" to (audio.ringerMode == android.media.AudioManager.RINGER_MODE_NORMAL),
        )
    }

    private fun scheduleOne(c: Context, row: JSONObject) {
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
        try {
            // Fajr is the one alarm most likely to occur after hours of Doze.
            // AlarmClock is more reliable overnight than an ordinary exact alarm.
            // It can appear in Android's system next-alarm UI.
            if ((id - 310000) % 5 == 0) {
                val openApp = c.packageManager.getLaunchIntentForPackage(c.packageName)
                val show = openApp?.let {
                    PendingIntent.getActivity(
                        c, 731207, it,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                }
                if (show != null) {
                    manager.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), pending)
                } else if (Build.VERSION.SDK_INT >= 23) {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
                } else manager.setExact(AlarmManager.RTC_WAKEUP, at, pending)
            } else if (Build.VERSION.SDK_INT >= 23) {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else manager.setExact(AlarmManager.RTC_WAKEUP, at, pending)
        } catch (error: SecurityException) {
            Log.w("QooutAdhan", "Exact alarm denied for id=$id; using delayed fallback", error)
            if (Build.VERSION.SDK_INT >= 23)
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            else manager.set(AlarmManager.RTC_WAKEUP, at, pending)
        }
        // Other platform failures propagate to the transaction's rollback.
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
