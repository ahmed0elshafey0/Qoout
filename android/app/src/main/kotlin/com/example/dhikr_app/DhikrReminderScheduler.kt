package com.example.dhikr_app

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONObject

/**
 * App reminders share civil-time scheduling, expiry checks and durable group replacement. Adhan
 * playback has its own queue; ongoing Quran/media notifications are never cancelled.
 */
internal object DhikrReminderScheduler {
    private const val PREFS = "qoout_timed_dhikr_v1"
    private const val KEY = "alarms"
    private const val TAG = "QooutDhikrReminder"

    @Synchronized
    fun replaceGroup(context: Context, group: String, events: List<Map<String, Any?>>): Int {
        val range =
            when (group) {
                "morning" -> 30000..30079
                "evening" -> 80000..80079
                "salawat" -> 130000..130079
                "friday" -> 15000..15011
                "prayer" -> 11000..11069
                "approach" -> 320000..320034
                "iqama" -> 321000..321034
                "floating" -> 170000..170011
                "khatma" -> 190000..190000
                else -> throw IllegalArgumentException("Unknown reminder group")
            }
        require(events.size <= 80) { "Too many reminders" }
        val incoming =
            events.map { values ->
                val row = JSONObject(values).put("group", group)
                require(row.getInt("id") in range) { "Invalid reminder ID" }
                require(row.getLong("maxDelayMs") in 1L..1_800_000L) { "Invalid reminder expiry" }
                require(row.getString("title").isNotBlank()) { "Missing reminder title" }
                require(
                    row.getString("payload") in
                        setOf(
                            "dhikr_morning",
                            "dhikr_evening",
                            "dhikr",
                            "home",
                            "prayer",
                            "quran_khatma",
                        )
                ) {
                    "Invalid reminder destination"
                }
                atMillis(row) // Validate all civil fields before cancelling the old queue.
                row
            }
        require(incoming.map { it.getInt("id") }.toSet().size == incoming.size) {
            "Duplicate reminder IDs"
        }
        val previous = load(context)
        val kept = JSONArray()
        val future = incoming.filter { atMillis(it) > System.currentTimeMillis() }
        for (i in 0 until previous.length()) {
            val row = previous.getJSONObject(i)
            if (row.optString("group") != group) kept.put(row)
        }
        future.forEach { kept.put(it) }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        check(prefs.edit().putString("staged", kept.toString()).commit())
        try {
            future.forEach { scheduleOne(context, it) }
            val ids = future.map { it.getInt("id") }.toSet()
            for (i in 0 until previous.length()) {
                val row = previous.getJSONObject(i)
                if (row.optString("group") == group && row.getInt("id") !in ids)
                    cancelOne(context, row.getInt("id"))
            }
            save(context, kept)
        } catch (error: Exception) {
            recover(context)
            throw error
        }
        return future.size
    }

    @Synchronized
    fun cancelAll(context: Context) {
        recover(context)
        val rows = load(context)
        for (i in 0 until rows.length()) rows.optJSONObject(i)?.let {
            cancelOne(context, it.optInt("id"))
        }
        save(context, JSONArray())
    }

    private fun recover(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val staged = prefs.getString("staged", null) ?: return
        val rows = JSONArray(staged)
        for (i in 0 until rows.length()) cancelOne(context, rows.getJSONObject(i).getInt("id"))
        val previous = load(context)
        for (i in 0 until previous.length()) {
            val row = previous.getJSONObject(i)
            if (atMillis(row) > System.currentTimeMillis()) {
                try {
                    scheduleOne(context, row)
                } catch (e: Exception) {
                    Log.e(TAG, "Rollback schedule failed", e)
                }
            }
        }
        prefs.edit().remove("staged").commit()
    }

    @Synchronized
    fun restore(context: Context) {
        recover(context)
        val old = load(context)
        val future = JSONArray()
        for (i in 0 until old.length()) {
            val row = old.optJSONObject(i) ?: continue
            try {
                // Resolve the saved wall-clock fields in the current device zone.
                // TIME_SET/TIMEZONE_CHANGED must not leave old UTC alarms active.
                val now = System.currentTimeMillis()
                if (atMillis(row) <= now && row.optInt("repeatDays", 0) == 1) {
                    advanceDaily(row, now)
                }
                if (atMillis(row) > now) future.put(row) else cancelOne(context, row.optInt("id"))
            } catch (error: Exception) {
                cancelOne(context, row.optInt("id"))
                Log.w(TAG, "Discarding invalid reminder clock time", error)
            }
        }
        save(context, future)
        for (i in 0 until future.length()) scheduleOne(context, future.getJSONObject(i))
    }

    @Synchronized
    fun receive(context: Context, id: Int) {
        val rows = load(context)
        var current: JSONObject? = null
        val kept = JSONArray()
        for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            if (row.optInt("id") == id) current = row else kept.put(row)
        }
        val row = current ?: return // Cancelled/previous-generation broadcast.
        val expected = atMillis(row)
        val now = System.currentTimeMillis()
        // Daily khatma is renewed in native code even when delivery has expired.
        if (row.optInt("repeatDays", 0) == 1 && now >= expected) {
            val next = JSONObject(row.toString())
            advanceDaily(next, now)
            kept.put(next)
            scheduleOne(context, next)
        }
        when (ReminderTimingPolicy.delivery(now, expected, row.getLong("maxDelayMs"))) {
            ReminderTimingPolicy.Delivery.EARLY -> scheduleOne(context, row)
            ReminderTimingPolicy.Delivery.EXPIRED -> {
                save(context, kept)
                Log.i(
                    TAG,
                    "Skipped expired ${row.optString("group")} reminder; late by ${now - expected} ms",
                )
            }
            ReminderTimingPolicy.Delivery.DELIVER -> {
                save(context, kept)
                show(context, row, expected, row.getLong("maxDelayMs") - (now - expected))
            }
        }
    }

    private fun advanceDaily(row: JSONObject, now: Long) {
        val calendar = java.util.Calendar.getInstance().apply { timeInMillis = atMillis(row) }
        do {
            calendar.add(java.util.Calendar.DAY_OF_MONTH, 1)
        } while (calendar.timeInMillis <= now)
        row.put("year", calendar.get(java.util.Calendar.YEAR))
            .put("month", calendar.get(java.util.Calendar.MONTH) + 1)
            .put("day", calendar.get(java.util.Calendar.DAY_OF_MONTH))
    }

    private fun load(context: Context): JSONArray =
        try {
            JSONArray(
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]")
                    ?: "[]"
            )
        } catch (_: Exception) {
            JSONArray()
        }

    private fun save(context: Context, rows: JSONArray) {
        check(
            context
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY, rows.toString())
                .remove("staged")
                .commit()
        ) {
            "Could not persist reminder queue"
        }
    }

    private fun atMillis(row: JSONObject): Long =
        ReminderTimingPolicy.wallTimeMillis(
            row.getInt("year"),
            row.getInt("month"),
            row.getInt("day"),
            row.getInt("hour"),
            row.getInt("minute"),
            TimeZone.getDefault(),
        )

    private fun alarmIntent(context: Context, id: Int) =
        Intent(context, DhikrReminderReceiver::class.java).apply {
            action = "${context.packageName}.TIMED_DHIKR_$id"
            putExtra("reminderId", id)
        }

    private fun scheduleOne(context: Context, row: JSONObject) {
        val id = row.getInt("id")
        val pending =
            PendingIntent.getBroadcast(
                context,
                id,
                alarmIntent(context, id),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = atMillis(row)
        try {
            val exact =
                Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
            if (exact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else if (exact) {
                manager.setExact(AlarmManager.RTC_WAKEUP, at, pending)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else manager.set(AlarmManager.RTC_WAKEUP, at, pending)
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else manager.set(AlarmManager.RTC_WAKEUP, at, pending)
        }
    }

    private fun cancelOne(context: Context, id: Int) {
        if (id < 0) return
        val pending =
            PendingIntent.getBroadcast(
                context,
                id,
                alarmIntent(context, id),
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
        if (pending != null) {
            (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pending)
            pending.cancel()
        }
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(id)
    }

    private fun show(context: Context, row: JSONObject, expected: Long, remainingMs: Long) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled())
            return
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                    PackageManager.PERMISSION_GRANTED
        )
            return
        // Resolve the latest saved choice, including alarms queued before it changed.
        if (row.optString("group") == "salawat") {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val selected = prefs.getString("flutter.notify_salawat_sound", null)
                ?: if (prefs.getBoolean("flutter.notify_salawat_spoken", false)) "peace_on_mohamed_1" else "system"
            if (selected == "system") row.remove("soundAsset") else row.put("soundAsset", selected)
        }
        val sound = row.optString("soundAsset")
        if (sound.isNotEmpty()) {
            ReminderSoundService.deliver(context, row, remainingMs)
            return
        }
        val requestedChannel = row.getString("channelId")
        val channelId = when (requestedChannel) {
            "qoout_spoken_reminders_v1" -> "qoout_spoken_reminders_priority_v2"
            "dhikr_salawat_v2" -> "dhikr_salawat_priority_v3"
            else -> requestedChannel
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (manager.getNotificationChannel(channelId) == null) {
                val oldChannel = if (channelId == "dhikr_salawat_priority_v3")
                    manager.getNotificationChannel("dhikr_salawat_v2")
                else if (channelId == "qoout_spoken_reminders_priority_v2")
                    manager.getNotificationChannel("qoout_spoken_reminders_v1")
                else null
                manager.createNotificationChannel(
                    NotificationChannel(
                            channelId,
                            row.getString("channelName"),
                            if (oldChannel?.importance == NotificationManager.IMPORTANCE_NONE)
                                NotificationManager.IMPORTANCE_NONE
                            else NotificationManager.IMPORTANCE_HIGH,
                        )
                        .apply { lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC }
                )
            }
        }
        val open =
            Intent(context, MainActivity::class.java).apply {
                flags =
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("qoout_notification_destination", row.getString("payload"))
            }
        val content =
            PendingIntent.getActivity(
                context,
                row.getInt("id"),
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val notification =
            NotificationCompat.Builder(context, channelId)
                .setSmallIcon(com.example.dhikr_app.R.drawable.ic_stat_qoout)
                .setContentTitle(row.getString("title"))
                .setContentText(row.getString("body"))
                .setStyle(NotificationCompat.BigTextStyle().bigText(row.getString("body")))
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setSilent(
                    (context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager)
                        .ringerMode != android.media.AudioManager.RINGER_MODE_NORMAL
                )
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setWhen(expected)
                .setTimeoutAfter(20 * 60_000L)
                .setContentIntent(content)
                .setAutoCancel(true)
                .let { ReminderSoundService.applyCountdown(it, row.optLong("countdownToMillis")) }
                .let {
                    ReminderSoundService.addRedApproachCountdown(
                        it, context, row.getString("title"), row.getString("body"), row.optLong("countdownToMillis"))
                }
                .build()
        manager.notify(row.getInt("id"), notification)
    }
}

class DhikrReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            DhikrReminderScheduler.receive(context, intent.getIntExtra("reminderId", -1))
        } catch (error: Exception) {
            Log.e("QooutDhikrReminder", "Could not deliver reminder", error)
        }
    }
}

class DhikrReminderClockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_TIMEZONE_CHANGED) TimeZone.setDefault(null)
        val result = goAsync()
        Thread {
                try {
                    DhikrReminderScheduler.restore(context.applicationContext)
                    AdhanAlarmScheduler.restoreSchedules(context.applicationContext)
                    ScheduleRefreshService.ensureScheduled(
                        context.applicationContext,
                        immediate = true,
                    )
                } catch (error: Exception) {
                    Log.e("QooutDhikrReminder", "Could not restore reminders", error)
                } finally {
                    result.finish()
                }
            }
            .start()
    }
}
