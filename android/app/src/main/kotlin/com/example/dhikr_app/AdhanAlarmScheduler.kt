package com.example.dhikr_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

internal object AdhanAlarmScheduler {
    private const val PREFS = "qoout_adhan_native_schedule"
    private const val KEY_ALARMS = "alarms_json"

    fun replaceSchedules(context: Context, alarms: List<Map<String, Any?>>): Int {
        cancelStored(context)
        val json = JSONArray()
        var scheduledCount = 0
        val now = System.currentTimeMillis()

        alarms.forEach { alarm ->
            val id = (alarm["id"] as? Number)?.toInt() ?: return@forEach
            val atMillis = (alarm["atMillis"] as? Number)?.toLong() ?: return@forEach
            val voice = (alarm["voice"] as? String).orEmpty()
            val prayer = (alarm["prayer"] as? String).orEmpty()
            if (atMillis <= now || voice.isBlank() || prayer.isBlank()) return@forEach

            val item = JSONObject()
                .put("id", id)
                .put("atMillis", atMillis)
                .put("voice", voice)
                .put("prayer", prayer)
            json.put(item)
            scheduleOne(context, id, atMillis, voice, prayer)
            scheduledCount++
        }

        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ALARMS, json.toString())
            .apply()
        return scheduledCount
    }


    fun updateSchedules(
        context: Context,
        alarms: List<Map<String, Any?>>,
        replaceIds: List<Int>
    ): Int {
        val replaceSet = replaceIds.toSet()
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val existingRaw = prefs.getString(KEY_ALARMS, null)
        val existing = try { JSONArray(existingRaw ?: "[]") } catch (_: Exception) { JSONArray() }
        val merged = JSONArray()
        val now = System.currentTimeMillis()

        for (index in 0 until existing.length()) {
            val item = existing.optJSONObject(index) ?: continue
            val id = item.optInt("id", -1)
            if (id in replaceSet) {
                if (id >= 0) cancelOne(context, id)
                continue
            }
            if (id >= 0 && item.optLong("atMillis", 0L) > now) merged.put(item)
        }

        var scheduledCount = 0
        alarms.forEach { alarm ->
            val id = (alarm["id"] as? Number)?.toInt() ?: return@forEach
            val atMillis = (alarm["atMillis"] as? Number)?.toLong() ?: return@forEach
            val voice = (alarm["voice"] as? String).orEmpty()
            val prayer = (alarm["prayer"] as? String).orEmpty()
            if (id !in replaceSet || atMillis <= now || voice.isBlank() || prayer.isBlank()) return@forEach
            val item = JSONObject()
                .put("id", id)
                .put("atMillis", atMillis)
                .put("voice", voice)
                .put("prayer", prayer)
            merged.put(item)
            scheduleOne(context, id, atMillis, voice, prayer)
            scheduledCount++
        }

        prefs.edit().putString(KEY_ALARMS, merged.toString()).apply()
        return scheduledCount
    }

    fun restoreSchedules(context: Context) {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_ALARMS, null) ?: return
        val json = try { JSONArray(raw) } catch (_: Exception) { return }
        val now = System.currentTimeMillis()
        for (index in 0 until json.length()) {
            val item = json.optJSONObject(index) ?: continue
            val id = item.optInt("id", -1)
            val atMillis = item.optLong("atMillis", 0L)
            val voice = item.optString("voice", "")
            val prayer = item.optString("prayer", "")
            if (id >= 0 && atMillis > now && voice.isNotBlank() && prayer.isNotBlank()) {
                scheduleOne(context, id, atMillis, voice, prayer)
            }
        }
    }

    fun cancelStored(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ALARMS, null)
        if (!raw.isNullOrBlank()) {
            val json = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
            for (index in 0 until json.length()) {
                val id = json.optJSONObject(index)?.optInt("id", -1) ?: -1
                if (id >= 0) cancelOne(context, id)
            }
        }
        prefs.edit().remove(KEY_ALARMS).apply()
    }

    private fun scheduleOne(context: Context, id: Int, atMillis: Long, voice: String, prayer: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            action = "${context.packageName}.ACTION_PLAY_ADHAN_$id"
            putExtra(AdhanNotificationController.EXTRA_VOICE, voice)
            putExtra(AdhanNotificationController.EXTRA_PRAYER, prayer)
            putExtra(AdhanNotificationController.EXTRA_PREVIEW, false)
            putExtra(AdhanNotificationController.EXTRA_NOTIFICATION_ID, id)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pendingIntent)
            } else {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, atMillis, pendingIntent)
            }
        } catch (_: SecurityException) {
            // Graceful fallback when the user has not granted exact-alarm access.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pendingIntent)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, atMillis, pendingIntent)
            }
        }
    }

    private fun cancelOne(context: Context, id: Int) {
        val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            action = "${context.packageName}.ACTION_PLAY_ADHAN_$id"
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        ) ?: return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()
    }
}
