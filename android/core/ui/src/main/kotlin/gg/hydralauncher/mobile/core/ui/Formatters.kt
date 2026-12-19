package gg.hydralauncher.mobile.core.ui

import android.icu.text.CompactDecimalFormat
import android.text.format.DateFormat
import android.text.format.DateUtils
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt

/** 8 → "8m", 72 → "1h 12m", 1080 → "18h". */
@Composable
fun formatPlaytime(minutes: Int): String {
    if (minutes < 60) return stringResource(R.string.core_ui_library_minutes_short, minutes)
    val hours = minutes / 60
    val rest = minutes % 60
    return if (hours < 10 && rest != 0) {
        stringResource(R.string.core_ui_hours_minutes_short, hours, rest)
    } else {
        stringResource(R.string.core_ui_library_hours_short, hours)
    }
}

/**
 * "2 days ago", "Yesterday", "3 hours ago"; a date from a week on. [resolution] is the smallest
 * step shown. [inSentence] drops the capital for text that follows other words ("Last played
 * yesterday"), except on dates, whose month name may need it.
 */
@Composable
fun formatRelativeTime(
    epochMillis: Long,
    now: Long = System.currentTimeMillis(),
    resolution: Long = DateUtils.MINUTE_IN_MILLIS,
    inSentence: Boolean = false,
): String {
    val age = now - epochMillis
    val text = if (age < DateUtils.MINUTE_IN_MILLIS && resolution <= DateUtils.MINUTE_IN_MILLIS) {
        stringResource(R.string.core_ui_now)
    } else {
        DateUtils.getRelativeTimeSpanString(epochMillis, now, resolution).toString()
    }
    return if (inSentence && age < DateUtils.WEEK_IN_MILLIS) text.replaceFirstChar { it.lowercase() } else text
}

private const val COMPACT_MAX_FRACTION_DIGITS = 1

/** 1_200_000 → "1.2M", 18_400 → "18.4K", with the language's own units ("1,2 млн"). */
fun formatCompact(value: Long): String =
    CompactDecimalFormat.getInstance(Locale.getDefault(), CompactDecimalFormat.CompactStyle.SHORT)
        .apply { maximumFractionDigits = COMPACT_MAX_FRACTION_DIGITS }
        .format(value)

fun formatRating(value: Double): String = String.format(Locale.getDefault(), "%.1f", value)

fun formatPercent(value: Double): String =
    if (value >= 10) "${value.roundToInt()}%" else String.format(Locale.getDefault(), "%.1f%%", value)

/** A formatter for the fields in [skeleton] ("MMMd"), ordered the way [locale] writes them: "Dec 18", "18 дек.". */
fun dateFormatter(skeleton: String, locale: Locale = Locale.getDefault()): DateTimeFormatter =
    DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, skeleton), locale)

@Composable
fun ProfileVisibility.label(): String = stringResource(
    when (this) {
        ProfileVisibility.Public -> R.string.core_ui_visibility_public
        ProfileVisibility.FriendsOnly -> R.string.core_ui_visibility_friends
        ProfileVisibility.Private -> R.string.core_ui_visibility_private
    },
)

/**
 * "pt" → "Portuguese", named in [displayLocale] and capitalised as a label, like desktop's
 * Intl.DisplayNames. Codes Android can't name come back upper-cased ("XX").
 */
fun languageName(code: String, displayLocale: Locale = Locale.getDefault()): String {
    val name = Locale.forLanguageTag(code).getDisplayLanguage(displayLocale)
    if (name.isBlank() || name.equals(code, ignoreCase = true)) return code.uppercase(displayLocale)
    return name.replaceFirstChar { if (it.isLowerCase()) it.titlecase(displayLocale) else it.toString() }
}
