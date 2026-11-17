package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.network.HydraApi
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

@Singleton
internal class FeatureFlags @Inject constructor(
    private val api: HydraApi,
    session: SessionRepository,
    network: NetworkMonitor,
    @ApplicationScope scope: CoroutineScope,
) {
    private val _enabled = MutableStateFlow<Set<String>>(emptySet())
    val enabled: StateFlow<Set<String>> = _enabled.asStateFlow()

    init {
        scope.launch {
            session.signedIn.collectLatest {
                _enabled.value = emptySet()
                if (!load()) network.whenBackOnline { load() }
            }
        }
    }

    private suspend fun load(): Boolean {
        val flags = attempt { api.features() } ?: return false
        _enabled.value = flags.toSet()
        return true
    }

    companion object {
        const val SCREENSHOTS = "SCREENSHOTS"
        const val SCREENSHOT_COMMENTS = "SCREENSHOT_COMMENTS"
    }
}
