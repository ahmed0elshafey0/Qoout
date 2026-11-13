package com.example.dhikr_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.text.SpannableString
import android.text.style.RelativeSizeSpan
import android.text.style.ForegroundColorSpan
import android.graphics.Color

object QooutWidgetStore {
    private const val PREFS = "qoout_home_widget_data"

    fun update(context: Context, values: Map<String, Any?>) {
        val editor = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        values.forEach { (key, value) ->
            when (value) {
                is Number -> editor.putInt(key, value.toInt())
                is Boolean -> editor.putBoolean(key, value)
                null -> editor.remove(key)
                else -> editor.putString(key, value.toString())
            }
        }
        editor.apply()
        refreshAll(context)
    }

    private fun value(context: Context, key: String, fallback: String = "—"): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(key, fallback) ?: fallback

    private fun int(context: Context, key: String, fallback: Int = 0): Int =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(key, fallback)

    fun refreshAll(context: Context) {
        updateProvider(context, QooutDashboardWidgetProvider::class.java, ::dashboardViews)
        updateProvider(context, QooutHadithWidgetProvider::class.java, ::hadithViews)
        updateProvider(context, QooutPrayerWidgetProvider::class.java, ::prayerViews)
    }

    private fun updateProvider(
        context: Context,
        provider: Class<out AppWidgetProvider>,
        createViews: (Context) -> RemoteViews,
    ) {
        val manager = AppWidgetManager.getInstance(context)
        val component = ComponentName(context, provider)
        manager.getAppWidgetIds(component).forEach { manager.updateAppWidget(it, createViews(context)) }
    }

    private fun openApp(context: Context, requestCode: Int, destination: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("qoout_notification_destination", destination)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun dashboardViews(context: Context) =
        RemoteViews(context.packageName, R.layout.qoout_widget_dashboard).apply {
            setTextViewText(R.id.widget_dashboard_date, value(context, "dashboard_date", "افتح قُوت لتحديث التاريخ"))
            setTextViewText(R.id.widget_dashboard_hijri, value(context, "dashboard_hijri", ""))
            val verse = value(context, "dashboard_quote", "ألا بذكر الله تطمئن القلوب").trim()
            val verseReference = value(context, "dashboard_quote_source", "الرعد: 28").trim()
            val inlineReference = verse.length <= 34
            val combinedVerse = if (verseReference.isBlank()) verse else if (inlineReference) {
                "$verse  ·  $verseReference"
            } else {
                "$verse\n$verseReference"
            }
            val styledVerse = SpannableString(combinedVerse)
            if (verseReference.isNotBlank()) {
                val referenceStart = combinedVerse.lastIndexOf(verseReference)
                if (referenceStart >= 0) {
                    styledVerse.setSpan(RelativeSizeSpan(0.58f), referenceStart, combinedVerse.length, 0)
                    styledVerse.setSpan(ForegroundColorSpan(Color.rgb(213, 224, 216)), referenceStart, combinedVerse.length, 0)
                }
            }
            setTextViewText(R.id.widget_dashboard_quote, styledVerse)
            setViewVisibility(R.id.widget_dashboard_quote_source, android.view.View.GONE)
            val dhikrCount = int(context, "dashboard_dhikr_count").coerceAtLeast(0)
            setTextViewText(R.id.widget_dashboard_count, "$dhikrCount / 30")
            setProgressBar(R.id.widget_dashboard_progress, 30, dhikrCount.coerceAtMost(30), false)
            setTextViewText(R.id.widget_dashboard_next, value(context, "dashboard_next_prayer", "الموقع غير محدد"))
            setOnClickPendingIntent(R.id.widget_dashboard_root, openApp(context, 74101, "home"))
        }

    private fun hadithViews(context: Context) =
        RemoteViews(context.packageName, R.layout.qoout_widget_hadith).apply {
            val hadithText = value(context, "hadith_text", "افتح قُوت لتحديث حديث اليوم")
            val explanation = value(context, "hadith_explanation", "")
            val reference = value(context, "hadith_reference", "")
            val grade = value(context, "hadith_grade", "")
            setTextViewText(R.id.widget_hadith_text, hadithText)
            setTextViewText(R.id.widget_hadith_explanation, explanation)
            setTextViewText(R.id.widget_hadith_reference, reference)
            setTextViewText(R.id.widget_hadith_grade, grade)
            setViewVisibility(
                R.id.widget_hadith_explanation_title,
                if (explanation.isBlank()) android.view.View.GONE else android.view.View.VISIBLE,
            )
            setViewVisibility(
                R.id.widget_hadith_explanation,
                if (explanation.isBlank()) android.view.View.GONE else android.view.View.VISIBLE,
            )
            setViewVisibility(
                R.id.widget_hadith_reference,
                if (reference.isBlank()) android.view.View.GONE else android.view.View.VISIBLE,
            )
            setViewVisibility(
                R.id.widget_hadith_grade,
                if (grade.isBlank()) android.view.View.GONE else android.view.View.VISIBLE,
            )
            setOnClickPendingIntent(R.id.widget_hadith_root, openApp(context, 74102, "home"))
        }

    private fun prayerViews(context: Context) =
        RemoteViews(context.packageName, R.layout.qoout_widget_prayers).apply {
            setTextViewText(R.id.widget_prayer_date, value(context, "prayer_date", "مواقيت اليوم"))
            setTextViewText(R.id.widget_prayer_next, value(context, "prayer_next", "الموقع غير محدد"))
            setTextViewText(R.id.widget_prayer_fajr, value(context, "prayer_fajr", "—"))
            setTextViewText(R.id.widget_prayer_dhuhr, value(context, "prayer_dhuhr", "—"))
            setTextViewText(R.id.widget_prayer_asr, value(context, "prayer_asr", "—"))
            setTextViewText(R.id.widget_prayer_maghrib, value(context, "prayer_maghrib", "—"))
            setTextViewText(R.id.widget_prayer_isha, value(context, "prayer_isha", "—"))
            setOnClickPendingIntent(R.id.widget_prayer_root, openApp(context, 74103, "prayer"))
        }

    fun dashboardForProvider(context: Context): RemoteViews = dashboardViews(context)
    fun hadithForProvider(context: Context): RemoteViews = hadithViews(context)
    fun prayerForProvider(context: Context): RemoteViews = prayerViews(context)
}

class QooutDashboardWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        appWidgetIds.forEach { manager.updateAppWidget(it, QooutWidgetStore.dashboardForProvider(context)) }
    }
}

class QooutHadithWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        appWidgetIds.forEach { manager.updateAppWidget(it, QooutWidgetStore.hadithForProvider(context)) }
    }
}

class QooutPrayerWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        appWidgetIds.forEach { manager.updateAppWidget(it, QooutWidgetStore.prayerForProvider(context)) }
    }
}
