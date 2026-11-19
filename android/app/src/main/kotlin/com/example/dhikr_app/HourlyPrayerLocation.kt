package com.example.dhikr_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicBoolean

/**
 * One-shot GPS reading during Qoout's existing hourly JobScheduler refresh.
 * No foreground tracking, network upload, or automatic request for permissions.
 * Explicit manual locations (and the Cairo fallback) are never overwritten.
 * Android is free to defer periodic work during Doze or battery restrictions.
 */
internal object HourlyPrayerLocation {
    private const val TAG = "QooutHourlyLocation"
    private const val PREF_FILE = "FlutterSharedPreferences"
    private const val STATE_FILE = "qoout_hourly_gps_state"
    private const val DOUBLE_PREFIX = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu"
    private const val PERIOD_MS = 55 * 60_000L
    private const val TIMEOUT_MS = 16_000L

    private fun permitted(context: Context): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED
    }

    fun refreshIfAllowed(context: Context, handler: Handler, done: () -> Unit) {
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        // Never silently replace a manually selected country or city.
        if (prefs.getString("flutter.prayer_location_source", null) != "gps" || !permitted(context)) {
            done(); return
        }
        val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        if (!manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) { done(); return }
        val state = context.getSharedPreferences(STATE_FILE, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        if (now - state.getLong("last_attempt", 0L) < PERIOD_MS) { done(); return }
        state.edit().putLong("last_attempt", now).apply()

        val completed = AtomicBoolean(false)
        var listener: LocationListener? = null
        val timeout = Runnable {
            if (completed.compareAndSet(false, true)) {
                listener?.let { manager.removeUpdates(it) }
                done()
            }
        }
        fun finish(location: Location?) {
            if (!completed.compareAndSet(false, true)) return
            handler.removeCallbacks(timeout)
            listener?.let { manager.removeUpdates(it) }
            try {
                if (location != null && location.latitude in -90.0..90.0 &&
                    location.longitude in -180.0..180.0 &&
                    location.time > System.currentTimeMillis() - 30 * 60_000L &&
                    location.accuracy <= 2000f &&
                    prefs.getString("flutter.prayer_location_source", null) == "gps" && permitted(context) &&
                    manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                    val latKey = "flutter.prayer_latitude"
                    val lonKey = "flutter.prayer_longitude"
                    val previousLat = prefs.getString(latKey, null)?.removePrefix(DOUBLE_PREFIX)?.toDoubleOrNull()
                    val previousLon = prefs.getString(lonKey, null)?.removePrefix(DOUBLE_PREFIX)?.toDoubleOrNull()
                    // Avoid expensive alarm rebuilding for GPS jitter under roughly 100 m.
                    val changed = previousLat == null || previousLon == null ||
                        Location("old").apply { latitude = previousLat; longitude = previousLon }
                            .distanceTo(location) >= 100f
                    if (changed) {
                        check(prefs.edit()
                            .putString(latKey, DOUBLE_PREFIX + location.latitude.toString())
                            .putString(lonKey, DOUBLE_PREFIX + location.longitude.toString())
                            .putLong("flutter.notify_schedule_refresh_due_ms", 0L)
                            .commit())
                    }
                }
            } catch (error: Exception) {
                Log.w(TAG, "Could not persist GPS coordinates", error)
            } finally { done() }
        }

        handler.postDelayed(timeout, TIMEOUT_MS)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val executor = Executor { handler.post(it) }
                manager.getCurrentLocation(LocationManager.GPS_PROVIDER, null, executor) { finish(it) }
            } else {
                listener = object : LocationListener {
                    override fun onLocationChanged(location: Location) { finish(location) }
                    override fun onProviderDisabled(provider: String) { finish(null) }
                    @Deprecated("Legacy location callback")
                    override fun onStatusChanged(provider: String, status: Int, extras: android.os.Bundle?) { }
                }
                @Suppress("DEPRECATION")
                manager.requestSingleUpdate(LocationManager.GPS_PROVIDER, listener!!, Looper.getMainLooper())
            }
        } catch (error: Exception) {
            Log.w(TAG, "Background GPS unavailable", error)
            finish(null)
        }
    }
}
