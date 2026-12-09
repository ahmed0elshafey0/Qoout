package com.example.dhikr_app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import androidx.core.graphics.ColorUtils

object QooutWidgetStore {
    private const val PREFS = "qoout_home_widget_data"

    private const val ACCENT_KEY = "app_icon_accent"
    private const val HADITH_BADGE_BACKGROUND_KEY = "dark_home_logo_background"

    fun accent(context: Context): Int =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getInt(ACCENT_KEY, 0xFF166A46.toInt())

    fun updateAppearance(context: Context, accent: Int, hadithBadgeBackground: Int) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val accentChanged = prefs.getInt(ACCENT_KEY, 0) != accent
        val badgeChanged = prefs.getInt(HADITH_BADGE_BACKGROUND_KEY, 0) != hadithBadgeBackground
        if (!accentChanged && !badgeChanged) return

        prefs.edit().putInt(ACCENT_KEY, accent).putInt(HADITH_BADGE_BACKGROUND_KEY, hadithBadgeBackground).apply()
        refreshAll(context)
        if (accentChanged) QooutPrayerTimesWidgetProvider.refresh(context)
    }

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

    fun refreshAll(context: Context) {
        updateProvider(context, QooutHadithWidgetProvider::class.java, ::hadithViews)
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

    private fun hadithViews(context: Context) =
        RemoteViews(context.packageName, R.layout.qoout_widget_hadith).apply {
            val indic = QooutNumerals.useIndic(context)
            val color = accent(context)
            val badgeBackground = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getInt(HADITH_BADGE_BACKGROUND_KEY, ContextCompat.getColor(context, R.color.qoout_hadith_badge_default))
            setInt(R.id.widget_hadith_brand_pill, "setColorFilter", badgeBackground)
            setInt(R.id.widget_hadith_grade_pill, "setColorFilter", badgeBackground)
            val hadithTextColor = ColorUtils.blendARGB(color, Color.WHITE, 0.26f)
            setTextColor(R.id.widget_hadith_text, hadithTextColor)
            setTextColor(R.id.widget_hadith_reference, color)
            val hadithText = value(context, "hadith_text", "افتح قُوت لتحديث حديث اليوم")
            val explanation = value(context, "hadith_explanation", "")
            val reference = value(context, "hadith_reference", "")
            val grade = value(context, "hadith_grade", "")
            setTextViewText(R.id.widget_hadith_text, QooutNumerals.format(hadithText, indic))
            setTextViewText(R.id.widget_hadith_explanation, QooutNumerals.format(explanation, indic))
            setTextViewText(R.id.widget_hadith_reference, QooutNumerals.format(reference, indic))
            setTextViewText(R.id.widget_hadith_grade, QooutNumerals.format(grade, indic))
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
                R.id.widget_hadith_grade_badge,
                if (grade.isBlank()) android.view.View.GONE else android.view.View.VISIBLE,
            )
            setOnClickPendingIntent(R.id.widget_hadith_root, QooutSplash.widgetLaunch(context, 74102, "home"))
        }

    fun hadithForProvider(context: Context): RemoteViews = hadithViews(context)
}

class QooutHadithWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        manager.updateAppWidget(appWidgetIds, QooutWidgetStore.hadithForProvider(context))
    }
}
