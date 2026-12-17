package gg.hydralauncher.mobile.core.ui

import android.content.ComponentName
import android.content.Context
import gg.hydralauncher.mobile.core.model.AppIcon

fun AppIcon.launcherEntry(context: Context): ComponentName {
    val entry = when (this) {
        AppIcon.Default -> "MainActivity"
        AppIcon.Graphite -> "GraphiteIcon"
        AppIcon.Bone -> "BoneIcon"
        AppIcon.Cloud -> "CloudIcon"
        AppIcon.CloudTeal -> "CloudTealIcon"
    }
    return ComponentName(context.packageName, "gg.hydralauncher.mobile.$entry")
}
