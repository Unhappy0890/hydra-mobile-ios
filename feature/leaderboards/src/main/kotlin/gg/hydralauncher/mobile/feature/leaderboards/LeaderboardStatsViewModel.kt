package gg.hydralauncher.mobile.feature.leaderboards

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.model.FriendStreak
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.PlayActivity
import javax.inject.Inject
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class LeaderboardStatsUiState(
    val me: LeaderboardUser? = null,
    val activity: Load<PlayActivity> = Load.Loading,
    val streaks: Load<List<FriendStreak>> = Load.Loading,
)

@HiltViewModel
class LeaderboardStatsViewModel @Inject constructor(
    private val repository: LeaderboardsRepository,
) : ViewModel() {

    private val state = MutableStateFlow(LeaderboardStatsUiState())
    val uiState: StateFlow<LeaderboardStatsUiState> = state.asStateFlow()

    private var job: Job? = null

    init {
        retry()
    }

    fun retry() {
        job?.cancel()
        state.update { LeaderboardStatsUiState(me = it.me) }
        job = viewModelScope.launch {
            launch { viewerOrNull(repository)?.let { me -> state.update { it.copy(me = me) } } }
            launch {
                val activity = load { repository.playActivity() }
                state.update { it.copy(activity = activity) }
            }
            launch {
                val streaks = load { repository.friendStreaks() }
                state.update { it.copy(streaks = streaks) }
            }
        }
    }
}
