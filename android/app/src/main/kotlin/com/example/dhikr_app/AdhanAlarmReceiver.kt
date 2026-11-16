package com.example.dhikr_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            AdhanAlarmScheduler.receive(
                context,
                intent.getIntExtra(AdhanNotificationController.EXTRA_NOTIFICATION_ID, -1),
                intent.getLongExtra("expectedAt", -1L),
            )
        } catch (error: Exception) {
            Log.e("QooutAdhan", "Cannot deliver adhan", error)
        }
        ScheduleRefreshService.ensureScheduled(context)
    }
}
