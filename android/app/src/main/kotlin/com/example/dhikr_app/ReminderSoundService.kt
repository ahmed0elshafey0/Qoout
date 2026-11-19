package com.example.dhikr_app

import android.app.*
import android.content.*
import android.media.*
import android.os.*
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import android.widget.RemoteViews
import android.graphics.Color

/** Short bundled speech, with silent status and bounded background playback. */
class ReminderSoundService : Service() {
    companion object {
        private const val CHANNEL = "qoout_spoken_reminders_priority_v2"
        private val allowed = setOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha", "Iqama", "peace_on_mohamed_1", "salawat_dakhin", "salawat_dakhin_ibrahimic")
        private fun soundPath(context: Context, sound: String): String {
            val filename = when(sound) {
                "salawat_dakhin" -> "peace_on_mohamed_Haitham_Al_Dakhin.mp3"
                "salawat_dakhin_ibrahimic" -> "peace_on_mohamed_Haitham_Al_Dakhin_ibrahimic_form.mp3"
                else -> "$sound.mp3"
            }
            for (folder in listOf("sounds", "sound")) {
                val directory = "flutter_assets/$folder"
                // Flutter can URI-encode asset names containing spaces. Dart's
                // player resolves these, whereas AssetManager.open needs the APK key.
                val candidates = linkedSetOf(
                    "$directory/$filename",
                    "$directory/${android.net.Uri.encode(filename)}",
                )
                context.assets.list(directory)?.forEach { name ->
                    if (android.net.Uri.decode(name) == filename) candidates.add("$directory/$name")
                }
                for (path in candidates) {
                    try { context.assets.open(path).close(); return path } catch (_: java.io.IOException) {}
                }
            }
            throw IllegalStateException("Missing sound: $filename")
        }
        /** Live countdown (mm:ss) to [countdownTo]; the notification disappears at that moment. */
        fun applyCountdown(builder: NotificationCompat.Builder, countdownTo: Long, withTimeout: Boolean = true): NotificationCompat.Builder {
            val remaining = countdownTo - System.currentTimeMillis()
            if (countdownTo <= 0L || remaining <= 0L) return builder
            builder.setShowWhen(true).setWhen(countdownTo).setUsesChronometer(true).setChronometerCountDown(true)
            if (withTimeout) builder.setTimeoutAfter(remaining)
            return builder
        }
        /**
         * Android controls the color of the standard notification chronometer.
         * Use an actual Chronometer inside red RemoteViews for prayer-approach
         * notifications, while preserving the platform chronometer as fallback.
         * This is not a screenshot/text snapshot: System UI ticks it live.
         */
        fun addRedApproachCountdown(
            builder: NotificationCompat.Builder,
            context: Context,
            title: String,
            body: String,
            countdownTo: Long,
        ): NotificationCompat.Builder {
            val remaining = countdownTo - System.currentTimeMillis()
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N || remaining <= 0L) return builder
            try {
                // Chronometer bases use elapsedRealtime, unlike Notification.setWhen.
                val base = SystemClock.elapsedRealtime() + remaining
                val parts = body.split('\n', limit = 2)
                val prayerTime = parts.firstOrNull().orEmpty()
                val hadith = parts.getOrElse(1) { "" }
                fun view(layoutId: Int): RemoteViews = RemoteViews(context.packageName, layoutId).apply {
                    setTextViewText(R.id.qoout_approach_title, title)
                    setTextViewText(R.id.qoout_approach_prayer_time, prayerTime)
                    if (layoutId == R.layout.qoout_approach_notification_expanded) {
                        setTextViewText(R.id.qoout_approach_hadith, hadith)
                    }
                    setChronometer(R.id.qoout_approach_red_timer, base, "%s", true)
                    setChronometerCountDown(R.id.qoout_approach_red_timer, true)
                    setTextColor(R.id.qoout_approach_red_timer, Color.rgb(211, 47, 47))
                }
                return builder
                    // Avoid a second grey system countdown in the notification header.
                    // On unsupported Android versions, applyCountdown() above remains
                    // the sole native-chronometer fallback.
                    .setShowWhen(false)
                    .setUsesChronometer(false)
                    .setStyle(NotificationCompat.DecoratedCustomViewStyle())
                    .setCustomContentView(view(R.layout.qoout_approach_notification_compact))
                    .setCustomBigContentView(view(R.layout.qoout_approach_notification_expanded))
                    .setCustomHeadsUpContentView(view(R.layout.qoout_approach_notification_compact))
            } catch (error: Exception) {
                android.util.Log.w("QooutApproach", "Custom countdown unavailable; using Android chronometer", error)
                return builder
            }
        }
        fun notification(context: Context, title: String, body: String, destination: String = "prayer", playing: Boolean = false, countdownTo: Long = 0L): Notification {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) {
                val old = manager.getNotificationChannel("qoout_spoken_reminders_v1")
                if (manager.getNotificationChannel(CHANNEL) == null) manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "التنبيهات الصوتية",
                    if (old?.importance == NotificationManager.IMPORTANCE_NONE)
                        NotificationManager.IMPORTANCE_NONE else NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(null, null); enableVibration(false); lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                })
            }
            val open = PendingIntent.getActivity(context, 736001 + destination.hashCode(), Intent(context, MainActivity::class.java).putExtra("qoout_notification_destination", destination), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val stop = PendingIntent.getService(context, 736002, Intent(context, ReminderSoundService::class.java).setAction("stop"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = NotificationCompat.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_stat_qoout)
                .setContentTitle(title).setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body)).setContentIntent(open)
                .setSilent(true).setSound(null).setDefaults(0).setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOnlyAlertOnce(true).setAutoCancel(!playing)
                .apply { if (!playing) setTimeoutAfter(20 * 60_000L) }
                .setPriority(NotificationCompat.PRIORITY_HIGH)
            applyCountdown(builder, countdownTo, withTimeout = !playing)
            addRedApproachCountdown(builder, context, title, body, countdownTo)
            if (playing) builder.addAction(android.R.drawable.ic_media_pause, "إيقاف", stop)
            return builder.build()
        }
        private fun permitted(context: Context): Boolean {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
            return Build.VERSION.SDK_INT < 26 || manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }

        private val soundLabels = mapOf(
            "Fajr" to "الفجر", "Dhuhr" to "الظهر", "Asr" to "العصر", "Maghrib" to "المغرب", "Isha" to "العشاء",
            "Iqama" to "الإقامة", "peace_on_mohamed_1" to "الصلاة على النبي",
            "salawat_dakhin" to "الصلاة على النبي - الدخين",
            "salawat_dakhin_ibrahimic" to "الصلاة على النبي - الدخين (الإبراهيمية)",
        )
        // OEMs whose battery managers commonly block a media foreground service that is
        // started from a background alarm. There the clip is attached to the notification
        // channel itself, so the system plays it even if no service is allowed to start.
        private val restrictiveOems = listOf(
            "xiaomi", "redmi", "poco", "blackshark", "oppo", "realme", "oneplus", "vivo", "iqoo",
            "huawei", "honor", "meizu", "tecno", "infinix", "itel",
        )
        private fun preferNotificationSound(context: Context): Boolean {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            when (prefs.getString("flutter.qoout_reminder_delivery", "auto")) {
                "notification" -> return true
                "service" -> return false
            }
            val maker = Build.MANUFACTURER.lowercase(java.util.Locale.ROOT)
            val brand = Build.BRAND.lowercase(java.util.Locale.ROOT)
            return restrictiveOems.any { maker.contains(it) || brand.contains(it) }
        }
        /** Copies the bundled clip to app storage and returns a content URI the system UI may read. */
        private fun channelSoundUri(context: Context, sound: String): Pair<android.net.Uri, String> {
            val stamp = try { context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime } catch (_: Exception) { 0L }
            val directory = java.io.File(context.filesDir, "spoken_sounds").apply { mkdirs() }
            val name = "$sound-$stamp"
            val file = java.io.File(directory, "$name.mp3")
            if (!file.isFile || file.length() == 0L) {
                val temporary = java.io.File(directory, "$name.tmp")
                context.assets.open(soundPath(context, sound)).use { input -> temporary.outputStream().use { input.copyTo(it) } }
                check(temporary.renameTo(file)) { "Cannot store sound: $sound" }
            }
            directory.listFiles()?.forEach { old ->
                if (old.name.startsWith("$sound-") && old.name != file.name) old.delete()
            }
            val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.qooutfiles", file)
            for (pkg in listOf("android", "com.android.systemui")) try {
                context.grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (_: Exception) {}
            return uri to name
        }
        /**
         * Posts the reminder with the recording as the channel sound. Needs no foreground service,
         * so it still sounds when the OEM blocks background service starts; the system also applies
         * silent/DND modes itself. Returns false when it could not be posted.
         */
        private fun deliverAsNotificationSound(context: Context, row: JSONObject, remainingMs: Long): Boolean {
            return try {
                val sound = row.optString("soundAsset")
                if (sound !in allowed) return false
                val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return true // user turned notifications off: nothing to deliver
                val (uri, name) = channelSoundUri(context, sound)
                val channelId = "qoout_spoken_priority_v3_$name"
                val attributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
                if (Build.VERSION.SDK_INT >= 26) {
                    if (manager.getNotificationChannel(channelId) == null) {
                        // A channel's sound is fixed once created, so a refreshed clip gets a new channel.
                        val previousWasDisabled = manager.notificationChannels.any {
                            (it.id.startsWith("qoout_spoken_v2_$sound-") ||
                                it.id.startsWith("qoout_spoken_priority_v3_$sound-")) &&
                                it.importance == NotificationManager.IMPORTANCE_NONE
                        }
                        manager.notificationChannels.filter { it.id.startsWith("qoout_spoken_priority_v3_$sound-") }
                            .forEach { manager.deleteNotificationChannel(it.id) }
                        manager.createNotificationChannel(
                            NotificationChannel(channelId, "تنبيه صوتي - ${soundLabels[sound] ?: sound}",
                                if (previousWasDisabled)
                                    NotificationManager.IMPORTANCE_NONE else NotificationManager.IMPORTANCE_HIGH).apply {
                                setSound(uri, attributes); enableVibration(false); enableLights(false)
                                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                            })
                    } else if (manager.getNotificationChannel(channelId)?.importance == NotificationManager.IMPORTANCE_NONE) return true // channel switched off by the user
                }
                val destination = row.optString("payload", "prayer")
                val open = PendingIntent.getActivity(context, 736001 + destination.hashCode(),
                    Intent(context, MainActivity::class.java).putExtra("qoout_notification_destination", destination),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                val body = row.getString("body")
                val notification = NotificationCompat.Builder(context, channelId).setSmallIcon(R.drawable.ic_stat_qoout)
                    .setContentTitle(row.getString("title")).setContentText(body)
                    .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                    .setContentIntent(open).setAutoCancel(true)
                    .setCategory(NotificationCompat.CATEGORY_REMINDER).setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                    // Pre-Oreo devices have no channels, so the sound is set on the notification.
                    .setDefaults(0).setSound(uri, AudioManager.STREAM_NOTIFICATION)
                    .setTimeoutAfter(20 * 60_000L)
                    .let { applyCountdown(it, row.optLong("countdownToMillis")) }
                    .let { addRedApproachCountdown(it, context, row.getString("title"), body, row.optLong("countdownToMillis")) }
                    .build()
                manager.notify(row.getInt("id"), notification)
                true
            } catch (error: Exception) {
                android.util.Log.e("QooutSpokenReminder", "Cannot post channel-sound reminder", error)
                false
            }
        }
        fun deliver(context: Context, row: JSONObject, remainingMs: Long) {
            if (remainingMs <= 0) return
            if (preferNotificationSound(context) && deliverAsNotificationSound(context, row, remainingMs)) return
            val title = row.getString("title")
            val body = row.getString("body")
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val destination = row.optString("payload", "prayer")
            val countdownTo = row.optLong("countdownToMillis")
            val status = notification(context, title, body, destination, false, countdownTo)
            if (!permitted(context)) return
            manager.notify(row.getInt("id"), status)
            val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL || audio.mode != AudioManager.MODE_NORMAL) return
            val sound = row.optString("soundAsset")
            if (sound !in allowed) return
            try {
                soundPath(context,sound)
                val intent = Intent(context, ReminderSoundService::class.java).putExtra("sound", sound).putExtra("title", title).putExtra("body", body).putExtra("destination", destination)
                    .putExtra("notificationId", row.getInt("id"))
                    .putExtra("countdownTo", countdownTo)
                    .putExtra("expiresAt", SystemClock.elapsedRealtime() + remainingMs)
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
            } catch (error: Exception) {
                android.util.Log.e("QooutSpokenReminder", "Cannot start sound: $sound", error)
                // The OS refused the background service (common on MIUI/HyperOS): let the
                // notification channel play the recording instead of leaving it silent.
                deliverAsNotificationSound(context, row, remainingMs)
            }
        }
    }
    private var soundFile: java.io.File? = null
    private var player: MediaPlayer? = null
    private var request: AudioFocusRequest? = null
    private val handler = Handler(Looper.getMainLooper())
    private data class Pending(val intent: Intent)
    private val pending = mutableListOf<Pending>()
    private val io = java.util.concurrent.Executors.newSingleThreadExecutor()
    private var activeIntent: Intent? = null
    private var playbackTimeout: Runnable? = null
    private var generation = 0
    private var playing = false
    private val audio get() = getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val focus = AudioManager.OnAudioFocusChangeListener { change ->
        // AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK only asks to lower the volume for a
        // moment (navigation prompt, notification sound); a short spoken reminder
        // keeps playing. A real loss still stops playback and clears the queue.
        if (change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
            pending.clear(); stopSelf()
        }
    }
    private val ringer = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
                pending.clear()
                cleanup()
                stopSelf()
            }
        }
    }
    override fun onCreate() {
        super.onCreate()
        val filter = IntentFilter(AudioManager.RINGER_MODE_CHANGED_ACTION)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(ringer, filter, Context.RECEIVER_NOT_EXPORTED)
        else registerReceiver(ringer, filter)
    }
    override fun onBind(intent: Intent?): IBinder? = null
    private fun priority(item: Pending): Int = when (item.intent.getStringExtra("sound")) {
        "Iqama" -> 0
        "Fajr", "Dhuhr", "Asr", "Maghrib", "Isha" -> 1
        else -> 2
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Always satisfy the foreground-service contract, including stop requests.
        if (!playing) {
            val id = intent?.getIntExtra("notificationId", 736000) ?: 736000
            startForeground(id, notification(this, intent?.getStringExtra("title") ?: "تذكير", intent?.getStringExtra("body") ?: "", intent?.getStringExtra("destination") ?: "prayer", true, intent?.getLongExtra("countdownTo", 0L) ?: 0L))
            activeIntent = intent ?: Intent()
        }
        if (intent == null || intent.action == "stop") {
            pending.clear(); cleanup(); stopSelf(); return START_NOT_STICKY
        }
        if (pending.size < 10) pending.add(Pending(Intent(intent)))
        if (!playing) next()
        return START_NOT_STICKY
    }
    private fun cleanup() {
        generation++
        playbackTimeout?.let { handler.removeCallbacks(it) }
        playbackTimeout = null
        player?.release(); player = null
        soundFile?.delete(); soundFile = null
        activeIntent?.let { previous ->
            // Detach the foreground notification, then keep the readable reminder.
            stopForeground(false)
            val id = previous.getIntExtra("notificationId", 736000)
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (id != 736000 && permitted(this)) {
                manager.notify(id, notification(this, previous.getStringExtra("title") ?: "تذكير", previous.getStringExtra("body") ?: "", previous.getStringExtra("destination") ?: "prayer", false, previous.getLongExtra("countdownTo", 0L)))
            } else manager.cancel(id)
        }
        activeIntent = null
        if (Build.VERSION.SDK_INT >= 26) request?.let { audio.abandonAudioFocusRequest(it) }
        else audio.abandonAudioFocus(focus)
        request = null
        playing = false
    }
    private fun next() {
        cleanup()
        pending.removeAll { SystemClock.elapsedRealtime() >= it.intent.getLongExtra("expiresAt", 0L) }
        if (!permitted(this) || audio.ringerMode != AudioManager.RINGER_MODE_NORMAL || audio.mode != AudioManager.MODE_NORMAL) pending.clear()
        val item = pending.minByOrNull { priority(it) }
        if (item == null) { stopSelf(); return }
        pending.remove(item)
        playing = true
        val token = generation
        val intent = item.intent
        activeIntent = intent
        startForeground(intent.getIntExtra("notificationId", 736000), notification(this, intent.getStringExtra("title") ?: "تذكير", intent.getStringExtra("body") ?: "", intent.getStringExtra("destination") ?: "prayer", true, intent.getLongExtra("countdownTo", 0L)))
        try {
            val sound = intent.getStringExtra("sound") ?: ""
            require(sound in allowed)
            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
            val granted = if (Build.VERSION.SDK_INT >= 26) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).setAudioAttributes(attrs).setOnAudioFocusChangeListener(focus).build()
                request = req; audio.requestAudioFocus(req)
            } else audio.requestAudioFocus(focus, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            if (granted != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) { pending.clear(); cleanup(); stopSelf(); return }
            val asset = soundPath(this, sound)
            // Asset extraction is off the main thread. Each request owns its file,
            // so an old copy can never overwrite a newer player's source.
            io.execute {
                var preparedFile: java.io.File? = null
                try {
                    val file = java.io.File.createTempFile("spoken_", ".mp3", cacheDir)
                    preparedFile = file
                    assets.open(asset).use { input -> file.outputStream().use { output -> input.copyTo(output) } }
                    handler.post {
                        if (generation != token || !playing) { file.delete(); return@post }
                        soundFile = file
                        if (SystemClock.elapsedRealtime() >= intent.getLongExtra("expiresAt", 0L)) {
                            next(); return@post
                        }
                        try {
                            val p = MediaPlayer(); player = p
                            p.setAudioAttributes(attrs)
                            p.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                            p.setDataSource(file.absolutePath)
                            p.setOnPreparedListener {
                                if (generation == token && player === it) {
                                    if (permitted(this) && audio.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
                                        audio.mode == AudioManager.MODE_NORMAL &&
                                        SystemClock.elapsedRealtime() < intent.getLongExtra("expiresAt", 0L)) it.start()
                                    else next()
                                }
                            }
                            p.setOnCompletionListener { if (generation == token) next() }
                            p.setOnErrorListener { _, _, _ -> if (generation == token) next(); true }
                            p.prepareAsync()
                        } catch (error: Exception) {
                            android.util.Log.e("QooutSpokenReminder", "Cannot prepare sound", error)
                            if (generation == token) next()
                        }
                    }
                } catch (error: Exception) {
                    preparedFile?.delete()
                    android.util.Log.e("QooutSpokenReminder", "Cannot extract sound", error)
                    handler.post { if (generation == token) next() }
                }
            }
            val timeout = Runnable { if (generation == token) next() }
            playbackTimeout = timeout
            handler.postDelayed(timeout, 120000)

        } catch (error: Exception) {
            android.util.Log.e("QooutSpokenReminder", "Cannot play sound: ${intent.getStringExtra("sound")}", error)
            handler.post { if (generation == token) next() }
        }
    }
    override fun onDestroy() {
        unregisterReceiver(ringer)
        pending.clear()
        cleanup()
        io.shutdown()
        super.onDestroy()
    }
}
