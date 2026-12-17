package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.feature.game.navigation.GameRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface GameRankingBoard {
    data object Loading : GameRankingBoard
    data object Failed : GameRankingBoard
    data class Ready(val metric: LeaderboardMetric, val board: Leaderboard) : GameRankingBoard
}

data class GameRankingUiState(
    val visible: Boolean = false,
    val viewer: LeaderboardUser? = null,
    val period: LeaderboardPeriod = LeaderboardPeriod.Week,
    val scope: LeaderboardScope = LeaderboardScope.Global,
    val periods: List<LeaderboardPeriod> = emptyList(),
    val scopes: List<LeaderboardScope> = emptyList(),
    val board: GameRankingBoard = GameRankingBoard.Loading,
    val metrics: List<LeaderboardMetric> = emptyList(),
)

@HiltViewModel
class GameRankingViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: LeaderboardsRepository,
    private val session: SessionRepository,
) : ViewModel() {

    val gameId = savedStateHandle.toRoute<GameRoute>().gameId

    private val state = MutableStateFlow(GameRankingUiState())
    val uiState: StateFlow<GameRankingUiState> = state.asStateFlow()

    private val filters = MutableStateFlow(LeaderboardPeriod.Week to LeaderboardScope.Global)
    private var boards: Map<String, Leaderboard> = emptyMap()
    var metricId: String = LeaderboardMetric.PLAYTIME
        private set
    private val reloads = MutableStateFlow(0)

    init {
        viewModelScope.launch {
            combine(repository.features, session.signedIn, reloads) { features, signedIn, _ ->
                RankingAccess(
                    visible = features.enabled && LeaderboardsRepository.hasBoard(gameId),
                    extended = features.extended,
                    signedIn = signedIn,
                )
            }.collectLatest { access ->
                boards = emptyMap()
                state.update {
                    if (access.visible && it.visible) it.copy(board = GameRankingBoard.Loading, metrics = emptyList()) else GameRankingUiState()
                }
                if (access.visible) loadRanking(access)
            }
        }
    }

    private suspend fun loadRanking(access: RankingAccess) {
        val viewer = if (access.signedIn) attempt { repository.viewer() } else null
        val bundles = RankingBundles(viewer?.id) { period, scope ->
            repository.gameBoards(gameId, period, scope, LeaderboardsRepository.CARD_BOARD_SIZE)
        }
        val scopes = LeaderboardScope.entries.filter { it == LeaderboardScope.Global || (viewer != null && access.extended) }
        val available = coroutineScope {
            scopes.map { scope -> async { scope to (attempt { bundles.periods(scope) } ?: LeaderboardPeriod.entries) } }.awaitAll()
        }.toMap()
        val offers = MutableStateFlow(available.filterValues { it.isNotEmpty() })
        combine(filters, offers, ::Pair).collectLatest { (wanted, offered) ->
            if (offered.isEmpty()) {
                state.value = GameRankingUiState()
                return@collectLatest
            }
            val (wantedPeriod, wantedScope) = wanted
            val scope = wantedScope.takeIf { it in offered } ?: offered.keys.first()
            val periods = offered.getValue(scope)
            val period = wantedPeriod.takeIf { it in periods } ?: periods.first()
            state.value = GameRankingUiState(
                visible = true,
                viewer = viewer,
                period = period,
                scope = scope,
                periods = periods,
                scopes = offered.keys.toList(),
            )
            val bundle = attempt { bundles.take(period, scope) }
            if (bundle != null && bundle.boards.isEmpty()) {
                offers.value = (offered + (scope to periods - period)).filterValues { it.isNotEmpty() }
                return@collectLatest
            }
            boards = bundle?.boards.orEmpty()
            val metrics = bundle?.metrics.orEmpty().filter { it.id in boards }
            val metric = metrics.firstOrNull { it.id == metricId }
                ?: metrics.firstOrNull { it.id == LeaderboardMetric.PLAYTIME }
                ?: metrics.firstOrNull()
            state.update {
                it.copy(
                    board = if (metric == null) GameRankingBoard.Failed else GameRankingBoard.Ready(metric, boards.getValue(metric.id)),
                    metrics = if (access.extended) metrics else emptyList(),
                )
            }
        }
    }

    fun setPeriod(period: LeaderboardPeriod) = filters.update { it.copy(first = period) }

    fun setScope(scope: LeaderboardScope) = filters.update { it.copy(second = scope) }

    fun retry() = reloads.update { it + 1 }

    fun selectMetric(id: String) {
        if (state.value.board !is GameRankingBoard.Ready) return
        val metric = state.value.metrics.firstOrNull { it.id == id } ?: return
        val leaderboard = boards[id] ?: return
        metricId = id
        state.update { it.copy(board = GameRankingBoard.Ready(metric, leaderboard)) }
    }

    private data class RankingAccess(
        val visible: Boolean,
        val extended: Boolean,
        val signedIn: Boolean,
    )
}

private suspend fun <T> attempt(block: suspend () -> T): T? = try {
    block()
} catch (cancellation: CancellationException) {
    throw cancellation
} catch (_: Exception) {
    null
}

internal class RankingBundles(
    private val viewerId: String?,
    private val load: suspend (LeaderboardPeriod, LeaderboardScope) -> LeaderboardBundle,
) {
    private val probed = mutableMapOf<Pair<LeaderboardPeriod, LeaderboardScope>, LeaderboardBundle>()

    suspend fun take(period: LeaderboardPeriod, scope: LeaderboardScope): LeaderboardBundle =
        probed.remove(period to scope) ?: fetch(period, scope)

    suspend fun periods(scope: LeaderboardScope): List<LeaderboardPeriod> = when {
        probe(LeaderboardPeriod.Week, scope).boards.isNotEmpty() -> LeaderboardPeriod.entries
        attempt { probe(LeaderboardPeriod.AllTime, scope) }?.boards?.isEmpty() == true -> emptyList()
        else -> listOf(LeaderboardPeriod.AllTime)
    }

    private suspend fun probe(period: LeaderboardPeriod, scope: LeaderboardScope): LeaderboardBundle =
        fetch(period, scope).also { probed[period to scope] = it }

    private suspend fun fetch(period: LeaderboardPeriod, scope: LeaderboardScope): LeaderboardBundle {
        val bundle = load(period, scope)
        val metricIds = bundle.metrics.map { it.id }
        return bundle.copy(boards = bundle.boards.filter { (id, board) -> id in metricIds && board.hasPlayers(scope) })
    }

    private fun Leaderboard.hasPlayers(scope: LeaderboardScope): Boolean = when (scope) {
        LeaderboardScope.Global -> entries.isNotEmpty() || viewer?.rank != null
        LeaderboardScope.Friends -> entries.any { it.user.id != viewerId }
    }
}
