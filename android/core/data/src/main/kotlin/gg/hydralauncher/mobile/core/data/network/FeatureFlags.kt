package gg.hydralauncher.mobile.core.data.network

import android.content.Context
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.network.HydraApi
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Singleton
internal class FeatureFlags @Inject constructor(
    @ApplicationContext context: Context,
    private val api: HydraApi,
    session: SessionRepository,
    network: NetworkMonitor,
    @ApplicationScope scope: CoroutineScope,
) {
    private val prefs by lazy { context.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val _enabled = MutableStateFlow<Set<String>>(emptySet())
    val enabled: StateFlow<Set<String>> = _enabled.asStateFlow()
    private val _known = MutableStateFlow(false)
    val known: StateFlow<Boolean> = _known.asStateFlow()

    init {
        scope.launch {
            val cached = withContext(Dispatchers.IO) { prefs.getStringSet(KEY_LAST_KNOWN, null)?.toSet() }
            if (cached != null) _enabled.compareAndSet(emptySet(), cached)
            _known.value = true
            var wasSignedIn = false
            session.signedIn.collectLatest { signedIn ->
                if (wasSignedIn && !signedIn) {
                    _known.value = false
                    _enabled.value = emptySet()
                    withContext(Dispatchers.IO) { prefs.edit().remove(KEY_LAST_KNOWN).apply() }
                }
                wasSignedIn = signedIn
                if (!load()) network.whenBackOnline { load() }
            }
        }
    }

    private suspend fun load(): Boolean {
        val flags = attempt { api.features() }?.toSet() ?: return false
        _enabled.value = flags
        _known.value = true
        withContext(Dispatchers.IO) { prefs.edit().putStringSet(KEY_LAST_KNOWN, flags).apply() }
        return true
    }

    companion object {
        const val SCREENSHOTS = "SCREENSHOTS"
        const val SCREENSHOT_COMMENTS = "SCREENSHOT_COMMENTS"
        const val GLOBAL_LEADERBOARDS = "GLOBAL_LEADERBOARDS"
        const val GAME_LEADERBOARDS_EXTENDED = "GAME_LEADERBOARDS_EXTENDED"
        const val LEADERBOARD_REPORTS = "LEADERBOARD_REPORTS"
        const val RECOMPILATIONS = "RECOMPILATIONS"
        const val PUSH_NOTIFICATIONS = "PUSH_NOTIFICATIONS"
        private const val PREFS = "hydra_feature_flags"
        private const val KEY_LAST_KNOWN = "last_known"
    }
}
