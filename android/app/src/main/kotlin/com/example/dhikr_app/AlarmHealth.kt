package com.example.dhikr_app

import android.content.Context
import android.os.SystemClock
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject

/** Persistent app-side evidence about registration, delivery and missing tokens. */
internal object AlarmHealth {
    private const val PREFS = "qoout_alarm_health_v1"

    private const val HISTORY_MS = 48L * 60 * 60 * 1000
    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /**
     * Must run BEFORE the queues are restored. Never throws. Deliberately NOT
     * synchronized: it calls into the schedulers, which themselves call logEvent();
     * holding this object's lock here could deadlock against them.
     */
    fun inspectBeforeRestore(c: Context) {
        try {
            val (adhanSaved, adhanMissing) = AdhanAlarmScheduler.pendingHealth(c)
            val (dhikrSaved, dhikrMissing) = DhikrReminderScheduler.pendingHealth(c)
            val saved = adhanSaved + dhikrSaved
            val missing = adhanMissing + dhikrMissing
            val editor = prefs(c).edit()
                .putLong("lastCheckedAt", System.currentTimeMillis())
                .putInt("lastSaved", saved)
                .putInt("lastMissing", missing)
            // Right after boot/update the restore job may not have finished;
            // that is expected and must not be reported as a kill.
            val bootRestore = c.getSharedPreferences("qoout_boot_restore_v1", Context.MODE_PRIVATE)
                .getLong("requestedAtMillis", 0L)
            val recentBoot = SystemClock.elapsedRealtime() < 5 * 60_000L ||
                System.currentTimeMillis() - bootRestore < 10 * 60_000L
            if (!recentBoot && saved > 0 && missing * 2 >= saved) {
                logEvent(c, "MISSING_TOKENS missing=$missing saved=$saved")
                editor.putInt("wipeCount", prefs(c).getInt("wipeCount", 0) + 1)
                    .putLong("lastWipeAt", System.currentTimeMillis())
                    .putInt("lastWipeMissing", missing)
                    .putBoolean("wipeUnacknowledged", true)
            }
            editor.apply()
        } catch (_: Exception) {
        }
    }

    // Old versions stored the same timestamped rows, but kept only 60 entries.
    @Synchronized
    private fun history(c: Context, append: String? = null): List<JSONObject> {
        val now = System.currentTimeMillis()
        val p = prefs(c)
        val old = JSONArray(p.getString("events", "[]") ?: "[]")
        val rows = (0 until old.length()).mapNotNull { old.optJSONObject(it) }
            .filter { RollingAlarmPolicy.inReportWindow(now, it.optLong("t")) }.toMutableList()
        if (append != null) rows.add(JSONObject().put("t", now).put("m", append.take(1000)))
        if (append != null || rows.size != old.length())
            p.edit().putString("events", JSONArray(rows).toString()).apply()
        return rows
    }

    fun logEvent(c: Context, text: String) {
        runCatching { history(c, text) }
    }

    @Synchronized
    fun recordExpired(c: Context, group: String, lateMs: Long) {
        try {
            val p = prefs(c)
            logEvent(c, "EXPIRED $group late=${lateMs}ms")
            p.edit()
                .putInt("expiredCount", p.getInt("expiredCount", 0) + 1)
                .putInt("expired.$group", p.getInt("expired.$group", 0) + 1)
                .putLong("lastExpiredAt", System.currentTimeMillis())
                .putString("lastExpiredGroup", group)
                .putLong("lastExpiredLateMs", lateMs)
                .apply()
        } catch (_: Exception) {
        }
    }

    /**
     * Record a past-due row still present when a queue is rebuilt. A delivered
     * reminder is removed by its receiver, so this indicates there is no
     * recorded receipt before reconciliation. It does NOT prove Android never
     * attempted delivery (the process/receiver could have crashed).
     */
    @Synchronized
    fun recordUnconfirmedDelivery(c: Context, group: String, id: Int, dueMillis: Long) {
        val delay = System.currentTimeMillis() - dueMillis
        if (delay < 2 * 60_000L) return
        try {
            val p = prefs(c)
            p.edit()
                .putInt("unconfirmedCount", p.getInt("unconfirmedCount", 0) + 1)
                .putLong("lastUnconfirmedDue", dueMillis)
                .putLong("lastUnconfirmedDetected", System.currentTimeMillis())
                .putString("lastUnconfirmedGroup", group)
                .putLong("lastUnconfirmedLateMs", delay)
                .apply()
            logEvent(c, "UNCONFIRMED $group id=$id overdue=${delay}ms")
        } catch (_: Exception) {
        }
    }

    fun register(c: Context, group: String, at: Long, id: Int = 0, action: () -> String) {
        val mode = try { action() } catch (error: Exception) {
            synchronized(this) {
                val p = prefs(c)
                logEvent(c, "REGISTER_FAILED $group id=$id")
                p.edit().putLong("failed.$group.$id", at).putInt("registerFailures", p.getInt("registerFailures", 0) + 1)
                    .putString("registrationError", "$group at=$at: $error")
                    .putLong("registrationFailureAt", System.currentTimeMillis()).apply()
            }
            throw error
        }
        prefs(c).edit().remove("failed.$group.$id").putLong("registeredAt", System.currentTimeMillis())
            .putLong("registeredFor", at).putString("registeredGroup", group)
            .putString("registrationMode", mode).apply()
    }

    fun failedRegistrations(c: Context) = prefs(c).all.filterKeys { it.startsWith("failed.") }

    fun received(c: Context, group: String, expected: Long) {
        val now = System.currentTimeMillis()
        prefs(c).edit().putLong("receivedAt", now).putLong("expectedAt", expected)
            .putLong("delayMs", now - expected).putString("receivedGroup", group).apply()
    }

    @Synchronized
    fun ignored(c: Context, group: String, reason: String) {
        val p = prefs(c)
        val key = "ignored.$reason"
        p.edit().putInt(key, p.getInt(key, 0) + 1).apply()
        logEvent(c, "IGNORED $group $reason")
    }

    fun processExitDetails(c: Context): List<Map<String, Any?>> {
        if (android.os.Build.VERSION.SDK_INT < 30) return emptyList()
        val manager = c.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        return runCatching {
            var tracesLeft = 2
            val now = System.currentTimeMillis()
            manager.getHistoricalProcessExitReasons(c.packageName, 0, 0)
                .filter { RollingAlarmPolicy.inReportWindow(now, it.timestamp) }.map { exit ->
                val report = mutableMapOf<String, Any?>(
                    "atMillis" to exit.timestamp,
                    "process" to exit.processName,
                    "pid" to exit.pid,
                    "reason" to exit.reason,
                    "reasonName" to ScheduleRefreshService.reasonName(
                        android.app.ApplicationExitInfo::class.java, "REASON_", exit.reason),
                    "description" to exit.description,
                    "status" to exit.status,
                    "importance" to exit.importance,
                    "pssKb" to exit.pss,
                    "rssKb" to exit.rss,
                )
                if (tracesLeft > 0) runCatching {
                    exit.traceInputStream?.use { stream ->
                        tracesLeft--
                        val limit = 64 * 1024
                        val bytes = java.io.ByteArrayOutputStream()
                        val buffer = ByteArray(4096)
                        while (bytes.size() <= limit) {
                            val read = stream.read(buffer, 0, minOf(buffer.size, limit + 1 - bytes.size()))
                            if (read <= 0) break
                            bytes.write(buffer, 0, read)
                        }
                        val payload = bytes.toByteArray().let { if (it.size > limit) it.copyOf(limit) else it }
                        val nativeCrash = exit.reason == android.app.ApplicationExitInfo.REASON_CRASH_NATIVE
                        if (nativeCrash) {
                            report["nativeTraceBase64"] = android.util.Base64.encodeToString(payload, android.util.Base64.NO_WRAP)
                        } else {
                            report["traceText"] = payload.toString(Charsets.UTF_8)
                        }
                        report["traceTruncated"] = bytes.size() > limit
                    }
                }.onFailure { report["traceError"] = it.javaClass.simpleName }
                report
            }
        }.getOrDefault(emptyList())
    }

    fun recoverInterruptedRefresh(c: Context) {
        val p = prefs(c)
        val run = p.getString("activeRefreshRun", null) ?: return
        val phase = p.getString("refreshState", "")
        refresh(c, p.getInt("refreshJob", 0), "interrupted", run, "previous service ended during $phase")
    }

    fun refresh(c: Context, id: Int, state: String, run: String, detail: String = "") {
        val editor = prefs(c).edit().putLong("refreshAt", System.currentTimeMillis())
            .putInt("refreshJob", id).putString("refreshState", state)
            .putString("refreshRun", run).putString("refreshDetail", detail.take(700))
        if (state == "started" || state == "flutter_initializing" || state == "flutter_running") {
            editor.putString("activeRefreshRun", run)
        } else {
            editor.remove("activeRefreshRun")
        }
        // Retain the current phase if the process dies before the next callback.
        editor.commit()
        logEvent(c, "REFRESH_JOB $id $state run=$run ${detail.take(700)}")
    }

    fun acknowledgeWipe(c: Context) {
        prefs(c).edit().putBoolean("wipeUnacknowledged", false).apply()
    }

    fun snapshot(c: Context): Map<String, Any?> {
        val p = prefs(c)
        val now = System.currentTimeMillis()
        val rows = runCatching { history(c) }.getOrDefault(emptyList())
        val messages = rows.map { it.optString("m") }
        val expired = messages.filter { it.startsWith("EXPIRED ") }.groupingBy { it.substringAfter(' ').substringBefore(' ') }.eachCount()
        val ignored = messages.filter { it.startsWith("IGNORED ") }.groupingBy { it.substringAfter(' ').substringAfter(' ') }.eachCount()
        val format = SimpleDateFormat("MM-dd HH:mm:ss", Locale.US)
        return mapOf(
            "historyHours" to 48,
            "alarmWipeCount" to messages.count { it.startsWith("MISSING_TOKENS ") },
            "lastAlarmWipeAtMillis" to p.getLong("lastWipeAt", 0L),
            "lastAlarmWipeMissing" to p.getInt("lastWipeMissing", 0),
            "alarmWipeUnacknowledged" to p.getBoolean("wipeUnacknowledged", false),
            "lastHealthCheckAtMillis" to p.getLong("lastCheckedAt", 0L),
            "savedAlarmsAtLastCheck" to p.getInt("lastSaved", 0),
            "missingAlarmsAtLastCheck" to p.getInt("lastMissing", 0),
            "expiredReminderCount" to expired.values.sum(),
            "lastExpiredAtMillis" to p.getLong("lastExpiredAt", 0L),
            "lastExpiredGroup" to (p.getString("lastExpiredGroup", "") ?: ""),
            "lastExpiredLateMs" to p.getLong("lastExpiredLateMs", 0L),
            "unconfirmedReminderCount" to messages.count { it.startsWith("UNCONFIRMED ") },
            "lastUnconfirmedDueMillis" to p.getLong("lastUnconfirmedDue", 0L),
            "lastUnconfirmedDetectedMillis" to p.getLong("lastUnconfirmedDetected", 0L),
            "lastUnconfirmedGroup" to (p.getString("lastUnconfirmedGroup", "") ?: ""),
            "lastUnconfirmedLateMs" to p.getLong("lastUnconfirmedLateMs", 0L),
            "lastRegisteredAtMillis" to p.getLong("registeredAt", 0),
            "lastRegisteredForMillis" to p.getLong("registeredFor", 0),
            "lastRegisteredGroup" to p.getString("registeredGroup", ""),
            "lastRegistrationMode" to p.getString("registrationMode", ""),
            "alarmRegistrationFailureCount" to messages.count { it.startsWith("REGISTER_FAILED ") },
            "lastRegistrationError" to p.getString("registrationError", ""),
            "lastRegistrationFailureMillis" to p.getLong("registrationFailureAt", 0),
            "lastReceiverAtMillis" to p.getLong("receivedAt", 0),
            "lastReceiverExpectedMillis" to p.getLong("expectedAt", 0),
            "lastReceiverDelayMs" to p.getLong("delayMs", 0),
            "lastReceiverGroup" to p.getString("receivedGroup", ""),
            "expiredByGroup48h" to expired,
            "ignoredCount" to ignored.values.sum(),
            "ignoredByReason" to ignored,
            "lastRefreshAtMillis" to p.getLong("refreshAt", 0),
            "lastRefreshJobId" to p.getInt("refreshJob", 0),
            "lastRefreshRun" to p.getString("refreshRun", ""),
            "lastRefreshState" to p.getString("refreshState", ""),
            "lastRefreshDetail" to p.getString("refreshDetail", ""),
            "systemAlarmInventory" to "Requires adb shell dumpsys alarm",
            "missingPendingIntentTokensAtLastCheck" to p.getInt("lastMissing", 0),
            "recentEvents" to rows.asReversed().map { "${format.format(Date(it.getLong("t")))}  ${it.optString("m")}" },
        ).toMutableMap().apply {
            fun omitOld(timestamp: String, vararg details: String) {
                val at = (get(timestamp) as? Long) ?: return
                if (at > 0 && at < now - HISTORY_MS) {
                    remove(timestamp)
                    details.forEach { remove(it) }
                }
            }
            omitOld("lastAlarmWipeAtMillis", "lastAlarmWipeMissing", "alarmWipeUnacknowledged")
            omitOld("lastHealthCheckAtMillis", "savedAlarmsAtLastCheck", "missingAlarmsAtLastCheck", "missingPendingIntentTokensAtLastCheck")
            omitOld("lastExpiredAtMillis", "lastExpiredGroup", "lastExpiredLateMs")
            omitOld("lastUnconfirmedDetectedMillis", "lastUnconfirmedDueMillis", "lastUnconfirmedGroup", "lastUnconfirmedLateMs")
            omitOld("lastRegistrationFailureMillis", "lastRegistrationError")
            omitOld("lastRegisteredAtMillis", "lastRegisteredForMillis", "lastRegisteredGroup", "lastRegistrationMode")
            omitOld("lastReceiverAtMillis", "lastReceiverExpectedMillis", "lastReceiverDelayMs", "lastReceiverGroup")
            omitOld("lastRefreshAtMillis", "lastRefreshState", "lastRefreshDetail", "lastRefreshRun", "lastRefreshJobId")
        } + RollingSchedule.diagnostics(c)
    }
}
