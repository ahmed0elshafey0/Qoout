package com.example.dhikr_app

import androidx.core.content.FileProvider
import androidx.core.app.NotificationManagerCompat

import android.content.Context
import android.content.ClipData
import android.content.Intent
import android.app.ActivityManager
import android.app.DownloadManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import java.io.File
import java.io.FileOutputStream
import java.io.FileInputStream
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.os.Vibrator
import android.os.VibrationEffect
import android.os.VibratorManager
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val ADHAN_CHANNEL = "com.qoout/adhan_audio"
        private const val PROFILE_CHANNEL = "com.qoout/profile"
        private const val SHARE_CHANNEL = "com.qoout/share"
        private const val BACKGROUND_CHANNEL = "com.qoout/background"
        private const val HAPTICS_CHANNEL = "com.qoout/haptics"
        private const val NOTIFICATION_NAVIGATION_CHANNEL = "com.qoout/notification_navigation"
        private const val APP_UPDATE_CHANNEL = "com.qoout/app_update"
        private const val HOME_WIDGET_CHANNEL = "com.qoout/home_widgets"
        private const val NOTIFICATION_DESTINATION_EXTRA = "qoout_notification_destination"
        private const val PROFILE_PICK_REQUEST = 9281
    }

    private var contentTransfer: ContentTransferBridge? = null
    private var pendingMushafPick: MethodChannel.Result? = null
    private var pendingProfilePickResult: MethodChannel.Result? = null


    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        QooutSplash.install(this)
        runCatching { QooutLocalAudio.schedule(this) }.onFailure {
            android.util.Log.w("QooutAudio", "Could not schedule audio download", it)
        }
        QooutLauncherIcon.restoreGreen(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private val autostartSettings by lazy { AutostartSettings(this) }
    private val scheduleBridge by lazy { ScheduleBridge(applicationContext) }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        scheduleBridge.close()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qoout/splash")
            .setMethodCallHandler { call, result ->
                if (call.method != "updateSplashTheme") result.notImplemented()
                else try {
                    QooutSplash.saveColors(
                        this,
                        requireNotNull(call.argument<Number>("lightColor")).toInt(),
                        requireNotNull(call.argument<Number>("darkColor")).toInt(),
                        call.argument<Boolean>("dark") == true,
                        call.argument<Boolean>("initial") == true,
                        call.argument<Boolean>("followSystem") ?: true,
                    )
                    call.argument<Number>("widgetAccent")?.toInt()?.let { accent ->
                        val hadithBadgeBackground = requireNotNull(
                            call.argument<Number>("hadithBadgeBackground")
                        ).toInt()
                        QooutWidgetStore.updateAppearance(this, accent, hadithBadgeBackground)
                    }
                    result.success(null)
                } catch (error: Exception) { result.error("SPLASH_THEME", error.message, null) }
            }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            for (channel in notifications.notificationChannels) {
                channel.lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                notifications.createNotificationChannel(channel)
            }
        }
        val recordings = QuranAudioDownloads(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        val transfer = ContentTransferBridge(this, recordings)
        contentTransfer = transfer
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qoout/content_transfer")
            .setMethodCallHandler { call, result -> transfer.handle(call, result) }
        // Daily update discovery runs in its own native receiver; it does not touch Adhan scheduling.
        QooutDailyUpdateScheduler.scheduleNext(this)
        val adhanChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ADHAN_CHANNEL)
        AdhanNotificationController.previewCompletedCallback = {
            runOnUiThread { adhanChannel.invokeMethod("previewCompleted", null) }
        }
        AdhanNotificationController.previewFailedCallback = { message ->
            runOnUiThread { adhanChannel.invokeMethod("previewFailed", message) }
        }
        adhanChannel.setMethodCallHandler { call, result ->
                if (scheduleBridge.handle(call, result)) return@setMethodCallHandler
                try {
                    when (call.method) {
                        "getAvailableAdhanVoices" -> {
                            result.success(AdhanRawResources.voices.toList() + CustomAdhanStore.list(this).map { it.getValue("key") })
                        }
                        "previewAdhan" -> {
                            val voice = call.argument<String>("voice")
                                ?: throw IllegalArgumentException("Missing adhan voice")
                            val prayer = call.argument<String>("prayer") ?: ""
                            AdhanNotificationController.showPreview(this, voice, prayer)
                            result.success(null)
                        }
                        "stopAdhanPreview" -> {
                            AdhanNotificationController.stopPreview(this)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("QOOUT_ADHAN_ERROR", error.message ?: "Adhan operation failed", null)
                }
            }

        val notificationNavigationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATION_NAVIGATION_CHANNEL,
        )
        notificationNavigationChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumeDestination" -> {
                    val destination = intent?.getStringExtra(NOTIFICATION_DESTINATION_EXTRA)
                    intent?.removeExtra(NOTIFICATION_DESTINATION_EXTRA)
                    result.success(destination)
                }
                else -> result.notImplemented()
            }
        }

        val appUpdateChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_UPDATE_CHANNEL)
        appUpdateChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getUpdateCacheDirectory" -> {
                        val updateDirectory = File(cacheDir, "qoout_updates")
                        if (!updateDirectory.exists() && !updateDirectory.mkdirs()) {
                            throw IllegalStateException("Could not create the update cache directory")
                        }
                        result.success(updateDirectory.absolutePath)
                    }
                    "controlledUpdate" -> {
                        val action = call.argument<String>("action") ?: "pause"
                        val url = call.argument<String>("url")
                        if (action == "cancel" || action == "pause") {
                            UpdateDownloadService.stopTransfer(this, action == "cancel") { result.success(null) }
                        } else {
                            UpdateDownloadService.control(this, action, url)
                            result.success(mapOf("downloadId" to -84, "filePath" to UpdateDownloadService.file(this).absolutePath))
                        }
                    }
                    "controlledUpdateSnapshot" -> result.success(UpdateDownloadService.snapshot(this))
                    "enqueueBackgroundApkDownload" -> {
                        val url = call.argument<String>("url")?.trim()
                            ?: throw IllegalArgumentException("Missing update APK URL")
                        val uri = Uri.parse(url)
                        if (uri.scheme != "https") {
                            throw IllegalArgumentException("Only HTTPS update URLs are accepted")
                        }
                        val fileName = call.argument<String>("fileName")?.trim()
                            ?: throw IllegalArgumentException("Missing update APK file name")
                        if (!fileName.matches(Regex("Qoout_[0-9]+\\.apk"))) {
                            throw IllegalArgumentException("Invalid update APK file name")
                        }
                        val downloadDirectory = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                            ?: throw IllegalStateException("Android update download storage is unavailable")
                        if (!downloadDirectory.exists() && !downloadDirectory.mkdirs()) {
                            throw IllegalStateException("Could not create the update download directory")
                        }
                        val targetFile = File(downloadDirectory, fileName)
                        if (targetFile.exists() && !targetFile.delete()) {
                            throw IllegalStateException("Could not replace an older temporary update APK")
                        }

                        val title = call.argument<String>("title") ?: "تحديث قُوت"
                        val description = call.argument<String>("description")
                            ?: "يستمر تنزيل التحديث في الخلفية."
                        val request = DownloadManager.Request(uri).apply {
                            setTitle(title)
                            // Keep a recognizable filename token in the completion notification
                            // metadata so the receiver can persist the APK if the UI is closed.
                            setDescription("$description ($fileName)")
                            setMimeType("application/vnd.android.package-archive")
                            setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                            setAllowedOverMetered(true)
                            setAllowedOverRoaming(false)
                            setDestinationInExternalFilesDir(
                                this@MainActivity,
                                Environment.DIRECTORY_DOWNLOADS,
                                fileName,
                            )
                        }
                        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        val downloadId = manager.enqueue(request)
                        result.success(mapOf(
                            "downloadId" to downloadId,
                            "filePath" to targetFile.absolutePath,
                        ))
                    }
                    "queryBackgroundApkDownload" -> {
                        val downloadId = call.argument<Number>("downloadId")?.toLong()
                            ?: throw IllegalArgumentException("Missing DownloadManager ID")
                        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        val versionCode = call.argument<Number>("versionCode")?.toLong()
                            ?: throw IllegalArgumentException("Missing update versionCode")
                        val durableFile = File(filesDir, "qoout_updates/Qoout_${versionCode}.apk")
                        val cursor = manager.query(DownloadManager.Query().setFilterById(downloadId))
                        if (cursor == null || !cursor.moveToFirst()) {
                            cursor?.close()
                            result.success(mapOf(
                                "status" to if (durableFile.isFile && durableFile.length() >= 4L) "SUCCESSFUL" else "NOT_FOUND",
                                "filePath" to if (durableFile.isFile) durableFile.absolutePath else null,
                            ))
                        } else {
                            cursor.use {
                                val statusIndex = it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)
                                val statusCode = it.getInt(statusIndex)
                                val status = when (statusCode) {
                                    DownloadManager.STATUS_PENDING -> "PENDING"
                                    DownloadManager.STATUS_RUNNING -> "RUNNING"
                                    DownloadManager.STATUS_PAUSED -> "PAUSED"
                                    DownloadManager.STATUS_SUCCESSFUL -> "SUCCESSFUL"
                                    DownloadManager.STATUS_FAILED -> "FAILED"
                                    else -> "UNKNOWN"
                                }
                                val downloaded = it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
                                val total = it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
                                val reasonIndex = it.getColumnIndex(DownloadManager.COLUMN_REASON)
                                val reason = if (reasonIndex >= 0 && !it.isNull(reasonIndex)) it.getInt(reasonIndex) else 0
                                if (status == "SUCCESSFUL") {
                                    Thread {
                                        try {
                                            val file = UpdateDownloadCompletedReceiver.persistApk(manager, downloadId, durableFile)
                                            runOnUiThread { result.success(mapOf("status" to status, "bytesDownloaded" to downloaded,
                                                "totalBytes" to total, "reason" to reason, "filePath" to file.absolutePath)) }
                                        } catch (error: Exception) {
                                            runOnUiThread { result.error("UPDATE_COPY", error.message, null) }
                                        }
                                    }.start()
                                    return@use
                                }
                                result.success(mapOf(
                                    "status" to status,
                                    "bytesDownloaded" to downloaded,
                                    "totalBytes" to total,
                                    "reason" to reason,
                                ))
                            }
                        }
                    }
                    "removeBackgroundApkDownload" -> {
                        val downloadId = call.argument<Number>("downloadId")?.toLong()
                            ?: throw IllegalArgumentException("Missing DownloadManager ID")
                        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        result.success(manager.remove(downloadId))
                    }
                    "canInstallPackages" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else true
                        result.success(allowed)
                    }
                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val settingsIntent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(settingsIntent)
                        } else {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        result.success(null)
                    }
                    "installApk" -> {
                        val filePath = call.argument<String>("filePath")
                            ?: throw IllegalArgumentException("Missing APK file path")
                        val expectedVersionCode = call.argument<Int>("versionCode")
                            ?: throw IllegalArgumentException("Missing expected APK versionCode")
                        val apkFile = File(filePath)
                        if (!apkFile.isFile || apkFile.length() < 4L) {
                            throw IllegalArgumentException("The downloaded APK file was not found or is incomplete")
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        @Suppress("DEPRECATION")
                        val archiveInfo = packageManager.getPackageArchiveInfo(apkFile.absolutePath, 0)
                            ?: throw SecurityException("Android could not read the downloaded APK package metadata")
                        if (archiveInfo.packageName != packageName) {
                            throw SecurityException("The APK does not belong to the installed Qoout package")
                        }
                        @Suppress("DEPRECATION")
                        val installedInfo = packageManager.getPackageInfo(packageName, 0)
                        val archiveCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            archiveInfo.longVersionCode
                        } else archiveInfo.versionCode.toLong()
                        val installedCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            installedInfo.longVersionCode
                        } else installedInfo.versionCode.toLong()
                        if (archiveCode != expectedVersionCode.toLong() || archiveCode <= installedCode) {
                            throw SecurityException("The APK versionCode does not match the update manifest or is not newer than the installed app")
                        }
                        val apkUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.qooutfiles",
                            apkFile,
                        )
                        val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                            setDataAndType(apkUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            putExtra(Intent.EXTRA_RETURN_RESULT, true)
                        }
                        startActivity(installIntent)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                android.util.Log.e("QooutUpdater", "Update installer request failed", error)
                result.error("QOOUT_UPDATE_INSTALL_ERROR", error.message ?: "Could not start Android installer", null)
            }
        }

        val hapticsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HAPTICS_CHANNEL)
        hapticsChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pulse" -> {
                    val event = call.argument<String>("event").orEmpty()
                    runOnUiThread {
                        try {
                            result.success(performQooutHaptic(event))
                        } catch (error: Exception) {
                            android.util.Log.e("QooutHaptics", "Native haptic request failed", error)
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        val backgroundChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKGROUND_CHANNEL)
        backgroundChannel.setMethodCallHandler { call, result ->
            if (call.method != "getDeviceInfo" && scheduleBridge.handle(call, result)) return@setMethodCallHandler
            try {
                when (call.method) {
                    "getAudioPackStatus" -> result.success(QooutLocalAudio.status(this))
                    "requestAudioPack" -> {
                        check(QooutLocalAudio.schedule(this, manual = true)) { "Could not schedule audio download" }
                        result.success(null)
                    }
                    "getRecordedSoundPath" -> {
                        val key = requireNotNull(call.argument<String>("sound"))
                        result.success(ReminderSoundService.savedSound(this, key)?.absolutePath)
                    }
                    "getNotificationSoundUri" -> {
                        result.success(android.media.RingtoneManager.getActualDefaultRingtoneUri(this, android.media.RingtoneManager.TYPE_NOTIFICATION)?.toString())
                    }
                    "listCustomAdhan" -> result.success(CustomAdhanStore.list(this))
                    "importCustomAdhan" -> CustomAdhanStore.pick(this, result)
                    "deleteCustomAdhan" -> { CustomAdhanStore.delete(this, call.argument<String>("key") ?: ""); result.success(null) }
                    "getDeviceInfo" -> {
                        result.success(mapOf(
                            "manufacturer" to Build.MANUFACTURER,
                            "brand" to Build.BRAND,
                            "model" to Build.MODEL,
                            "systemVersion" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                            "timezoneId" to java.util.TimeZone.getDefault().id,
                        ))
                    }
                    "getBackgroundStatus", "getSettingsPermissionStatus" -> {
                        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val notificationsEnabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            notificationManager.areNotificationsEnabled()
                        } else true
                        val exactAlarmsAllowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            alarmManager.canScheduleExactAlarms()
                        } else true
                        val batteryOptimizationExempt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            powerManager.isIgnoringBatteryOptimizations(packageName)
                        } else true
                        val backgroundRestricted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            activityManager.isBackgroundRestricted
                        } else false
                        if (call.method == "getSettingsPermissionStatus") {
                            result.success(mapOf(
                                "notificationsEnabled" to notificationsEnabled,
                                "exactAlarmsAllowed" to exactAlarmsAllowed,
                                "batteryOptimizationExempt" to batteryOptimizationExempt,
                                "backgroundRestricted" to backgroundRestricted,
                                "adhanSoundIssues" to AdhanNotificationController.notificationSoundIssues(this),
                            ))
                            return@setMethodCallHandler
                        }
                        val scheduler = getSystemService(Context.JOB_SCHEDULER_SERVICE) as android.app.job.JobScheduler
                        val jobs = scheduler.allPendingJobs.filter { it.id in 731220..731222 }
                        val reasons = if (Build.VERSION.SDK_INT >= 36) jobs.associate {
                            it.id.toString() to runCatching { scheduler.getPendingJobReasons(it.id).map { code ->
                                ScheduleRefreshService.reasonName(android.app.job.JobScheduler::class.java, "PENDING_JOB_REASON_", code)
                            } }.getOrDefault(emptyList())
                        } else emptyMap()
                        result.success(AlarmHealth.snapshot(this) + mapOf(
                            "notificationsEnabled" to notificationsEnabled,
                            "exactAlarmsAllowed" to exactAlarmsAllowed,
                            "batteryOptimizationExempt" to batteryOptimizationExempt,
                            "backgroundRestricted" to backgroundRestricted,
                            "manufacturer" to Build.MANUFACTURER,
                            "autostartSettingsAvailable" to autostartSettings.isAvailable(),
                            "deviceIdleMode" to (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) powerManager.isDeviceIdleMode else false),
                            "powerSaveMode" to powerManager.isPowerSaveMode,
                            "osVersion" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                            "pendingRefreshJobs" to jobs.count { it.service.className == ScheduleRefreshService::class.java.name },
                            "androidPendingJobReasonsById" to reasons,
                        ))
                    }
                    "requestIgnoreBatteryOptimization" -> {
                        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                            !powerManager.isIgnoringBatteryOptimizations(packageName)) {
                            try {
                                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = Uri.parse("package:$packageName")
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                })
                            } catch (_: Exception) {
                                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            }
                        }
                        result.success(null)
                    }
                    "openAutostartSettings" -> result.success(autostartSettings.open())
                    "openAppBatterySettings" -> {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.parse("package:$packageName")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "openBatteryOptimizationSettings" -> {
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        } else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.parse("package:$packageName")
                        }
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    "openExactAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        } else {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            })
                        }
                        result.success(null)
                    }
                    "openAdhanChannelSettings" -> {
                        val channelId = requireNotNull(call.argument<String>("channelId"))
                        require(channelId.startsWith("qoout_adhan_long_v5_") || channelId.startsWith("qoout_adhan_long_v6_"))
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startActivity(Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                .putExtra(Settings.EXTRA_CHANNEL_ID, channelId))
                        }
                        result.success(null)
                    }
                    "openNotificationSettings" -> {
                        val intent = Intent("android.settings.APP_NOTIFICATION_SETTINGS").apply {
                            putExtra("android.provider.extra.APP_PACKAGE", packageName)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "quranMediaNotificationsEnabled" -> {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        var enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val channelId = "com.qoout.quran_audio_silent_v2"
                            var channel = manager.getNotificationChannel(channelId)
                            if (channel == null) {
                                val previous = manager.getNotificationChannel("com.qoout.quran_audio")
                                val importance = if (previous?.importance == NotificationManager.IMPORTANCE_NONE)
                                    NotificationManager.IMPORTANCE_NONE else NotificationManager.IMPORTANCE_LOW
                                channel = android.app.NotificationChannel(channelId, "تلاوة القرآن الكريم", importance).apply {
                                    description = "أدوات تشغيل تلاوة القرآن في الإشعارات وشاشة القفل"
                                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                                    setShowBadge(true)
                                    setSound(null, null)
                                    enableVibration(false)
                                    enableLights(false)
                                }
                                manager.createNotificationChannel(channel)
                            }
                            enabled = enabled && channel.importance != NotificationManager.IMPORTANCE_NONE
                        }
                        result.success(enabled)
                    }
                    "openQuranNotificationSettings" -> {
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                putExtra(Settings.EXTRA_CHANNEL_ID, "com.qoout.quran_audio_silent_v2")
                            }
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply { data = Uri.parse("package:$packageName") }
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("QOOUT_SETTINGS_ERROR", error.message ?: "Could not open Android settings", null)
            }
        }

        val shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
        shareChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "shareApk" -> ApkShare.share(this, result)
                "shareText" -> {
                    val text = call.argument<String>("text")?.trim().orEmpty()
                    val title = call.argument<String>("title")?.trim().orEmpty()
                        .ifBlank { getString(R.string.app_name) }
                    if (text.isEmpty()) {
                        result.error("SHARE_EMPTY_TEXT", "There is no text to share", null)
                    } else {
                        try {
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, text)
                            }
                            startActivity(Intent.createChooser(sendIntent, title))
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("SHARE_FAILED", error.message ?: "Could not open the Android share sheet", null)
                        }
                    }
                }
                "shareImage" -> {
                    val path = call.argument<String>("path")?.trim().orEmpty()
                    val title = call.argument<String>("title")?.trim().orEmpty()
                        .ifBlank { getString(R.string.app_name) }
                    val text = call.argument<String>("text")?.trim().orEmpty()
                    if (path.isEmpty()) {
                        result.error("SHARE_IMAGE_EMPTY_PATH", "There is no image path to share", null)
                    } else {
                        try {
                            val imageFile = File(path)
                            if (!imageFile.exists() || !imageFile.isFile) {
                                throw IllegalArgumentException("Share image does not exist")
                            }
                            val imageUri = FileProvider.getUriForFile(
                                this,
                                "$packageName.qooutfiles",
                                imageFile,
                            )
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "image/png"
                                putExtra(Intent.EXTRA_STREAM, imageUri)
                                if (text.isNotEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                                clipData = ClipData.newUri(contentResolver, title, imageUri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(sendIntent, title))
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("SHARE_IMAGE_FAILED", error.message ?: "Could not share image", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        val homeWidgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HOME_WIDGET_CHANNEL)
        homeWidgetChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "refreshPrayerTimes" -> {
                        QooutPrayerTimesWidgetProvider.refresh(this)
                        result.success(null)
                    }
                    "refreshNumberFormatting" -> {
                        QooutPrayerTimesWidgetProvider.refresh(this)
                        QooutNextPrayerWidgetProvider.refresh(this)
                        QooutDateWidgetProvider.refresh(this)
                        QooutWidgetStore.refreshAll(this)
                        result.success(null)
                    }
                    "updateDailyHadith" -> {
                        val values = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        val keyMap = mapOf(
                            "text" to "hadith_text",
                            "explanation" to "hadith_explanation",
                            "reference" to "hadith_reference",
                            "grade" to "hadith_grade",
                        )
                        val safeValues = values.entries.mapNotNull { entry ->
                            val inputKey = entry.key.toString()
                            keyMap[inputKey]?.let { it to entry.value }
                        }.toMap()
                        QooutWidgetStore.update(this, safeValues)
                        result.success(true)
                    }
                    "refreshAll" -> {
                        QooutWidgetStore.refreshAll(this)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("QOOUT_WIDGET_ERROR", error.message ?: "Could not update home-screen widgets", null)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qoout/mushaf_import")
            .setMethodCallHandler { call, result ->
                if (call.method != "pickApk") result.notImplemented()
                else if (pendingMushafPick != null) result.error("BUSY", "Picker already open", null)
                else {
                    pendingMushafPick = result
                    try {
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }, 9282)
                    } catch (error: Exception) {
                        pendingMushafPick = null
                        result.error("PICK", error.message, null)
                    }
                }
            }
        val profileChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PROFILE_CHANNEL)
        profileChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pickProfileImage" -> {
                    if (pendingProfilePickResult != null) {
                        result.error("PROFILE_PICK_BUSY", "An image selection is already in progress", null)
                    } else {
                        pendingProfilePickResult = result
                        try {
                            val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "image/*"
                            }
                            startActivityForResult(picker, PROFILE_PICK_REQUEST)
                        } catch (error: Exception) {
                            pendingProfilePickResult = null
                            result.error("PROFILE_PICK_FAILED", error.message ?: "Could not open photo picker", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated by Android, but kept for compatibility with the current FlutterActivity result flow")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (CustomAdhanStore.receive(this, requestCode, resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
        if (contentTransfer?.receive(requestCode, resultCode, data) == true) return
        if (requestCode == 9282) {
            val callback = pendingMushafPick ?: return
            pendingMushafPick = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) {
                callback.success(null)
                return
            }
            Thread {
                var temp: File? = null
                try {
                    val file = File.createTempFile("mushaf-import-", ".apk", cacheDir)
                    temp = file
                    requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                        file.outputStream().use { output -> input.copyTo(output) }
                    }
                    runOnUiThread { callback.success(file.absolutePath) }
                } catch (error: Exception) {
                    temp?.delete()
                    runOnUiThread { callback.error("COPY", error.message, null) }
                }
            }.start()
            return
        }
        if (requestCode != PROFILE_PICK_REQUEST) return
        val callback = pendingProfilePickResult
        pendingProfilePickResult = null
        if (callback == null) return
        val selectedUri = data?.data
        if (resultCode != RESULT_OK || selectedUri == null) {
            callback.success(null)
            return
        }
        try {
            val saved = saveProfileImage(selectedUri)
            callback.success(saved.absolutePath)
        } catch (error: Exception) {
            callback.error("PROFILE_IMAGE_SAVE_FAILED", error.message ?: "Could not save selected image", null)
        }
    }

    /** Copies the selected content URI into app-private storage and downsizes it.
     * No broad gallery/storage permission is requested from the user.
     */
    private fun saveProfileImage(uri: Uri): File {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        contentResolver.openInputStream(uri).use { input ->
            val stream = requireNotNull(input) { "Could not read selected image" }
            BitmapFactory.decodeStream(stream, null, bounds)
        }
        require(bounds.outWidth > 0 && bounds.outHeight > 0) { "Selected file is not a valid image" }

        val maxDimension = 900
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxDimension) {
            sample *= 2
        }
        val options = BitmapFactory.Options().apply { inSampleSize = sample.coerceAtLeast(1) }
        val bitmap = contentResolver.openInputStream(uri).use { input ->
            val stream = requireNotNull(input) { "Could not read selected image" }
            BitmapFactory.decodeStream(stream, null, options)
        } ?: throw IllegalArgumentException("Could not decode selected image")

        val scale = minOf(1f, maxDimension.toFloat() / maxOf(bitmap.width, bitmap.height))
        val outputBitmap = if (scale < 1f) {
            Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt().coerceAtLeast(1), (bitmap.height * scale).toInt().coerceAtLeast(1), true)
        } else bitmap
        val folder = File(filesDir, "profile").apply { if (!exists()) mkdirs() }
        val output = File(folder, "qoout_profile_${System.currentTimeMillis()}.jpg")
        FileOutputStream(output).use { stream ->
            if (!outputBitmap.compress(Bitmap.CompressFormat.JPEG, 88, stream)) {
                throw IllegalStateException("Could not encode profile image")
            }
            stream.flush()
        }
        if (outputBitmap !== bitmap) outputBitmap.recycle()
        bitmap.recycle()
        return output
    }

    @Suppress("DEPRECATION")
    private fun getQooutVibrators(): List<Vibrator> {
        val found = LinkedHashMap<Int, Vibrator>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                val manager = getSystemService(VibratorManager::class.java)
                manager?.vibratorIds?.forEach { id ->
                    try { found[id] = manager.getVibrator(id) } catch (error: Exception) {
                        android.util.Log.w("QooutHaptics", "Could not access vibrator id=$id", error)
                    }
                }
                manager?.defaultVibrator?.let { found.putIfAbsent(-1, it) }
            } catch (error: Exception) {
                android.util.Log.w("QooutHaptics", "VibratorManager lookup failed", error)
            }
        }
        try {
            val legacy = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (legacy != null) found.putIfAbsent(-2, legacy)
        } catch (error: Exception) {
            android.util.Log.w("QooutHaptics", "Legacy vibrator lookup failed", error)
        }
        return found.values.distinctBy { System.identityHashCode(it) }
    }

    /**
     * Uses Android's ordinary vibrator service (not touch-haptics feedback).
     * On devices exposing multiple vibrator IDs, each available vibrator is tried.
     */
    @Suppress("DEPRECATION")
    private fun performQooutHaptic(event: String): Boolean {
        if (event != "dhikrCompleted" && event != "qiblaAligned") return false

        val vibrators = getQooutVibrators().filter {
            try { it.hasVibrator() } catch (_: Exception) { false }
        }
        if (vibrators.isEmpty()) {
            android.util.Log.w("QooutHaptics", "No available vibrator service was found")
            return false
        }

        val effect = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            VibrationEffect.createOneShot(65L, 255)
        } else null

        var succeeded = false
        vibrators.forEachIndexed { index, vibrator ->
            try {
                vibrator.cancel()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && effect != null) {
                    vibrator.vibrate(effect)
                } else {
                    vibrator.vibrate(65L)
                }
                succeeded = true
                android.util.Log.i("QooutHaptics", "Vibration request accepted: event=$event vibratorIndex=$index")
            } catch (error: Exception) {
                android.util.Log.e("QooutHaptics", "Vibration failed for vibratorIndex=$index", error)
            }
        }
        return succeeded
    }

}
