package com.example.dhikr_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager

/** Optional links exposed by device manufacturers, separate from alarm scheduling. */
internal class AutostartSettings(private val activity: Activity) {
    private val unavailable = mutableSetOf<ComponentName>()

    private fun availableIntents(): Sequence<Intent> {
        val manager = activity.packageManager
        return components.asSequence().filterNot(unavailable::contains).mapNotNull { component ->
            val intent = Intent().setComponent(component)
            val info = manager.resolveActivity(intent, 0)?.activityInfo ?: return@mapNotNull null
            val systemFlags = ApplicationInfo.FLAG_SYSTEM or ApplicationInfo.FLAG_UPDATED_SYSTEM_APP
            if (!info.exported || !info.enabled || !info.applicationInfo.enabled ||
                (info.applicationInfo.flags and systemFlags) == 0
            ) return@mapNotNull null
            val permission = info.permission
            if (permission != null &&
                manager.checkPermission(permission, activity.packageName) != PackageManager.PERMISSION_GRANTED
            ) return@mapNotNull null
            intent
        }
    }

    fun isAvailable(): Boolean = availableIntents().any()

    fun open(): Boolean {
        for (intent in availableIntents()) {
            try {
                activity.startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                intent.component?.let(unavailable::add)
            } catch (_: SecurityException) {
                intent.component?.let(unavailable::add)
            }
        }
        return false
    }

    private companion object {
        val components = listOf(
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity"),
            ComponentName("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity"),
            ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
            ComponentName("com.oneplus.security", "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity"),
            ComponentName("com.asus.mobilemanager", "com.asus.mobilemanager.autostart.AutoStartActivity"),
            ComponentName("com.transsion.phonemaster", "com.cyin.himgr.autostart.AutoStartActivity"),
        )
    }
}
