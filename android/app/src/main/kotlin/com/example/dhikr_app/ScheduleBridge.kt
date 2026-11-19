package com.example.dhikr_app

import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Shared by the UI engine and the headless scheduler; one process-wide writer. */
internal class ScheduleBridge(private val context: Context) {
    companion object {
        private var owner: ScheduleBridge? = null
        private var restoredThisProcess = false
    }

    fun close() {
        synchronized(ScheduleBridge::class.java) { if (owner === this) owner = null }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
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
                    close()
                    result.success(null)
                }
                "ensureScheduleRefresh" -> {
                    synchronized(ScheduleBridge::class.java) {
                        if (!restoredThisProcess) {
                            DhikrReminderScheduler.restore(context)
                            AdhanAlarmScheduler.restoreSchedules(context)
                            restoredThisProcess = true
                        }
                    }
                    ScheduleRefreshService.ensureScheduled(context)
                    result.success(null)
                }
                "getDeviceInfo" ->
                    result.success(mapOf("timezoneId" to java.util.TimeZone.getDefault().id))
                "getAdhanScheduleStatus" ->
                    result.success(AdhanAlarmScheduler.scheduleStatus(context))
                "replaceDhikrReminders" ->
                    result.success(
                        DhikrReminderScheduler.replaceGroup(
                            context,
                            requireNotNull(call.argument<String>("group")),
                            call.argument<List<Map<String, Any?>>>("events") ?: emptyList(),
                        )
                    )
                "cancelDhikrReminders" -> {
                    DhikrReminderScheduler.cancelAll(context)
                    result.success(null)
                }
                "scheduleAdhanAlarms" ->
                    result.success(
                        AdhanAlarmScheduler.replaceSchedules(
                            context,
                            call.argument<List<Map<String, Any?>>>("alarms") ?: emptyList(),
                        )
                    )
                "updateAdhanAlarms" ->
                    result.success(
                        AdhanAlarmScheduler.updateSchedules(
                            context,
                            call.argument<List<Map<String, Any?>>>("alarms") ?: emptyList(),
                            call.argument<List<Int>>("replaceIds") ?: emptyList(),
                        )
                    )
                "cancelAdhanAlarms" -> {
                    AdhanAlarmScheduler.cancelStored(context)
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
