package gg.hydralauncher.mobile.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.model.FriendRequest
import javax.inject.Inject
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn

/** What the app shows at the top level. The system splash stays up while [Loading]. */
enum class LaunchState { Loading, Onboarding, Main }

@HiltViewModel
class HydraAppViewModel @Inject constructor(
    friendsRepository: FriendsRepository,
    onboardingRepository: OnboardingRepository,
) : ViewModel() {
    /** Received requests drive the Friends tab badge. */
    val pendingFriendRequests: StateFlow<Int> = friendsRepository.requests
        .map { requests -> requests.count { it.direction == FriendRequest.Direction.Received } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)

    /** Onboarding (with the first-entrance splash) until it's finished once, then Main. */
    val launchState: StateFlow<LaunchState> = onboardingRepository.completed
        .map { completed -> if (completed) LaunchState.Main else LaunchState.Onboarding }
        .stateIn(viewModelScope, SharingStarted.Eagerly, LaunchState.Loading)
}
