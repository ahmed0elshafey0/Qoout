package com.example.dhikr_app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.util.Log

/**
 * Durable native restoration after reboot, package update or timezone change.
 * Unlike BroadcastReceiver.goAsync(), JobService can perform the full queue
 * restoration without the short broadcast time budget.
 */
class BootScheduleRestoreJob : JobService() {
    companion object {
        private const val TAG = "QooutBootRestore"
        private const val JOB_ID = 731222
        private const val PREFS = "qoout_boot_restore_v1"

        fun enqueue(context: Context, reason: String) {
            val app = context.applicationContext
            val scheduler = app.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            val job = JobInfo.Builder(JOB_ID, ComponentName(app, BootScheduleRestoreJob::class.java))
                .setMinimumLatency(0L)
                .setOverrideDeadline(60_000L)
                .setPersisted(true)
                .build()
            app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putBoolean("needsRestore", true).commit()
            app.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).edit()
                .putLong("flutter.notify_schedule_refresh_due_ms", 0L)
                .putLong("flutter.floating_refresh_due_ms", 0L).apply()
            val result = scheduler.schedule(job)
            app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("requestedReason", reason)
                .putLong("requestedAtMillis", System.currentTimeMillis())
                .putBoolean("jobQueued", result == JobScheduler.RESULT_SUCCESS)
                .apply()
            if (result != JobScheduler.RESULT_SUCCESS) {
                Log.e(TAG, "Android refused the boot restore job")
            }
        }

        fun needsRestore(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean("needsRestore", false)

        fun diagnostics(context: Context): Map<String, Any?> {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            return mapOf(
                "requestedAtMillis" to prefs.getLong("requestedAtMillis", 0L),
                "lastStartedAtMillis" to prefs.getLong("startedAtMillis", 0L),
                "lastCompletedAtMillis" to prefs.getLong("completedAtMillis", 0L),
                "lastSuccess" to prefs.getBoolean("lastSuccess", false),
                "lastError" to (prefs.getString("lastError", "") ?: ""),
                "needsRestore" to needsRestore(context),
                "broadcast" to prefs.getString("requestedReason", ""),
                "lastStopReason" to prefs.getString("lastStopReason", ""),
                "lastStopAtMillis" to prefs.getLong("lastStopAt", 0),
                "lastEnqueueAccepted" to prefs.getBoolean("jobQueued", false),
                "jobPending" to scheduler.allPendingJobs.any { it.id == JOB_ID },
            )
        }
    }

    @Volatile private var active: JobParameters? = null

    override fun onStartJob(params: JobParameters): Boolean {
        active = params
        val app = applicationContext
        AlarmHealth.logEvent(app, "RESTORE_JOB start")
        app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putLong("startedAtMillis", System.currentTimeMillis()).apply()
        Thread({
            val failures = mutableListOf<String>()
            try {
                // Restore each queue independently. Failure in one queue must
                // not prevent the other queue or the Flutter refresh job.
                try {
                    AdhanAlarmScheduler.restoreSchedules(app)
                } catch (error: Exception) {
                    failures.add("adhan: $error")
                    Log.e(TAG, "Adhan restore failed", error)
                }
                try {
                    DhikrReminderScheduler.restore(app)
                } catch (error: Exception) {
                    failures.add("dhikr: $error")
                    Log.e(TAG, "Dhikr restore failed", error)
                }
                if (active !== params) return@Thread
                try { RollingSchedule.topUp(app, force = true) }
                catch (error: Exception) { failures.add("native top-up: $error") }
                // Rolling reminders may be exhausted while the saved refresh
                // deadline is days away. Force only the scheduling calculation.
                try {
                    check(app.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        .edit().putLong("flutter.notify_schedule_refresh_due_ms", 0L)
                        .putLong("flutter.floating_refresh_due_ms", 0L).commit()) {
                        "Could not flag reminders for boot renewal"
                    }
                } catch (error: Exception) {
                    failures.add("refreshFlag: $error")
                    Log.e(TAG, "Could not request schedule renewal", error)
                }
                try {
                    ScheduleRefreshService.ensureScheduled(app, immediate = true)
                } catch (error: Exception) {
                    failures.add("refreshJob: $error")
                    Log.e(TAG, "Could not start schedule renewal", error)
                }
            } finally {
                android.os.Handler(mainLooper).post {
                    if (active === params) {
                        val success = failures.isEmpty()
                        AlarmHealth.logEvent(app, "RESTORE_JOB done success=$success")
                        app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                            .putLong("completedAtMillis", System.currentTimeMillis())
                            .putBoolean("needsRestore", !success)
                            .putBoolean("lastSuccess", success)
                            .putString("lastError", failures.joinToString("; ").take(700)).apply()
                        active = null
                        jobFinished(params, !success)
                    }
                }
            }
        }, "QooutNativeAlarmRestore").start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        active = null
        val reason = ScheduleRefreshService.stopReason(params)
        getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("lastStopReason", reason)
            .putLong("lastStopAt", System.currentTimeMillis()).apply()
        AlarmHealth.logEvent(this, "RESTORE_JOB stopped $reason")
        // Retry if Android interrupted the restoration before it completed.
        return true
    }
}
