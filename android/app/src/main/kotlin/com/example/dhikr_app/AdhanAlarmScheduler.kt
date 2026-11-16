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
    private const val MAX_DELAY = 15 * 60_000L

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(c: Context) = JSONArray(prefs(c).getString(KEY, "[]") ?: "[]")

    private fun rows(a: JSONArray) = (0 until a.length()).map { a.getJSONObject(it) }

    private fun save(c: Context, a: JSONArray) {
        check(prefs(c).edit().putString(KEY, a.toString()).remove(JOURNAL).commit()) {
            "Cannot save adhan queue"
        }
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
        val kept =
            rows(old).filter {
                ids != null && it.getInt("id") !in ids && it.getLong("atMillis") > now
            }
        val next = JSONArray(kept + incoming)
        check(prefs(c).edit().putString(JOURNAL, next.toString()).commit())
        try {
            rows(next).forEach { scheduleOne(c, it) }
            val nextIds = rows(next).map { it.getInt("id") }.toSet()
            rows(old)
                .filter { it.getInt("id") !in nextIds }
                .forEach { cancelOne(c, it.getInt("id")) }
            save(c, next)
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
        rows(load(c))
            .filter { it.getLong("atMillis") > System.currentTimeMillis() }
            .forEach {
                try {
                    scheduleOne(c, it)
                } catch (e: Exception) {
                    Log.e("QooutAdhan", "Could not restore alarm", e)
                }
            }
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
            if (Build.VERSION.SDK_INT >= 23)
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            else manager.setExact(AlarmManager.RTC_WAKEUP, at, pending)
        } catch (_: SecurityException) {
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
