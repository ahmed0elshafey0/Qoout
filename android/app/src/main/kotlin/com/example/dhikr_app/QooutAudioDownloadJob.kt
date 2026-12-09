package com.example.dhikr_app

import android.app.job.JobParameters
import android.app.job.JobService
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.concurrent.Executors
import java.util.concurrent.Future

internal class QooutAudioDownloadJob : JobService() {
    private companion object {
        val executor = Executors.newSingleThreadExecutor()
    }

    private val main = Handler(Looper.getMainLooper())
    private var active: JobParameters? = null
    private var task: Future<*>? = null

    override fun onStartJob(params: JobParameters): Boolean {
        active = params
        QooutLocalAudio.downloading = true
        task = executor.submit {
            val retry = try {
                QooutLocalAudio.installMissing(applicationContext)
                false
            } catch (error: Exception) {
                Log.w("QooutAudio", "Could not install recordings", error)
                true
            }
            main.post {
                if (active === params) {
                    active = null
                    task = null
                    QooutLocalAudio.lastAttemptFailed = retry
                    QooutLocalAudio.downloading = false
                    jobFinished(params, retry)
                }
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (active === params) {
            active = null
            task?.cancel(true)
            task = null
            QooutLocalAudio.downloading = false
        }
        return true
    }
}
