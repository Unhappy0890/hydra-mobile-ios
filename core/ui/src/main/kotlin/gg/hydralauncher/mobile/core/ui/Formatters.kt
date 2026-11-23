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
    value >= 999_950 -> compact(value / 1_000_000.0, "M")
    value >= 1_000 -> compact(value / 1_000.0, "K")
    else -> value.toString()
}

private fun compact(scaled: Double, unit: String): String = String.format(Locale.US, "%.1f", scaled).removeSuffix(".0") + unit

fun formatRating(value: Double): String = String.format(Locale.US, "%.1f", value)

fun formatPercent(value: Double): String =
    if (value >= 10) "${value.roundToInt()}%" else String.format(Locale.US, "%.1f%%", value)

/**
 * "pt" → "Portuguese", named in [displayLocale] and capitalised as a label, like desktop's
 * Intl.DisplayNames. Codes Android can't name come back upper-cased ("XX").
 */
fun languageName(code: String, displayLocale: Locale = Locale.getDefault()): String {
    val name = Locale.forLanguageTag(code).getDisplayLanguage(displayLocale)
    if (name.isBlank() || name.equals(code, ignoreCase = true)) return code.uppercase(displayLocale)
    return name.replaceFirstChar { if (it.isLowerCase()) it.titlecase(displayLocale) else it.toString() }
}
