package com.example.dhikr_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/**
 * Dart computes the calendar. Android arms only the next window, and can extend
 * it from these predictions even when the Flutter refresh job is deferred.
 * All writers enter this monitor before touching a projection or its active queue.
 */
internal object RollingSchedule {
    private const val PREFS = "qoout_rolling_calendar_v1"
    private const val NEXT = "nextTopUp"
    private val groups = listOf("adhan", "iqama", "approach", "post_adhan",
        "morning", "evening", "salawat", "floating")
    fun isCalendarGroup(group: String) = group in groups
    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun calendar(c: Context, group: String) =
        c.getSharedPreferences("qoout_calendar_$group", Context.MODE_PRIVATE)
    private fun dirty(c: Context, group: String) = calendar(c, group).getLong("revision", 0) !=
        prefs(c).getLong("applied_$group", 0)
    private fun hasEvents(c: Context) = groups.any { (calendar(c, it).getString("rows", null)?.length ?: 0) > 2 }
    private fun rows(array: JSONArray) = (0 until array.length()).map { array.getJSONObject(it) }
    private fun asMap(row: JSONObject) = row.keys().asSequence().associateWith { row.get(it) }

    @Synchronized
    fun replace(c: Context, group: String, events: List<Map<String, Any?>>, ids: List<Int>? = null): Int {
        if (group !in groups) return DhikrReminderScheduler.replaceGroup(c, group, events)
        val plan = calendar(c, group)
        val kept = if (ids == null) emptyList() else {
            val old = plan.getString("rows", null)?.let { rows(JSONArray(it)) }
                ?: AdhanAlarmScheduler.savedRows(c)
            val changed = ids.toHashSet()
            old.filter { it.getInt("id") !in changed }
        }
        val incoming = kept + events.map { JSONObject(it).put("group", group) }
        require(incoming.map { it.getInt("id") }.distinct().size == incoming.size)
        val now = System.currentTimeMillis()
        val snapshot = JSONArray(incoming.sortedBy { due(group, it) })
        // Write intent before Android mutations. An interrupted install is replayed
        // by the next maintenance alarm, job, or process start.
        val revision = plan.getLong("revision", 0) + 1
        check(plan.edit().putString("rows", snapshot.toString()).putLong("revision", revision).commit())
        armIfNeeded(c)
        return apply(c, group, snapshot, now)
    }

    private fun due(group: String, row: JSONObject) = if (group == "adhan") row.getLong("atMillis")
        else DhikrReminderScheduler.atMillis(row)

    private fun apply(c: Context, group: String, snapshot: JSONArray, now: Long): Int {
        val candidates = rows(snapshot).mapNotNull { row ->
            // Changing zone can turn a previously valid local hour into a DST gap.
            try { due(group, row) to row } catch (_: IllegalArgumentException) { null }
        }.sortedBy { it.first }
        val selected = RollingAlarmPolicy.select(group, now, candidates) { it.first }.map { asMap(it.second) }
        // Keep matching overdue alarms in delivery grace. Renewal can run just
        // before the receiver and must never withdraw a still-deliverable prayer.
        val graceIds = candidates.asSequence().filter { (at, row) ->
            at <= now && now - at <= row.optLong("maxDelayMs", 15 * 60_000L)
        }.associate { it.second.getInt("id") to it.first }
        val count = if (group == "adhan") AdhanAlarmScheduler.replaceSchedules(c, selected, graceIds)
            else DhikrReminderScheduler.replaceGroup(c, group, selected, graceIds)
        val state = prefs(c)
        val editor = state.edit().putInt("eligible_$group", candidates.count { RollingAlarmPolicy.inside(group, now, it.first) })
            .putLong("lastPrediction_$group", candidates.lastOrNull()?.first ?: 0L)
            .putLong("applied_$group", calendar(c, group).getLong("revision", 0))
        check(editor.commit())
        return count
    }

    @Synchronized
    fun cancelReminders(c: Context) {
        val edit = prefs(c).edit()
        groups.filter { it != "adhan" }.forEach {
            check(calendar(c, it).edit().clear().commit())
            edit.remove("applied_$it").remove("eligible_$it").remove("lastPrediction_$it")
        }
        check(edit.commit())
        DhikrReminderScheduler.cancelAll(c)
        armIfNeeded(c)
    }

    @Synchronized
    fun topUp(c: Context, force: Boolean = false) {
        val now = System.currentTimeMillis()
        val p = prefs(c)
        val due = p.getLong(NEXT, 0)
        val all = force || due <= now || due > now + RollingAlarmPolicy.TOP_UP
        // A one-shot broadcast is consumed on dispatch. Leave a retry armed before
        // touching the queues in case Android terminates us halfway through.
        if (all && hasEvents(c)) arm(c, now + 30 * 60_000L)
        val failures = mutableListOf<String>()
        for (group in groups) {
            if (!all && !dirty(c, group)) continue
            val saved = calendar(c, group).getString("rows", null) ?: continue
            try { apply(c, group, JSONArray(saved), now) }
            catch (e: Exception) { failures.add("$group: ${e.message}") }
        }
        if (all || failures.isNotEmpty()) {
            val next = now + if (failures.isEmpty()) RollingAlarmPolicy.TOP_UP else 30 * 60_000L
            if (hasEvents(c) || BootScheduleRestoreJob.needsRestore(c)) arm(c, next) else disarm(c)
            if (BootScheduleRestoreJob.needsRestore(c)) {
                AdhanAlarmScheduler.restoreUpcoming(c)
                DhikrReminderScheduler.restoreUpcoming(c)
            } else if (all) {
                // Identical saved rows can outlive their OS registration. Reuse this
                // scheduled maintenance wake to renew one upcoming reminder per group.
                DhikrReminderScheduler.restoreUpcoming(c, perGroup = 1)
                AdhanAlarmScheduler.checkNextAlarmClock(c)
            }
            p.edit().putLong("lastTopUp", now).putString("lastTopUpError", failures.joinToString()).apply()
            check(failures.isEmpty()) { failures.joinToString() }
        }
    }

    /** The periodic job can run even when the maintenance broadcast has gone missing.
     * Inspect actual delivery gaps even when Dart has weeks of predictions left.
     */
    @Synchronized
    fun reconcileJob(c: Context) {
        val now = System.currentTimeMillis()
        // Protect the next prayer even if parsing a reminder later fails.
        val rearmError = runCatching { AdhanAlarmScheduler.rearmNext(c) }.exceptionOrNull()
        val missed = AdhanAlarmScheduler.hasMissed(c, now) ||
            DhikrReminderScheduler.hasMissedCalendarRow(c, now)
        // Preserve the maintenance deadline if the OS discarded its registration.
        // topUp will set a new deadline itself when the old one is due.
        val due = prefs(c).getLong(NEXT, 0L)
        topUp(c, force = missed)
        if (!missed && due > now) armIfNeeded(c, reinstall = true)
        prefs(c).edit().putLong("lastJobCheck", now).putBoolean("lastJobGap", missed).apply()
        if (rearmError != null) throw rearmError
    }

    // No extra wakeup per delivery. An already-awake receiver can promote the
    // next window if Android has deferred the single inexact maintenance alarm.
    fun isDue(c: Context) = prefs(c).getLong(NEXT, 0L) in 1..System.currentTimeMillis()

    @Synchronized
    fun armIfNeeded(c: Context, afterReset: Boolean = false, reinstall: Boolean = false) {
        val now = System.currentTimeMillis()
        val existing = prefs(c).getLong(NEXT, 0L)
        if (!afterReset && !hasEvents(c) && !BootScheduleRestoreJob.needsRestore(c)) {
            if (existing > 0) disarm(c)
            return
        }
        if (afterReset || existing <= 0L || existing > now + RollingAlarmPolicy.TOP_UP)
            arm(c, if (afterReset) now + 60_000L else now + RollingAlarmPolicy.TOP_UP)
        else if (reinstall) arm(c, maxOf(existing, now + 1_000L))
    }

    private fun disarm(c: Context) {
        val token = PendingIntent.getBroadcast(c, 731223, Intent(c, ScheduleTopUpReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE)
        if (token != null) {
            (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(token)
            token.cancel()
        }
        prefs(c).edit().remove(NEXT).apply()
    }

    private fun arm(c: Context, at: Long) {
        val operation = PendingIntent.getBroadcast(c, 731223, Intent(c, ScheduleTopUpReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val manager = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        AlarmHealth.register(c, "maintenance", at) {
            if (Build.VERSION.SDK_INT >= 23) manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
            else manager.set(AlarmManager.RTC_WAKEUP, at, operation)
            "inexactMaintenance"
        }
        prefs(c).edit().putLong(NEXT, at).apply()
    }

    fun diagnostics(c: Context): Map<String, Any?> {
        val p = prefs(c)
        return mapOf("lastNativeJobCheckMillis" to p.getLong("lastJobCheck", 0),
            "lastNativeJobFoundGap" to p.getBoolean("lastJobGap", false),
            "nextNativeTopUpMillis" to p.getLong(NEXT, 0),
            "dailyUpdateRequestedForMillis" to c.getSharedPreferences("qoout_update_alarm", Context.MODE_PRIVATE).getLong("due", 0),
            "lastNativeTopUpMillis" to p.getLong("lastTopUp", 0),
            "lastNativeTopUpError" to p.getString("lastTopUpError", ""),
            "eligibleAtLastPlanByGroup" to groups.associateWith { p.getInt("eligible_$it", 0) },
            "lastPredictedEventByGroupMillis" to groups.associateWith { p.getLong("lastPrediction_$it", 0) },
            "dirtyCalendarGroups" to groups.filter { dirty(c, it) },
            "maintenanceAlarmLastRequested" to (p.getLong(NEXT, 0) > 0))
    }
}

class ScheduleTopUpReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = topUpAfterReceipt(context, true)
}

internal fun BroadcastReceiver.topUpAfterReceipt(context: Context, force: Boolean = false) {
    if (!force && !RollingSchedule.isDue(context)) return
    val app = context.applicationContext
    val token = goAsync()
    Thread({
        try {
            try {
                RollingSchedule.topUp(app, force)
            } catch (error: Exception) {
                AlarmHealth.logEvent(app, "TOP_UP failed: $error")
            }
            ScheduleRefreshService.ensureScheduled(app, immediate = ScheduleRefreshService.calendarDue(app))
        } catch (error: Exception) {
            AlarmHealth.logEvent(app, "REFRESH_ENQUEUE failed: $error")
        } finally { token.finish() }
    }, "QooutCalendarTopUp").start()
}
