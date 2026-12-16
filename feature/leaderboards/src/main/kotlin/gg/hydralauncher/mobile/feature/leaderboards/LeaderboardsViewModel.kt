package gg.hydralauncher.mobile.feature.leaderboards

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUnavailableException
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.MyGameRanking
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class BoardFilters(
    val period: LeaderboardPeriod = LeaderboardPeriod.Week,
    val scope: LeaderboardScope = LeaderboardScope.Global,
)

data class LeaderboardsUiState(
    val enabled: Boolean,
    val signedIn: Boolean,
    val filters: BoardFilters,
    val me: LeaderboardUser? = null,
    val boards: Load<LeaderboardBundle> = Load.Loading,
    val games: Load<List<MyGameRanking>> = Load.Loading,
)

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class LeaderboardsViewModel @Inject constructor(
    private val repository: LeaderboardsRepository,
    session: SessionRepository,
    profileRepository: ProfileRepository,
    private val displayPreferences: DisplayPreferencesRepository,
) : ViewModel() {

    private val state = MutableStateFlow(
        LeaderboardsUiState(
            enabled = repository.features.value.enabled,
            signedIn = session.signedIn.value,
            filters = BoardFilters(
                period = displayPreferences.preferences.value.leaderboardPeriod,
                scope = savedScope(session.signedIn.value),
            ),
        ),
    )
    val uiState: StateFlow<LeaderboardsUiState> = state.asStateFlow()

    private val reloads = MutableStateFlow(0)

    init {
        viewModelScope.launch {
            repository.features.collect { features -> state.update { it.copy(enabled = features.enabled) } }
        }
        viewModelScope.launch {
            session.signedIn.collectLatest { signedIn ->
                state.update {
                    it.copy(signedIn = signedIn, me = it.me.takeIf { signedIn }, filters = it.filters.copy(scope = savedScope(signedIn)))
                }
                if (signedIn) {
                    profileRepository.me.collectLatest {
                        viewerOrNull(repository)?.let { me -> state.update { it.copy(me = me) } }
                    }
                }
            }
        }
        viewModelScope.launch {
            combine(
                state.map { Triple(it.enabled, it.signedIn, it.filters) }.distinctUntilChanged(),
                reloads,
            ) { key, _ -> key }
                .collectLatest { (enabled, signedIn, filters) ->
                    if (!enabled) {
                        state.update { it.copy(boards = Load.Unavailable, games = Load.Unavailable) }
                        return@collectLatest
                    }
                    state.update { it.copy(boards = Load.Loading, games = Load.Loading) }
                    coroutineScope {
                        launch {
                            val boards = load { repository.globalBoards(filters.period, filters.scope) }
                            state.update { it.copy(boards = boards) }
                        }
                        if (signedIn) {
                            launch {
                                val games = load { repository.myGames(filters.period, filters.scope) }
                                state.update { it.copy(games = games) }
                            }
                        }
                    }
                }
        }
    }

    fun setPeriod(period: LeaderboardPeriod) {
        state.update { it.copy(filters = it.filters.copy(period = period)) }
        saveFilters()
    }

    fun setScope(scope: LeaderboardScope) {
        if (!state.value.signedIn) return
        state.update { it.copy(filters = it.filters.copy(scope = scope)) }
        saveFilters()
    }

    fun retry() = reloads.update { it + 1 }

    private fun savedScope(signedIn: Boolean): LeaderboardScope =
        if (signedIn) displayPreferences.preferences.value.leaderboardScope else LeaderboardScope.Global

    private fun saveFilters() {
        val current = state.value
        val scope = if (current.signedIn) current.filters.scope else displayPreferences.preferences.value.leaderboardScope
        displayPreferences.setLeaderboardFilters(current.filters.period, scope)
    }
}

internal suspend fun viewerOrNull(repository: LeaderboardsRepository): LeaderboardUser? =
    (load { repository.viewer() } as? Load.Ready)?.value

internal suspend fun <T> load(block: suspend () -> T): Load<T> = try {
    Load.Ready(block())
} catch (cancellation: CancellationException) {
    throw cancellation
} catch (_: LeaderboardUnavailableException) {
    Load.Unavailable
} catch (_: Exception) {
    Load.Failed
}
