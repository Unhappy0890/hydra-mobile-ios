package gg.hydralauncher.mobile

import android.content.Context
import android.content.pm.PackageManager
import android.content.pm.PackageManager.ComponentEnabledSetting
import android.os.Build
import gg.hydralauncher.mobile.core.model.AppIcon
import gg.hydralauncher.mobile.core.ui.launcherEntry

internal fun Context.applyLauncherIcon(icon: AppIcon) {
    if (AppIcon.entries.all { isLauncherEntryEnabled(it) == (it == icon) }) return
    val states = AppIcon.entries.sortedByDescending { it == icon }.map {
        it.launcherEntry(this) to
            if (it == icon) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        packageManager.setComponentEnabledSettings(
            states.map { (entry, state) -> ComponentEnabledSetting(entry, state, PackageManager.DONT_KILL_APP) },
        )
    } else {
        states.forEach { (entry, state) -> packageManager.setComponentEnabledSetting(entry, state, PackageManager.DONT_KILL_APP) }
    }
}

private fun Context.isLauncherEntryEnabled(icon: AppIcon): Boolean =
    when (packageManager.getComponentEnabledSetting(icon.launcherEntry(this))) {
        PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> icon == AppIcon.Default
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
        else -> false
    }
