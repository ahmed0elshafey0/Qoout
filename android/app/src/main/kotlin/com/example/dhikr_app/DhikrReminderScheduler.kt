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
    fun replaceGroup(context: Context, group: String, events: List<Map<String, Any?>>, graceIds: Map<Int, Long> = emptyMap()): Int {
        recover(context)
        val range =
            when (group) {
                "morning" -> 1000000..1023039
                "evening" -> 1030000..1053039
                "salawat" -> 1060000..1083039
                "friday" -> 15000..15011
                "prayer" -> 11000..11069
                "approach" -> 320000..320079
                "iqama" -> 321000..321079
                "post_adhan" -> 322000..322079
                "floating" -> 1090000..1113039
                "khatma" -> 190000..190000
                else -> throw IllegalArgumentException("Unknown reminder group")
            }
        require(events.size <= 80) { "Too many reminders" }
        val incoming =
            events.map { values ->
                val row = JSONObject(values).put("group", group)
                require(row.getInt("id") in range) { "Invalid reminder ID" }
                val maxGrace = if (group == "post_adhan") 175 * 60_000L else 1_800_000L
                require(row.getLong("maxDelayMs") in 1L..maxGrace) { "Invalid reminder expiry" }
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
                require(row.optInt("second", 0) in 0..59) { "Invalid seconds" }
                atMillis(row) // Validate all civil fields before cancelling the old queue.
                row
            }
        require(incoming.map { it.getInt("id") }.toSet().size == incoming.size) {
            "Duplicate reminder IDs"
        }
        val previous = load(context)
        val now = System.currentTimeMillis()
        val old = (0 until previous.length()).map { previous.getJSONObject(it) }
        val current = old.filter { it.optString("group") == group }.associateBy { it.getInt("id") }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val future = incoming.filter { atMillis(it) > now &&
            prefs.getLong("settled_${it.getInt("id")}", -1L) != atMillis(it) }
        val kept = JSONArray(old.filter { it.optString("group") != group })
        val retained = current.values.filter { row ->
            graceIds[row.getInt("id")] == atMillis(row) && future.none { it.getInt("id") == row.getInt("id") }
        }
        retained.forEach { kept.put(it) }
        future.forEach { kept.put(it) }
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
        val force = !prefs.contains("exact_$group") || prefs.getBoolean("exact_$group", false) != exact
        val ids = (future + retained).map { it.getInt("id") }.toSet()
        val obsolete = current.values.filter { it.getInt("id") !in ids }
        val gap = current.values.any { RollingAlarmPolicy.missed(now, atMillis(it), it.getLong("maxDelayMs")) }
        val failures = AlarmHealth.failedRegistrations(context)
        val changes = future.filter { row ->
            val prior = current[row.getInt("id")]
            force || failures["failed.$group.${row.getInt("id")}"] == atMillis(row) ||
                gap || prior == null || !sameEvent(prior, row)
        }
        if (obsolete.isEmpty() && changes.isEmpty()) return future.size
        check(prefs.edit().putString("staged", kept.toString()).putString("stagedGroup", group).commit())
        try {
            // Release obsolete slots before a migration can exceed the UID quota.
            obsolete.forEach { cancelOne(context, it.getInt("id")) }
            changes.forEach { scheduleOne(context, it) }
            save(context, kept)
            prefs.edit().putBoolean("exact_$group", exact).apply()
            current.values.filter { atMillis(it) < now && it !in retained }.forEach {
                AlarmHealth.recordUnconfirmedDelivery(context, group, it.getInt("id"), atMillis(it))
            }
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
        val group = prefs.getString("stagedGroup", null)
        val previous = load(context)
        val old = (0 until previous.length()).map { previous.getJSONObject(it) }
        val oldIds = old.map { it.getInt("id") }.toSet()
        val stagedRows = JSONArray(staged)
        for (i in 0 until stagedRows.length()) {
            val id = stagedRows.getJSONObject(i).getInt("id")
            if (id !in oldIds) cancelOne(context, id)
        }
        for (row in old) if ((group == null || row.optString("group") == group) &&
            atMillis(row) > System.currentTimeMillis()) scheduleOne(context, row)
        check(prefs.edit().remove("staged").remove("stagedGroup").commit())
    }

    private fun sameEvent(a: JSONObject, b: JSONObject): Boolean =
        a.length() == b.length() && b.keys().asSequence().all { a.opt(it)?.toString() == b.opt(it)?.toString() }

    @Synchronized
    fun hasMissedCalendarRow(context: Context, now: Long): Boolean {
        val rows = load(context)
        return (0 until rows.length()).any { index ->
            val row = rows.getJSONObject(index)
            RollingSchedule.isCalendarGroup(row.optString("group")) &&
                RollingAlarmPolicy.missed(now, atMillis(row), row.getLong("maxDelayMs"))
        }
    }

    @Synchronized
    fun reconcileStart(context: Context, lost: Boolean) {
        if (lost) restore(context) else {
            recover(context)
            val rows = load(context)
            val late = System.currentTimeMillis() - 120_000L
            val gaps = (0 until rows.length()).map { rows.getJSONObject(it) }
                .filter { runCatching { atMillis(it) < late }.getOrDefault(false) }
                .map { it.getString("group") }.toSet()
            for (group in gaps) restoreUpcoming(context, group)
        }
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
                if (atMillis(row) <= now && row.optInt("repeatDays", 0) in setOf(1, 7)) {
                    advanceDaily(row, now)
                }
                if (atMillis(row) > now) {
                    future.put(row)
                } else {
                    AlarmHealth.recordUnconfirmedDelivery(
                        context, row.optString("group"), row.optInt("id"), atMillis(row))
                    cancelOne(context, row.optInt("id"))
                }
            } catch (error: Exception) {
                cancelOne(context, row.optInt("id"))
                AlarmHealth.ignored(context, row.optString("group"), "invalidCivilTime")
                Log.w(TAG, "Discarding invalid reminder clock time", error)
            }
        }
        val grouped = (0 until future.length()).map { future.getJSONObject(it) }.groupBy { it.getString("group") }
        val bounded = JSONArray()
        val now = System.currentTimeMillis()
        for ((group, records) in grouped) {
            val sorted = records.sortedBy { atMillis(it) }
            val keep = when (group) {
                "friday", "khatma" -> sorted.take(1)
                else -> RollingAlarmPolicy.select(group, now, sorted) { atMillis(it) }
            }
            keep.forEach { bounded.put(it) }
            (sorted - keep.toSet()).forEach { cancelOne(context, it.getInt("id")) }
        }
        save(context, bounded)
        var failure: Exception? = null
        for (i in 0 until bounded.length()) {
            try { scheduleOne(context, bounded.getJSONObject(i)) } catch (error: Exception) { failure = error }
        }
        failure?.let { throw it }
    }

    /** (saved future reminders, how many have no live PendingIntent). Read-only. */
    @Synchronized
    fun pendingHealth(context: Context): Pair<Int, Int> {
        val now = System.currentTimeMillis()
        val saved = load(context)
        var total = 0
        var missing = 0
        for (index in 0 until saved.length()) {
            val row = saved.optJSONObject(index) ?: continue
            val due = try { atMillis(row) } catch (_: Exception) { continue }
            if (due <= now) continue
            total++
            val id = row.optInt("id", -1)
            val pending = PendingIntent.getBroadcast(
                context, id, alarmIntent(context, id),
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pending == null) missing++
        }
        return total to missing
    }

    /**
     * Boot-time fast path. The full queue can contain hundreds of alarms and must
     * never be restored within the broadcast receiver's lifetime. Restore a few
     * near-term reminders immediately, while a durable JobService restores all.
     * Read-only with respect to the saved queue: the full job owns pruning.
     */
    @Synchronized
    fun restoreUpcoming(context: Context, onlyGroup: String? = null, perGroup: Int = if (onlyGroup == null) 3 else 1): Int {
        val now = System.currentTimeMillis()
        val saved = load(context)
        val valid = (0 until saved.length()).mapNotNull { index ->
            try {
                val row = saved.getJSONObject(index)
                if (atMillis(row) > now) row else null
            } catch (_: Exception) { null }
        }
        val near = valid.filter { onlyGroup == null || it.optString("group") == onlyGroup }
            .groupBy { it.optString("group") }.values.flatMap { group ->
                group.sortedBy { atMillis(it) }.take(perGroup)
            }
        var scheduled = 0
        for (row in near) {
            try {
                scheduleOne(context, row)
                scheduled++
            } catch (error: Exception) {
                Log.w(TAG, "Fast boot restore failed for ${row.optInt("id")}", error)
            }
        }
        return scheduled
    }

    @Synchronized
    fun receive(context: Context, id: Int, broadcastAt: Long) {
        recover(context)
        val rows = load(context)
        var current: JSONObject? = null
        val kept = JSONArray()
        for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            if (row.optInt("id") == id) current = row else kept.put(row)
        }
        val row = current
        if (row == null) { AlarmHealth.ignored(context, "reminder", "unknownId"); return }
        val expected = atMillis(row)
        if (!RollingAlarmPolicy.matchesDelivery(broadcastAt, expected, !row.has("atMillis"))) {
            AlarmHealth.ignored(context, row.optString("group"), "superseded")
            return
        }
        AlarmHealth.received(context, row.optString("group"), expected)
        val now = System.currentTimeMillis()
        AlarmHealth.logEvent(context, "ALARM ${row.optString("group")} id=$id late=${now - expected}ms")
        // Dismiss the elapsed timer as soon as the iqama alarm actually fires,
        // even when the reminder is too late to play its sound. The elapsed
        // timer's ID is paired with the iqama alarm's ID (+1000).
        if (row.optString("group") == "iqama" && now >= expected) {
            (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                .cancel(row.getInt("id") + 1_000)
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putLong("lastReceivedAt", now)
            .putLong("lastExpectedAt", expected)
            .putString("lastReceivedGroup", row.optString("group"))
            .apply()
        val decision = ReminderTimingPolicy.delivery(now, expected, row.getLong("maxDelayMs"))
        if (decision == ReminderTimingPolicy.Delivery.EARLY) {
            scheduleOne(context, row)
            return
        }
        val next = if (row.optInt("repeatDays", 0) in setOf(1, 7)) {
            JSONObject(row.toString()).also { advanceDaily(it, now); kept.put(it) }
        } else null
        save(context, kept, consumed = row)
        if (next != null) try {
            scheduleOne(context, next)
        } catch (error: Exception) {
            AlarmHealth.logEvent(context, "RECURRENCE_FAILED ${row.getString("group")} $error")
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).edit()
                .putLong("flutter.notify_schedule_refresh_due_ms", 0L).apply()
            runCatching { ScheduleRefreshService.ensureScheduled(context, immediate = true) }
        }
        val group = row.optString("group")
        if (group == "iqama" || group == "post_adhan") {
            val base = if (group == "iqama") 321000 else 322000
            val prayerAt = row.optLong("countUpFromMillis", expected)
            if (!iqamaEnabled(context) || !PrayerCounterPolicy.hasIqama((id - base) % 5, prayerAt)) return
            if (group == "post_adhan" &&
                (AdhanPlaybackService.isPlayingScheduledAdhan(id - 12_000, prayerAt) ||
                    AdhanNotificationController.isNativeSoundNotificationActive(context, id - 12_000, prayerAt))) return
        }
        when (decision) {
            ReminderTimingPolicy.Delivery.EARLY -> return
            ReminderTimingPolicy.Delivery.EXPIRED -> {
                AlarmHealth.recordExpired(context, row.optString("group"), now - expected)
                Log.i(
                    TAG,
                    "Skipped expired ${row.optString("group")} reminder; late by ${now - expected} ms",
                )
            }
            ReminderTimingPolicy.Delivery.DELIVER -> {
                if (group in setOf("salawat", "floating", "morning", "evening") && !insideActiveWindow(context, now, group)) {
                    AlarmHealth.ignored(context, group, "outsideActiveWindow")
                } else if (group == "approach" && row.optLong("countdownToMillis") <= now) {
                    AlarmHealth.ignored(context, group, "adhanAlreadyDue")
                } else if (row.optString("group") in setOf("salawat", "morning", "evening", "floating", "friday") &&
                    inPrayerQuietWindow(context, now)) {
                    AlarmHealth.ignored(context, row.optString("group"), "prayerQuiet")
                    Log.i(TAG, "Skipping ${row.optString("group")} during prayer quiet window")
                } else {
                    show(context, row, expected, row.getLong("maxDelayMs") - (now - expected))
                }
            }
        }
        if (BootScheduleRestoreJob.needsRestore(context)) restoreUpcoming(context, row.optString("group"))
    }

    private fun insideActiveWindow(context: Context, now: Long, group: String): Boolean {
        val p = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val settings = p.all
        fun minute(key: String, fallback: Int): Int {
            val hour = ((settings["flutter.notify_window_${key}_hour"] ?: settings["flutter.notify_salawat_${key}_hour"]) as? Number)?.toInt() ?: fallback / 60
            val minute = ((settings["flutter.notify_window_${key}_minute"] ?: settings["flutter.notify_salawat_${key}_minute"]) as? Number)?.toInt() ?: fallback % 60
            return hour * 60 + minute
        }
        val calendar = java.util.Calendar.getInstance().apply { timeInMillis = now }
        val current = calendar.get(java.util.Calendar.HOUR_OF_DAY) * 60 + calendar.get(java.util.Calendar.MINUTE)
        return ReminderTimingPolicy.inActiveWindow(current, minute("start", 420), minute("end", 1260), group != "floating")
    }

    private fun advanceDaily(row: JSONObject, now: Long) {
        val calendar = java.util.Calendar.getInstance().apply { timeInMillis = atMillis(row) }
        do {
            calendar.add(java.util.Calendar.DAY_OF_MONTH, row.optInt("repeatDays", 1))
        } while (calendar.timeInMillis <= now)
        row.remove("atMillis") // Next civil occurrence must resolve against the current zone.
        row.put("year", calendar.get(java.util.Calendar.YEAR))
            .put("month", calendar.get(java.util.Calendar.MONTH) + 1)
            .put("day", calendar.get(java.util.Calendar.DAY_OF_MONTH))
    }

    /** Native check protects saved alarms that predate a Flutter-side reschedule. */
    private fun inPrayerQuietWindow(context: Context, now: Long): Boolean = try {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val windows = JSONArray(prefs.getString("flutter.notify_prayer_quiet_windows_v1", "[]"))
        val matches = (0 until windows.length()).any { index ->
            val window = windows.getJSONArray(index)
            ReminderTimingPolicy.isInQuietWindow(now, window.getLong(0), window.getLong(1))
        }
        matches
    } catch (error: Exception) {
        Log.w(TAG, "Could not inspect prayer quiet window", error)
        false
    }

    /** Read-only status. Counts reflect the app's saved alarms, not an Android delivery guarantee. */
    @Synchronized
    fun diagnostics(context: Context): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val queued = load(context)
        val upcoming = listOf("morning","evening","salawat","floating","approach","post_adhan","iqama","friday","khatma","prayer")
            .associateWith { mutableListOf<Long>() }
        val groups = upcoming.keys.associateWith { 0 }.toMutableMap()
        var overdue = 0
        val failed = AlarmHealth.failedRegistrations(context)
        val failedCounts = mutableMapOf<String, Int>()
        val next = mutableMapOf<String, Long>()
        for (i in 0 until queued.length()) {
            val row = queued.optJSONObject(i) ?: continue
            val group = row.optString("group")
            val due = try { atMillis(row) } catch (_: Exception) { continue }
            if (due <= now) { if (now - due >= 120_000L) overdue++; continue }
            if (failed["failed.$group.${row.optInt("id")}"] == due) {
                failedCounts[group] = (failedCounts[group] ?: 0) + 1
            }
            upcoming[group]?.add(due)
            groups[group] = (groups[group] ?: 0) + 1
            if (due < (next[group] ?: Long.MAX_VALUE)) next[group] = due
        }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return mapOf(
            "scheduledTotal" to groups.values.sum(),
            "failedFutureByGroup" to failedCounts,
            "successfulFutureRegistrations" to groups.values.sum() - failedCounts.values.sum(),
            "upcomingByGroupMillis" to upcoming.mapValues { it.value.sorted() },
            "overdueAwaitingReceipt" to overdue,
            "groupCounts" to groups,
            "nextByGroupMillis" to next,
            "lastReceivedAtMillis" to prefs.getLong("lastReceivedAt", 0L),
            "lastExpectedAtMillis" to prefs.getLong("lastExpectedAt", 0L),
            "lastReceivedGroup" to (prefs.getString("lastReceivedGroup", "") ?: ""),
            "isInPrayerQuietWindow" to inPrayerQuietWindow(context, now),
            "prayerQuietWindowsLoaded" to JSONArray(context.getSharedPreferences(
                "FlutterSharedPreferences", Context.MODE_PRIVATE).getString(
                "flutter.notify_prayer_quiet_windows_v1", "[]") ?: "[]").length(),
        )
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

    private fun save(context: Context, rows: JSONArray, consumed: JSONObject? = null) {
        check(
            context
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .apply { consumed?.let { putLong("settled_${it.getInt("id")}", atMillis(it)) } }
                .putString(KEY, rows.toString())
                .remove("staged").remove("stagedGroup")
                .commit()
        ) {
            "Could not persist reminder queue"
        }
    }

    fun atMillis(row: JSONObject): Long {
        // Preserve the instant selected by Dart in an ambiguous DST hour. For
        // civil reminders a device-zone change must resolve the saved wall time.
        val group = row.optString("group")
        if (row.has("atMillis") && (row.optString("zone") == TimeZone.getDefault().id ||
                group in setOf("approach", "post_adhan", "iqama"))) return row.getLong("atMillis")
        return ReminderTimingPolicy.wallTimeMillis(
            row.getInt("year"),
            row.getInt("month"),
            row.getInt("day"),
            row.getInt("hour"),
            row.getInt("minute"),
            TimeZone.getDefault(),
        ) + row.optInt("second", 0) * 1_000L
    }

    private fun alarmIntent(context: Context, id: Int) =
        Intent(context, DhikrReminderReceiver::class.java).apply {
            action = "${context.packageName}.TIMED_DHIKR_$id"
            putExtra("reminderId", id)
        }

    private fun scheduleOne(context: Context, row: JSONObject) =
        AlarmHealth.register(context, row.optString("group"), atMillis(row), row.getInt("id")) { registerOne(context, row) }

    private fun registerOne(context: Context, row: JSONObject): String {
        val id = row.getInt("id")
        val pending =
            PendingIntent.getBroadcast(
                context,
                id,
                alarmIntent(context, id).putExtra("expectedAt", atMillis(row)),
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
            return if (exact) "exactIdle" else "inexactFallback"
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else manager.set(AlarmManager.RTC_WAKEUP, at, pending)
            return "inexactFallback"
        }
    }

    private fun cancelOne(context: Context, id: Int) {
        cancelAlarm(context, id)
        if (id >= 0) (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(id)
    }

    private fun cancelAlarm(context: Context, id: Int) {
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
    }

    private fun iqamaEnabled(context: Context): Boolean =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getBoolean("flutter.notify_iqama_enabled", false)

    @Synchronized
    fun onAdhanPlaybackEnded(context: Context, adhanId: Int, prayerAt: Long, completedNaturally: Boolean) {
        if (adhanId !in 310000..310079 || !iqamaEnabled(context) ||
            !PrayerCounterPolicy.hasIqama((adhanId - 310000) % 5, prayerAt)) return
        recover(context)
        val rows = load(context)
        val iqamaId = adhanId + 11_000
        val counterId = adhanId + 12_000
        var iqama: JSONObject? = null
        var backup: JSONObject? = null
        val remaining = JSONArray()
        for (i in 0 until rows.length()) {
            val event = rows.getJSONObject(i)
            val matchesPrayer = event.optLong("countUpFromMillis") == prayerAt
            val id = event.optInt("id")
            if (matchesPrayer && id == iqamaId) iqama = event
            if (matchesPrayer && id == counterId) backup = event else remaining.put(event)
        }
        val row = iqama ?: return
        if (!PrayerCounterPolicy.showAfterPlayback(
                prayerAt, atMillis(row), System.currentTimeMillis(), completedNaturally)) return
        if (showPostAdhanElapsed(context, counterId, row.getString("counterTitle"),
                row.getString("counterBody"), prayerAt, atMillis(row))) {
            backup?.let {
                // Retire the fallback only after posting. Preserve its settled
                // stamp so a rolling refresh cannot bring back the same alarm.
                save(context, remaining, consumed = it)
                cancelAlarm(context, counterId)
            }
        }
    }

    internal fun showPostAdhanElapsed(
        context: Context, id: Int, title: String, body: String, start: Long, until: Long,
    ): Boolean {
        val now = System.currentTimeMillis()
        if (start <= 0L || until <= now) { AlarmHealth.ignored(context, "post_adhan", "iqamaPassed"); return false }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) return false
        val channel = "qoout_post_adhan_elapsed_v1"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && manager.getNotificationChannel(channel) == null) {
            manager.createNotificationChannel(NotificationChannel(
                channel, "الوقت بين الأذان والإقامة", NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            })
        }
        val destination = PendingIntent.getActivity(context, id,
            Intent(context, MainActivity::class.java).putExtra("qoout_notification_destination", "prayer"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_qoout)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(destination)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setSilent(true)
            .setOnlyAlertOnce(true)
        ReminderSoundService.pinPrayerCounter(builder, context, id, title, body, until, start)
        ReminderSoundService.addGreenElapsedCounter(builder, context, title,
            body, start)
        manager.notify(id, builder.build())
        return true
    }

    private fun show(context: Context, row: JSONObject, expected: Long, remainingMs: Long) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) {
            AlarmHealth.ignored(context, row.optString("group"), "notificationsDisabled"); return
        }
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                    PackageManager.PERMISSION_GRANTED
        ) { AlarmHealth.ignored(context, row.optString("group"), "permissionDenied"); return }
        // Resolve the latest saved choice, including alarms queued before it changed.
        if (row.optString("group") == "salawat") {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val selected = prefs.getString("flutter.notify_salawat_sound", null)
                ?: if (prefs.contains("flutter.notify_salawat_spoken") &&
                    !prefs.getBoolean("flutter.notify_salawat_spoken", true)) "system" else "peace_on_mohamed_1"
            if (selected == "system") row.remove("soundAsset") else row.put("soundAsset", selected)
        }
        if (row.optString("group") == "post_adhan") {
            showPostAdhanElapsed(context, row.getInt("id"), row.getString("title"),
                row.getString("body"), row.optLong("countUpFromMillis"), row.optLong("countUntilMillis"))
            return
        }
        val group = row.optString("group")
        val overlapsAdhan = AdhanNotificationController.hasActiveLongAdhan(context)
        val silentForAdhan = overlapsAdhan && group != "iqama"
        if (overlapsAdhan) {
            val action = if (silentForAdhan) "silenced" else "iqamaKeptAudible"
            AlarmHealth.logEvent(context, "ADHAN_OVERLAP group=$group id=${row.getInt("id")} action=$action")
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
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(channelId)?.importance == NotificationManager.IMPORTANCE_NONE) {
            AlarmHealth.ignored(context, row.optString("group"), "channelDisabled")
            return
        }
        val sound = row.optString("soundAsset")
        val useSpokenSound = group != "floating" || (
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getBoolean("flutter.notify_floating_adhkar_spoken", false) &&
                ReminderSoundService.hasSound(context, sound)
            )
        if (sound.isNotEmpty() && !silentForAdhan && useSpokenSound) {
            ReminderSoundService.deliver(context, row, remainingMs)
            return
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
                    silentForAdhan ||
                        (context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager)
                        .ringerMode != android.media.AudioManager.RINGER_MODE_NORMAL
                )
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setWhen(expected)
                .setTimeoutAfter(5 * 60_000L)
                .setContentIntent(content)
                .setAutoCancel(true)
                .let {
                    ReminderSoundService.pinPrayerCounter(it, context, row.getInt("id"),
                        row.getString("title"), row.getString("body"), row.optLong("countdownToMillis"))
                    ReminderSoundService.applyCountdown(it, row.optLong("countdownToMillis"))
                }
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
            DhikrReminderScheduler.receive(context, intent.getIntExtra("reminderId", -1), intent.getLongExtra("expectedAt", -1L))
        } catch (error: Exception) {
            AlarmHealth.ignored(context, "reminder", "receiverError")
            AlarmHealth.logEvent(context, "RECEIVER_ERROR $error")
            Log.e("QooutDhikrReminder", "Could not deliver reminder", error)
        }
        try { AdhanAlarmScheduler.checkNextAlarmClock(context) }
        catch (error: Exception) { AlarmHealth.logEvent(context, "ADHAN_REARM_ERROR $error") }
        topUpAfterReceipt(context)
    }
}

class DhikrReminderClockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_TIMEZONE_CHANGED) TimeZone.setDefault(null)
        val app = context.applicationContext
        AlarmHealth.logEvent(app, "BROADCAST ${intent.action}")
        try { RollingSchedule.armIfNeeded(app, afterReset = true) }
        catch (error: Exception) { AlarmHealth.logEvent(app, "top-up registration failed: $error") }
        // Schedule durable restoration FIRST. A goAsync() receiver is still
        // subject to Android's short broadcast timeout and cannot safely
        // reinstall hundreds of alarms before returning.
        try {
            BootScheduleRestoreJob.enqueue(app, intent.action.orEmpty())
        } catch (error: Exception) {
            Log.e("QooutBootRestore", "Could not enqueue restore job", error)
        }
        // Reinstall the next alerts urgently, without waiting for JobScheduler.
        // Full reconciliation (including journal recovery) happens in the job.
        val pending = goAsync()
        Thread({
            try {
                try { AdhanAlarmScheduler.restoreUpcoming(app) }
                catch (error: Exception) {
                    Log.e("QooutBootRestore", "Urgent adhan restore failed", error)
                }
                try { DhikrReminderScheduler.restoreUpcoming(app) }
                catch (error: Exception) {
                    Log.e("QooutBootRestore", "Urgent dhikr restore failed", error)
                }
            } finally {
                pending.finish()
            }
        }, "QooutUrgentBootAlarms").start()
    }
}
