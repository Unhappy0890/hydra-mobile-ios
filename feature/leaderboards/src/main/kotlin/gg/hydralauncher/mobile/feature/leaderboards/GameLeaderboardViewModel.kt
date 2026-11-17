package gg.hydralauncher.mobile.feature.leaderboards

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardFeatures
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardReportResult
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.feature.leaderboards.navigation.GameLeaderboardRoute
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class GameLeaderboardUiState(
    val gameId: String,
    val title: String,
    val features: LeaderboardFeatures,
    val signedIn: Boolean = false,
    val me: LeaderboardUser? = null,
    val filters: BoardFilters = BoardFilters(),
    val boards: Load<LeaderboardBundle> = Load.Loading,
    val metricId: String? = null,
    val visible: Int = BOARD_PAGE,
)

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class GameLeaderboardViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: LeaderboardsRepository,
    session: SessionRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<GameLeaderboardRoute>()

    private val state = MutableStateFlow(
        GameLeaderboardUiState(
            gameId = route.gameId,
            title = route.title,
            features = repository.features.value,
            signedIn = session.signedIn.value,
            filters = BoardFilters(
                period = LeaderboardPeriod.entries.firstOrNull { it.apiValue == route.period } ?: LeaderboardPeriod.Week,
                scope = LeaderboardScope.entries.firstOrNull { it.apiValue == route.scope } ?: LeaderboardScope.Global,
            ),
        ),
    )
    val uiState: StateFlow<GameLeaderboardUiState> = state.asStateFlow()

    private val reportResults = Channel<LeaderboardReportResult>(Channel.BUFFERED)
    val reports: Flow<LeaderboardReportResult> = reportResults.receiveAsFlow()

    private val reloads = MutableStateFlow(0)

    init {
        viewModelScope.launch {
            repository.features.collect { features -> state.update { it.copy(features = features) } }
        }
        viewModelScope.launch {
            session.signedIn.collectLatest { signedIn ->
                state.update {
                    it.copy(
                        signedIn = signedIn,
                        me = it.me.takeIf { signedIn },
                        filters = if (signedIn) it.filters else it.filters.copy(scope = LeaderboardScope.Global),
                    )
                }
                if (signedIn) viewerOrNull(repository)?.let { me -> state.update { it.copy(me = me) } }
            }
        }
        viewModelScope.launch {
            combine(
                state.map { Triple(it.features.enabled, it.signedIn, it.filters) }.distinctUntilChanged(),
                reloads,
            ) { key, _ -> key }
                .collectLatest { (enabled, _, filters) ->
                    if (!enabled) {
                        state.update { it.copy(boards = Load.Unavailable) }
                        return@collectLatest
                    }
                    state.update { it.copy(boards = Load.Loading, visible = BOARD_PAGE) }
                    val boards = load {
                        repository.gameBoards(route.gameId, filters.period, filters.scope, LeaderboardsRepository.FULL_BOARD_SIZE)
                    }
                    state.update { current ->
                        val bundle = (boards as? Load.Ready)?.value
                        val metric = current.metricId?.takeIf { id -> bundle?.metrics?.any { it.id == id } != false }
                            ?: bundle?.metrics?.firstOrNull { it.id == LeaderboardMetric.PLAYTIME }?.id
                            ?: bundle?.metrics?.firstOrNull()?.id
                        current.copy(boards = boards, metricId = metric)
                    }
                }
        }
    }

    fun selectMetric(metricId: String) = state.update { it.copy(metricId = metricId, visible = BOARD_PAGE) }

    fun setPeriod(period: LeaderboardPeriod) = state.update { it.copy(filters = it.filters.copy(period = period)) }

    fun setScope(scope: LeaderboardScope) {
        if (scope == LeaderboardScope.Friends && !state.value.signedIn) return
        state.update { it.copy(filters = it.filters.copy(scope = scope)) }
    }

    fun showMore() = state.update { it.copy(visible = it.visible + BOARD_STEP) }

    fun retry() = reloads.update { it + 1 }

    fun report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) {
        viewModelScope.launch {
            reportResults.send(repository.report(entry, context, description))
        }
    }
}
