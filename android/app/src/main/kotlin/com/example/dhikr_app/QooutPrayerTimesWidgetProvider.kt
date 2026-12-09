package com.example.dhikr_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class QooutPrayerTimesWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) =
        refresh(context)

    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(tickIntent(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TICK, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> refresh(context)
        }
    }

    companion object {
        private fun progressImage(progress: Int, color: Int): Bitmap {
            val width = 480
            val height = 64
            val radius = 16f
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = 0xFF415169.toInt() }
            canvas.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), radius, radius, paint)
            canvas.clipRect(width * (100 - progress) / 100f, 0f, width.toFloat(), height.toFloat())
            paint.color = color
            canvas.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), radius, radius, paint)
            return bitmap
        }

        private const val ACTION_TICK = "com.qoout.app.widget.PRAYER_TIMES_TICK"
        private const val MINUTE = 60_000L
        private val prayerIndices = listOf(1, 4, 5, 6, 7)
        private val arabic = listOf("", "الفجر", "الشروق", "الضحى", "الظهر", "العصر",
            "المغرب", "العشاء", "نهاية الثلث الأول", "منتصف الليل", "بداية الثلث الأخير")
        private val english = listOf("", "Fajr", "Sunrise", "Duha", "Dhuhr", "Asr",
            "Maghrib", "Isha", "First third ends", "Midnight", "Last third starts")
        private val nameIds = intArrayOf(
            0, R.id.qw_name_1, R.id.qw_name_2, R.id.qw_name_3, R.id.qw_name_4,
            R.id.qw_name_5, R.id.qw_name_6, R.id.qw_name_7, R.id.qw_name_8,
            R.id.qw_name_9, R.id.qw_name_10,
        )
        private val timeIds = intArrayOf(
            0, R.id.qw_time_1, R.id.qw_time_2, R.id.qw_time_3, R.id.qw_time_4,
            R.id.qw_time_5, R.id.qw_time_6, R.id.qw_time_7, R.id.qw_time_8,
            R.id.qw_time_9, R.id.qw_time_10,
        )
        private val RED = 0xFFF05257.toInt()

        private data class Prayer(val index: Int, val at: Long, val day: Int)

        private fun dayKey(calendar: Calendar): Int =
            calendar.get(Calendar.YEAR) * 10000 + (calendar.get(Calendar.MONTH) + 1) * 100 +
                calendar.get(Calendar.DAY_OF_MONTH)

        private fun tickIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context, 74108, Intent(context, QooutPrayerTimesWidgetProvider::class.java)
                .setAction(ACTION_TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun firstPlaceName(label: String): String =
            label.substringBefore('،').substringBefore(',').trim()

        private fun location(prefs: SharedPreferences, data: JSONObject, isEnglish: Boolean): String {
            val lang = if (isEnglish) "en" else "ar"
            val label = firstPlaceName(prefs.getString("flutter.prayer_location_name_$lang", "").orEmpty())
            if (label.isNotBlank()) return label
            val cached = runCatching {
                JSONArray(prefs.getString("flutter.prayer_gps_label_$lang", "[]") ?: "[]")
            }.getOrNull()
            if (cached != null && cached.optDouble(0) == data.optDouble("latitude") &&
                cached.optDouble(1) == data.optDouble("longitude") &&
                firstPlaceName(cached.optString(2)).isNotBlank()
            ) return firstPlaceName(cached.optString(2))
            return if (isEnglish) "Saved location" else "الموقع المحفوظ"
        }

        @Synchronized
        internal fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, QooutPrayerTimesWidgetProvider::class.java))
            if (ids.isEmpty()) return

            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val indic = QooutNumerals.useIndic(prefs)
            val isEnglish = prefs.getString("flutter.app_language", "ar") == "en"
            val now = System.currentTimeMillis()
            val today = Calendar.getInstance().apply { timeInMillis = now }
            val todayKey = dayKey(today)
            val data = runCatching {
                JSONObject(prefs.getString("flutter.qoout_prayer_widget_calendar_v1", "{}") ?: "{}")
            }.getOrNull()
            val days = data?.optJSONArray("days") ?: JSONArray()
            val rows = (0 until days.length()).mapNotNull { days.optJSONArray(it) }
            val row = rows.firstOrNull { it.optInt(0) == todayKey }
            val prayers = rows.flatMap { day ->
                prayerIndices.mapNotNull { index ->
                    val at = day.optLong(index)
                    if (at > 0) Prayer(index, at, day.optInt(0)) else null
                }
            }
            val next = prayers.filter { it.at > now }.minByOrNull { it.at }
            val previous = prayers.filter { it.at <= now }.maxByOrNull { it.at }

            val tap = QooutSplash.widgetLaunch(context, 74109, "prayer")
            val views = RemoteViews(context.packageName, R.layout.qoout_widget_prayer_times)
            views.setOnClickPendingIntent(R.id.qw_root, tap)
            val dateLocale = Locale.forLanguageTag(if (isEnglish) "en" else "ar-EG")
            val date = SimpleDateFormat("EEEE d MMMM yyyy", dateLocale).format(Date(now))
            views.setTextViewText(R.id.qw_date, QooutNumerals.format(date, indic))

            val alarms = context.getSystemService(AlarmManager::class.java)
            val tick = tickIntent(context)
            if (row == null || next == null || data == null) {
                views.setViewVisibility(R.id.qw_content, View.GONE)
                views.setViewVisibility(R.id.qw_empty, View.VISIBLE)
                views.setTextViewText(R.id.qw_empty,
                    if (isEnglish) "Open Qoout to update prayer times" else "افتح قُوت لتحديث مواقيت الصلاة")
                manager.updateAppWidget(ids, views)
                alarms?.cancel(tick)
                return
            }

            val lead = (prefs.all["flutter.notify_approach_minutes"] as? Number)?.toLong() ?: 10L
            val nearAt = next.at - lead.coerceIn(0L, 1440L) * MINUTE
            val near = now >= nearAt
            val accent = if (near) RED else QooutWidgetStore.accent(context)
            val timeFormat = SimpleDateFormat("hh:mm", Locale.US)
            fun label(index: Int, friday: Boolean): String =
                if (index == 4 && friday) (if (isEnglish) "Friday prayer" else "الجمعة")
                else (if (isEnglish) english else arabic)[index]
            val fridayToday = today.get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY
            val fridayNext = Calendar.getInstance().apply { timeInMillis = next.at }
                .get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY
            val minutesLeft = (next.at - now + MINUTE - 1) / MINUTE
            val progress = previous?.let {
                ((now - it.at) * 100 / (next.at - it.at)).coerceIn(0L, 100L).toInt()
            } ?: 0

            views.setViewVisibility(R.id.qw_content, View.VISIBLE)
            views.setViewVisibility(R.id.qw_empty, View.GONE)
            views.setTextViewText(R.id.qw_place, location(prefs, data, isEnglish))
            views.setTextViewText(R.id.qw_next, label(next.index, fridayNext))
            views.setTextViewText(R.id.qw_remaining, if (isEnglish) "Until adhan" else "تبقّى على الأذان")
            val clock = String.format(Locale.US, "%02d:%02d", minutesLeft / 60, minutesLeft % 60)
            views.setTextViewText(R.id.qw_clock, QooutNumerals.format(clock, indic))
            views.setImageViewBitmap(R.id.qw_progress, progressImage(progress, accent))

            for (index in 1..10) {
                val upcoming = next.index == index
                val tomorrow = upcoming && next.day != todayKey
                val at = if (tomorrow) next.at else row.optLong(index)
                val color = if (upcoming) accent else android.graphics.Color.WHITE
                val name = label(index, if (tomorrow) fridayNext else fridayToday)
                val title = if (tomorrow && next.day > todayKey) {
                    if (isEnglish) "$name tomorrow" else "$name غدًا"
                } else name
                views.setTextViewText(nameIds[index], title)
                val time = if (at > 0) timeFormat.format(Date(at)) else "—"
                views.setTextViewText(timeIds[index], QooutNumerals.format(time, indic))
                views.setTextColor(nameIds[index], color)
                views.setTextColor(timeIds[index], color)
            }
            manager.updateAppWidget(ids, views)

            if (alarms == null) return
            val midnight = (today.clone() as Calendar).apply {
                add(Calendar.DAY_OF_MONTH, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            val minuteChange = next.at - (minutesLeft - 1) * MINUTE
            val triggerAt = maxOf(now + 100, minOf(minuteChange, next.at, midnight,
                if (near) Long.MAX_VALUE else nearAt))
            // Home screen refresh must not wake the device or compete with adhan alarms.
            try {
                if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                    alarms.setExact(AlarmManager.RTC, triggerAt, tick)
                } else {
                    alarms.set(AlarmManager.RTC, triggerAt, tick)
                }
            } catch (_: SecurityException) {
                alarms.set(AlarmManager.RTC, triggerAt, tick)
            }
        }
    }
}
