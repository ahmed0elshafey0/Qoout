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

        fun ensureScheduled(context: Context, immediate: Boolean = false) {
            val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            val component = ComponentName(context, ScheduleRefreshService::class.java)
            if (scheduler.allPendingJobs.none { it.id == PERIODIC }) {
                scheduler.schedule(
                    JobInfo.Builder(PERIODIC, component)
                        .setPeriodic(60 * 60_000L)
                        .setPersisted(true)
                        .build()
                )
            }
            if (immediate)
                scheduler.schedule(
                    JobInfo.Builder(IMMEDIATE, component)
                        .setMinimumLatency(1_000L)
                        .setOverrideDeadline(60_000L)
                        .build()
                )
        }
    }

    private var engine: FlutterEngine? = null
    private var bridge: ScheduleBridge? = null
    private var active: JobParameters? = null
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { finish(true) }

    override fun onStartJob(params: JobParameters): Boolean {
        if (active != null) return false
        active = params
        handler.postDelayed(timeout, 90_000L)
        // The same hourly job refreshes GPS only when background permission and
        // GPS-based prayer location are both enabled. Skip without requesting anything.
        try {
            HourlyPrayerLocation.refreshIfAllowed(applicationContext, handler) {
                if (active === params) initializeFlutter(params)
            }
        } catch (error: Exception) {
            Log.w("QooutSchedule", "Optional GPS refresh failed", error)
            initializeFlutter(params)
        }
        return true
    }

    private fun initializeFlutter(params: JobParameters) {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationCompleteAsync(applicationContext, null, handler) {
                if (active === params) startEngine()
            }
        } catch (error: Exception) {
            Log.e("QooutSchedule", "Could not initialize refresh", error)
            handler.post { finish(true) }
        }
    }

    private fun startEngine() {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            // Register only scheduler dependencies: a second audio_service plugin
            // could interfere with the Quran's existing media session.
            val flutter = FlutterEngine(applicationContext, null, false)
            flutter.plugins.add(io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin())
            flutter.plugins.add(
                com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin()
            )
            flutter.plugins.add(net.wolverinebeach.flutter_timezone.FlutterTimezonePlugin())
            engine = flutter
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
                        val success = call.arguments == true
                        result.success(null)
                        handler.post { finish(!success) }
                    } else result.notImplemented()
                }
            flutter.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "notificationSchedulerMain")
            )
        } catch (error: Exception) {
            Log.e("QooutSchedule", "Could not start refresh", error)
            handler.post { finish(true) }
        }
    }

    private fun release() {
        handler.removeCallbacks(timeout)
        engine?.destroy()
        engine = null
        bridge?.close()
        bridge = null
    }

    private fun finish(retry: Boolean) {
        val params = active ?: return
        active = null
        release()
        jobFinished(params, retry)
    }

    override fun onStopJob(params: JobParameters): Boolean {
        active = null
        release()
        return true
    }

    override fun onDestroy() {
        release()
        super.onDestroy()
    }
}
