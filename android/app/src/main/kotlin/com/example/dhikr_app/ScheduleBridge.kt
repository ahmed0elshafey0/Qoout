package com.example.dhikr_app

import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Shared by the UI engine and the headless scheduler; one process-wide writer. */
internal class ScheduleBridge(private val context: Context) {
    companion object {
        private val writer = java.util.concurrent.Executors.newSingleThreadExecutor()
        private val scheduleMethods = setOf("ensureScheduleRefresh", "replaceDhikrReminders",
            "cancelDhikrReminders", "scheduleAdhanAlarms", "updateAdhanAlarms", "cancelAdhanAlarms")
        private var owner: ScheduleBridge? = null
        private var restoredThisProcess = false
    }

    @Volatile private var detached = false
    fun close() {
        detached = true
        releaseLease()
    }

    private fun releaseLease() {
        synchronized(ScheduleBridge::class.java) { if (owner === this) owner = null }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        if (call.method == "getProcessExitDetails") {
            Thread({
                result.success(AlarmHealth.processExitDetails(context))
            }, "QooutProcessExitReport").start()
            return true
        }
        if (call.method in scheduleMethods) {
            writer.execute {
                if (detached) result.error("ENGINE_CLOSED", "Scheduler engine detached", null)
                else dispatch(call, result)
            }
            return true
        }
        return dispatch(call, result)
    }

    private fun dispatch(call: MethodCall, result: MethodChannel.Result): Boolean {
        try {
            when (call.method) {
                "acquireScheduleLease" ->
                    result.success(
                        synchronized(ScheduleBridge::class.java) {
                            if (owner == null || owner === this) {
                                owner = this
                                true
                            } else false
                        }
                    )
                "releaseScheduleLease" -> {
                    releaseLease()
                    result.success(null)
                }
                "ensureScheduleRefresh" -> {
                    if (!restoredThisProcess) {
                        // Detect an OEM/force-stop wipe BEFORE restoring.
                        AlarmHealth.inspectBeforeRestore(context)
                        AlarmHealth.logEvent(context, "PROCESS_START")
                        // Normal process death does not clear AlarmManager. Only
                        // force replay when token inspection detects a loss.
                        val lost = (AlarmHealth.snapshot(context)["missingAlarmsAtLastCheck"] as? Int ?: 0) > 0
                        AdhanAlarmScheduler.reconcileStart(context, lost)
                        DhikrReminderScheduler.reconcileStart(context, lost)
                        // Consume an overdue deadline before reinstalling its one-shot alarm.
                        RollingSchedule.topUp(context)
                        RollingSchedule.armIfNeeded(context, afterReset = lost, reinstall = true)
                        runCatching { AdhanAlarmScheduler.checkNextAlarmClock(context) }.onFailure {
                            AlarmHealth.logEvent(context, "ADHAN_REARM_ERROR $it")
                        }
                        restoredThisProcess = true
                    }
                    ScheduleRefreshService.ensureScheduled(context)
                    result.success(null)
                }
                "refreshNextPrayerWidget" -> {
                    QooutNextPrayerWidgetProvider.refresh(context)
                    QooutPrayerTimesWidgetProvider.refresh(context)
                    result.success(null)
                }
                "getAlarmHealth" -> result.success(AlarmHealth.snapshot(context))
                "acknowledgeAlarmWipe" -> {
                    AlarmHealth.acknowledgeWipe(context)
                    result.success(null)
                }
                "getDeviceInfo" ->
                    result.success(mapOf("timezoneId" to java.util.TimeZone.getDefault().id))
                "getAdhanScheduleStatus" ->
                    result.success(AdhanAlarmScheduler.scheduleStatus(context))
                "getReminderDiagnostics" ->
                    result.success(DhikrReminderScheduler.diagnostics(context))
                "getBootRestorationDiagnostics" ->
                    result.success(BootScheduleRestoreJob.diagnostics(context))
                "replaceDhikrReminders" ->
                    result.success(
                        RollingSchedule.replace(
                            context,
                            requireNotNull(call.argument<String>("group")),
                            call.argument<List<Map<String, Any?>>>("events") ?: emptyList(),
                        )
                    )
                "cancelDhikrReminders" -> {
                    RollingSchedule.cancelReminders(context)
                    result.success(null)
                }
                "scheduleAdhanAlarms" ->
                    result.success(
                        RollingSchedule.replace(
                            context, "adhan",
                            call.argument<List<Map<String, Any?>>>("alarms") ?: emptyList(),
                        )
                    )
                "updateAdhanAlarms" ->
                    result.success(
                        RollingSchedule.replace(
                            context, "adhan",
                            call.argument<List<Map<String, Any?>>>("alarms") ?: emptyList(),
                            call.argument<List<Int>>("replaceIds") ?: emptyList(),
                        )
                    )
                "cancelAdhanAlarms" -> {
                    RollingSchedule.replace(context, "adhan", emptyList())
                    result.success(null)
                }
                else -> return false
            }
        } catch (error: Exception) {
            result.error("SCHEDULE_FAILED", error.message, null)
        }
        return true
    }
}
