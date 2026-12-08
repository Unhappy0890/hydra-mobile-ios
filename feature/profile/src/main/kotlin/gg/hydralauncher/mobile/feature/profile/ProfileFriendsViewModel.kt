package gg.hydralauncher.mobile.feature.profile

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.feature.profile.navigation.ProfileFriendsRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class ProfileFriendsUiState(
    val friends: List<Friend> = emptyList(),
    val total: Int = 0,
    val loading: Boolean = true,
    val failed: Boolean = false,
)

enum class ProfileFriendsEvent { RequestSent, RequestFailed }

internal fun List<Friend>.matching(query: String): List<Friend> {
    val needle = query.trim()
    return if (needle.isEmpty()) this else filter { it.user.displayName.contains(needle, ignoreCase = true) }
}

internal val Friend.isOnline: Boolean get() = presence == Presence.Online || presence == Presence.InGame

@HiltViewModel
class ProfileFriendsViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val profileRepository: ProfileRepository,
    private val friendsRepository: FriendsRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<ProfileFriendsRoute>()
    val ownerName: String = route.displayName

    private val _state = MutableStateFlow(ProfileFriendsUiState(total = route.total))
    val state: StateFlow<ProfileFriendsUiState> = _state.asStateFlow()

    private val sending = MutableStateFlow(emptySet<String>())
    private val listsLoaded = MutableStateFlow(false)

    val unaddable: StateFlow<Set<String>?> = combine(
        profileRepository.me.map { it.user.id }.filter { it != ProfileRepository.SELF }.catch { emit("") },
        friendsRepository.friends,
        friendsRepository.requests,
        sending,
        listsLoaded,
    ) { selfId, friends, requests, pending, loaded ->
        if (!loaded) return@combine null
        buildSet<String> {
            add(selfId)
            friends.mapTo(this) { it.user.id }
            requests.mapTo(this) { it.user.id }
            addAll(pending)
        }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    private val eventChannel = Channel<ProfileFriendsEvent>(Channel.BUFFERED)
    val events: Flow<ProfileFriendsEvent> = eventChannel.receiveAsFlow()

    private var loadJob: Job? = null

    init {
        load()
        viewModelScope.launch {
            friendsRepository.refresh()
            listsLoaded.value = true
        }
    }

    fun load() {
        if (loadJob?.isActive == true) return
        _state.update { it.copy(loading = true, failed = false) }
        loadJob = viewModelScope.launch {
            var skip: Int? = _state.value.friends.size
            while (skip != null) {
                val page = try {
                    profileRepository.friendPage(route.userId, skip, PAGE_SIZE)
                } catch (cancellation: CancellationException) {
                    throw cancellation
                } catch (_: Exception) {
                    _state.update { it.copy(loading = false, failed = true) }
                    return@launch
                }
                _state.update { state ->
                    state.copy(friends = (state.friends + page.friends).distinctBy { it.user.id }, total = page.total)
                }
                skip = page.nextSkip
            }
            _state.update { it.copy(loading = false) }
        }
    }

    fun sendRequest(friend: Friend) {
        val id = friend.user.id
        if (unaddable.value?.contains(id) != false) return
        sending.update { it + id }
        viewModelScope.launch {
            val sent = friendsRepository.sendRequest(id)
            if (!sent) sending.update { it - id }
            eventChannel.send(if (sent) ProfileFriendsEvent.RequestSent else ProfileFriendsEvent.RequestFailed)
        }
    }

    private companion object {
        const val PAGE_SIZE = 50
    }
}
