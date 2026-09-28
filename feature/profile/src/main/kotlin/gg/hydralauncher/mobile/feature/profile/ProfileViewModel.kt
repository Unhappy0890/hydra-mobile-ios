package gg.hydralauncher.mobile.feature.profile

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.feature.profile.navigation.ProfileRoute
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface ProfileUiState {
    data object Loading : ProfileUiState
    data object NotFound : ProfileUiState

    /** Network or server failure; the screen offers a retry. */
    data object Error : ProfileUiState
    data class Success(val profile: UserProfile) : ProfileUiState
}

/** One-off feedback shown as a snackbar. */
enum class ProfileEvent {
    RequestSent,
    RequestCancelled,
    RequestAccepted,
    RequestRefused,
    FriendshipRemoved,
    UserBlocked,
}

@HiltViewModel
class ProfileViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    profileRepository: ProfileRepository,
    private val friendsRepository: FriendsRepository,
) : ViewModel() {

    private val userId: String = savedStateHandle.toRoute<ProfileRoute>().userId

    /** Bumped by [retry] to re-collect the profile after a failure. */
    private val attempts = MutableStateFlow(0)

    @OptIn(ExperimentalCoroutinesApi::class)
    val uiState: StateFlow<ProfileUiState> = attempts
        .flatMapLatest { profileRepository.profile(userId).asLoadState() }
        .map { state ->
            when (state) {
                LoadState.Loading -> ProfileUiState.Loading
                is LoadState.Success -> ProfileUiState.Success(state.data)
                is LoadState.Error -> if (state.isNotFound) ProfileUiState.NotFound else ProfileUiState.Error
            }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ProfileUiState.Loading)

    private val eventChannel = Channel<ProfileEvent>(Channel.BUFFERED)
    val events: Flow<ProfileEvent> = eventChannel.receiveAsFlow()

    fun retry() = attempts.update { it + 1 }

    fun sendRequest() = act(ProfileEvent.RequestSent) { friendsRepository.sendRequest(userId) }

    fun cancelRequest() = act(ProfileEvent.RequestCancelled) {
        requestFor(FriendRequest.Direction.Sent)?.let { friendsRepository.cancelRequest(it.id) }
    }

    fun acceptRequest() = act(ProfileEvent.RequestAccepted) {
        requestFor(FriendRequest.Direction.Received)?.let { friendsRepository.acceptRequest(it.id) }
    }

    fun refuseRequest() = act(ProfileEvent.RequestRefused) {
        requestFor(FriendRequest.Direction.Received)?.let { friendsRepository.refuseRequest(it.id) }
    }

    fun undoFriendship() = act(ProfileEvent.FriendshipRemoved) { friendsRepository.undoFriendship(userId) }

    fun blockUser() = act(ProfileEvent.UserBlocked) { friendsRepository.blockUser(userId) }


    private suspend fun requestFor(direction: FriendRequest.Direction): FriendRequest? =
        friendsRepository.requests.first().firstOrNull { it.user.id == userId && it.direction == direction }

    private fun act(event: ProfileEvent, block: suspend () -> Unit) {
        viewModelScope.launch {
            block()
            eventChannel.send(event)
        }
    }
}
