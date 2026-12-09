package com.example.dhikr_app

import android.app.Activity
import android.content.*
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

internal object CustomAdhanStore {
    private const val PICK = 7392
    private var pending: MethodChannel.Result? = null
    fun file(context: Context, id: String): File? {
        if (!Regex("custom_[a-f0-9]{32}").matches(id)) return null
        return File(context.filesDir, "custom_adhan/$id.mp3").takeIf { it.isFile }
    }
    fun uri(context: Context, id: String): Uri? = file(context, id)?.let {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.qooutfiles", it)
        for (pkg in listOf("android", "com.android.systemui")) try {
            context.grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: Exception) {}
        uri
    }
    fun list(context: Context): List<Map<String, String>> {
        val prefs = context.getSharedPreferences("custom_adhan", Context.MODE_PRIVATE)
        return prefs.all.keys.sorted().mapNotNull { id ->
            if (file(context,id) == null) null else mapOf("key" to id, "name" to (prefs.getString(id,id) ?: id))
        }
    }
    fun pick(activity: Activity, result: MethodChannel.Result) {
        if (pending != null) { result.error("busy", "اختيار ملف جار بالفعل", null); return }
        pending = result
        try { activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).setType("audio/*").addCategory(Intent.CATEGORY_OPENABLE), PICK) }
        catch (e: Exception) { pending = null; result.error("picker", e.message, null) }
    }
    fun receive(activity: Activity, code: Int, status: Int, data: Intent?): Boolean {
        if (code != PICK) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (status != Activity.RESULT_OK || uri == null) { result.success(null); return true }
        Thread {
            var target: File? = null
            try {
                check(list(activity).size < 100) { "وصلت للحد الأقصى: 100 ملف" }
                var name = "أذان مضاف"
                activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) name = cursor.getString(0).substringBeforeLast('.').take(120)
                }
                val id = "custom_" + java.util.UUID.randomUUID().toString().replace("-", "")
                val dest = File(activity.filesDir, "custom_adhan/$id.mp3")
                target = dest; dest.parentFile?.mkdirs()
                activity.contentResolver.openInputStream(uri)!!.use { input -> dest.outputStream().use { output ->
                    val buffer = ByteArray(16384); var total = 0L
                    while (true) { val count = input.read(buffer); if (count < 0) break
                        total += count; check(total <= 40L * 1024 * 1024) { "الملف أكبر من 40 ميجابايت" }; output.write(buffer,0,count)
                    }
                } }
                val metadata = MediaMetadataRetriever()
                try { metadata.setDataSource(dest.absolutePath)
                    check((metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0) > 0) { "ملف صوت غير صالح" }
                } finally { metadata.release() }
                check(activity.getSharedPreferences("custom_adhan", Context.MODE_PRIVATE).edit().putString(id,name).commit())
                CustomAdhanStore.uri(activity,id)
                activity.runOnUiThread { result.success(mapOf("key" to id, "name" to name)) }
            } catch (e: Exception) { target?.delete(); activity.runOnUiThread { result.error("import", e.message, null) } }
        }.start()
        return true
    }
    fun delete(context: Context, id: String) {
        require(Regex("custom_[a-f0-9]{32}").matches(id))
        if (context.getSharedPreferences("qoout_adhan_notification_state", Context.MODE_PRIVATE).getString("active_voice", "") == id)
            context.stopService(Intent(context, AdhanPlaybackService::class.java))
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val edit = prefs.edit()
        for (key in listOf("fajr","dhuhr","asr","maghrib","isha")) {
            for (kind in listOf("voice", "method")) if (prefs.getString("flutter.azan_${kind}_$key", "") == id)
                edit.putString("flutter.azan_${kind}_$key", "quds_nagy_qazaz")
        }
        check(edit.commit())
        file(context,id)?.let { check(it.delete()) }
        check(context.getSharedPreferences("custom_adhan",Context.MODE_PRIVATE).edit().remove(id).commit())
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            manager.deleteNotificationChannel(AdhanNotificationController.longChannelId(id))
            manager.deleteNotificationChannel("qoout_adhan_long_v4_$id")
        }
    }
}
