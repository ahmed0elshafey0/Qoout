package com.example.dhikr_app

import android.app.*
import android.content.*
import android.media.*
import android.os.*
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import android.widget.RemoteViews

/** Short bundled speech, with silent status and bounded background playback. */
class ReminderSoundService : Service() {
    companion object {
        private const val CHANNEL = "qoout_spoken_reminders_priority_v2"
        internal val soundAssets = mapOf(
            "Fajr" to "sounds/Prayer time approaching alert/Fajr.mp3",
            "Dhuhr" to "sounds/Prayer time approaching alert/Dhuhr.mp3",
            "jumma" to "sounds/Prayer time approaching alert/jumma.mp3",
            "Asr" to "sounds/Prayer time approaching alert/Asr.mp3",
            "Maghrib" to "sounds/Prayer time approaching alert/Maghrib.mp3",
            "Isha" to "sounds/Prayer time approaching alert/Isha.mp3",
            "Iqama" to "sounds/Iqama/Iqama.mp3",
            "peace_on_mohamed_1" to "sounds/peace on mohamed/peace_on_mohamed_1.mp3",
            "salawat_dakhin" to "sounds/peace on mohamed/peace_on_mohamed_Haitham_Al_Dakhin.mp3",
            "salawat_dakhin_ibrahimic" to "sounds/peace on mohamed/peace_on_mohamed_Haitham_Al_Dakhin_ibrahimic_form.mp3",
            "azkar_subhanallah" to "sounds/Azkar/SubhanAllah.mp3",
            "azkar_alhamdulillah" to "sounds/Azkar/Alhamdulillah.mp3",
            "azkar_allahu_akbar" to "sounds/Azkar/AllahuAkbar.mp3",
            "azkar_tahlil" to "sounds/Azkar/LaIlahaIllaAllah.mp3",
            "azkar_istighfar" to "sounds/Azkar/Astaghfirullah.mp3",
            "azkar_tasbih_praise" to "sounds/Azkar/SubhanAllahiWaBihamdih.mp3",
            "azkar_tasbih_azeem" to "sounds/Azkar/SubhanAllahAlAzeem.mp3",
            "azkar_salawat" to "sounds/Azkar/AllahummaSalliWaSallimAlaNabiyyinaMuhammad.mp3",
            "azkar_raditu" to "sounds/Azkar/RadituBillahiRabbanWaBilIslamiDinanWaBiMuhammadinNabiyya.mp3",
            "azkar_tasbih_both" to "sounds/Azkar/SubhanAllahiWaBihamdihSubhanAllahAlAzeem.mp3",
            "azkar_help_me_worship" to "sounds/Azkar/AllahummaAinniAlaDhikrikaWaShukrikaWaHusniIbadatik.mp3",
        )

        internal fun savedSound(context: Context, sound: String): java.io.File? =
            soundAssets[sound]?.let { QooutLocalAudio.savedFile(context, it) }
                ?: QooutLocalAudio.legacySpokenFile(context, sound)

        private fun openSound(context: Context, sound: String): java.io.InputStream =
            savedSound(context, sound)?.inputStream() ?: throw java.io.FileNotFoundException(sound)

        internal fun hasSound(context: Context, sound: String): Boolean = savedSound(context, sound) != null

        internal fun pinPrayerCounter(
            builder: NotificationCompat.Builder,
            context: Context,
            id: Int,
            title: String,
            body: String,
            until: Long,
            start: Long = 0L,
        ) {
            val remaining = until - System.currentTimeMillis()
            if (id < 0 || remaining <= 0L) return
            val restore = Intent(context, PrayerCounterDismissReceiver::class.java)
                .setData(android.net.Uri.parse("qoout://prayer-counter/$id/$until"))
                .putExtra("id", id)
                .putExtra("title", title)
                .putExtra("body", body)
                .putExtra("until", until)
                .putExtra("start", start)
            builder.setOngoing(true)
                .setAutoCancel(false)
                .setTimeoutAfter(remaining)
                .setDeleteIntent(PendingIntent.getBroadcast(
                    context, id, restore, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ))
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
        /** Android's native Chronometer increments without waking Flutter each second. */
        fun addGreenElapsedCounter(
            builder: NotificationCompat.Builder,
            context: Context,
            title: String,
            body: String,
            startMillis: Long,
        ): NotificationCompat.Builder {
            if (startMillis <= 0L) return builder
            val base = SystemClock.elapsedRealtime() - (System.currentTimeMillis() - startMillis)
            // Android's built-in chronometer is the fallback for unsupported RemoteViews.
            builder.setUsesChronometer(true).setChronometerCountDown(false)
                .setShowWhen(true).setWhen(startMillis)
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return builder
            try {
                fun makeView(layout: Int) = RemoteViews(context.packageName, layout).apply {
                    setTextViewText(R.id.qoout_elapsed_title, title)
                    setTextViewText(R.id.qoout_elapsed_description, body)
                    setChronometer(R.id.qoout_elapsed_timer, base, "%s", true)
                    setChronometerCountDown(R.id.qoout_elapsed_timer, false)
                }
                builder.setUsesChronometer(false).setShowWhen(false)
                    .setStyle(NotificationCompat.DecoratedCustomViewStyle())
                    .setCustomContentView(makeView(R.layout.qoout_elapsed_notification_compact))
                    .setCustomBigContentView(makeView(R.layout.qoout_elapsed_notification_expanded))
            } catch (error: Exception) {
                android.util.Log.w("QooutIqamaElapsed", "Using standard chronometer", error)
                builder.setUsesChronometer(true).setShowWhen(true).setWhen(startMillis)
            }
            return builder
        }

        fun notification(context: Context, title: String, body: String, destination: String = "prayer", playing: Boolean = false, countdownTo: Long = 0L, id: Int = -1): Notification {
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
                .apply { if (!playing) setTimeoutAfter(5 * 60_000L) }
                .setPriority(NotificationCompat.PRIORITY_HIGH)
            applyCountdown(builder, countdownTo, withTimeout = !playing)
            addRedApproachCountdown(builder, context, title, body, countdownTo)
            pinPrayerCounter(builder, context, id, title, body, countdownTo)
            if (playing) builder.addAction(android.R.drawable.ic_media_pause, "إيقاف", stop)
            return builder.build()
        }
        private fun permitted(context: Context): Boolean {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
            return Build.VERSION.SDK_INT < 26 || manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }

        private val soundLabels = mapOf(
            "Fajr" to "الفجر", "Dhuhr" to "الظهر", "jumma" to "الجمعة", "Asr" to "العصر", "Maghrib" to "المغرب", "Isha" to "العشاء",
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
        private fun channelSoundUri(context: Context, sound: String): Pair<android.net.Uri, String> {
            val file = savedSound(context, sound) ?: throw java.io.FileNotFoundException(sound)
            val channelKey = if (file.parentFile?.name == "spoken_sounds") file.nameWithoutExtension else "$sound-pack-v1"
            return QooutLocalAudio.notificationUri(context, file) to channelKey
        }

        /**
         * Posts the reminder with the recording as the channel sound. Needs no foreground service,
         * so it still sounds when the OEM blocks background service starts; the system also applies
         * silent/DND modes itself. Returns false when it could not be posted.
         */
        private fun deliverAsNotificationSound(context: Context, row: JSONObject, remainingMs: Long): Boolean {
            return try {
                val sound = row.optString("soundAsset")
                if (sound !in soundAssets) return false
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
                        manager.createNotificationChannel(
                            NotificationChannel(channelId, "تنبيه صوتي - ${soundLabels[sound] ?: row.optString("body", sound)}",
                                if (previousWasDisabled)
                                    NotificationManager.IMPORTANCE_NONE else NotificationManager.IMPORTANCE_HIGH).apply {
                                setSound(uri, attributes); enableVibration(false); enableLights(false)
                                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                            })
                    }
                    if (manager.getNotificationChannel(channelId)?.importance == NotificationManager.IMPORTANCE_NONE) {
                        AlarmHealth.ignored(context, row.optString("group"), "channelDisabled")
                        return true
                    }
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
                    .setTimeoutAfter(5 * 60_000L)
                    .let {
                        pinPrayerCounter(it, context, row.getInt("id"), row.getString("title"), body,
                            row.optLong("countdownToMillis"))
                        applyCountdown(it, row.optLong("countdownToMillis"))
                    }
                    .let { addRedApproachCountdown(it, context, row.getString("title"), body, row.optLong("countdownToMillis")) }
                    .build()
                manager.notify(row.getInt("id"), notification)
                true
            } catch (error: Exception) {
                AlarmHealth.logEvent(context, "SOUND_CHANNEL ${row.optString("group")} $error")
                android.util.Log.e("QooutSpokenReminder", "Cannot post channel-sound reminder", error)
                false
            }
        }
        fun deliver(context: Context, row: JSONObject, remainingMs: Long) {
            val countdownTo = row.optLong("countdownToMillis")
            if (remainingMs <= 0 || countdownTo in 1..System.currentTimeMillis()) return
            // The iqama must sound with its replacement notification immediately,
            // even when Android refuses to start a background media service.
            // If the platform cannot post the channel sound, use the existing
            // foreground-service player as the fallback.
            if ((row.optString("group") == "iqama" || preferNotificationSound(context)) &&
                deliverAsNotificationSound(context, row, remainingMs)) return
            val title = row.getString("title")
            val body = row.getString("body")
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val destination = row.optString("payload", "prayer")
            val status = notification(context, title, body, destination, false, countdownTo, row.getInt("id"))
            if (!permitted(context)) return
            manager.notify(row.getInt("id"), status)
            val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL || audio.mode != AudioManager.MODE_NORMAL) return
            val sound = row.optString("soundAsset")
            if (sound !in soundAssets) return
            try {
                if (!hasSound(context, sound)) return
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
        "Fajr", "Dhuhr", "jumma", "Asr", "Maghrib", "Isha" -> 1
        else -> 2
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Always satisfy the foreground-service contract, including stop requests.
        if (!playing) {
            val id = intent?.getIntExtra("notificationId", 736000) ?: 736000
            startForeground(id, notification(this, intent?.getStringExtra("title") ?: "تذكير", intent?.getStringExtra("body") ?: "", intent?.getStringExtra("destination") ?: "prayer", true, intent?.getLongExtra("countdownTo", 0L) ?: 0L, id))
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
            val countdownTo = previous.getLongExtra("countdownTo", 0L)
            if (id != 736000 && permitted(this) && (countdownTo == 0L || countdownTo > System.currentTimeMillis())) {
                manager.notify(id, notification(this, previous.getStringExtra("title") ?: "تذكير", previous.getStringExtra("body") ?: "", previous.getStringExtra("destination") ?: "prayer", false, countdownTo, id))
            } else manager.cancel(id)
        }
        activeIntent = null
        if (Build.VERSION.SDK_INT >= 26) request?.let { audio.abandonAudioFocusRequest(it) }
        else audio.abandonAudioFocus(focus)
        request = null
        playing = false
    }
    private fun silenceDuringAdhan(intent: Intent): Boolean {
        if (intent.getStringExtra("sound") == "Iqama" ||
            !AdhanNotificationController.hasActiveLongAdhan(this)) return false
        AlarmHealth.logEvent(this,
            "ADHAN_OVERLAP id=${intent.getIntExtra("notificationId", -1)} action=queuedSoundSilenced")
        return true
    }

    private fun next() {
        cleanup()
        pending.removeAll {
            SystemClock.elapsedRealtime() >= it.intent.getLongExtra("expiresAt", 0L) ||
                it.intent.getLongExtra("countdownTo", 0L) in 1..System.currentTimeMillis() ||
                silenceDuringAdhan(it.intent)
        }
        if (!permitted(this) || audio.ringerMode != AudioManager.RINGER_MODE_NORMAL || audio.mode != AudioManager.MODE_NORMAL) pending.clear()
        val item = pending.minByOrNull { priority(it) }
        if (item == null) { stopSelf(); return }
        pending.remove(item)
        playing = true
        val token = generation
        val intent = item.intent
        activeIntent = intent
        try {
            startForeground(intent.getIntExtra("notificationId", 736000), notification(this, intent.getStringExtra("title") ?: "تذكير", intent.getStringExtra("body") ?: "", intent.getStringExtra("destination") ?: "prayer", true, intent.getLongExtra("countdownTo", 0L), intent.getIntExtra("notificationId", 736000)))
            val sound = intent.getStringExtra("sound") ?: ""
            require(sound in soundAssets)
            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
            val granted = if (Build.VERSION.SDK_INT >= 26) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).setAudioAttributes(attrs).setOnAudioFocusChangeListener(focus).build()
                request = req; audio.requestAudioFocus(req)
            } else audio.requestAudioFocus(focus, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            if (granted != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                AlarmHealth.logEvent(this, "REMINDER_FOCUS_DENIED id=${intent.getIntExtra("notificationId", -1)}")
                handler.post { if (generation == token) next() }
                return
            }
            // Asset extraction is off the main thread. Each request owns its file,
            // so an old copy can never overwrite a newer player's source.
            io.execute {
                var preparedFile: java.io.File? = null
                try {
                    val file = java.io.File.createTempFile("spoken_", ".mp3", cacheDir)
                    preparedFile = file
                    openSound(this@ReminderSoundService, sound).use { input -> file.outputStream().use { output -> input.copyTo(output) } }
                    handler.post {
                        if (generation != token || !playing) { file.delete(); return@post }
                        soundFile = file
                        if (SystemClock.elapsedRealtime() >= intent.getLongExtra("expiresAt", 0L)) {
                            next(); return@post
                        }
                        try {
                            val p = MediaPlayer(); player = p
                            p.setAudioAttributes(attrs)
                            p.setVolume(0.90f, 0.90f)
                            p.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                            p.setDataSource(file.absolutePath)
                            p.setOnPreparedListener {
                                if (generation == token && player === it) {
                                    if (!silenceDuringAdhan(intent) && permitted(this) && audio.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
                                        audio.mode == AudioManager.MODE_NORMAL &&
                                        SystemClock.elapsedRealtime() < intent.getLongExtra("expiresAt", 0L)) {
                                        try {
                                            it.start()
                                            AlarmHealth.logEvent(this, "REMINDER_PLAYER_STARTED id=${intent.getIntExtra("notificationId", -1)}")
                                        } catch (error: Exception) {
                                            AlarmHealth.logEvent(this, "REMINDER_PLAYER_ERROR $error")
                                            next()
                                        }
                                    } else next()
                                }
                            }
                            p.setOnCompletionListener { if (generation == token) next() }
                            p.setOnErrorListener { _, what, extra ->
                                if (generation == token) {
                                    AlarmHealth.logEvent(this, "REMINDER_PLAYER_ERROR id=${intent.getIntExtra("notificationId", -1)} what=$what extra=$extra")
                                    next()
                                }
                                true
                            }
                            p.prepareAsync()
                        } catch (error: Exception) {
                            AlarmHealth.logEvent(this, "REMINDER_PLAYER_ERROR stage=prepare id=${intent.getIntExtra("notificationId", -1)} error=$error")
                            android.util.Log.e("QooutSpokenReminder", "Cannot prepare sound", error)
                            if (generation == token) next()
                        }
                    }
                } catch (error: Exception) {
                    preparedFile?.delete()
                    AlarmHealth.logEvent(this, "REMINDER_PLAYER_ERROR stage=extract id=${intent.getIntExtra("notificationId", -1)} error=$error")
                    android.util.Log.e("QooutSpokenReminder", "Cannot extract sound", error)
                    handler.post { if (generation == token) next() }
                }
            }
            val timeout = Runnable { if (generation == token) next() }
            playbackTimeout = timeout
            handler.postDelayed(timeout, 120000)

        } catch (error: Exception) {
            AlarmHealth.logEvent(this, "REMINDER_PLAYER_ERROR stage=start id=${intent.getIntExtra("notificationId", -1)} error=$error")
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


// Android can let users swipe ongoing notifications on an unlocked device.
// Repost only the counter, silently, with its original deadline.
class PrayerCounterDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", -1)
        val until = intent.getLongExtra("until", 0L)
        if (id < 0 || until <= System.currentTimeMillis()) return
        val title = intent.getStringExtra("title") ?: return
        val body = intent.getStringExtra("body").orEmpty()
        val start = intent.getLongExtra("start", 0L)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (start > 0L) {
            if (prefs.getBoolean("flutter.notify_iqama_enabled", false)) {
                DhikrReminderScheduler.showPostAdhanElapsed(context, id, title, body, start, until)
            }
        } else if (prefs.getBoolean("flutter.notify_approach_enabled", false)) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(id, ReminderSoundService.notification(context, title, body, countdownTo = until, id = id))
        }
    }
}
