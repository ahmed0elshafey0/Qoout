package com.example.dhikr_app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class ContentTransferBridge(
    private val activity: Activity,
    private val recordings: QuranAudioDownloads,
) {
    private data class Pending(val transfer: QooutContentTransfer, val result: MethodChannel.Result)
    private var pending: Pending? = null
    private var running = false

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (running || pending != null) {
            result.error("TRANSFER_BUSY", null, null)
            return
        }
        try {
            @Suppress("UNCHECKED_CAST")
            val arguments = call.arguments as Map<String, Any?>
            val transfer = QooutContentTransfer(activity.applicationContext, recordings, arguments)
            when (call.method) {
                "inventory" -> run(result, transfer::inventory)
                "shareDownloads" -> {
                    val categories = call.argument<List<String>>("categories").orEmpty().toSet()
                    val includeApk = call.argument<Boolean>("includeApk") == true
                    if (includeApk && !activity.applicationInfo.splitSourceDirs.isNullOrEmpty()) {
                        result.error("APK_SPLIT", null, null)
                        return
                    }
                    run(result, {
                        val cache = File(activity.cacheDir, "qoout_transfer")
                        val cutoff = System.currentTimeMillis() - 7L * 24 * 60 * 60 * 1000
                        cache.listFiles()?.filter { it.lastModified() < cutoff }?.forEach { it.deleteRecursively() }
                        val directory = QooutContentTransfer.createFolder(cache)
                        try {
                            val archive = transfer.export(categories, directory)
                            val files = arrayListOf<File>()
                            if (includeApk) files.add(ApkShare.copyInstalled(activity, directory))
                            files.add(archive)
                            files
                        } catch (error: Exception) {
                            directory.deleteRecursively()
                            throw error
                        }
                    }, { files ->
                        share(files, call.argument<String>("title").orEmpty())
                        null
                    })
                }
                "importDownloads" -> {
                    pending = Pending(transfer, result)
                    activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        // Some file providers label ZIP documents as generic binary.
                        type = "*/*"
                    }, REQUEST)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            pending = null
            result.error("TRANSFER_FAILED", error.message, null)
        }
    }

    fun receive(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val operation = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) operation.result.success(null)
        else run(operation.result, { operation.transfer.restore(uri) })
        return true
    }

    private fun <T> run(result: MethodChannel.Result, work: () -> T) = run(result, work) { it }

    private fun <T> run(result: MethodChannel.Result, work: () -> T, deliver: (T) -> Any?) {
        running = true
        Thread {
            val outcome = runCatching(work)
            activity.runOnUiThread {
                running = false
                try {
                    result.success(deliver(outcome.getOrThrow()))
                } catch (error: Exception) {
                    android.util.Log.w("QooutTransfer", "Transfer failed", error)
                    result.error("TRANSFER_FAILED", null, null)
                }
            }
        }.start()
    }

    private fun share(files: List<File>, title: String) {
        check(!activity.isFinishing && !activity.isDestroyed)
        val uris = ArrayList(files.map {
            FileProvider.getUriForFile(activity, "${activity.packageName}.qooutfiles", it)
        })
        val intent = Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
            type = if (uris.size == 1) "application/zip" else "application/octet-stream"
            if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris.first())
            else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
            clipData = ClipData.newRawUri(title, uris.first()).apply {
                uris.drop(1).forEach { addItem(ClipData.Item(it)) }
            }
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(intent, title))
    }

    private companion object {
        const val REQUEST = 9284
    }
}
