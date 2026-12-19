package gg.hydralauncher.mobile.analytics

import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.UserProfile
import kotlin.math.roundToLong
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

internal data class Sampling(val usage: Boolean, val detail: Boolean) {
    companion object {
        val Off = Sampling(usage = false, detail = false)
    }
}

@Serializable
private data class Share(val percent: Double = MAX_PERCENT, val detailPercent: Double = MAX_PERCENT)

@Serializable
private data class SettingsFile(val version: Int = 0, val enabled: Boolean = false, val mobile: Share = Share())

private val settingsJson = Json { ignoreUnknownKeys = true }

internal fun samplingOf(settingsText: String, bucket: Int): Sampling {
    val file = runCatching { settingsJson.decodeFromString<SettingsFile>(settingsText) }.getOrNull() ?: return Sampling.Off
    val shares = listOf(file.mobile.percent, file.mobile.detailPercent)
    if (file.version != SETTINGS_VERSION || !file.enabled || shares.any { it !in 0.0..MAX_PERCENT }) return Sampling.Off
    val usage = bucket < file.mobile.percent * BUCKETS_PER_PERCENT
    return Sampling(usage = usage, detail = usage && bucket < file.mobile.detailPercent * BUCKETS_PER_PERCENT)
}

internal fun screenNameOf(route: String?): String {
    val name = route.orEmpty()
        .substringBefore('/')
        .substringBefore('?')
        .substringAfterLast('.')
        .removeSuffix("Route")
        .replace(WordStart, "_")
        .lowercase()
    return if (ScreenName.matches(name)) name else OTHER
}

internal fun publicIdOf(id: String?): String? = id?.takeIf(PublicId::matches)

internal fun usersOf(restored: Flow<Boolean>, signedIn: Flow<Boolean>, me: Flow<UserProfile>): Flow<String> =
    combine(restored, signedIn, me) { restored, signedIn, me ->
        when {
            !restored -> null
            !signedIn -> SIGNED_OUT
            else -> publicIdOf(me.user.id.takeUnless { it in ProfileRepository.PLACEHOLDER_IDS })
        }
    }.filterNotNull().distinctUntilChanged()

internal fun versionOf(name: String?): String = name?.takeIf(VersionName::matches) ?: OTHER

internal fun languageOf(code: String): String = code.lowercase().takeIf(Language::matches) ?: "en"

internal data class DayCount(val day: String = "", val events: Int = 0) {
    fun take(today: String, detail: Boolean): DayCount? {
        val used = if (day == today) events else 0
        val max = if (detail) MAX_DETAIL_EVENTS_PER_DAY else MAX_EVENTS_PER_DAY
        return if (used < max) DayCount(today, used + 1) else null
    }
}

internal class UiSummary {
    private val screens = mutableMapOf<String, Int>()
    private val screenMillis = mutableMapOf<String, Long>()
    private var screen: String? = null
    private var countedAt: Long? = null

    fun show(name: String, now: Long) {
        count(now)
        screen = name
        screens.merge(name, 1, Int::plus)
    }

    fun resume(now: Long) {
        countedAt = now
    }

    fun restart(now: Long) {
        screens.clear()
        screenMillis.clear()
        if (countedAt != null) countedAt = now
    }

    fun pause(now: Long) {
        count(now)
        countedAt = null
    }

    fun take(): Map<String, Any>? {
        val totalMillis = screenMillis.values.sum()
        val properties = mapOf(
            "screens" to screens.toMap(),
            "screen_seconds" to screenMillis.mapValues { secondsOf(it.value) },
            "duration_s" to secondsOf(totalMillis),
        )
        val empty = screens.isEmpty() && totalMillis < MILLIS_PER_SECOND
        screens.clear()
        screenMillis.clear()
        return properties.takeUnless { empty }
    }

    private fun count(now: Long) {
        val since = countedAt ?: return
        countedAt = now
        screen?.let { screenMillis.merge(it, now - since, Long::plus) }
    }

    private fun secondsOf(millis: Long): Double =
        (millis * TENTHS_PER_SECOND / MILLIS_PER_SECOND).roundToLong() / TENTHS_PER_SECOND
}

private const val SETTINGS_VERSION = 1
private const val MAX_PERCENT = 100.0
private const val BUCKETS_PER_PERCENT = 100
internal const val BUCKETS = 10_000
internal const val SIGNED_OUT = ""
private const val MAX_EVENTS_PER_DAY = 60
private const val MAX_DETAIL_EVENTS_PER_DAY = 40
private const val MILLIS_PER_SECOND = 1_000
private const val TENTHS_PER_SECOND = 10.0
private const val OTHER = "other"
private val WordStart = Regex("(?<=[a-z0-9])(?=[A-Z])")
private val ScreenName = Regex("^[a-z0-9_]{1,64}$")
private val PublicId = Regex("^[A-Za-z0-9_-]{1,200}$")
private val VersionName = Regex("^[0-9][A-Za-z0-9.+-]{0,31}$")
private val Language = Regex("^[a-z]{2,3}$")
