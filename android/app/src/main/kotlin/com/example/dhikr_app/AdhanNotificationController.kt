package com.example.dhikr_app

import android.app.NotificationManager
import android.content.Context
import android.media.RingtoneManager
import android.os.Build
import android.util.Log

/** Bridges scheduled alarms and Flutter preview controls to the native playback service. */
internal object AdhanNotificationController {
    const val ACTION_STOP = AdhanPlaybackService.ACTION_STOP
    const val ACTION_MUTE = AdhanPlaybackService.ACTION_MUTE
    const val ACTION_REPLAY = AdhanPlaybackService.ACTION_REPLAY
    const val ACTION_COMPLETE = "com.example.dhikr_app.adhan.COMPLETE"
    const val ACTION_RESTORE = AdhanPlaybackService.ACTION_RESTORE

    const val EXTRA_NOTIFICATION_ID = AdhanPlaybackService.EXTRA_ID
    const val EXTRA_VOICE = AdhanPlaybackService.EXTRA_VOICE
    const val EXTRA_PRAYER = AdhanPlaybackService.EXTRA_PRAYER
    const val EXTRA_PREVIEW = AdhanPlaybackService.EXTRA_PREVIEW

    private const val PREFS = "qoout_adhan_notification_state"
    private const val KEY_PREVIEW = "active_preview"
    private const val KEY_ACTIVE_ID = "active_id"
    private const val PREVIEW_ID = 731205
    private const val TAG = "QooutAdhanPlayback"

    @Volatile var previewCompletedCallback: (() -> Unit)? = null
        set(value) {
            field = value
            AdhanPlaybackService.previewCompletedCallback = value
        }

    @Volatile var previewFailedCallback: ((String) -> Unit)? = null
        set(value) {
            field = value
            AdhanPlaybackService.previewFailedCallback = value
        }

    fun isAdhanActive(context: Context): Boolean = AdhanPlaybackService.isActive(context)

    fun showScheduled(context: Context, notificationId: Int, voice: String, prayer: String) {
        try {
            val normalized = normalizeVoice(voice)
            AdhanPlaybackService.startPlayback(
                context = context,
                id = notificationId,
                voice = normalized,
                prayer = prayer,
                preview = false,
            )
        } catch (error: Exception) {
            Log.e(TAG, "Could not start scheduled adhan foreground service", error)
        }
    }

    fun showPreview(context: Context, voice: String, prayer: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (!manager.areNotificationsEnabled()) {
                throw IllegalStateException("إشعارات التطبيق غير مفعّلة. فعّل إشعارات قُوت أولاً.")
            }
        }
        if (isAdhanActive(context)) {
            throw IllegalStateException("يوجد أذان يعمل بالفعل. أوقفه أولاً قبل المعاينة.")
        }
        val normalized = normalizeVoice(voice)
        if (normalized != AdhanRawResources.SYSTEM_NOTIFICATION && AdhanRawResources.resourceId(normalized) == 0) {
            throw IllegalStateException("ملف الصوت '$normalized.mp3' غير موجود داخل APK.")
        }
        AdhanPlaybackService.startPlayback(
            context = context,
            id = PREVIEW_ID,
            voice = normalized,
            prayer = prayer,
            preview = true,
        )
    }

    fun stopPreview(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_PREVIEW, false)) {
            val id = prefs.getInt(KEY_ACTIVE_ID, PREVIEW_ID)
            AdhanPlaybackService.sendCommand(context, ACTION_STOP, id)
        }
    }

    fun handleAction(context: Context, intent: android.content.Intent) {
        val id = intent.getIntExtra(EXTRA_NOTIFICATION_ID, -1)
        val action = when (intent.action) {
            ACTION_STOP, ACTION_COMPLETE -> ACTION_STOP
            ACTION_MUTE -> ACTION_MUTE
            ACTION_REPLAY -> ACTION_REPLAY
            ACTION_RESTORE -> ACTION_RESTORE
            else -> return
        }
        AdhanPlaybackService.sendCommand(context, action, id)
    }

    private fun normalizeVoice(voice: String): String {
        if (voice == AdhanRawResources.SYSTEM_NOTIFICATION) return voice
        return AdhanRawResources.normalize(voice)
    }
}
