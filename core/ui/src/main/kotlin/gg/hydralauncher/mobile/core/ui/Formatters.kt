package gg.hydralauncher.mobile.core.ui

import android.text.format.DateUtils
import java.util.Locale
import kotlin.math.roundToInt

/** 8 → "8m", 72 → "1h 12m", 1080 → "18h". */
fun formatPlaytime(minutes: Int): String {
    if (minutes < 60) return "${minutes}m"
    val hours = minutes / 60
    val rest = minutes % 60
    return if (hours < 10 && rest != 0) "${hours}h ${rest}m" else "${hours}h"
}

/** "2 days ago", "Yesterday", "3 hours ago". */
fun formatRelativeTime(epochMillis: Long, now: Long = System.currentTimeMillis()): String {
    if (now - epochMillis < DateUtils.MINUTE_IN_MILLIS) return "Now"
    return DateUtils.getRelativeTimeSpanString(epochMillis, now, DateUtils.MINUTE_IN_MILLIS).toString()
}

/** 1_200_000 → "1.2M", 18_400 → "18.4K". */
fun formatCompact(value: Long): String = when {
    value >= 1_000_000 -> String.format(Locale.US, "%.1fM", value / 1_000_000.0).replace(".0M", "M")
    value >= 1_000 -> String.format(Locale.US, "%.1fK", value / 1_000.0).replace(".0K", "K")
    else -> value.toString()
}

fun formatRating(value: Double): String = String.format(Locale.US, "%.1f", value)

fun formatPercent(value: Double): String =
    if (value >= 10) "${value.roundToInt()}%" else String.format(Locale.US, "%.1f%%", value)
