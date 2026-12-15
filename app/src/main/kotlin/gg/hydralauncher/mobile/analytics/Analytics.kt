package gg.hydralauncher.mobile.analytics

import android.content.Context
import android.os.Process
import android.os.SystemClock
import com.posthog.PersonProfiles
import com.posthog.PostHog
import com.posthog.android.PostHogAndroid
import com.posthog.android.PostHogAndroidConfig
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.BuildConfig
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.push.AppForeground
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.random.Random
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Singleton
class Analytics @Inject constructor(
    @ApplicationContext private val context: Context,
    private val displayPreferences: DisplayPreferencesRepository,
    private val sessionRepository: SessionRepository,
    private val profileRepository: ProfileRepository,
    private val appForeground: AppForeground,
) {
    private val available =
        !BuildConfig.DEBUG && BuildConfig.POSTHOG_TOKEN.isNotEmpty() && BuildConfig.ANALYTICS_CONFIG_URL.isNotEmpty()
    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default.limitedParallelism(1))
    private val sampling = MutableStateFlow(if (available) null else Sampling.Off)
    private val summary = UiSummary()
    private val startReported = AtomicBoolean(false)
    private var configured = false
    private var user: String? = null

    fun start() {
        if (!available) return
        scope.launch {
            displayPreferences.preferences.map { it.usageAnalytics }.distinctUntilChanged().collect(::setEnabled)
        }
        scope.launch { followUser() }
        scope.launch { followForeground() }
    }

    fun started() {
        if (startReported.getAndSet(true)) return
        val startMillis = SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime()
        capture("app_start", if (startMillis <= MAX_START_MILLIS) mapOf("start_ms" to startMillis) else emptyMap())
        whenOn { reportUpdate() }
    }

    fun screen(name: String) {
        scope.launch { summary.show(name, SystemClock.elapsedRealtime()) }
        whenOn(detail = true) { PostHog.screen(name) }
    }

    fun pushOpened(kind: String) = capture("push_open", mapOf("kind" to kind))

    private suspend fun setEnabled(enabled: Boolean) {
        summary.restart(SystemClock.elapsedRealtime())
        if (!enabled) {
            sampling.value = Sampling.Off
            if (configured) {
                PostHog.optOut()
                PostHog.reset()
                prefs.edit().remove(KEY_IDENTIFIED_AS).apply()
            }
            File(context.cacheDir, "$QUEUE_FOLDER/${BuildConfig.POSTHOG_TOKEN}").listFiles()?.forEach(File::delete)
            return
        }
        val next = fetchSampling()
        if (next.usage) {
            if (!configured) configure()
            PostHog.optIn()
            identify()
        }
        sampling.value = next
    }

    private fun configure() {
        val common = mapOf(
            "app" to "mobile",
            "environment" to "production",
            "platform" to "android",
            "locale" to languageOf(Locale.getDefault().language),
            "app_version" to appVersion(),
        )
        val config = PostHogAndroidConfig(BuildConfig.POSTHOG_TOKEN, HOST).apply {
            captureApplicationLifecycleEvents = false
            captureDeepLinks = false
            captureScreenViews = false
            captureElementInteractions = false
            captureRageClicks = false
            captureDeadClicks = false
            capturePushNotificationSubscriptions = false
            capturePushNotificationOpened = false
            sessionReplay = false
            preloadFeatureFlags = false
            sendFeatureFlagEvent = false
            surveys = false
            personProfiles = PersonProfiles.IDENTIFIED_ONLY
            addBeforeSend { event ->
                val allowed = event.event == IDENTIFY_EVENT || takeFromToday(detail = event.event == SCREEN_EVENT)
                val properties = event.properties.orEmpty() - DEVICE_DETAILS + common
                event.takeIf { allowed }?.copy(properties = properties.toMutableMap())
            }
        }
        PostHogAndroid.setup(context, config)
        configured = true
    }

    private suspend fun fetchSampling(): Sampling = withContext(Dispatchers.IO) {
        runCatching {
            val connection = URL(BuildConfig.ANALYTICS_CONFIG_URL).openConnection() as HttpURLConnection
            connection.connectTimeout = SETTINGS_TIMEOUT_MILLIS
            connection.readTimeout = SETTINGS_TIMEOUT_MILLIS
            try {
                connection.inputStream.bufferedReader().use { it.readText() }
            } finally {
                connection.disconnect()
            }
        }.map { samplingOf(it, bucket()) }.getOrDefault(Sampling.Off)
    }

    private fun bucket(): Int {
        val stored = prefs.getInt(KEY_BUCKET, -1)
        if (stored in 0 until BUCKETS) return stored
        return Random.nextInt(BUCKETS).also { prefs.edit().putInt(KEY_BUCKET, it).apply() }
    }

    @Synchronized
    private fun takeFromToday(detail: Boolean): Boolean {
        val counted = DayCount(prefs.getString(KEY_DAY, "").orEmpty(), prefs.getInt(KEY_DAY_EVENTS, 0))
        val next = counted.take(LocalDate.now(ZoneOffset.UTC).toString(), detail) ?: return false
        prefs.edit().putString(KEY_DAY, next.day).putInt(KEY_DAY_EVENTS, next.events).apply()
        return true
    }

    private suspend fun followUser() {
        var previous: String? = null
        combine(sessionRepository.restored, sessionRepository.signedIn, profileRepository.me) { restored, signedIn, me ->
            when {
                !restored -> null
                !signedIn -> SIGNED_OUT
                else -> publicIdOf(me.user.id.takeIf { it != ProfileRepository.SELF })
            }
        }.filterNotNull().distinctUntilChanged().collect { current ->
            val before = previous
            previous = current
            if (before != null && current == SIGNED_OUT) {
                sendSummary()
                capture("sign_out")
            }
            user = current
            whenOn { identify() }
            if (before == SIGNED_OUT) capture("sign_in")
        }
    }

    private fun identify() {
        val current = user ?: return
        val known = prefs.getString(KEY_IDENTIFIED_AS, SIGNED_OUT).orEmpty()
        if (current == known) return
        if (known != SIGNED_OUT) PostHog.reset()
        if (current != SIGNED_OUT) PostHog.identify(current)
        prefs.edit().putString(KEY_IDENTIFIED_AS, current).apply()
    }

    private suspend fun followForeground() {
        appForeground.foreground.collectLatest { foreground ->
            val now = SystemClock.elapsedRealtime()
            if (foreground) {
                summary.resume(now)
            } else {
                summary.pause(now)
                delay(BACKGROUND_GRACE_MILLIS)
                sendSummary()
            }
        }
    }

    private fun sendSummary() {
        val counts = summary.take() ?: return
        capture("ui_summary", counts)
        whenOn { PostHog.flush() }
    }

    private fun reportUpdate() {
        val version = appVersion()
        val last = prefs.getString(KEY_LAST_VERSION, null)
        if (last == version) return
        prefs.edit().putString(KEY_LAST_VERSION, version).apply()
        if (last != null) PostHog.capture("update_installed", properties = mapOf("from" to last, "to" to version))
    }

    private fun appVersion(): String =
        versionOf(runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull())

    private fun capture(event: String, properties: Map<String, Any> = emptyMap()) {
        val at = Date()
        whenOn { PostHog.capture(event, properties = properties, timestamp = at) }
    }

    private fun whenOn(detail: Boolean = false, action: () -> Unit) {
        scope.launch {
            val current = sampling.filterNotNull().first()
            if (current.usage && (current.detail || !detail)) action()
        }
    }

    private companion object {
        const val HOST = "https://posthog.hydralauncher.gg"
        const val PREFS = "hydra_analytics"
        const val QUEUE_FOLDER = "posthog-disk-queue"
        const val KEY_BUCKET = "bucket"
        const val KEY_DAY = "day"
        const val KEY_DAY_EVENTS = "day_events"
        const val KEY_IDENTIFIED_AS = "identified_as"
        const val KEY_LAST_VERSION = "last_version"
        const val SIGNED_OUT = ""
        const val SCREEN_EVENT = "\$screen"
        const val IDENTIFY_EVENT = "\$identify"
        const val MAX_START_MILLIS = 60_000L
        val DEVICE_DETAILS = setOf(
            "\$device_name",
            "\$locale",
            "\$network_bluetooth",
            "\$network_carrier",
            "\$network_cellular",
            "\$network_wifi",
            "\$raw_user_agent",
            "\$timezone",
            "\$user_agent",
        )
        const val SETTINGS_TIMEOUT_MILLIS = 15_000
        const val BACKGROUND_GRACE_MILLIS = 2_000L
    }
}
