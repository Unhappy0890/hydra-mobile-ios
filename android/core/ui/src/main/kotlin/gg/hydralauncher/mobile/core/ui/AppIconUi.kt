package gg.hydralauncher.mobile.core.ui

import android.content.ComponentName
import android.content.Context
import gg.hydralauncher.mobile.core.model.AppIcon

fun AppIcon.launcherEntry(context: Context): ComponentName {
    val entry = when (this) {
        AppIcon.Default -> "MainActivity"
        AppIcon.Hydra -> "HydraIcon"
        AppIcon.Graphite -> "GraphiteIcon"
        AppIcon.Bone -> "BoneIcon"
        AppIcon.Christmas -> "ChristmasIcon"
        AppIcon.Cloud -> "CloudIcon"
        AppIcon.CloudTeal -> "CloudTealIcon"
        AppIcon.CloudDesktop -> "CloudDesktopIcon"
        AppIcon.Neo -> "NeoIcon"
        AppIcon.Recap2026 -> "Recap2026Icon"
    }
    return ComponentName(context.packageName, "gg.hydralauncher.mobile.$entry")
}
