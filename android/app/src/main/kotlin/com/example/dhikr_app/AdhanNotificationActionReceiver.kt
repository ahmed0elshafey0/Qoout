package com.example.dhikr_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AdhanNotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AdhanNotificationController.handleAction(context, intent)
    }
}
