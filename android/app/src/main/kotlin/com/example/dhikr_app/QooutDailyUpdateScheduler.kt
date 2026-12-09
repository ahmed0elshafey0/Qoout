package com.example.dhikr_app

import android.Manifest
import android.app.DownloadManager
import android.net.Uri
import android.os.Environment
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.BroadcastReceiver.PendingResult
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.io.File
import java.util.concurrent.Executors

/** Daily update check, independent from the Adhan alarms and audio service. */
object QooutDailyUpdateScheduler {
    private const val TAG = "QooutDailyUpdate"
    private const val INTERVAL = 4 * 60 * 60_000L
    private const val READY_ID = 74012
    private const val REQUEST_CODE = 74010
    private const val CHANNEL_ID = "qoout_daily_update"
    private const val NOTIFICATION_ID = 74011
    private const val PREFS = "qoout_daily_update_check"
    private const val LAST_NOTIFIED_VERSION = "last_notified_version_code"

    private val MANIFEST_URL: String
        get() {
            val source = BuildConfig.QOOUT_UPDATE_MANIFEST_URL
            val id = Regex("/file/d/([^/]+)").find(source)?.groupValues?.get(1)
            return if (id != null) "https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t" else source
        }

    private val executor = Executors.newSingleThreadExecutor()

    private fun english(context: Context) = context.getSharedPreferences(
        "FlutterSharedPreferences", Context.MODE_PRIVATE
    ).getString("flutter.app_language", "ar") == "en"

    private fun apkUri(raw: String): Uri {
        val uri = Uri.parse(raw.trim())
        require(uri.scheme == "https" && !uri.host.isNullOrBlank())
        if (uri.host !in setOf("drive.google.com", "www.drive.google.com", "drive.usercontent.google.com")) return uri
        val id = uri.getQueryParameter("id") ?: Regex("/file/d/([^/]+)").find(uri.path.orEmpty())?.groupValues?.get(1) ?: return uri
        val builder = Uri.parse("https://drive.usercontent.google.com/download").buildUpon()
            .appendQueryParameter("id", id).appendQueryParameter("export", "download").appendQueryParameter("confirm", "t")
        uri.getQueryParameter("resourcekey")?.let { builder.appendQueryParameter("resourcekey", it) }
        return builder.build()
    }

    @Synchronized
    private fun enqueueIfEnabled(context: Context, code: Long, uri: Uri, hash: String) {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.qoout_auto_download_updates", false) ||
            prefs.getLong("flutter.qoout_cancelled_update_version", 0L) == code) return
        val manager = context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val oldId = prefs.getLong("flutter.qoout_update_download_manager_id", 0L)
        val oldCode = prefs.getLong("flutter.qoout_update_download_version_code", 0L)
        if (oldId != 0L && oldCode > installedVersionCode(context)) {
            if (oldId == -84L || oldCode > code) return
            if (oldCode == code && manager.query(DownloadManager.Query().setFilterById(oldId))?.use {
                it.moveToFirst() && it.getInt(it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)) != DownloadManager.STATUS_FAILED
            } == true) return
            manager.remove(oldId)
        }
        val name = "Qoout_${code}.apk"
        val directory = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: return
        val target = File(directory, name)
        if (target.exists() && !target.delete()) return
        val request = DownloadManager.Request(uri)
            .setTitle(if (english(context)) "Qoout update" else "تحديث قُوت")
            .setDescription(name)
            .setMimeType("application/vnd.android.package-archive")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
            .setAllowedOverRoaming(false)
            .setDestinationInExternalFilesDir(context, Environment.DIRECTORY_DOWNLOADS, name)
        val durable = File(context.filesDir, "qoout_updates/$name")
        if (durable.exists() && !durable.delete()) return
        val id = manager.enqueue(request)
        prefs.edit().putLong("flutter.qoout_update_download_manager_id", id)
            .putLong("flutter.qoout_update_download_version_code", code)
            .putString("flutter.qoout_update_download_file_path", File(context.filesDir, "qoout_updates/$name").absolutePath)
            .putString("flutter.qoout_download_expected_sha256", hash).apply()
    }

    fun scheduleNext(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, QooutDailyUpdateCheckReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val now = System.currentTimeMillis()
        val schedule = context.getSharedPreferences("qoout_update_alarm", Context.MODE_PRIVATE)
        val saved = schedule.getLong("due", 0)
        val nextRun = if (saved > 0) saved.coerceIn(now, now + INTERVAL) else now + INTERVAL

        try {
            // A network update check may wait for a maintenance window. Reserve
            // idle-allowed delivery opportunities for user-facing reminders.
            AlarmHealth.register(context, "update", nextRun) {
                alarmManager.setInexactRepeating(AlarmManager.RTC_WAKEUP, nextRun, INTERVAL, pendingIntent)
                "inexactRepeating"
            }
            context.getSharedPreferences("qoout_update_alarm", Context.MODE_PRIVATE).edit()
                .putLong("due", nextRun).apply()
            Log.i(TAG, "Next daily update check scheduled for $nextRun")
        } catch (error: RuntimeException) {
            AlarmHealth.logEvent(context, "UPDATE_ALARM registration failed: $error")
            Log.w(TAG, "Could not schedule the four-hour update alarm", error)
        }
    }

    fun cancel(context: Context) {
        val intent = Intent(context, QooutDailyUpdateCheckReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        ) ?: return
        (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pendingIntent)
        pendingIntent.cancel()
        context.getSharedPreferences("qoout_update_alarm", Context.MODE_PRIVATE).edit().remove("due").apply()
    }

    fun checkInBackground(context: Context, pendingResult: PendingResult? = null) {
        context.getSharedPreferences("qoout_update_alarm", Context.MODE_PRIVATE).edit()
            .putLong("due", System.currentTimeMillis() + INTERVAL).apply()
        executor.execute {
            try {
                val readyCode = remindDownloaded(context)
                val connection = URL(MANIFEST_URL).openConnection() as HttpURLConnection
                connection.connectTimeout = 3_500
                connection.readTimeout = 4_500
                connection.instanceFollowRedirects = true
                connection.setRequestProperty("Cache-Control", "no-cache, no-store, max-age=0")
                connection.setRequestProperty("Pragma", "no-cache")
                connection.setRequestProperty("User-Agent", "Qoout-DailyUpdateCheck/1.0")

                val body = try {
                    val status = connection.responseCode
                    if (status !in 200..299) {
                        throw IllegalStateException("Update manifest request returned HTTP $status")
                    }
                    connection.inputStream.use { input ->
                        val bytes = java.io.ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            require(bytes.size() + count <= 512 * 1024)
                            bytes.write(buffer, 0, count)
                        }
                        bytes.toString("UTF-8")
                    }
                } finally {
                    connection.disconnect()
                }

                val manifest = JSONObject(body)
                if (!manifest.optString("appName").equals("Qoout", ignoreCase = true)) {
                    throw IllegalArgumentException("Unexpected appName in update manifest")
                }
                val remoteCode = manifest.opt("versionCode").toString().trim().toLongOrNull() ?: 0L
                val remoteVersion = manifest.optString("latestVersion", "")
                if (remoteCode <= 0L || remoteVersion.isBlank()) {
                    throw IllegalArgumentException("Invalid update version in manifest")
                }

                require(manifest.opt("latestVersion") is String && remoteVersion.isNotBlank())
                require(manifest.opt("releaseDate") is String && manifest.getString("releaseDate").isNotBlank())
                require(manifest.optJSONArray("releaseNotes") != null)
                val hash = manifest.getString("apkSha256").trim().lowercase()
                require(hash.matches(Regex("[a-f0-9]{64}")))
                val uri = apkUri(manifest.getString("apkUrl"))
                val installedCode = installedVersionCode(context)
                if (remoteCode <= installedCode || remoteCode == readyCode) {
                    Log.i(TAG, "No update available. Installed=$installedCode remote=$remoteCode")
                    return@execute
                }

                runCatching { enqueueIfEnabled(context, remoteCode, uri, hash) }.onFailure { Log.w(TAG, "Auto-download deferred", it) }
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                if (prefs.getLong(LAST_NOTIFIED_VERSION, 0L) == remoteCode) {
                    Log.i(TAG, "Version $remoteVersion was already announced")
                    return@execute
                }

                if (showUpdateNotification(context, if (english(context)) "Qoout update available · $remoteVersion" else "تحديث جديد متاح لقُوت · $remoteVersion",
                        manifest.optJSONArray("releaseNotes")?.optString(0).orEmpty() +
                            (if (english(context)) "\nOpen Qoout Updates to download." else "\nاضغط لفتح تحديثات قُوت وتنزيل النسخة الجديدة."), NOTIFICATION_ID)) {
                    prefs.edit().putLong(LAST_NOTIFIED_VERSION, remoteCode).apply()
                }
            } catch (error: Exception) {
                Log.w(TAG, "Daily update check failed; next attempt remains scheduled", error)
            } finally {
                pendingResult?.finish()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun installedVersionCode(context: Context): Long {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            context.packageManager.getPackageInfo(context.packageName, 0)
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()
    }

    @JvmStatic
    fun clearDownloadedNotice(context: Context) {
        NotificationManagerCompat.from(context).cancel(READY_ID)
    }

    fun clearUpdateNotices(context: Context) {
        clearDownloadedNotice(context)
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
        NotificationManagerCompat.from(context).cancel(99001)
    }

    @Suppress("DEPRECATION")
    private fun announceFile(context: Context, file: File): Long {
        if (!file.isFile) return 0
        val info = context.packageManager.getPackageArchiveInfo(file.absolutePath, 0) ?: return 0
        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        if (info.packageName != context.packageName || code <= installedVersionCode(context)) return 0
        val settings = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val expected = settings.getString("flutter.qoout_download_expected_sha256", null) ?: return 0
        if (!matchesHash(file, expected)) return 0
        showUpdateNotification(context, if (english(context)) "Qoout update downloaded" else "تم تنزيل تحديث قُوت ${info.versionName.orEmpty()}",
            if (english(context)) "Tap to install the downloaded update." else "التحديث موجود على جهازك ولم يُثبّت بعد. اضغط لفتح تحديثات قُوت وإكمال التثبيت.", READY_ID)
        return code
    }

    @JvmStatic
    fun matchesHash(file: File, expected: String): Boolean {
        val digest = java.security.MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }.equals(expected, ignoreCase = true)
    }

    @JvmStatic
    fun downloadCompleted(context: Context, file: File) {
        try {
            if (announceFile(context, file) > 0) {
                NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
                NotificationManagerCompat.from(context).cancel(99001)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not show download reminder", error)
        }
    }

    private fun remindDownloaded(context: Context): Long {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val code = prefs.getLong("flutter.qoout_update_download_version_code", 0)
        val id = prefs.getLong("flutter.qoout_update_download_manager_id", 0)
        if (code > installedVersionCode(context)) {
            val file = if (id == -84L) {
                if (UpdateDownloadService.snapshot(context)["status"] != "SUCCESSFUL") return 0
                UpdateDownloadService.file(context)
            } else File(context.filesDir, "qoout_updates/Qoout_${code}.apk")
            val found = announceFile(context, file)
            if (found > 0) return found
        }
        clearDownloadedNotice(context)
        return 0
    }

    private fun showUpdateNotification(context: Context, title: String, detail: String, id: Int): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            Log.i(TAG, "Notifications are disabled; the update will be checked again in the next cycle")
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            Log.i(TAG, "POST_NOTIFICATIONS is not granted; the update will be checked again in the next cycle")
            return false
        }

        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "تحديثات قُوت",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "تنبيهات توفر التحديثات وتذكيرات تثبيتها"
                },
            )
            if (manager.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }

        val openUpdates = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("qoout_notification_destination", "app_update")
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            openUpdates,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_qoout)
            .setContentTitle(title)
            .setContentText(detail)
            .setStyle(NotificationCompat.BigTextStyle().bigText(detail))
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()

        return try {
            NotificationManagerCompat.from(context).notify(id, notification)
            true
        } catch (error: SecurityException) {
            Log.w(TAG, "Notifications are not permitted for this installation", error)
            false
        }
    }
}

class QooutDailyUpdateCheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        // Keep the receiver alive while the network check runs on its worker thread.
        val pendingResult = goAsync()
        QooutDailyUpdateScheduler.checkInBackground(context.applicationContext, pendingResult)
    }
}

class QooutDailyUpdateBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            QooutDailyUpdateScheduler.clearUpdateNotices(context)
        }
        when (intent?.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> QooutDailyUpdateScheduler.scheduleNext(context.applicationContext)
        }
    }
}
