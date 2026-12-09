package com.example.dhikr_app

import android.app.DownloadManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.io.File
import java.io.FileInputStream

/**
 * Copies a completed app-update APK from DownloadManager's managed external
 * directory into app-private internal files. This avoids relying on the
 * DownloadManager's non-visible download retention for the install-ready APK.
 */
class UpdateDownloadCompletedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != DownloadManager.ACTION_DOWNLOAD_COMPLETE) return
        val downloadId = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1L)
        if (downloadId <= 0L) return

        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (prefs.getLong("flutter.qoout_update_download_manager_id", 0L) != downloadId) return
        val pending = goAsync()
        Thread {
            try { persist(context, downloadId) }
            catch (error: Exception) { android.util.Log.w("QooutUpdater", "Could not persist completed APK", error) }
            finally { pending.finish() }
        }.start()
    }

    private fun persist(context: Context, downloadId: Long) {
        val manager = context.getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager ?: return
        val cursor = manager.query(DownloadManager.Query().setFilterById(downloadId)) ?: return
        cursor.use {
            if (!it.moveToFirst()) return
            val status = it.getInt(it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
            if (status != DownloadManager.STATUS_SUCCESSFUL) return

            val descriptionIndex = it.getColumnIndex(DownloadManager.COLUMN_DESCRIPTION)
            val description = if (descriptionIndex >= 0 && !it.isNull(descriptionIndex)) it.getString(descriptionIndex) else ""
            val fileName = Regex("Qoout_([0-9]+)\\.apk").find(description)?.value ?: return

            val destinationDirectory = File(context.filesDir, "qoout_updates")
            if (!destinationDirectory.exists() && !destinationDirectory.mkdirs()) return
            val destination = File(destinationDirectory, fileName)
            val file = persistApk(manager, downloadId, destination)
            QooutDailyUpdateScheduler.downloadCompleted(context, file)
        }
    }

    companion object {
        @Synchronized
        fun persistApk(manager: DownloadManager, id: Long, destination: File): File {
            if (destination.isFile && destination.length() >= 4L) return destination
            val directory = requireNotNull(destination.parentFile)
            check(directory.isDirectory || directory.mkdirs())
            val temp = File.createTempFile("update-", ".part", directory)
            try {
                manager.openDownloadedFile(id).use { fd ->
                    FileInputStream(fd.fileDescriptor).use { input ->
                        temp.outputStream().use { out -> input.copyTo(out) }
                    }
                }
                check(temp.length() >= 4L && temp.renameTo(destination))
                return destination
            } finally { temp.delete() }
        }
    }
}
