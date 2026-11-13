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
            try {
                manager.openDownloadedFile(downloadId).use { descriptor ->
                    FileInputStream(descriptor.fileDescriptor).use { input ->
                        destination.outputStream().use { output -> input.copyTo(output) }
                    }
                }
                if (destination.length() < 4L) {
                    destination.delete()
                    android.util.Log.e("QooutUpdater", "Update APK copy was incomplete: $fileName")
                } else {
                    android.util.Log.i("QooutUpdater", "Update APK is safely stored in app files: $fileName")
                }
            } catch (error: Exception) {
                destination.delete()
                android.util.Log.e("QooutUpdater", "Could not persist downloaded APK", error)
            }
        }
    }
}
