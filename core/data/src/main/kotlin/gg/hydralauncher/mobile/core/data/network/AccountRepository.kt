package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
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
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** The signed-in user as `GET /profile/me` reports them, shared by the profile and settings. */
@Singleton
internal class AccountRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    @ApplicationScope scope: CoroutineScope,
) {
    private val state = MutableStateFlow<MeDto?>(null)

    /** Null when signed out, or signed in but not loaded yet (e.g. offline). */
    val me: StateFlow<MeDto?> = state.asStateFlow()

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                state.value = null
                if (signedIn) refresh()
            }
        }
    }

    /** The account, loading it first if it hasn't been yet; null when that fails or signed out. */
    suspend fun current(): MeDto? = state.value ?: if (session.signedIn.value) refresh() else null

    suspend fun refresh(): MeDto? = attempt { api.me() }?.also { state.value = it }

    fun update(transform: (MeDto) -> MeDto) = state.update { it?.let(transform) }
}
