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
    // The service starts asynchronously; remember a queued preview so a
    // rapid tap on Stop still cancels it before playback can begin.
    @Volatile private var previewQueued = false

    @Volatile
    var previewCompletedCallback: (() -> Unit)? = null
        set(value) {
            field = value
            AdhanPlaybackService.previewCompletedCallback = {
                previewQueued = false
                value?.invoke()
            }
        }

    @Volatile
    var previewFailedCallback: ((String) -> Unit)? = null
        set(value) {
            field = value
            AdhanPlaybackService.previewFailedCallback = { error ->
                previewQueued = false
                value?.invoke(error)
            }
        }

    fun isAdhanActive(context: Context): Boolean = AdhanPlaybackService.isActive(context)

    fun showScheduled(context: Context, notificationId: Int, voice: String, prayer: String) {
        if (voice.startsWith("custom_") && CustomAdhanStore.file(context, voice) == null) {
            showScheduled(context, notificationId, "quds_nagy_qazaz", prayer)
            return
        }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        val preferences =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val delivery = preferences.getString("flutter.qoout_adhan_delivery", "notification")
        // Continuous (media) mode plays on the media stream, so it keeps playing on
        // silent/vibrate. Long-notification mode still honours the ringer.
        val ignoreRinger =
            delivery == "persistent" && voice != AdhanRawResources.SYSTEM_NOTIFICATION
        val audioRoute = if (ignoreRinger)
            preferences.getString("flutter.qoout_continuous_adhan_audio_route", AdhanPlaybackService.ROUTE_MEDIA)
        else AdhanPlaybackService.ROUTE_MEDIA
        if (!ignoreRinger &&
            audio.ringerMode != android.media.AudioManager.RINGER_MODE_NORMAL) {
            showSilentNotification(context, notificationId, prayer)
            return
        }
        try {
            val usesSystemSound = voice == AdhanRawResources.SYSTEM_NOTIFICATION
            val requestsNotification = delivery == "notification"
            // Overnight notification-channel MP3 playback is vendor dependent.
            // At Fajr, prefer the wake-locked foreground player even if the
            // global preference is "long notification". Explicit system sounds
            // and silent/Do-not-disturb policies remain respected.
            val reliableFajr = prayer == "الفجر" && !usesSystemSound
            if (usesSystemSound || (requestsNotification && !reliableFajr)) {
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
                ignoreRinger = ignoreRinger,
                audioRoute = audioRoute ?: AdhanPlaybackService.ROUTE_MEDIA,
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
        val channelId = "qoout_adhan_silent_priority_v2"
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(channelId) == null) {
            val old = manager.getNotificationChannel("qoout_adhan_silent_v1")
            manager.createNotificationChannel(
                android.app
                    .NotificationChannel(
                        channelId,
                        "أذان دون صوت",
                        if (old?.importance == NotificationManager.IMPORTANCE_NONE)
                            NotificationManager.IMPORTANCE_NONE else NotificationManager.IMPORTANCE_HIGH,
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
                .setCategory(android.app.Notification.CATEGORY_ALARM)
                .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
                .setVisibility(androidx.core.app.NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setTimeoutAfter(20 * 60_000L)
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

    private const val BLOCKED_MESSAGE =
        "إشعار الأذان الصوتي مقفول من إعدادات الأندرويد؛ فعّل قناة الأذان لقُوت"

    /** Returns false when Android blocks the channel; never fails silently. */
    private fun showLongNotification(
        context: Context,
        id: Int,
        voice: String,
        prayer: String,
        forPreview: Boolean = false,
    ): Boolean {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "qoout_adhan_long_v5_$voice"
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
            // Always IMPORTANCE_HIGH. A legacy channel the user had switched off must not
            // leak into this one, otherwise the adhan notification is posted but never shown.
            val importance = NotificationManager.IMPORTANCE_HIGH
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
        if (Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(channelId)?.importance ==
                NotificationManager.IMPORTANCE_NONE) {
            if (forPreview) throw IllegalStateException(BLOCKED_MESSAGE)
            showSilentNotification(context, id, prayer, BLOCKED_MESSAGE)
            return false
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
                .setTimeoutAfter(20 * 60_000L)
                .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
                .setDefaults(0)
                .setOnlyAlertOnce(true)
                .setSound(sound)
        if (pending != null) builder.setContentIntent(pending)
        manager.notify(id, builder.build())
        return true
    }

    fun showPreview(context: Context, voice: String, prayer: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (!manager.areNotificationsEnabled()) {
                throw IllegalStateException("إشعارات التطبيق غير مفعّلة. فعّل إشعارات قُوت أولاً.")
            }
        }
        val activePrefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        // Replacing a PREVIEW is allowed; interrupting a scheduled real adhan
        // is not. The service will synchronously release the previous player
        // before starting the replacement at position zero.
        if (isAdhanActive(context) && !activePrefs.getBoolean(KEY_PREVIEW, false)) {
            throw IllegalStateException("يوجد أذان يعمل بالفعل. أوقفه أولاً قبل المعاينة.")
        }
        val normalized = normalizeVoice(voice)
        if (
            normalized != AdhanRawResources.SYSTEM_NOTIFICATION &&
                AdhanRawResources.resourceId(normalized) == 0 && CustomAdhanStore.file(context, normalized) == null
        ) {
            throw IllegalStateException("ملف الصوت '$normalized.mp3' غير موجود داخل APK.")
        }
        // Notification-channel sounds cannot be reliably stopped/restarted
        // while playing on every Android version. Preview ALWAYS uses our
        // controllable foreground player (with its own notification). The
        // scheduled delivery preference remains unchanged.
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(PREVIEW_ID)
        val selectedRoute = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.qoout_continuous_adhan_audio_route", AdhanPlaybackService.ROUTE_MEDIA)
        previewQueued = true
        try {
            AdhanPlaybackService.startPlayback(
            context = context,
            id = PREVIEW_ID,
            voice = normalized,
            prayer = prayer,
            preview = true,
            // Preview uses the chosen stream too, without changing ringer policy.
            audioRoute = selectedRoute ?: AdhanPlaybackService.ROUTE_MEDIA,
            )
        } catch (error: Exception) {
            previewQueued = false
            throw error
        }
    }

    fun stopPreview(context: Context) {
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(PREVIEW_ID)
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val stopQueued = previewQueued
        previewQueued = false
        if (prefs.getBoolean(KEY_PREVIEW, false) || stopQueued) {
            // Always address the preview ID, never a scheduled real adhan.
            // UI-initiated stop suppresses callbacks from the superseded voice.
            AdhanPlaybackService.sendCommand(
                context, ACTION_STOP, PREVIEW_ID, suppressPreviewCallback = true
            )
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
