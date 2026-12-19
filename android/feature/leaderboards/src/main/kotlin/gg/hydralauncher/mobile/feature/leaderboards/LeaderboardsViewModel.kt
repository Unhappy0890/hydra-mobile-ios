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
import kotlin.time.Duration.Companion.minutes
import kotlin.time.TimeMark
import kotlin.time.TimeSource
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

    /** The last good load of each signed-in state and filter pair, touched only by the loader below. */
    private val snapshots = mutableMapOf<Pair<Boolean, BoardFilters>, BoardsSnapshot>()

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
            ) { key, reload -> key to reload }
                .collectLatest { (key, reload) ->
                    val (enabled, signedIn, filters) = key
                    if (!enabled) {
                        state.update { it.copy(boards = Load.Unavailable, games = Load.Unavailable) }
                        return@collectLatest
                    }
                    // Switching back to a period or scope shows what it loaded before; a retry starts over.
                    val cacheKey = signedIn to filters
                    val cached = snapshots[cacheKey]?.takeIf { it.reload == reload }
                    if (cached != null) {
                        state.update { it.copy(boards = cached.boards, games = cached.games) }
                        if (cached.loadedAt.elapsedNow() < SNAPSHOT_FRESH_FOR) return@collectLatest
                    } else {
                        state.update { it.copy(boards = Load.Loading, games = Load.Loading) }
                    }
                    var boards: Load<LeaderboardBundle> = Load.Loading
                    var games: Load<List<MyGameRanking>> = Load.Loading
                    coroutineScope {
                        // Refreshing a stale snapshot keeps it on screen if the refresh fails.
                        launch {
                            boards = load { repository.globalBoards(filters.period, filters.scope) }
                            if (cached == null || boards is Load.Ready) state.update { it.copy(boards = boards) }
                        }
                        if (signedIn) {
                            launch {
                                games = load { repository.myGames(filters.period, filters.scope) }
                                if (cached == null || games is Load.Ready) state.update { it.copy(games = games) }
                            }
                        }
                    }
                    if (boards is Load.Ready && (!signedIn || games is Load.Ready)) {
                        snapshots[cacheKey] = BoardsSnapshot(boards, games, reload, TimeSource.Monotonic.markNow())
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

private class BoardsSnapshot(
    val boards: Load<LeaderboardBundle>,
    val games: Load<List<MyGameRanking>>,
    val reload: Int,
    val loadedAt: TimeMark,
)

/** A snapshot this young is shown as is; an older one is shown while it refreshes. */
private val SNAPSHOT_FRESH_FOR = 5.minutes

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
