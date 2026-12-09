package com.example.dhikr_app

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.LayerDrawable
import android.os.Build

internal object QooutSplash {
    private const val PREFERENCES = "qoout_splash"
    private const val LIGHT_KEY = "light_logo_color"
    private const val DARK_KEY = "dark_color"

    private val lightGreen = Color.parseColor("#166A46")
    private val darkGreen = Color.parseColor("#203B2C")
    private val lightBlue = Color.parseColor("#346782")
    private val darkBlue = Color.parseColor("#1F3E4E")
    private val lightCyan = Color.parseColor("#007070")
    private val darkCyan = Color.parseColor("#004F4F")
    private val lightColors = listOf(lightGreen, lightBlue, lightCyan)
    private val darkColors = listOf(darkGreen, darkBlue, darkCyan)
    private val lightThemes = listOf(R.style.QooutSplashGreen, R.style.QooutSplashBlue, R.style.QooutSplashCyan)
    private val darkThemes = listOf(R.style.QooutSplashDarkGreen, R.style.QooutSplashDarkBlue, R.style.QooutSplashDarkCyan)
    private val followSystemThemes = listOf(
        listOf(R.style.QooutSplashAutoGreenGreen, R.style.QooutSplashAutoGreenBlue, R.style.QooutSplashAutoGreenCyan, R.style.QooutSplashAutoGreenCustom),
        listOf(R.style.QooutSplashAutoBlueGreen, R.style.QooutSplashAutoBlueBlue, R.style.QooutSplashAutoBlueCyan, R.style.QooutSplashAutoBlueCustom),
        listOf(R.style.QooutSplashAutoCyanGreen, R.style.QooutSplashAutoCyanBlue, R.style.QooutSplashAutoCyanCyan, R.style.QooutSplashAutoCyanCustom),
        listOf(R.style.QooutSplashAutoCustomGreen, R.style.QooutSplashAutoCustomBlue, R.style.QooutSplashAutoCustomCyan, R.style.LaunchTheme),
    )

    fun widgetLaunch(context: Context, requestCode: Int, destination: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = "com.qoout.app.OPEN_WIDGET"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("qoout_notification_destination", destination)
        }
        return PendingIntent.getActivity(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun savedLogoColor(context: Context): Int {
        val settings = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val followSystem = settings.getBoolean("flutter.qoout_follow_system_appearance", true)
        val dark = if (followSystem) {
            (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
        } else {
            settings.getBoolean("flutter.dark_mode", false)
        }

        val colors = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
        return if (dark) {
            val fallback = if (settings.getString("flutter.qoout_dark_accent", "blue") == "green") {
                0xFF203B2C.toInt()
            } else {
                0xFF1F3E4E.toInt()
            }
            colors.getInt(DARK_KEY, fallback)
        } else {
            val fallback = when (settings.getString("flutter.qoout_light_accent", "green")) {
                "blue", "gold", "#346782" -> 0xFF346782.toInt()
                else -> 0xFF166A46.toInt()
            }
            colors.getInt(LIGHT_KEY, fallback)
        }
    }

    fun install(activity: Activity) {
        showLoadingBackground(activity, savedLogoColor(activity))
        if (Build.VERSION.SDK_INT >= 29) {
            activity.window.decorView.setForceDarkAllowed(false)
        }
        if (Build.VERSION.SDK_INT >= 31) {
            // The theme saved on the last settings change applies to the next cold start.
            activity.splashScreen.setOnExitAnimationListener { view ->
                view.remove()
            }
        }
    }

    private fun brandedBackground(context: Context, color: Int): LayerDrawable =
        (context.getDrawable(R.drawable.launch_background)!!.mutate() as LayerDrawable).apply {
            setDrawable(0, ColorDrawable(color))
            getDrawable(1).setTint(Color.WHITE)
        }

    private fun showLoadingBackground(activity: Activity, color: Int) {
        activity.window.setBackgroundDrawable(brandedBackground(activity, color))
    }

    fun saveColors(activity: Activity, lightColor: Int, darkColor: Int, dark: Boolean, initial: Boolean, followSystem: Boolean) {
        val saved = activity.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
        if (saved.getInt(LIGHT_KEY, 0) != lightColor || saved.getInt(DARK_KEY, 0) != darkColor) {
            saved.edit().putInt(LIGHT_KEY, lightColor).putInt(DARK_KEY, darkColor).apply()
        }
        if (initial) showLoadingBackground(activity, if (dark) darkColor else lightColor)
        rememberSystemTheme(activity, lightColor, darkColor, dark, followSystem)
    }

    private fun rememberSystemTheme(activity: Activity, lightColor: Int, darkColor: Int, darkMode: Boolean, followSystem: Boolean) {
        if (Build.VERSION.SDK_INT < 31) return

        val light = lightColors.indexOf(lightColor)
        val dark = darkColors.indexOf(darkColor)
        // Android's starting window uses resources before application code runs.
        // The last row and column use a neutral resource for an exact color
        // outside the native presets, while keeping the other mode's preset.
        val theme = if (followSystem) {
            val lightIndex = if (light >= 0) light else lightColors.size
            val darkIndex = if (dark >= 0) dark else darkColors.size
            followSystemThemes[lightIndex][darkIndex]
        } else if (darkMode) {
            darkThemes.getOrNull(dark) ?: R.style.LaunchTheme
        } else {
            lightThemes.getOrNull(light) ?: R.style.LaunchTheme
        }
        activity.splashScreen.setSplashScreenTheme(theme)
    }
}
