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

    @Volatile
    var previewCompletedCallback: (() -> Unit)? = null
        set(value) {
            field = value
            AdhanPlaybackService.previewCompletedCallback = value
        }

    @Volatile
    var previewFailedCallback: ((String) -> Unit)? = null
        set(value) {
            field = value
            AdhanPlaybackService.previewFailedCallback = value
        }

    fun isAdhanActive(context: Context): Boolean = AdhanPlaybackService.isActive(context)

    fun showScheduled(context: Context, notificationId: Int, voice: String, prayer: String) {
        if (voice.startsWith("custom_") && CustomAdhanStore.file(context, voice) == null) {
            showScheduled(context, notificationId, "quds_nagy_qazaz", prayer)
            return
        }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        if (audio.ringerMode != android.media.AudioManager.RINGER_MODE_NORMAL) {
            showSilentNotification(context, notificationId, prayer)
            return
        }
        val preferences =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        try {
            if (
                preferences.getString("flutter.qoout_adhan_delivery", "notification") ==
                    "notification" || voice == AdhanRawResources.SYSTEM_NOTIFICATION
            ) {
                showLongNotification(context, notificationId, normalizeVoice(voice), prayer)
                return
            }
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
            showPlaybackFailure(context, notificationId, prayer)
        }
    }

    fun showPlaybackFailure(context: Context, id: Int, prayer: String) {
        showSilentNotification(context, id, prayer, "تعذر تشغيل صوت الأذان؛ حان وقت الصلاة")
    }

    fun showSilentNotification(
        context: Context,
        id: Int,
        prayer: String,
        message: String = "الهاتف في وضع الصامت أو الاهتزاز",
        missed: Boolean = false,
    ) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "qoout_adhan_silent_v1"
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(channelId) == null) {
            manager.createNotificationChannel(
                android.app
                    .NotificationChannel(
                        channelId,
                        "أذان دون صوت",
                        NotificationManager.IMPORTANCE_DEFAULT,
                    )
                    .apply {
                        setSound(null, null)
                        enableVibration(false)
                        lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                    }
            )
        }
        val builder =
            androidx.core.app.NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.drawable.ic_stat_qoout)
                .setContentTitle(if (missed) "فاتك أذان $prayer" else "حان وقت أذان $prayer")
                .setContentText(message)
                .setCategory(android.app.Notification.CATEGORY_REMINDER)
                .setVisibility(androidx.core.app.NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setSilent(true)
                .setOnlyAlertOnce(true)
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            it.putExtra("qoout_notification_destination", "prayer")
            builder.setContentIntent(
                android.app.PendingIntent.getActivity(
                    context,
                    id,
                    it,
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or
                        android.app.PendingIntent.FLAG_IMMUTABLE,
                )
            )
        }
        try {
            manager.notify(id, builder.build())
        } catch (e: SecurityException) {
            Log.w(TAG, "Notification permission is disabled", e)
        }
    }

    private fun showLongNotification(context: Context, id: Int, voice: String, prayer: String) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "qoout_adhan_long_v3_$voice"
        val resource = AdhanRawResources.resourceId(voice)
        val sound =
            if (voice == AdhanRawResources.SYSTEM_NOTIFICATION)
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            else if (voice.startsWith("custom_")) CustomAdhanStore.uri(context,voice)
                ?: throw IllegalStateException("ملف الأذان المحمل غير موجود")
            else
                android.net.Uri.parse(
                    "android.resource://${context.packageName}/raw/${context.resources.getResourceEntryName(resource)}"
                )
        val attributes =
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(channelId) == null) {
            val old =
                manager.getNotificationChannel("qoout_adhan_long_v2_$voice")
                    ?: manager.getNotificationChannel("qoout_adhan_long_v1_$voice")
            val importance =
                if (old?.importance == NotificationManager.IMPORTANCE_NONE)
                    NotificationManager.IMPORTANCE_NONE
                else NotificationManager.IMPORTANCE_HIGH
            // One sound source only: the selected adhan resource, never a
            // legacy channel's generic system notification tone.
            manager.createNotificationChannel(
                android.app.NotificationChannel(channelId, "أذان $voice", importance).apply {
                    setSound(sound, attributes)
                    enableVibration(false)
                    enableLights(false)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                }
            )
        }
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val pending =
            launch?.let {
                android.app.PendingIntent.getActivity(
                    context,
                    id,
                    it,
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or
                        android.app.PendingIntent.FLAG_IMMUTABLE,
                )
            }
        val builder =
            androidx.core.app.NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.drawable.ic_stat_qoout)
                .setContentTitle("حان وقت أذان $prayer")
                .setContentText("يمكن كتم الصوت بزر مستوى الصوت")
                .setCategory(android.app.Notification.CATEGORY_ALARM)
                .setVisibility(androidx.core.app.NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
                .setDefaults(0)
                .setOnlyAlertOnce(true)
                .setSound(sound)
        if (pending != null) builder.setContentIntent(pending)
        manager.notify(id, builder.build())
    }

    fun showPreview(context: Context, voice: String, prayer: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (!manager.areNotificationsEnabled()) {
                throw IllegalStateException("إشعارات التطبيق غير مفعّلة. فعّل إشعارات قُوت أولاً.")
            }
        }
        if (isAdhanActive(context)) {
            throw IllegalStateException("يوجد أذان يعمل بالفعل. أوقفه أولاً قبل المعاينة.")
        }
        val normalized = normalizeVoice(voice)
        if (
            normalized != AdhanRawResources.SYSTEM_NOTIFICATION &&
                AdhanRawResources.resourceId(normalized) == 0 && CustomAdhanStore.file(context, normalized) == null
        ) {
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
        val action =
            when (intent.action) {
                ACTION_STOP,
                ACTION_COMPLETE -> ACTION_STOP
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
