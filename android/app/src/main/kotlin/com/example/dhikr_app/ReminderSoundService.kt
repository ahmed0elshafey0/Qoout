package com.example.dhikr_app

import android.app.*
import android.content.*
import android.media.*
import android.os.*
import androidx.core.app.NotificationCompat
import org.json.JSONObject

/** Short bundled speech, with silent status and bounded background playback. */
class ReminderSoundService : Service() {
    companion object {
        private const val CHANNEL = "qoout_spoken_reminders_v1"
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
        fun notification(context: Context, title: String, body: String, destination: String = "prayer", playing: Boolean = false): Notification {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "التنبيهات الصوتية", NotificationManager.IMPORTANCE_LOW).apply {
                    setSound(null, null); enableVibration(false); lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                })
            val open = PendingIntent.getActivity(context, 736001 + destination.hashCode(), Intent(context, MainActivity::class.java).putExtra("qoout_notification_destination", destination), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val stop = PendingIntent.getService(context, 736002, Intent(context, ReminderSoundService::class.java).setAction("stop"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = NotificationCompat.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_stat_qoout)
                .setContentTitle(title).setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body)).setContentIntent(open)
                .setSilent(true).setSound(null).setDefaults(0).setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOnlyAlertOnce(true).setAutoCancel(!playing)
            if (playing) builder.addAction(android.R.drawable.ic_media_pause, "إيقاف", stop)
            return builder.build()
        }
        private fun permitted(context: Context): Boolean {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
            return Build.VERSION.SDK_INT < 26 || manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }
        fun deliver(context: Context, row: JSONObject, remainingMs: Long) {
            if (remainingMs <= 0) return
            val title = row.getString("title")
            val body = row.getString("body")
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val destination = row.optString("payload", "prayer")
            val status = notification(context, title, body, destination)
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
                    .putExtra("expiresAt", SystemClock.elapsedRealtime() + remainingMs)
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
            } catch (error: Exception) {
                android.util.Log.e("QooutSpokenReminder", "Cannot start sound: $sound", error)
                // The already posted silent reminder remains visible on failure.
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
    private val focus = AudioManager.OnAudioFocusChangeListener { change -> if (change < 0) { pending.clear(); stopSelf() } }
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
            startForeground(id, notification(this, intent?.getStringExtra("title") ?: "تذكير", intent?.getStringExtra("body") ?: "", intent?.getStringExtra("destination") ?: "prayer", true))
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
                manager.notify(id, notification(this, previous.getStringExtra("title") ?: "تذكير", previous.getStringExtra("body") ?: "", previous.getStringExtra("destination") ?: "prayer"))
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
        startForeground(intent.getIntExtra("notificationId", 736000), notification(this, intent.getStringExtra("title") ?: "تذكير", intent.getStringExtra("body") ?: "", intent.getStringExtra("destination") ?: "prayer", true))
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
