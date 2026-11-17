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
    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val _enabled = MutableStateFlow(prefs.getStringSet(KEY_LAST_KNOWN, null).orEmpty().toSet())
    val enabled: StateFlow<Set<String>> = _enabled.asStateFlow()

    init {
        scope.launch {
            var sessionChanged = false
            session.signedIn.collectLatest {
                if (sessionChanged) _enabled.value = emptySet()
                sessionChanged = true
                if (!load()) network.whenBackOnline { load() }
            }
        }
    }

    private suspend fun load(): Boolean {
        val flags = attempt { api.features() }?.toSet() ?: return false
        _enabled.value = flags
        withContext(Dispatchers.IO) { prefs.edit().putStringSet(KEY_LAST_KNOWN, flags).apply() }
        return true
    }

    companion object {
        const val SCREENSHOTS = "SCREENSHOTS"
        const val SCREENSHOT_COMMENTS = "SCREENSHOT_COMMENTS"
        const val GLOBAL_LEADERBOARDS = "GLOBAL_LEADERBOARDS"
        const val GAME_LEADERBOARDS_EXTENDED = "GAME_LEADERBOARDS_EXTENDED"
        const val LEADERBOARD_REPORTS = "LEADERBOARD_REPORTS"
        private const val PREFS = "hydra_feature_flags"
        private const val KEY_LAST_KNOWN = "last_known"
    }
}
