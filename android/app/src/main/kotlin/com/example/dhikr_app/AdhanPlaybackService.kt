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

        private const val TAG = "QooutAdhanPlayback"
        private const val CHANNEL_ID = "qoout_adhan_playback_status_v3"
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
        ) {
            val intent =
                Intent(context, AdhanPlaybackService::class.java).apply {
                    action = ACTION_PLAY
                    putExtra(EXTRA_ID, id)
                    putExtra(EXTRA_VOICE, voice)
                    putExtra(EXTRA_PRAYER, prayer)
                    putExtra(EXTRA_PREVIEW, preview)
                }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun sendCommand(context: Context, action: String, id: Int) {
            val intent =
                Intent(context, AdhanPlaybackService::class.java).apply {
                    this.action = action
                    putExtra(EXTRA_ID, id)
                }
            try {
                context.startService(intent)
            } catch (error: Exception) {
                Log.e(TAG, "Could not send playback command $action", error)
            }
        }

        @Volatile private var running = false

        fun isActive(@Suppress("UNUSED_PARAMETER") context: Context): Boolean = running
    }

    private val ringerReceiver =
        object : android.content.BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (
                    !isPreview &&
                        activeId >= 0 &&
                        audioManager?.ringerMode != AudioManager.RINGER_MODE_NORMAL
                ) {
                    val id = activeId
                    val prayer = activePrayer
                    finishPlayback(notifyPreview = false)
                    AdhanNotificationController.showSilentNotification(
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
    private var pausedForFocus = false
    private var userMuted = false
    private var activeId = -1
    private var activeVoice = ""
    private var activePrayer = ""
    private var isPreview = false
    private var completionRunnable: Runnable? = null

    private val audioAttributes: AudioAttributes by lazy {
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
    }

    private val focusListener =
        AudioManager.OnAudioFocusChangeListener { change ->
            when (change) {
                AudioManager.AUDIOFOCUS_GAIN -> {
                    hasAudioFocus = true
                    if (pausedForFocus && !userMuted) {
                        pausedForFocus = false
                        try {
                            mediaPlayer?.let {
                                it.start()
                                scheduleCompletion(it.duration - it.currentPosition)
                            }
                        } catch (error: Exception) {
                            reportPlaybackError(error.message ?: "تعذر استئناف الأذان")
                        }
                    }
                }
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                    hasAudioFocus = false
                    pausedForFocus = true
                    cancelCompletion()
                    val player = mediaPlayer
                    if (player?.isPlaying == true) {
                        pausedForFocus = true
                        cancelCompletion()
                        try {
                            player.pause()
                        } catch (_: Exception) {}
                    }
                }
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                    // Adhan is speech: keep its volume unchanged so short notification
                    // sounds cannot duck or interrupt the recitation.
                }
                AudioManager.AUDIOFOCUS_LOSS -> {
                    hasAudioFocus = false
                    // Permanent loss requires a deliberate replay, not an automatic resume.
                    mutePlayback()
                }
            }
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
                if (matchesActive(intent)) finishPlayback(notifyPreview = true)
                else stopSelf(startId)
            }
            ACTION_MUTE -> {
                if (matchesActive(intent)) mutePlayback() else stopSelf(startId)
            }
            ACTION_REPLAY -> {
                if (matchesActive(intent)) replayPlayback() else stopSelf(startId)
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
        try {
            // Even a rejected request must satisfy startForegroundService's contract.
            updateForegroundNotification()
            if (id < 0 || voice.isBlank()) {
                finishPlayback(notifyPreview = false)
                return
            }

            if (!preview && audioManager?.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
                finishPlayback(notifyPreview = false)
                AdhanNotificationController.showSilentNotification(this, id, prayer)
                return
            }
            if (activeId >= 0) finishPlayback(notifyPreview = true, stopService = false)
            activeId = id
            running = true
            activeVoice = voice
            activePrayer = prayer
            isPreview = preview
            userMuted = false
            pausedForFocus = false
            persistActiveState()

            // Android requires startForeground promptly after startForegroundService.
            updateForegroundNotification()
            if (!requestAudioFocus()) {
                throw IllegalStateException("تعذر الحصول على أولوية تشغيل الصوت من Android.")
            }
            val resourceId = AdhanRawResources.resourceId(voice)
            if (voice != AdhanRawResources.SYSTEM_NOTIFICATION && resourceId == 0 && CustomAdhanStore.file(this,voice) == null) {
                throw IllegalStateException("ملف صوت الأذان غير موجود داخل التطبيق: $voice")
            }

            val player =
                if (voice == AdhanRawResources.SYSTEM_NOTIFICATION) {
                    val ringtone =
                        android.media.RingtoneManager.getDefaultUri(
                            android.media.RingtoneManager.TYPE_ALARM
                        )
                            ?: android.media.RingtoneManager.getDefaultUri(
                                android.media.RingtoneManager.TYPE_NOTIFICATION
                            )
                            ?: throw IllegalStateException(
                                "لا يوجد صوت تنبيه افتراضي مضبوط على الهاتف."
                            )
                    MediaPlayer().apply {
                        setAudioAttributes(audioAttributes)
                        setDataSource(this@AdhanPlaybackService, ringtone)
                        setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                        setOnPreparedListener { prepared ->
                            try {
                                if (
                                    prepared === mediaPlayer &&
                                        !userMuted &&
                                        hasAudioFocus &&
                                        !pausedForFocus
                                ) {
                                    prepared.start()
                                    scheduleCompletion(prepared.duration)
                                }
                            } catch (error: Exception) {
                                reportPlaybackError(error.message ?: "تعذر تشغيل الأذان")
                            }
                        }
                        setOnCompletionListener { finishPlayback(notifyPreview = true) }
                        setOnErrorListener { _, what, extra ->
                            reportPlaybackError("MediaPlayer error ($what/$extra)")
                            true
                        }
                        prepareAsync()
                    }
                } else if (voice.startsWith("custom_")) {
                    MediaPlayer().apply {
                        setAudioAttributes(audioAttributes)
                        setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                        setDataSource(CustomAdhanStore.file(this@AdhanPlaybackService,voice)!!.absolutePath)
                        setOnCompletionListener { finishPlayback(notifyPreview = true) }
                        setOnErrorListener { _, what, extra -> reportPlaybackError("MediaPlayer error ($what/$extra)"); true }
                        prepare()
                    }
                } else {
                    MediaPlayer.create(this, resourceId, audioAttributes, 0)?.apply {
                        setAudioAttributes(audioAttributes)
                        setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                        setOnCompletionListener { finishPlayback(notifyPreview = true) }
                        setOnErrorListener { _, what, extra ->
                            reportPlaybackError("MediaPlayer error ($what/$extra)")
                            true
                        }
                    } ?: throw IllegalStateException("تعذر فتح ملف صوت الأذان.")
                }
            mediaPlayer = player
            if (voice != AdhanRawResources.SYSTEM_NOTIFICATION) {
                player.setVolume(1f, 1f)
                player.start()
                scheduleCompletion(player.duration)
            }
            Log.i(
                TAG,
                "Adhan playback started: id=$activeId voice=$activeVoice prayer=$activePrayer preview=$isPreview",
            )
        } catch (error: Exception) {
            Log.e(TAG, "Adhan playback failed", error)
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
                    AudioManager.STREAM_MUSIC,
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
        pausedForFocus = false
    }

    private fun mutePlayback() {
        if (userMuted) return
        userMuted = true
        cancelCompletion()
        try {
            if (mediaPlayer?.isPlaying == true) mediaPlayer?.pause()
        } catch (_: Exception) {}
        abandonAudioFocus()
        persistActiveState()
        updateForegroundNotification()
    }

    private fun replayPlayback() {
        val player = mediaPlayer ?: return
        if (!requestAudioFocus()) return
        try {
            userMuted = false
            pausedForFocus = false
            player.seekTo(0)
            player.start()
            scheduleCompletion(player.duration)
            persistActiveState()
            updateForegroundNotification()
        } catch (error: Exception) {
            reportPlaybackError(error.message ?: "تعذر إعادة تشغيل الأذان")
        }
    }

    private fun reportPlaybackError(message: String) {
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

    private fun scheduleCompletion(durationMs: Int) {
        completionRunnable?.let(mainHandler::removeCallbacks)
        val safeDuration = durationMs.takeIf { it > 0 }?.toLong() ?: 240_000L
        val finish = Runnable { finishPlayback(notifyPreview = true) }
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
        val old = manager.getNotificationChannel("qoout_adhan_playback_status_v2")
        val importance =
            if (old?.importance == NotificationManager.IMPORTANCE_NONE)
                NotificationManager.IMPORTANCE_NONE
            else NotificationManager.IMPORTANCE_LOW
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
                userMuted -> "الأذان متوقف مؤقتًا — اضغط لاستئناف الصوت من البداية."
                isPreview -> "تعمل المعاينة في الخلفية؛ يمكنك إيقافها من هنا."
                else -> "يعمل الأذان في الخلفية حتى مع إطفاء الشاشة."
            }
        val stopIntent = actionIntent(ACTION_STOP, 10)
        val toggleIntent = actionIntent(if (userMuted) ACTION_REPLAY else ACTION_MUTE, 11)
        val restoreIntent = actionIntent(ACTION_RESTORE, 12)
        val launch =
            packageManager.getLaunchIntentForPackage(packageName)?.apply {
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra("qoout_notification_destination", "prayer")
                data = Uri.parse("qoout://notification/adhan/$SERVICE_NOTIFICATION_ID")
            }
        val contentIntent =
            launch?.let {
                PendingIntent.getActivity(
                    this,
                    SERVICE_NOTIFICATION_ID + 13,
                    it,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }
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
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setDefaults(0)
            .setSound(null)
            .setShowWhen(false)
            .setDeleteIntent(restoreIntent)
            .addAction(
                if (userMuted) android.R.drawable.ic_media_play
                else android.R.drawable.ic_lock_silent_mode,
                if (userMuted) "استئناف الأذان" else "كتم الأذان",
                toggleIntent,
            )
            .addAction(
                android.R.drawable.ic_media_pause,
                if (isPreview) "إيقاف المعاينة" else "إيقاف الأذان",
                stopIntent,
            )
        if (contentIntent != null) builder.setContentIntent(contentIntent)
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

    private fun finishPlayback(notifyPreview: Boolean, stopService: Boolean = true) {
        val wasPreview = isPreview
        completionRunnable?.let(mainHandler::removeCallbacks)
        completionRunnable = null
        try {
            mediaPlayer?.setOnCompletionListener(null)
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
        if (stopService) stopSelf()
    }

    override fun onDestroy() {
        running = false
        try {
            unregisterReceiver(ringerReceiver)
        } catch (_: Exception) {}
        completionRunnable?.let(mainHandler::removeCallbacks)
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
