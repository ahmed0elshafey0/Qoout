package com.example.dhikr_app

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.MediaMetadataRetriever
import android.provider.Settings
import android.net.Uri
import android.media.RingtoneManager
import android.os.Build
import android.os.SystemClock
import android.util.Log

/** Bridges scheduled alarms and Flutter preview controls to the native playback service. */
internal object AdhanNotificationController {
    const val ACTION_STOP = AdhanPlaybackService.ACTION_STOP
    const val ACTION_MUTE = AdhanPlaybackService.ACTION_MUTE
    const val ACTION_REPLAY = AdhanPlaybackService.ACTION_REPLAY
    const val ACTION_COMPLETE = "com.example.dhikr_app.adhan.COMPLETE"
    private const val ACTION_NATIVE_SOUND_END = "com.qoout.adhan.NATIVE_SOUND_END"
    private const val EXTRA_PRAYER_AT = "prayerAt"
    private const val EXTRA_LONG_ADHAN = "qoout_long_adhan"
    private const val SOUND_START_GRACE_MILLIS = 2_000L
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

    fun isStreamMuted(audio: AudioManager, stream: Int): Boolean =
        audio.getStreamVolume(stream) == 0 ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && audio.isStreamMute(stream))

    fun bypassSilentForContinuous(context: Context): Boolean {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        return prefs.getString("flutter.qoout_adhan_delivery", "notification") == "persistent" &&
            prefs.getBoolean("flutter.qoout_adhan_continuous_bypass_silent", false)
    }

    fun showScheduled(context: Context, notificationId: Int, voice: String, prayer: String, scheduledAt: Long) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val delivery = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.qoout_adhan_delivery", "notification")
        val usesSystemSound = voice == AdhanRawResources.SYSTEM_NOTIFICATION
        val requestsNotification = delivery != "persistent"
        val bypassSilent = !requestsNotification && bypassSilentForContinuous(context)
        val useChannel = requestsNotification || (usesSystemSound && !bypassSilent)
        val stream = if (useChannel) AudioManager.STREAM_NOTIFICATION else AudioManager.STREAM_ALARM
        val volume = audio.getStreamVolume(stream)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val dnd = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) manager.currentInterruptionFilter else -1
        AlarmHealth.logEvent(context,
            "ADHAN_ROUTE id=$notificationId mode=$delivery voice=$voice stream=$stream volume=$volume ringer=${audio.ringerMode} dnd=$dnd bypassSilent=$bypassSilent")
        if (!bypassSilent && audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
            showSilentNotification(context, notificationId, prayer)
            return
        }
        try {
            val normalized = resolvePlayableVoice(context, voice)
            if (normalized != normalizeVoice(voice)) {
                AlarmHealth.logEvent(context, "ADHAN_VOICE_FALLBACK id=$notificationId missing=$voice selected=$normalized")
            }
            if (normalized in AdhanRawResources.voices && QooutLocalAudio.adhanFile(context, normalized) == null) {
                showSilentNotification(context, notificationId, prayer, "حان وقت الصلاة؛ لم تُنزّل ملفات الأذان بعد")
                return
            }
            if (useChannel) {
                showLongNotification(context, notificationId, normalized, prayer,
                    trackedPrayerAt = if (requestsNotification && !usesSystemSound) scheduledAt else 0L)
                return
            }
            if (isStreamMuted(audio, stream)) {
                showSilentNotification(context, notificationId, prayer,
                    "حان وقت الأذان، لكن صوت المنبّهات مكتوم", soundSettings = true)
                return
            }
            AdhanPlaybackService.startPlayback(context, notificationId, normalized, prayer,
                preview = false, scheduledAt = scheduledAt, bypassSilent = bypassSilent)
        } catch (error: Exception) {
            AlarmHealth.logEvent(context, "ADHAN_START_FAILED id=$notificationId error=$error")
            Log.e(TAG, "Could not deliver scheduled adhan audio", error)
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
        message: String = "حان وقت الأذان والهاتف في الوضع الصامت أو الاهتزاز",
        missed: Boolean = false,
        channelSettings: String? = null,
        soundSettings: Boolean = false,
    ) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        AlarmHealth.logEvent(context, "ADHAN_SILENT id=$id reason=$message")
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
                .setTimeoutAfter(5 * 60_000L)
                .setSilent(true)
                .setOnlyAlertOnce(true)
        val launch = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            putExtra("qoout_notification_destination", "prayer")
        }
        builder.setContentIntent(
            android.app.PendingIntent.getActivity(
                context,
                id,
                launch,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
            )
        )
        if (channelSettings != null || soundSettings) {
            val settings = if (channelSettings != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, channelSettings)
            else Intent(Settings.ACTION_SOUND_SETTINGS)
            builder.addAction(0, "إعدادات الصوت",
                PendingIntent.getActivity(context, id, settings,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        try {
            manager.notify(id, builder.build())
        } catch (e: SecurityException) {
            Log.w(TAG, "Notification permission is disabled", e)
        }
    }

    internal fun longChannelId(voice: String): String {
        val key = normalizeVoice(voice)
        val version = if (key in AdhanRawResources.voices) 6 else 5
        return "qoout_adhan_long_v${version}_$key"
    }

    private fun channelProblem(manager: NotificationManager, channelId: String): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val channel = manager.getNotificationChannel(channelId) ?: return null
        return when {
            channel.importance == NotificationManager.IMPORTANCE_NONE -> "channel_blocked"
            channel.importance < NotificationManager.IMPORTANCE_DEFAULT || channel.sound == null ->
                "channel_silent"
            else -> null
        }
    }

    fun notificationSoundIssues(context: Context): List<Map<String, String>> {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val usesLong = prefs.getString("flutter.qoout_adhan_delivery", "notification") != "persistent"
        val bypassSilent = bypassSilentForContinuous(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return listOf("fajr", "dhuhr", "asr", "maghrib", "isha").mapNotNull { prayer ->
            val voice = when (prefs.getString("flutter.azan_mode_$prayer", "off")) {
                "system" -> if (bypassSilent) return@mapNotNull null
                    else AdhanRawResources.SYSTEM_NOTIFICATION
                "auto", "adhan" -> if (usesLong) prefs.getString("flutter.azan_voice_$prayer",
                    AdhanRawResources.DEFAULT_VOICE) ?: AdhanRawResources.DEFAULT_VOICE else return@mapNotNull null
                else -> return@mapNotNull null
            }
            val id = longChannelId(resolvePlayableVoice(context, voice))
            val reason = channelProblem(manager, id) ?: return@mapNotNull null
            mapOf("prayer" to prayer, "channelId" to id, "reason" to reason)
        }
    }

    private fun resolvePlayableVoice(context: Context, voice: String): String {
        val normalized = normalizeVoice(voice)
        if (normalized == AdhanRawResources.SYSTEM_NOTIFICATION) return normalized
        return if (normalized in AdhanRawResources.voices ||
            CustomAdhanStore.file(context, normalized) != null) normalized else AdhanRawResources.DEFAULT_VOICE
    }

    private fun showLongNotification(
        context: Context,
        id: Int,
        voice: String,
        prayer: String,
        trackedPrayerAt: Long = 0L,
    ) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) {
            AlarmHealth.logEvent(context, "ADHAN_NOTIFICATION_DENIED id=$id")
            return
        }
        val channelId = longChannelId(voice)
        val sound =
            if (voice == AdhanRawResources.SYSTEM_NOTIFICATION)
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            else if (voice.startsWith("custom_")) CustomAdhanStore.uri(context,voice)
                ?: throw IllegalStateException("ملف الأذان المحمل غير موجود")
            else QooutLocalAudio.notificationUri(context, checkNotNull(QooutLocalAudio.adhanFile(context, voice)))
        val attributes =
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(channelId) == null) {
            // The previous preset channel held a resource URI from the old APK.
            val previous = if (voice in AdhanRawResources.voices) {
                manager.getNotificationChannel("qoout_adhan_long_v5_${normalizeVoice(voice)}")
            } else null
            val importance = previous?.importance ?: NotificationManager.IMPORTANCE_HIGH
            manager.createNotificationChannel(
                android.app.NotificationChannel(channelId, "أذان $voice", importance).apply {
                    setSound(sound, attributes)
                    enableVibration(false)
                    enableLights(false)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                }
            )
        }
        val problem = channelProblem(manager, channelId)
        if (problem != null) {
            AlarmHealth.logEvent(context, "ADHAN_CHANNEL_ISSUE id=$id channel=$channelId reason=$problem")
            val message = if (problem == "channel_blocked") "قناة الأذان مقفولة في إعدادات الإشعارات"
                else "صوت قناة الأذان مكتوم في إعدادات الإشعارات"
            showSilentNotification(context, id, prayer, message, channelSettings = channelId)
            return
        }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (isStreamMuted(audio, AudioManager.STREAM_NOTIFICATION)) {
            showSilentNotification(context, id, prayer,
                "حان وقت الأذان، لكن مستوى صوت الإشعارات مكتوم", soundSettings = true)
            return
        }
        val channel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            manager.getNotificationChannel(channelId) else null
        val effectiveSound = channel?.sound ?: sound
        if (effectiveSound == RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION) &&
            RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_NOTIFICATION) == null) {
            showSilentNotification(context, id, prayer,
                "صوت إشعار النظام غير مضبوط", soundSettings = true)
            return
        }
        val duration = if (trackedPrayerAt > 0L) {
            soundDuration(context, effectiveSound)
        } else 0L
        if (trackedPrayerAt > 0L && duration <= 0L) {
            AlarmHealth.logEvent(context, "ADHAN_SOUND_UNREADABLE id=$id channel=$channelId")
            // Android may still be able to play the tone. Use notification expiry
            // and the existing post-adhan backup when duration is unavailable.
        }
        val displayDuration = if (duration > 0L) duration + SOUND_START_GRACE_MILLIS else 5 * 60_000L
        val launch = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val pending = android.app.PendingIntent.getActivity(
            context,
            id,
            launch,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
        )
        val builder =
            androidx.core.app.NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.drawable.ic_stat_qoout)
                .setContentTitle("حان وقت أذان $prayer")
                .setContentText("يتحكم النظام في كتم صوت الإشعار")
                .setCategory(android.app.Notification.CATEGORY_ALARM)
                .setVisibility(androidx.core.app.NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setTimeoutAfter(displayDuration)
                .addExtras(android.os.Bundle().apply { putBoolean(EXTRA_LONG_ADHAN, trackedPrayerAt > 0L) })
                .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
                .setDefaults(0)
                .setOnlyAlertOnce(true)
                .setSound(sound)
        builder.setContentIntent(pending)
        val tag = if (duration > 0L && scheduleSoundEnd(context, id, trackedPrayerAt, displayDuration))
            nativeSoundTag(trackedPrayerAt) else null
        manager.notify(tag, id, builder.build())
        AlarmHealth.logEvent(context, "ADHAN_POSTED id=$id channel=$channelId importance=${channel?.importance} hasSound=${if (channel == null) true else channel.sound != null} dnd=${if (Build.VERSION.SDK_INT >= 23) manager.currentInterruptionFilter else -1}")
    }

    private fun soundDuration(context: Context, uri: Uri): Long {
        val metadata = MediaMetadataRetriever()
        return try {
            metadata.setDataSource(context, uri)
            metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.takeIf { it > 0L } ?: 0L
        } catch (error: Exception) {
            Log.w(TAG, "Could not read notification sound duration", error)
            0L
        } finally {
            runCatching { metadata.release() }
        }
    }

    private fun nativeSoundTag(prayerAt: Long) = "qoout-native-adhan-$prayerAt"

    fun hasActiveLongAdhan(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return manager.activeNotifications.any {
            it.notification.extras?.getBoolean(EXTRA_LONG_ADHAN) == true
        }
    }

    fun isNativeSoundNotificationActive(context: Context, id: Int, prayerAt: Long): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return manager.activeNotifications.any { it.id == id && it.tag == nativeSoundTag(prayerAt) }
    }

    private fun scheduleSoundEnd(context: Context, id: Int, prayerAt: Long, duration: Long): Boolean {
        val completion = Intent(context, AdhanNotificationActionReceiver::class.java)
            .setAction(ACTION_NATIVE_SOUND_END)
            .setData(Uri.parse("qoout://native-adhan-end/$id/$prayerAt"))
            .putExtra(EXTRA_NOTIFICATION_ID, id)
            .putExtra(EXTRA_PRAYER_AT, prayerAt)
        val pending = PendingIntent.getBroadcast(context, id, completion,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT)
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val end = SystemClock.elapsedRealtime() + duration
        return try {
            // This transition can use the normal alarm queue. It does not consume
            // the allow-while-idle quota shared by the actual iqama alarm.
            manager.setExact(AlarmManager.ELAPSED_REALTIME_WAKEUP, end, pending)
            true
        } catch (error: SecurityException) {
            pending.cancel()
            Log.w(TAG, "Exact notification sound transition unavailable", error)
            false
        }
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
                QooutLocalAudio.adhanFile(context, normalized) == null && CustomAdhanStore.file(context, normalized) == null
        ) {
            throw IllegalStateException("ملف الصوت غير متاح. نزّل ملفات الصوت من إعدادات الأذان.")
        }
        // Notification-channel sounds cannot be reliably stopped/restarted
        // while playing on every Android version. Preview ALWAYS uses our
        // controllable foreground player (with its own notification). The
        // scheduled delivery preference remains unchanged.
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(PREVIEW_ID)
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val bypassSilent = bypassSilentForContinuous(context)
        if (!bypassSilent && audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
            throw IllegalStateException("الهاتف في الوضع الصامت أو الاهتزاز")
        }
        if (isStreamMuted(audio, AudioManager.STREAM_ALARM)) {
            throw IllegalStateException("صوت المنبّهات مكتوم")
        }
        previewQueued = true
        try {
            AdhanPlaybackService.startPlayback(context, PREVIEW_ID, normalized, prayer,
                preview = true, bypassSilent = bypassSilent)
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
        if (intent.action == ACTION_NATIVE_SOUND_END) {
            val prayerAt = intent.getLongExtra(EXTRA_PRAYER_AT, 0L)
            if (id >= 0 && prayerAt > 0L) {
                (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                    .cancel(nativeSoundTag(prayerAt), id)
                AlarmHealth.logEvent(context, "ADHAN_NOTIFICATION_END id=$id prayerAt=$prayerAt")
                DhikrReminderScheduler.onAdhanPlaybackEnded(context, id, prayerAt, completedNaturally = true)
            }
            return
        }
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
