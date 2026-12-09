package com.example.dhikr_app

import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File
import java.io.InterruptedIOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.zip.ZipFile

internal object QooutLocalAudio {
    private const val JOB_ID = 760482
    private const val PACK_URL =
        "https://github.com/ahmed0elshafey0/Qoout/releases/download/app_files/Qoout_Audio_v1.zip"
    private const val PACK_SHA256 = "4d46fce0a4479aa59074d2644bf7c98dc9efd50cbb1199a98a6d7c475f1d4107"
    private const val PACK_BYTES = 9_204_167L

    @Volatile var downloading = false
    @Volatile var lastAttemptFailed = false

    private fun destination(context: Context, relativePath: String) =
        File(context.filesDir, "qoout_audio/v1/$relativePath")

    fun savedFile(context: Context, relativePath: String): File? =
        destination(context, relativePath).takeIf { it.isFile && it.length() > 0L }

    fun adhanFile(context: Context, voice: String): File? =
        voice.takeIf { it in AdhanRawResources.voices }?.let { savedFile(context, "sounds/azan/$it.mp3") }

    fun legacySpokenFile(context: Context, sound: String): File? {
        if (sound !in ReminderSoundService.soundAssets) return null
        // Older releases copied recordings here when creating a notification channel.
        return File(context.filesDir, "spoken_sounds").listFiles()
            ?.filter { it.name.startsWith("$sound-") && it.extension == "mp3" && it.isFile && it.length() > 0L }
            ?.maxByOrNull { it.lastModified() }
    }

    fun notificationUri(context: Context, file: File): Uri {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.qooutfiles", file)
        for (pkg in listOf("android", "com.android.systemui")) {
            runCatching { context.grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
        }
        return uri
    }

    internal fun portablePaths(): Set<String> =
        AdhanRawResources.voices.map { "sounds/azan/$it.mp3" }.toSet() +
            ReminderSoundService.soundAssets.values

    private fun missingPaths(context: Context): Set<String> = buildSet {
        for (voice in AdhanRawResources.voices) {
            if (adhanFile(context, voice) == null) add("sounds/azan/$voice.mp3")
        }
        for ((key, path) in ReminderSoundService.soundAssets) {
            if (ReminderSoundService.savedSound(context, key) == null) add(path)
        }
    }

    fun status(context: Context): String {
        if (missingPaths(context).isEmpty()) return "ready"
        if (downloading) return "downloading"
        val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
        if (network?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) != true) return "offline"
        return if (lastAttemptFailed) "retry" else "pending"
    }

    fun schedule(context: Context, manual: Boolean = false): Boolean {
        if (missingPaths(context).isEmpty() || downloading) return true
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        if (!manual && scheduler.getPendingJob(JOB_ID) != null) return true
        val job = JobInfo.Builder(JOB_ID, ComponentName(context, QooutAudioDownloadJob::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPersisted(true)
            .setBackoffCriteria(30_000L, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
            .build()
        val scheduled = scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS
        if (manual && scheduled) lastAttemptFailed = false
        return scheduled
    }

    fun installMissing(context: Context) {
        val missing = missingPaths(context)
        if (missing.isEmpty()) return
        val archive = File.createTempFile("audio-pack-", ".zip", context.cacheDir)
        try {
            download(archive)
            ZipFile(archive).use { zip ->
                val entries = zip.entries().asSequence().filterNot { it.isDirectory }.associateBy { entry ->
                    if (entry.name.startsWith("sounds/azan/")) {
                        val voice = AdhanRawResources.normalize(entry.name.substringAfterLast('/').substringBeforeLast('.'))
                        "sounds/azan/$voice.mp3"
                    } else entry.name
                }
                check(entries.keys.containsAll(missing)) { "Audio pack is incomplete" }
                for (path in missing) {
                    checkRunning()
                    val entry = entries.getValue(path)
                    val file = destination(context, path)
                    val parent = requireNotNull(file.parentFile)
                    check(parent.isDirectory || parent.mkdirs()) { "Cannot create audio directory" }
                    val temporary = File.createTempFile("recording-", ".part", parent)
                    try {
                        zip.getInputStream(entry).use { input ->
                            temporary.outputStream().use { output ->
                                val bytes = input.copyTo(output)
                                check(bytes > 0 && bytes == entry.size) { "Incomplete recording: $path" }
                            }
                        }
                        checkRunning()
                        check(temporary.renameTo(file)) { "Cannot save recording: $path" }
                    } finally {
                        temporary.delete()
                    }
                }
            }
        } finally {
            archive.delete()
        }
    }

    private fun download(target: File) {
        val connection = URL(PACK_URL).openConnection() as HttpURLConnection
        connection.connectTimeout = 15_000
        connection.readTimeout = 20_000
        val digest = MessageDigest.getInstance("SHA-256")
        try {
            check(connection.responseCode == HttpURLConnection.HTTP_OK) { "HTTP ${connection.responseCode}" }
            connection.inputStream.use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(32 * 1024)
                    var total = 0L
                    while (true) {
                        checkRunning()
                        val count = input.read(buffer)
                        if (count == -1) break
                        total += count
                        check(total <= PACK_BYTES) { "Audio pack exceeds its expected size" }
                        digest.update(buffer, 0, count)
                        output.write(buffer, 0, count)
                    }
                    check(total == PACK_BYTES) { "Audio pack download is incomplete" }
                }
            }
            val actual = digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
            check(actual == PACK_SHA256) { "Audio pack SHA-256 does not match" }
        } finally {
            connection.disconnect()
        }
    }

    private fun checkRunning() {
        if (Thread.currentThread().isInterrupted) throw InterruptedIOException("Audio job stopped")
    }
}
