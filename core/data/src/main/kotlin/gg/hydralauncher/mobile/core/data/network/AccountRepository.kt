package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.MeDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.updateAndGet
import kotlinx.coroutines.launch

/**
 * The signed-in user as `GET /profile/me` reports them, shared by the profile and settings.
 * The last copy is kept on the device, so it shows at once and offline.
 */
@Singleton
internal class AccountRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    private val offline: OfflineStore,
    network: NetworkMonitor,
    @ApplicationScope private val scope: CoroutineScope,
) {
    private val state = MutableStateFlow<MeDto?>(null)

    /** Null when signed out, or signed in but never loaded on this device. */
    val me: StateFlow<MeDto?> = state.asStateFlow()

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                state.value = null
                if (!signedIn) return@collectLatest
                offline.read(Shelf.Account, KEY, MeDto.serializer())?.let { state.value = it }
                refresh()
                network.whenBackOnline { refresh() }
            }
        }
    }

    /** The account, loading it first if it hasn't been yet; null when that fails or signed out. */
    suspend fun current(): MeDto? = state.value ?: if (session.signedIn.value) refresh() else null

    /** The account from the API, or the saved copy when offline. */
    suspend fun refresh(): MeDto? =
        attempt { offline.fetch(Shelf.Account, KEY, MeDto.serializer()) { api.me() } }?.also { state.value = it }

    fun update(transform: (MeDto) -> MeDto) {
        val updated = state.updateAndGet { it?.let(transform) } ?: return
        scope.launch { offline.write(Shelf.Account, KEY, MeDto.serializer(), updated) }
    }

    private companion object {
        const val KEY = "me"
    }
}
