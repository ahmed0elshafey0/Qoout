package com.example.dhikr_app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** Recalculates finite queues without opening the app. Android may defer jobs in Doze. */
class ScheduleRefreshService : JobService() {
    companion object {
        private const val PERIODIC = 731220
        private const val IMMEDIATE = 731221

        fun reasonName(type: Class<*>, prefix: String, code: Int): String =
            type.fields.firstOrNull { it.name.startsWith(prefix) && it.type == Integer.TYPE &&
                it.getInt(null) == code }?.let { "${it.name} ($code)" } ?: code.toString()

        fun stopReason(params: JobParameters): String = if (android.os.Build.VERSION.SDK_INT >= 31)
            reasonName(JobParameters::class.java, "STOP_REASON_", params.stopReason) else "reason unavailable"

        fun calendarDue(c: Context): Boolean {
            val settings = c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            return settings.getLong("flutter.notify_scheduler_schema_version", 0L) < 20 ||
                settings.getLong("flutter.notify_schedule_refresh_due_ms", 0L) <= now ||
                settings.getLong("flutter.floating_refresh_due_ms", 0L) <= now
        }

        @Synchronized
        fun ensureScheduled(context: Context, immediate: Boolean = false) {
            val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            val component = ComponentName(context, ScheduleRefreshService::class.java)
            if (scheduler.allPendingJobs.none { it.id == PERIODIC }) {
                check(scheduler.schedule(
                    JobInfo.Builder(PERIODIC, component)
                        .setPeriodic(60 * 60_000L)
                        .setPersisted(true)
                        .build()
                ) == JobScheduler.RESULT_SUCCESS) { "Periodic refresh registration refused" }
            }
            if (immediate && scheduler.allPendingJobs.none { it.id == IMMEDIATE })
                check(scheduler.schedule(
                    JobInfo.Builder(IMMEDIATE, component)
                        .setMinimumLatency(1_000L)
                        .setOverrideDeadline(60_000L)
                        .build()
                ) == JobScheduler.RESULT_SUCCESS) { "Immediate refresh registration refused" }
        }
    }

    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor()
    private var nativeError: String? = null
    private data class Attempt(val params: JobParameters, val token: String) {
        val id get() = params.jobId
    }

    // JobService callbacks run on the main thread. Keep each JobScheduler ID
    // pending separately and let only the active attempt own the Flutter engine.
    private val waiting = linkedMapOf<Int, Attempt>()
    private var recovering = true
    private var engine: FlutterEngine? = null
    private var bridge: ScheduleBridge? = null
    private var active: Attempt? = null
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { active?.let { finish(it, true, "90s timeout") } }

    override fun onStartJob(params: JobParameters): Boolean {
        val attempt = Attempt(params, java.util.UUID.randomUUID().toString().take(12))
        if (recovering) {
            recovering = false
            AlarmHealth.recoverInterruptedRefresh(applicationContext)
        }
        if (active?.id == attempt.id) {
            stopActive("superseded", "Android delivered a replacement for this job ID")
        }
        waiting.put(attempt.id, attempt)?.let { queued ->
            AlarmHealth.logEvent(applicationContext, "REFRESH_JOB ${queued.id} superseded run=${queued.token}")
        }
        AlarmHealth.logEvent(applicationContext, "REFRESH_JOB ${attempt.id} queued run=${attempt.token}")
        if (active == null) startWaiting()
        return true
    }

    private fun start(attempt: Attempt) {
        active = attempt
        nativeError = null
        AlarmHealth.refresh(applicationContext, attempt.id, "started", attempt.token, "native alarm check")
        handler.postDelayed(timeout, 90_000L)
        val app = applicationContext
        worker.execute {
            val failure = runCatching { RollingSchedule.reconcileJob(app) }.exceptionOrNull()
            handler.post {
                if (active === attempt) {
                    nativeError = failure?.toString()
                    if (failure != null) Log.e("QooutSchedule", "Native alarm check failed", failure)
                    refreshLocation(attempt)
                }
            }
        }
    }

    private fun refreshLocation(attempt: Attempt) {
        // The same hourly job refreshes GPS only when background permission and
        // GPS-based prayer location are both enabled. Skip without requesting anything.
        try {
            HourlyPrayerLocation.refreshIfAllowed(applicationContext, handler) {
                handler.post { continueAfterLocation(attempt) }
            }
        } catch (error: Exception) {
            Log.w("QooutSchedule", "Optional GPS refresh failed", error)
            continueAfterLocation(attempt)
        }
    }

    private fun continueAfterLocation(attempt: Attempt) {
        if (active !== attempt) return
        if (calendarDue(applicationContext)) initializeFlutter(attempt)
        else finish(attempt, false, "calendar still current")
    }

    private fun initializeFlutter(attempt: Attempt) {
        AlarmHealth.refresh(applicationContext, attempt.id, "flutter_initializing", attempt.token)
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationCompleteAsync(applicationContext, null, handler) {
                if (active === attempt) startEngine(attempt)
            }
        } catch (error: Exception) {
            Log.e("QooutSchedule", "Could not initialize refresh", error)
            handler.post { finish(attempt, true, error.toString()) }
        }
    }

    private fun startEngine(attempt: Attempt) {
        AlarmHealth.refresh(applicationContext, attempt.id, "flutter_running", attempt.token)
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            // Register only scheduler dependencies: a second audio_service plugin
            // could interfere with the Quran's existing media session.
            val flutter = FlutterEngine(applicationContext, null, false)
            engine = flutter
            // Pigeon in shared_preferences_android uses JNI at Dart registration time.
            flutter.plugins.add(com.github.dart_lang.jni.JniPlugin())
            flutter.plugins.add(com.github.dart_lang.jni_flutter.JniFlutterPlugin())
            flutter.plugins.add(io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin())
            flutter.plugins.add(
                com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin()
            )
            flutter.plugins.add(net.wolverinebeach.flutter_timezone.FlutterTimezonePlugin())
            val scheduleBridge = ScheduleBridge(applicationContext)
            bridge = scheduleBridge
            for (name in listOf("com.qoout/background", "com.qoout/adhan_audio")) {
                MethodChannel(flutter.dartExecutor.binaryMessenger, name).setMethodCallHandler {
                    call,
                    result ->
                    if (!scheduleBridge.handle(call, result)) result.notImplemented()
                }
            }
            MethodChannel(flutter.dartExecutor.binaryMessenger, "com.qoout/schedule_refresh")
                .setMethodCallHandler { call, result ->
                    if (call.method == "finished") {
                        val success = call.argument<Boolean>("success") == true
                        val detail = call.argument<String>("error") ?: ""
                        result.success(null)
                        handler.post { finish(attempt, !success, detail) }
                    } else result.notImplemented()
                }
            flutter.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "notificationSchedulerMain")
            )
        } catch (error: Exception) {
            Log.e("QooutSchedule", "Could not start refresh", error)
            handler.post { finish(attempt, true, error.toString()) }
        }
    }

    private fun release() {
        handler.removeCallbacks(timeout)
        bridge?.close()
        bridge = null
        val flutter = engine
        engine = null
        runCatching { flutter?.destroy() }.onFailure {
            Log.e("QooutSchedule", "Could not release refresh engine", it)
        }
    }

    private fun finish(attempt: Attempt, retry: Boolean, reason: String) {
        if (active !== attempt) return
        val retryJob = retry || nativeError != null
        val detail = listOfNotNull(nativeError, reason.takeIf { it.isNotBlank() }).joinToString(" / ")
        stopActive(if (retryJob) "failed" else "completed", detail)
        jobFinished(attempt.params, retryJob)
        startWaiting()
    }

    private fun stopActive(state: String, detail: String) {
        val attempt = active ?: return
        active = null
        AlarmHealth.refresh(applicationContext, attempt.id, state, attempt.token, detail)
        release()
    }

    private fun startWaiting() {
        val id = waiting.keys.firstOrNull() ?: return
        start(checkNotNull(waiting.remove(id)))
    }

    override fun onStopJob(params: JobParameters): Boolean {
        val reason = stopReason(params)
        waiting.remove(params.jobId)?.let {
            AlarmHealth.logEvent(applicationContext, "REFRESH_JOB ${it.id} stopped run=${it.token} before start: $reason")
            return true
        }
        if (active?.id != params.jobId) return false
        stopActive("stopped", reason)
        startWaiting()
        return true
    }

    override fun onDestroy() {
        for (attempt in waiting.values) {
            AlarmHealth.logEvent(applicationContext, "REFRESH_JOB ${attempt.id} interrupted run=${attempt.token} service destroyed")
        }
        waiting.clear()
        stopActive("interrupted", "service destroyed")
        worker.shutdownNow()
        super.onDestroy()
    }
}
