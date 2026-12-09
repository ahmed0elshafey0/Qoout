package com.example.dhikr_app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Share the installed, signed universal APK, without rebuilding or changing it. */
internal object ApkShare {
    fun copyInstalled(activity: Activity, folder: File): File {
        val app = activity.applicationContext
        check(app.applicationInfo.splitSourceDirs.isNullOrEmpty()) {
            "هذه النسخة مجزأة؛ يلزم ملف APK شامل لمشاركتها كملف تثبيت واحد."
        }
        val info = app.packageManager.getPackageInfo(app.packageName, 0)
        val version = (info.versionName ?: "app").replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val target = File(folder, "Qoout-$version.apk")
        synchronized(this) {
            val source = File(app.applicationInfo.sourceDir)
            val temp = File.createTempFile("apk-", ".part", folder)
            try {
                source.copyTo(temp, overwrite = true)
                check(temp.length() == source.length() && temp.length() > 0) {
                    "ملف المشاركة غير مكتمل"
                }
                check(temp.renameTo(target)) { "تعذر حفظ ملف المشاركة" }
            } finally { temp.delete() }
        }
        return target
    }

    fun share(activity: Activity, result: MethodChannel.Result) {
        val app = activity.applicationContext
        val main = Handler(Looper.getMainLooper())
        Thread {
                try {
                    val folder = File(app.cacheDir, "qoout_apk_share")
                    check(folder.isDirectory || folder.mkdirs()) { "تعذر تجهيز ملف المشاركة" }
                    val target = copyInstalled(activity, folder)
                    val uri =
                        FileProvider.getUriForFile(app, "${app.packageName}.qooutfiles", target)
                    main.post {
                        try {
                            check(!activity.isFinishing && !activity.isDestroyed) {
                                "أعد فتح صفحة المزيد ثم حاول مجددًا"
                            }
                            val send =
                                Intent(Intent.ACTION_SEND).apply {
                                    type = "application/vnd.android.package-archive"
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    putExtra(Intent.EXTRA_TITLE, target.nameWithoutExtension)
                                    clipData = ClipData.newRawUri("Qoout APK", uri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                            activity.startActivity(Intent.createChooser(send, "مشاركة تطبيق قُوت"))
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("APK_SHARE_FAILED", error.message, null)
                        }
                    }
                } catch (error: Exception) {
                    main.post { result.error("APK_SHARE_FAILED", error.message, null) }
                }
            }
            .start()
    }
}
