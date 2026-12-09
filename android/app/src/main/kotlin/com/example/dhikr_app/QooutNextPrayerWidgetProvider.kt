package com.example.dhikr_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import org.json.JSONArray

class QooutNextPrayerWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        refresh(context)
    }

    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(tickIntent(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TICK, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> refresh(context)
        }
    }

    companion object {
        private const val ACTION_TICK = "com.qoout.app.widget.NEXT_PRAYER_TICK"
        private const val MINUTE = 60_000L
        private const val HOUR = 60 * MINUTE
        private val prayerKeys = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")
        private val labels = mapOf(
            "fajr" to "الفجر", "dhuhr" to "الظهر", "asr" to "العصر",
            "maghrib" to "المغرب", "isha" to "العشاء", "friday" to "الجمعة",
        )

        @Synchronized
        internal fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, QooutNextPrayerWidgetProvider::class.java))
            if (ids.isEmpty()) return

            val now = System.currentTimeMillis()
            val next = nextPrayer(context, now)
            manager.updateAppWidget(ids, views(context, now, next))

            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val tick = tickIntent(context)
            if (next == null) {
                alarms.cancel(tick)
                return
            }
            val remaining = next.at - now
            val nextChange = if (remaining >= HOUR) {
                next.at - (remaining / HOUR) * HOUR + 1
            } else {
                next.at - (minuteCount(remaining) - 1) * MINUTE
            }
            val triggerAt = maxOf(now + 1_000L, nextChange)
            // The widget is only visible while the screen is on. Don't wake the device
            // or use the prayer alarms' allow-while-idle quota for this refresh.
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

        private data class Prayer(val at: Long, val key: String)

        private fun nextPrayer(context: Context, now: Long): Prayer? {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val saved = prefs.getString("flutter.notify_prayer_quiet_windows_v1", null) ?: return null
            val rows = runCatching { JSONArray(saved) }.getOrNull() ?: return null
            if (rows.length() % prayerKeys.size != 0) return null
            return (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONArray(index) ?: return@mapNotNull null
                val startsAt = row.optLong(0, -1L)
                if (startsAt <= 0) return@mapNotNull null
                val at = startsAt + 10 * MINUTE
                if (at <= now) return@mapNotNull null
                // The shared calendar saves these five prayer windows in order for each day.
                val key = prayerKeys[index % prayerKeys.size]
                val friday = key == "dhuhr" && Calendar.getInstance().apply {
                    timeInMillis = at
                }.get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY
                Prayer(at, if (friday) "friday" else key)
            }.minByOrNull { it.at }
        }

        private fun minuteCount(remaining: Long): Long =
            ((remaining + MINUTE - 1) / MINUTE).coerceIn(1L, 59L)

        private fun views(context: Context, now: Long, prayer: Prayer?): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.qoout_widget_next_prayer)
            views.setOnClickPendingIntent(
                R.id.widget_next_prayer_root,
                QooutSplash.widgetLaunch(context, 74107, "prayer"),
            )
            if (prayer == null) return views

            val remaining = prayer.at - now
            val hours = remaining >= HOUR
            val count = if (hours) remaining / HOUR else minuteCount(remaining)
            val digits = QooutNumerals.format(count.toString(), indic = true)
            val unit = when {
                count == 1L -> if (hours) "ساعة واحدة" else "دقيقة واحدة"
                count == 2L -> if (hours) "ساعتان" else "دقيقتان"
                count <= 10L -> "$digits ${if (hours) "ساعات" else "دقائق"}"
                else -> "$digits ${if (hours) "ساعة" else "دقيقة"}"
            }
            val caption = "تبقّى $unit على صلاة ${labels.getValue(prayer.key)}"
            val art = runCatching {
                drawCaption(context, "${if (hours) "h" else "m"}$count", prayer.key)
            }.getOrNull()
            views.setTextViewText(R.id.widget_next_prayer_message, caption)
            views.setViewVisibility(R.id.widget_next_prayer_art, if (art != null) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_next_prayer_message, if (art != null) View.GONE else View.VISIBLE)
            if (art != null) {
                views.setImageViewBitmap(R.id.widget_next_prayer_art, art)
                views.setContentDescription(R.id.widget_next_prayer_art, caption)
            }
            return views
        }

        private fun drawCaption(context: Context, amount: String, prayer: String): Bitmap {
            val prefix = context.assets.open("qoout_prayer_countdown/$amount.png").use {
                checkNotNull(BitmapFactory.decodeStream(it))
            }
            try {
                val suffix = context.assets.open("qoout_prayer_countdown/$prayer.png").use {
                    checkNotNull(BitmapFactory.decodeStream(it))
                }
                try {
                    val gap = 24
                    val bitmap = Bitmap.createBitmap(suffix.width + gap + prefix.width, suffix.height, Bitmap.Config.ARGB_8888)
                    Canvas(bitmap).apply {
                        drawBitmap(suffix, 0f, 0f, null)
                        drawBitmap(prefix, (suffix.width + gap).toFloat(), 0f, null)
                    }
                    if (bitmap.width <= 900) return bitmap
                    val scaled = Bitmap.createScaledBitmap(bitmap, 900,
                        (bitmap.height * 900 / bitmap.width).coerceAtLeast(1), true)
                    bitmap.recycle()
                    return scaled
                } finally {
                    suffix.recycle()
                }
            } finally {
                prefix.recycle()
            }
        }

        private fun tickIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context, 74106, Intent(context, QooutNextPrayerWidgetProvider::class.java).setAction(ACTION_TICK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
