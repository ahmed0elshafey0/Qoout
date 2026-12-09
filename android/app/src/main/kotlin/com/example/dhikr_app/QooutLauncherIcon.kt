package com.example.dhikr_app

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.content.Intent
import android.os.Build

internal object QooutLauncherIcon {
    private const val defaultColor = "166a46"

    fun restoreGreen(context: Context) {
        val colors = context.resources.getStringArray(R.array.qoout_launcher_colors)
        val manager = context.packageManager
        val changes = colors.mapNotNull { color ->
            val component = ComponentName(context, "${MainActivity::class.java.name.substringBeforeLast('.')}.Launcher_$color")
            val current = manager.getComponentEnabledSetting(component)
            val enabled = current == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                (current == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && color == defaultColor)
            val shouldEnable = color == defaultColor
            if (enabled == shouldEnable) null else component to if (shouldEnable) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
        }
        if (changes.isEmpty()) return
        val flags = PackageManager.DONT_KILL_APP
        if (Build.VERSION.SDK_INT >= 33) {
            manager.setComponentEnabledSettings(changes.map { (component, state) ->
                PackageManager.ComponentEnabledSetting(component, state, flags)
            })
        } else {
            // Keep an available launcher entry while transitioning on older Android versions.
            changes.sortedBy { it.second }.forEach { (component, state) ->
                manager.setComponentEnabledSetting(component, state, flags)
            }
        }
    }
}

class QooutLauncherIconUpgradeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            QooutLauncherIcon.restoreGreen(context)
            QooutWidgetStore.refreshAll(context)
        }
    }
}
