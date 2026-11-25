package gg.hydralauncher.mobile.feature.leaderboards

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.FriendStreak
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardFeatures
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardReportResult
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUnavailableException
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.MyGameRanking
import gg.hydralauncher.mobile.core.model.PlayActivity
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class LeaderboardTab { Rankings, Games, Stats }

data class BoardFilters(
    val period: LeaderboardPeriod = LeaderboardPeriod.Week,
    val scope: LeaderboardScope = LeaderboardScope.Global,
)

data class LeaderboardsUiState(
    val features: LeaderboardFeatures,
    val signedIn: Boolean = false,
    val me: LeaderboardUser? = null,
    val tab: LeaderboardTab = LeaderboardTab.Rankings,
    val filters: BoardFilters = BoardFilters(),
    val boards: Load<LeaderboardBundle> = Load.Loading,
    val metricId: String? = null,
    val visible: Int = BOARD_PAGE,
    val games: Load<List<MyGameRanking>> = Load.Loading,
    val gamesQuery: String = "",
    val activity: Load<PlayActivity> = Load.Loading,
    val streaks: Load<List<FriendStreak>> = Load.Loading,
)

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class LeaderboardsViewModel @Inject constructor(
    private val repository: LeaderboardsRepository,
    session: SessionRepository,
    private val displayPreferences: DisplayPreferencesRepository,
) : ViewModel() {

    private val state = MutableStateFlow(
        LeaderboardsUiState(
            features = repository.features.value,
            signedIn = session.signedIn.value,
            filters = displayPreferences.preferences.value.let { saved ->
                BoardFilters(
                    period = saved.leaderboardPeriod,
                    scope = saved.leaderboardScope.takeIf { session.signedIn.value } ?: LeaderboardScope.Global,
                )
            },
        ),
    )
    val uiState: StateFlow<LeaderboardsUiState> = state.asStateFlow()

    private val reportResults = Channel<LeaderboardReportResult>(Channel.BUFFERED)
    val reports: Flow<LeaderboardReportResult> = reportResults.receiveAsFlow()

    private val reloads = MutableStateFlow(0)
    private var gamesJob: Job? = null
    private var statsJob: Job? = null

    init {
        viewModelScope.launch {
            repository.features.collect { features -> state.update { it.copy(features = features) } }
        }
        viewModelScope.launch {
            session.signedIn.collectLatest { signedIn ->
                if (!signedIn) {
                    gamesJob?.cancel()
                    statsJob?.cancel()
                }
                state.update {
                    it.copy(
                        signedIn = signedIn,
                        me = it.me.takeIf { signedIn },
                        tab = if (signedIn) it.tab else LeaderboardTab.Rankings,
                        filters = it.filters.copy(
                            scope = if (signedIn) displayPreferences.preferences.value.leaderboardScope else LeaderboardScope.Global,
                        ),
                        games = if (signedIn) it.games else Load.Loading,
                        activity = if (signedIn) it.activity else Load.Loading,
                        streaks = if (signedIn) it.streaks else Load.Loading,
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
                    gamesJob?.cancel()
                    if (!enabled) {
                        state.update { it.copy(boards = Load.Unavailable, games = Load.Unavailable) }
                        return@collectLatest
                    }
                    state.update { it.copy(boards = Load.Loading, visible = BOARD_PAGE, games = Load.Loading) }
                    reloadTabData()
                    val boards = load { repository.globalBoards(filters.period, filters.scope) }
                    state.update { current ->
                        val bundle = (boards as? Load.Ready)?.value
                        val metric = current.metricId?.takeIf { id -> bundle?.metrics?.any { it.id == id } != false }
                            ?: bundle?.metrics?.firstOrNull()?.id
                        current.copy(boards = boards, metricId = metric)
                    }
                }
        }
    }

    fun selectTab(tab: LeaderboardTab) {
        if (tab != LeaderboardTab.Rankings && !state.value.signedIn) return
        state.update { it.copy(tab = tab) }
        reloadTabData(refreshStats = true)
    }

    fun selectMetric(metricId: String) = state.update { it.copy(metricId = metricId, visible = BOARD_PAGE) }

    fun setPeriod(period: LeaderboardPeriod) {
        state.update { it.copy(filters = it.filters.copy(period = period)) }
        saveFilters()
    }

    fun setScope(scope: LeaderboardScope) {
        if (scope == LeaderboardScope.Friends && !state.value.signedIn) return
        state.update { it.copy(filters = it.filters.copy(scope = scope)) }
        saveFilters()
    }

    private fun saveFilters() {
        val current = state.value
        val scope = if (current.signedIn) current.filters.scope else displayPreferences.preferences.value.leaderboardScope
        displayPreferences.setLeaderboardFilters(current.filters.period, scope)
    }

    fun showMore() = state.update { it.copy(visible = it.visible + BOARD_STEP) }

    fun setGamesQuery(query: String) = state.update { it.copy(gamesQuery = query) }

    fun retry() = reloads.update { it + 1 }

    fun report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) {
        viewModelScope.launch {
            reportResults.send(repository.report(entry, context, description))
        }
    }

    private fun reloadTabData(refreshStats: Boolean = false) {
        val current = state.value
        if (!current.signedIn || !current.features.enabled) return
        when (current.tab) {
            LeaderboardTab.Rankings -> Unit
            LeaderboardTab.Games -> if (current.games !is Load.Ready) loadGames(current.filters)
            LeaderboardTab.Stats -> if (refreshStats || current.activity !is Load.Ready || current.streaks !is Load.Ready) refreshStats()
        }
    }

    private fun loadGames(filters: BoardFilters) {
        gamesJob?.cancel()
        state.update { it.copy(games = Load.Loading) }
        gamesJob = viewModelScope.launch {
            val games = load { repository.myGames(filters.period, filters.scope) }
            state.update { it.copy(games = games) }
        }
    }

    private fun refreshStats() {
        statsJob?.cancel()
        state.update { it.copy(activity = it.activity.refreshing(), streaks = it.streaks.refreshing()) }
        statsJob = viewModelScope.launch {
            val activity = async { load { repository.playActivity() } }
            val streaks = async { load { repository.friendStreaks() } }
            val loadedActivity = activity.await()
            val loadedStreaks = streaks.await()
            state.update {
                it.copy(activity = loadedActivity.orKeep(it.activity), streaks = loadedStreaks.orKeep(it.streaks))
            }
        }
    }
}

private fun <T> Load<T>.refreshing(): Load<T> = if (this is Load.Ready) this else Load.Loading

private fun <T> Load<T>.orKeep(previous: Load<T>): Load<T> = if (this == Load.Failed && previous is Load.Ready) previous else this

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
