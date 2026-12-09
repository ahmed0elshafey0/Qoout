package com.example.dhikr_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.icu.util.IslamicCalendar
import android.widget.RemoteViews
import java.util.Calendar
import java.util.Locale

class QooutDateWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        if (appWidgetIds.isEmpty()) return
        manager.updateAppWidget(appWidgetIds, views(context))
        val next = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 1)
            set(Calendar.MILLISECOND, 0)
        }
        context.getSystemService(AlarmManager::class.java)
            ?.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, rolloverIntent(context))
    }

    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(rolloverIntent(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ROLLOVER, Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val manager = AppWidgetManager.getInstance(context)
                val component = ComponentName(context, QooutDateWidgetProvider::class.java)
                onUpdate(context, manager, manager.getAppWidgetIds(component))
            }
        }
    }

    private fun rolloverIntent(context: Context) = PendingIntent.getBroadcast(
        context, 74104,
        Intent(context, QooutDateWidgetProvider::class.java).setAction(ROLLOVER),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun views(context: Context): RemoteViews {
        val today = Calendar.getInstance()
        val hijri = IslamicCalendar().apply {
            calculationType = IslamicCalendar.CalculationType.ISLAMIC_UMALQURA
            timeInMillis = today.timeInMillis
        }
        val weekday = today.get(Calendar.DAY_OF_WEEK) - Calendar.SUNDAY
        val gMonth = today.get(Calendar.MONTH)
        val hMonth = hijri.get(Calendar.MONTH)
        val indic = QooutNumerals.useIndic(context)
        val gDay = today.get(Calendar.DAY_OF_MONTH)
        val hDay = hijri.get(Calendar.DAY_OF_MONTH)
        val openCalendar = QooutSplash.widgetLaunch(context, 74105, "calendar")
        return RemoteViews(context.packageName, R.layout.qoout_widget_date).apply {
            setImageViewResource(R.id.widget_date_weekday, WEEKDAY_IMAGES[weekday])
            setContentDescription(R.id.widget_date_weekday, WEEKDAY_NAMES[weekday])
            setTextViewText(R.id.widget_date_gregorian_day, QooutNumerals.format(gDay.toString(), indic))
            setTextViewText(R.id.widget_date_hijri_day, QooutNumerals.format(hDay.toString(), indic))
            setImageViewResource(R.id.widget_date_gregorian_month, GREGORIAN_IMAGES[gMonth])
            setImageViewResource(R.id.widget_date_hijri_month, HIJRI_IMAGES[hMonth])
            setContentDescription(R.id.widget_date_gregorian_month,
                today.getDisplayName(Calendar.MONTH, Calendar.LONG, Locale("ar", "EG")))
            setContentDescription(R.id.widget_date_hijri_month, HIJRI_NAMES[hMonth])
            setOnClickPendingIntent(R.id.widget_date_root, openCalendar)
        }
    }

    companion object {
        internal fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, QooutDateWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, QooutDateWidgetProvider().views(context))
        }

        private const val ROLLOVER = "com.qoout.widget.DATE_ROLLOVER"
        // Calendar.DAY_OF_WEEK starts with Sunday.
        private val WEEKDAY_NAMES = arrayOf(
            "الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت",
        )
        private val WEEKDAY_IMAGES = intArrayOf(
            R.drawable.qoout_weekday_sunday, R.drawable.qoout_weekday_monday,
            R.drawable.qoout_weekday_tuesday, R.drawable.qoout_weekday_wednesday,
            R.drawable.qoout_weekday_thursday, R.drawable.qoout_weekday_friday,
            R.drawable.qoout_weekday_saturday,
        )
        private val HIJRI_NAMES = arrayOf(
            "محرّم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
            "رجب", "شعبان", "رمضان", "شوّال", "ذو القعدة", "ذو الحجة",
        )
        private val GREGORIAN_IMAGES = intArrayOf(
            R.drawable.qoout_month_g01, R.drawable.qoout_month_g02, R.drawable.qoout_month_g03,
            R.drawable.qoout_month_g04, R.drawable.qoout_month_g05, R.drawable.qoout_month_g06,
            R.drawable.qoout_month_g07, R.drawable.qoout_month_g08, R.drawable.qoout_month_g09,
            R.drawable.qoout_month_g10, R.drawable.qoout_month_g11, R.drawable.qoout_month_g12,
        )
        private val HIJRI_IMAGES = intArrayOf(
            R.drawable.qoout_month_h01, R.drawable.qoout_month_h02, R.drawable.qoout_month_h03,
            R.drawable.qoout_month_h04, R.drawable.qoout_month_h05, R.drawable.qoout_month_h06,
            R.drawable.qoout_month_h07, R.drawable.qoout_month_h08, R.drawable.qoout_month_h09,
            R.drawable.qoout_month_h10, R.drawable.qoout_month_h11, R.drawable.qoout_month_h12,
        )
    }
}
