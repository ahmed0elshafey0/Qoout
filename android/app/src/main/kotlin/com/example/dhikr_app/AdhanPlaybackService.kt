package com.example.dhikr_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log

/**
 * Plays the full adhan as real background audio. The service is promoted before loading audio,
 * keeps a foreground notification visible, and uses MediaPlayer's partial wake lock so playback
 * survives screen-off.
 */
class AdhanPlaybackService : Service() {
    companion object {
        const val ACTION_PLAY = "com.example.dhikr_app.adhan.PLAY"
        const val ACTION_STOP = "com.example.dhikr_app.adhan.STOP"
        const val ACTION_MUTE = "com.example.dhikr_app.adhan.MUTE"
        const val ACTION_REPLAY = "com.example.dhikr_app.adhan.REPLAY"
        const val ACTION_RESTORE = "com.example.dhikr_app.adhan.RESTORE"

        const val EXTRA_ID = "adhan_notification_id"
        const val EXTRA_VOICE = "adhan_voice"
        const val EXTRA_PRAYER = "adhan_prayer"
        const val EXTRA_PREVIEW = "adhan_preview"
        private const val EXTRA_SCHEDULED_AT = "adhan_scheduled_at"
        private const val EXTRA_BYPASS_SILENT = "adhan_bypass_silent"
        const val EXTRA_SUPPRESS_PREVIEW_CALLBACK = "adhan_suppress_preview_callback"

        private const val TAG = "QooutAdhanPlayback"
        private const val CHANNEL_ID = "qoout_adhan_playback_status_priority_v4"
        private const val SERVICE_NOTIFICATION_ID = 731206
        private const val PREFS = "qoout_adhan_notification_state"
        private const val KEY_ACTIVE_ID = "active_id"
        private const val KEY_VOICE = "active_voice"
        private const val KEY_PRAYER = "active_prayer"
        private const val KEY_PREVIEW = "active_preview"
        private const val KEY_MUTED = "active_muted"
        private const val KEY_IS_ACTIVE = "playback_service_active"

        @Volatile var previewCompletedCallback: (() -> Unit)? = null
        @Volatile var previewFailedCallback: ((String) -> Unit)? = null

        fun startPlayback(
            context: Context,
            id: Int,
            voice: String,
            prayer: String,
            preview: Boolean,
            scheduledAt: Long = 0L,
            bypassSilent: Boolean = false,
        ) {
            val intent =
                Intent(context, AdhanPlaybackService::class.java).apply {
                    action = ACTION_PLAY
                    putExtra(EXTRA_ID, id)
                    putExtra(EXTRA_VOICE, voice)
                    putExtra(EXTRA_PRAYER, prayer)
                    putExtra(EXTRA_PREVIEW, preview)
                    putExtra(EXTRA_SCHEDULED_AT, scheduledAt)
                    putExtra(EXTRA_BYPASS_SILENT, bypassSilent)
                }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun sendCommand(
            context: Context,
            action: String,
            id: Int,
            suppressPreviewCallback: Boolean = false,
        ) {
            val intent =
                Intent(context, AdhanPlaybackService::class.java).apply {
                    this.action = action
                    putExtra(EXTRA_ID, id)
                    putExtra(EXTRA_SUPPRESS_PREVIEW_CALLBACK, suppressPreviewCallback)
                }
            try {
                context.startService(intent)
            } catch (error: Exception) {
                Log.e(TAG, "Could not send playback command $action", error)
            }
        }

        private data class ScheduledPlayback(val id: Int, val prayerAt: Long)
        @Volatile private var scheduledPlayback: ScheduledPlayback? = null

        fun isPlayingScheduledAdhan(id: Int, prayerAt: Long): Boolean =
            scheduledPlayback == ScheduledPlayback(id, prayerAt)

        @Volatile private var running = false

        fun isActive(@Suppress("UNUSED_PARAMETER") context: Context): Boolean = running
    }

    private val ringerReceiver =
        object : android.content.BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (
                    activeId >= 0 && !bypassSilent &&
                        audioManager?.ringerMode != AudioManager.RINGER_MODE_NORMAL
                ) {
                    val id = activeId
                    val prayer = activePrayer
                    val wasPreview = isPreview
                    finishPlayback(notifyPreview = wasPreview)
                    if (!wasPreview) AdhanNotificationController.showSilentNotification(
                        this@AdhanPlaybackService,
                        id,
                        prayer,
                    )
                }
            }
        }
    private val mainHandler = Handler(Looper.getMainLooper())
    private var mediaPlayer: MediaPlayer? = null
    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private var hasAudioFocus = false
    private var userMuted = false
    private var activeId = -1
    private var activeVoice = ""
    private var activePrayer = ""
    private var isPreview = false
    private var bypassSilent = false
    private var completionRunnable: Runnable? = null
    private var volumeRamp: Runnable? = null
    private var playerStarted = false

    private val audioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    private val focusListener =
        AudioManager.OnAudioFocusChangeListener { change ->
            hasAudioFocus = change == AudioManager.AUDIOFOCUS_GAIN
        }

    override fun onCreate() {
        super.onCreate()
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        createNotificationChannel()
        androidx.core.content.ContextCompat.registerReceiver(
            this,
            ringerReceiver,
            android.content.IntentFilter(AudioManager.RINGER_MODE_CHANGED_ACTION),
            androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PLAY -> beginPlayback(intent)
            ACTION_STOP -> {
                if (matchesActive(intent)) finishPlayback(
                    notifyPreview = !intent.getBooleanExtra(EXTRA_SUPPRESS_PREVIEW_CALLBACK, false)
                )
                else if (activeId < 0) stopSelf(startId)
            }
            ACTION_MUTE,
            ACTION_REPLAY -> {
                // Mute/resume was removed; ignore stale intents from older notifications.
                if (activeId >= 0 && mediaPlayer != null) updateForegroundNotification()
                else stopSelf(startId)
            }
            ACTION_RESTORE -> {
                if (activeId >= 0 && mediaPlayer != null) updateForegroundNotification()
                else stopSelf(startId)
            }
            else -> {
                if (activeId < 0) stopSelf(startId)
            }
        }
        return START_NOT_STICKY
    }

    private fun matchesActive(intent: Intent): Boolean {
        val requested = intent.getIntExtra(EXTRA_ID, -1)
        return requested < 0 || requested == activeId
    }

    private fun beginPlayback(intent: Intent) {
        val id = intent.getIntExtra(EXTRA_ID, -1)
        val voice = intent.getStringExtra(EXTRA_VOICE).orEmpty()
        val prayer = intent.getStringExtra(EXTRA_PRAYER).orEmpty()
        val preview = intent.getBooleanExtra(EXTRA_PREVIEW, false)
        val allowSilentPlayback = intent.getBooleanExtra(EXTRA_BYPASS_SILENT, false)
        try {
            if (id < 0 || voice.isBlank()) {
                updateForegroundNotification()
                finishPlayback(notifyPreview = false)
                return
            }

            val audio = checkNotNull(audioManager)
            val silent = !allowSilentPlayback && audio.ringerMode != AudioManager.RINGER_MODE_NORMAL
            val alarmMuted = AdhanNotificationController.isStreamMuted(audio, AudioManager.STREAM_ALARM)
            if (silent || alarmMuted) {
                updateForegroundNotification()
                val reason = if (silent) "حان وقت الأذان والهاتف في الوضع الصامت أو الاهتزاز"
                    else "صوت المنبّهات مكتوم"
                finishPlayback(notifyPreview = false)
                if (preview) previewFailedCallback?.invoke(reason)
                else AdhanNotificationController.showSilentNotification(this, id, prayer, reason,
                    soundSettings = !silent)
                return
            }
            // A replacement is not a completed preview. Avoid notifying
            // Flutter about the old recording after the new one was selected.
            if (activeId >= 0) finishPlayback(notifyPreview = false, stopService = false)
            activeId = id
            running = true
            activeVoice = voice
            activePrayer = prayer
            isPreview = preview
            bypassSilent = allowSilentPlayback
            val prayerAt = intent.getLongExtra(EXTRA_SCHEDULED_AT, 0L)
            if (!preview && prayerAt > 0L) scheduledPlayback = ScheduledPlayback(id, prayerAt)
            userMuted = false
            persistActiveState()

            // Android requires startForeground promptly after startForegroundService.
            updateForegroundNotification()
            val player = MediaPlayer()
            mediaPlayer = player
            player.setAudioAttributes(audioAttributes)
            player.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            when {
                voice == AdhanRawResources.SYSTEM_NOTIFICATION -> {
                    val type = android.media.RingtoneManager.TYPE_NOTIFICATION
                    check(android.media.RingtoneManager.getActualDefaultRingtoneUri(this, type) != null) {
                        "صوت إشعار النظام غير مضبوط"
                    }
                    player.setDataSource(this, android.media.RingtoneManager.getDefaultUri(type))
                }
                voice.startsWith("custom_") -> {
                    val file = checkNotNull(CustomAdhanStore.file(this, voice)) { "ملف الأذان غير موجود" }
                    player.setDataSource(file.absolutePath)
                }
                else -> {
                    val key = AdhanRawResources.normalize(voice)
                    val local = checkNotNull(QooutLocalAudio.adhanFile(this, key)) {
                        "ملفات صوت الأذان لم تُنزّل بعد"
                    }
                    player.setDataSource(local.absolutePath)
                }
            }
            player.setOnPreparedListener { prepared ->
                if (prepared === mediaPlayer) startPreparedPlayer(prepared)
            }
            player.setOnCompletionListener { onAudioCompleted(it) }
            player.setOnErrorListener { failedPlayer, what, extra ->
                if (failedPlayer === mediaPlayer) reportPlaybackError("MediaPlayer error ($what/$extra)")
                true
            }
            val timeout = Runnable {
                if (player === mediaPlayer && !playerStarted)
                    reportPlaybackError("انتهت مهلة تجهيز صوت الأذان")
            }
            completionRunnable = timeout
            mainHandler.postDelayed(timeout, 12_000L)
            player.prepareAsync()
        } catch (error: Exception) {
            Log.e(TAG, "Adhan playback failed", error)
            if (!preview && activeId < 0) {
                AlarmHealth.logEvent(this, "ADHAN_PLAYER_ERROR id=$id error=$error")
            }
            if (activeId < 0 && preview) {
                try {
                    previewFailedCallback?.invoke(error.message ?: "تعذر تشغيل المعاينة")
                } catch (_: Exception) {}
                finishPlayback(notifyPreview = false)
            } else if (activeId < 0 && id >= 0) {
                finishPlayback(notifyPreview = false)
                AdhanNotificationController.showPlaybackFailure(this, id, prayer)
            } else reportPlaybackError(error.message ?: "تعذر تشغيل الأذان")
        }
    }

    private fun startPreparedPlayer(player: MediaPlayer) {
        try {
            val audio = checkNotNull(audioManager)
            val silent = !bypassSilent && audio.ringerMode != AudioManager.RINGER_MODE_NORMAL
            val alarmMuted = AdhanNotificationController.isStreamMuted(audio, AudioManager.STREAM_ALARM)
            if (silent || alarmMuted) {
                val id = activeId
                val prayer = activePrayer
                val preview = isPreview
                val reason = if (silent) "حان وقت الأذان والهاتف في الوضع الصامت أو الاهتزاز"
                    else "صوت المنبّهات مكتوم"
                finishPlayback(notifyPreview = false)
                if (preview) previewFailedCallback?.invoke(reason)
                else AdhanNotificationController.showSilentNotification(this, id, prayer, reason,
                    soundSettings = !silent)
                return
            }
            val focusGranted = requestAudioFocus()
            if (!isPreview && !focusGranted) AlarmHealth.logEvent(this, "ADHAN_FOCUS_DENIED id=$activeId")
            player.setVolume(0.40f, 0.40f)
            player.start()
            startVolumeRamp(player)
            playerStarted = true
            if (!isPreview) AlarmHealth.logEvent(this, "ADHAN_PLAYER_STARTED id=$activeId route=alarm")
            scheduleCompletion(player.duration)
            updateForegroundNotification()
        } catch (error: Exception) {
            reportPlaybackError(error.message ?: "تعذر تشغيل الأذان")
        }
    }

    private fun startVolumeRamp(player: MediaPlayer) {
        cancelVolumeRamp()
        val start = SystemClock.uptimeMillis()
        val ramp = object : Runnable {
            override fun run() {
                if (player !== mediaPlayer) return
                val fraction = ((SystemClock.uptimeMillis() - start) / 10_000f)
                    .coerceIn(0f, 1f)
                val gain = 0.40f + 0.60f * fraction
                player.setVolume(gain, gain)
                if (fraction < 1f) mainHandler.postDelayed(this, 50L)
                else volumeRamp = null
            }
        }
        volumeRamp = ramp
        mainHandler.postDelayed(ramp, 50L)
    }

    private fun cancelVolumeRamp() {
        volumeRamp?.let(mainHandler::removeCallbacks)
        volumeRamp = null
    }

    private fun requestAudioFocus(): Boolean {
        val manager = audioManager ?: return false
        val result =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val request =
                    AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                        .setAudioAttributes(audioAttributes)
                        .setOnAudioFocusChangeListener(focusListener, mainHandler)
                        .setWillPauseWhenDucked(false)
                        .setAcceptsDelayedFocusGain(false)
                        .build()
                focusRequest = request
                manager.requestAudioFocus(request)
            } else {
                @Suppress("DEPRECATION")
                manager.requestAudioFocus(
                    focusListener,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
                )
            }
        hasAudioFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        return hasAudioFocus
    }

    private fun abandonAudioFocus() {
        val manager = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { manager.abandonAudioFocusRequest(it) }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION") manager.abandonAudioFocus(focusListener)
            }
        } catch (_: Exception) {}
        hasAudioFocus = false
    }

    private fun reportPlaybackError(message: String) {
        if (!isPreview) AlarmHealth.logEvent(this, "ADHAN_PLAYER_ERROR id=$activeId error=$message")
        Log.e(TAG, message)
        if (isPreview) {
            try {
                previewFailedCallback?.invoke(message)
            } catch (_: Exception) {}
        }
        val failedId = activeId
        val failedPrayer = activePrayer
        val scheduled = !isPreview && failedId >= 0
        finishPlayback(notifyPreview = false)
        if (scheduled) AdhanNotificationController.showPlaybackFailure(this, failedId, failedPrayer)
    }

    private fun cancelCompletion() {
        completionRunnable?.let(mainHandler::removeCallbacks)
        completionRunnable = null
    }

    private fun onAudioCompleted(player: MediaPlayer) {
        if (player === mediaPlayer) finishPlayback(notifyPreview = true, completedNaturally = true)
    }

    private fun scheduleCompletion(durationMs: Int) {
        completionRunnable?.let(mainHandler::removeCallbacks)
        val safeDuration = durationMs.takeIf { it > 0 }?.toLong() ?: 240_000L
        val player = mediaPlayer
        val finish = Runnable {
            if (player != null && player === mediaPlayer) {
                finishPlayback(notifyPreview = true, completedNaturally = true)
            }
        }
        completionRunnable = finish
        mainHandler.postDelayed(finish, safeDuration + 2_000L)
    }

    private fun persistActiveState() {
        getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_ACTIVE_ID, activeId)
            .putString(KEY_VOICE, activeVoice)
            .putString(KEY_PRAYER, activePrayer)
            .putBoolean(KEY_PREVIEW, isPreview)
            .putBoolean(KEY_MUTED, userMuted)
            .putBoolean(KEY_IS_ACTIVE, activeId >= 0)
            .apply()
    }

    private fun updateForegroundNotification() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                SERVICE_NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(SERVICE_NOTIFICATION_ID, notification)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val old = manager.getNotificationChannel("qoout_adhan_playback_status_v3")
            ?: manager.getNotificationChannel("qoout_adhan_playback_status_v2")
        val importance =
            if (old?.importance == NotificationManager.IMPORTANCE_NONE)
                NotificationManager.IMPORTANCE_NONE
            else NotificationManager.IMPORTANCE_HIGH
        val channel =
            NotificationChannel(CHANNEL_ID, "حالة تشغيل الأذان", importance).apply {
                description = "إشعار ثابت للتحكم في تشغيل الأذان"
                enableVibration(false)
                setSound(null, null)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val title = if (isPreview) "معاينة أذان قُوت" else "حان وقت أذان $activePrayer"
        val body =
            when {
                !playerStarted -> "جارٍ تجهيز الصوت"
                isPreview -> "المعاينة تعمل في الخلفية ويمكن إيقافها من هنا"
                else -> "الأذان يعمل الآن. اضغط إيقاف لإنهاء الصوت."
            }
        val stopIntent = actionIntent(ACTION_STOP, 10)
        val restoreIntent = actionIntent(ACTION_RESTORE, 12)
        val launch = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra("qoout_notification_destination", "prayer")
            data = Uri.parse("qoout://notification/adhan/$SERVICE_NOTIFICATION_ID")
        }
        val contentIntent = PendingIntent.getActivity(
            this,
            SERVICE_NOTIFICATION_ID + 13,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, CHANNEL_ID)
            } else {
                Notification.Builder(this)
            }
        builder
            .setSmallIcon(R.drawable.ic_stat_qoout)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setPriority(Notification.PRIORITY_HIGH)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setDefaults(0)
            .setSound(null)
            .setShowWhen(false)
            .setDeleteIntent(restoreIntent)
            .addAction(
                android.R.drawable.ic_media_pause,
                if (isPreview) "إيقاف المعاينة" else "إيقاف الأذان",
                stopIntent,
            )
        builder.setContentIntent(contentIntent)
        return builder.build()
    }

    private fun actionIntent(action: String, salt: Int): PendingIntent {
        val intent =
            Intent(this, AdhanNotificationActionReceiver::class.java).apply {
                this.action = action
                data = Uri.parse("qoout://adhan-service-action/$SERVICE_NOTIFICATION_ID/$salt")
                putExtra(AdhanNotificationController.EXTRA_NOTIFICATION_ID, activeId)
            }
        return PendingIntent.getBroadcast(
            this,
            SERVICE_NOTIFICATION_ID * 10 + salt,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun finishPlayback(
        notifyPreview: Boolean,
        stopService: Boolean = true,
        completedNaturally: Boolean = false,
    ) {
        val played = scheduledPlayback
        if (played != null && playerStarted) {
            AlarmHealth.logEvent(this, "ADHAN_PLAYER_ENDED id=${played.id} completed=$completedNaturally")
        }
        playerStarted = false
        scheduledPlayback = null
        val wasPreview = isPreview
        cancelCompletion()
        cancelVolumeRamp()
        try {
            mediaPlayer?.setOnCompletionListener(null)
            mediaPlayer?.setOnErrorListener(null)
        } catch (_: Exception) {}
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
        abandonAudioFocus()
        activeId = -1
        running = false
        activeVoice = ""
        activePrayer = ""
        isPreview = false
        bypassSilent = false
        userMuted = false
        getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_ACTIVE_ID)
            .remove(KEY_VOICE)
            .remove(KEY_PRAYER)
            .remove(KEY_PREVIEW)
            .remove(KEY_MUTED)
            .putBoolean(KEY_IS_ACTIVE, false)
            .apply()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION") stopForeground(true)
        }
        if (wasPreview && notifyPreview) {
            try {
                previewCompletedCallback?.invoke()
            } catch (_: Exception) {}
        }
        if (played != null) {
            try {
                DhikrReminderScheduler.onAdhanPlaybackEnded(this, played.id, played.prayerAt, completedNaturally)
            } catch (error: Exception) {
                Log.w(TAG, "Could not show post-adhan counter", error)
            }
        }
        if (stopService) stopSelf()
    }

    override fun onDestroy() {
        scheduledPlayback = null
        running = false
        try {
            unregisterReceiver(ringerReceiver)
        } catch (_: Exception) {}
        cancelCompletion()
        cancelVolumeRamp()
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
        abandonAudioFocus()
        if (activeId >= 0) {
            getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_IS_ACTIVE, false)
                .remove(KEY_ACTIVE_ID)
                .apply()
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
