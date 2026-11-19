package com.example.dhikr_app

import android.Manifest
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
import java.util.Calendar
import java.util.concurrent.Executors

/** Daily update check, independent from the Adhan alarms and audio service. */
object QooutDailyUpdateScheduler {
    private const val TAG = "QooutDailyUpdate"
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

    fun scheduleNext(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, QooutDailyUpdateCheckReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val now = Calendar.getInstance()
        val nextRun = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 10)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= now.timeInMillis) add(Calendar.DAY_OF_YEAR, 1)
        }

        try {
            val exactAlarmAllowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                alarmManager.canScheduleExactAlarms()
            if (exactAlarmAllowed && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    nextRun.timeInMillis,
                    pendingIntent,
                )
            } else if (exactAlarmAllowed) {
                alarmManager.setExact(
                    AlarmManager.RTC_WAKEUP,
                    nextRun.timeInMillis,
                    pendingIntent,
                )
            } else {
                // If exact-alarm access is off, Android runs this after 10:00
                // when the system permits; battery saving may defer it.
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    nextRun.timeInMillis,
                    pendingIntent,
                )
            }
            Log.i(TAG, "Next daily update check scheduled for ${nextRun.time}")
        } catch (error: SecurityException) {
            Log.w(TAG, "Could not schedule the 10 AM update alarm", error)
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
    }

    fun checkInBackground(context: Context, pendingResult: PendingResult? = null) {
        // Re-arm immediately, so a slow network or failed request cannot cancel tomorrow's check.
        scheduleNext(context)
        executor.execute {
            try {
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
                    connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                } finally {
                    connection.disconnect()
                }

                val manifest = JSONObject(body)
                if (!manifest.optString("appName").equals("Qoout", ignoreCase = true)) {
                    throw IllegalArgumentException("Unexpected appName in update manifest")
                }
                val remoteCode = manifest.optLong("versionCode", 0L)
                val remoteVersion = manifest.optString("latestVersion", "")
                if (remoteCode <= 0L || remoteVersion.isBlank()) {
                    throw IllegalArgumentException("Invalid update version in manifest")
                }

                val installedCode = installedVersionCode(context)
                if (remoteCode <= installedCode) {
                    Log.i(TAG, "No update available. Installed=$installedCode remote=$remoteCode")
                    return@execute
                }

                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                if (prefs.getLong(LAST_NOTIFIED_VERSION, 0L) == remoteCode) {
                    Log.i(TAG, "Version $remoteVersion was already announced")
                    return@execute
                }

                if (showUpdateNotification(context, remoteVersion, manifest)) {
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

    private fun showUpdateNotification(context: Context, version: String, manifest: JSONObject): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            Log.i(TAG, "Notifications are disabled; the update will be checked again tomorrow")
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            Log.i(TAG, "POST_NOTIFICATIONS is not granted; the update will be checked again tomorrow")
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
                    description = "إشعار يومي عند توفر إصدار جديد من قُوت"
                },
            )
        }

        val notes = manifest.optJSONArray("releaseNotes")
        val detail = if (notes != null && notes.length() > 0) {
            notes.optString(0, "يتوفر إصدار جديد من قُوت.")
        } else {
            "يتوفر إصدار جديد من قُوت. اضغط لمعرفة التفاصيل وتنزيله."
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
            .setContentTitle("تحديث جديد متاح لقُوت · $version")
            .setContentText(detail)
            .setStyle(NotificationCompat.BigTextStyle().bigText("$detail\nاضغط لفتح مركز تحديثات قُوت وتنزيل النسخة الجديدة."))
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setTimeoutAfter(20 * 60_000L)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()

        return try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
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
        when (intent?.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> QooutDailyUpdateScheduler.scheduleNext(context.applicationContext)
        }
    }
}
