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
            if (BootScheduleRestoreJob.needsRestore(context)) AdhanAlarmScheduler.restoreUpcoming(context, 1)
        } catch (error: Exception) {
            AlarmHealth.ignored(context, "adhan", "receiverError")
            AlarmHealth.logEvent(context, "RECEIVER_ERROR adhan $error")
            Log.e("QooutAdhan", "Cannot deliver adhan", error)
        }
        topUpAfterReceipt(context)
    }
}
