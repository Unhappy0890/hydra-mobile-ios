package gg.hydralauncher.mobile.feature.game

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.feature.game.navigation.GameRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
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
    val extended: Boolean = false,
    val signedIn: Boolean = false,
    val viewer: LeaderboardUser? = null,
    val period: LeaderboardPeriod = LeaderboardPeriod.Week,
    val scope: LeaderboardScope = LeaderboardScope.Global,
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
            combine(repository.features, session.signedIn, filters, reloads) { features, signedIn, (period, scope), _ ->
                RankingRequest(
                    visible = features.enabled && LeaderboardsRepository.hasBoard(gameId),
                    extended = features.extended,
                    signedIn = signedIn,
                    period = period,
                    scope = if (signedIn && features.extended) scope else LeaderboardScope.Global,
                )
            }.collectLatest { request ->
                boards = emptyMap()
                state.update {
                    it.copy(
                        visible = request.visible,
                        extended = request.extended,
                        signedIn = request.signedIn,
                        period = request.period,
                        scope = request.scope,
                        board = GameRankingBoard.Loading,
                        metrics = emptyList(),
                    )
                }
                if (!request.visible) return@collectLatest
                val viewer = if (request.signedIn) attemptViewer() else null
                val board = try {
                    val bundle = repository.gameBoards(gameId, request.period, request.scope, LeaderboardsRepository.CARD_BOARD_SIZE)
                    boards = bundle.boards
                    val shown = if (request.extended) bundle.metrics.filter { it.id in bundle.boards } else emptyList()
                    state.update { it.copy(metrics = shown) }
                    val metric = bundle.metrics.firstOrNull { it.id == metricId }
                        ?: bundle.metrics.firstOrNull { it.id == LeaderboardMetric.PLAYTIME }
                        ?: bundle.metrics.firstOrNull()
                    val leaderboard = metric?.let { bundle.boards[it.id] }
                    if (metric != null && leaderboard != null) GameRankingBoard.Ready(metric, leaderboard) else null
                } catch (cancellation: CancellationException) {
                    throw cancellation
                } catch (_: Exception) {
                    GameRankingBoard.Failed
                }
                state.update {
                    if (board == null) it.copy(visible = false) else it.copy(board = board, viewer = viewer)
                }
            }
        }
    }

    private suspend fun attemptViewer(): LeaderboardUser? = try {
        repository.viewer()
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Exception) {
        null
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

    private data class RankingRequest(
        val visible: Boolean,
        val extended: Boolean,
        val signedIn: Boolean,
        val period: LeaderboardPeriod,
        val scope: LeaderboardScope,
    )
}
