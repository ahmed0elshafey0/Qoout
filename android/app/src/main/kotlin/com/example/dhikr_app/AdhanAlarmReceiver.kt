package com.example.dhikr_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val voice = intent.getStringExtra(AdhanNotificationController.EXTRA_VOICE) ?: return
        val prayer = intent.getStringExtra(AdhanNotificationController.EXTRA_PRAYER) ?: return
        val id = intent.getIntExtra(AdhanNotificationController.EXTRA_NOTIFICATION_ID, -1)
        if (id < 0) return
        AdhanNotificationController.showScheduled(context, id, voice, prayer)
    }
}
