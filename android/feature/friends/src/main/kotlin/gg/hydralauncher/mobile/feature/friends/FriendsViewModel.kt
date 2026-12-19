package gg.hydralauncher.mobile.feature.friends

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import javax.inject.Inject
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface FriendsUiState {
    data object Loading : FriendsUiState

    data class Success(
        val me: UserSummary,
        val myFriendCode: String,
        val totalFriends: Int,
        val received: List<FriendRequest>,
        val sent: List<FriendRequest>,
        val online: List<Friend>,
        val offline: List<Friend>,
        val isFiltering: Boolean,
        val unread: Map<String, Int> = emptyMap(),
    ) : FriendsUiState {
        val hasRequests: Boolean get() = received.isNotEmpty() || sent.isNotEmpty()
        val isEmpty: Boolean get() = !hasRequests && online.isEmpty() && offline.isEmpty()
    }
}

/** Result of looking a friend code up in the Add friend sheet. */
sealed interface FriendLookup {
    data object Idle : FriendLookup
    data object Searching : FriendLookup
    data object NotFound : FriendLookup
    data object Self : FriendLookup
    data class Found(val user: UserSummary, val relation: FoundRelation) : FriendLookup
}

enum class FoundRelation { None, Friends, Pending }

data class AddFriendUiState(
    val code: String = "",
    val lookup: FriendLookup = FriendLookup.Idle,
    val requestSent: Boolean = false,
)

enum class FriendsEvent { Accepted, Refused, Cancelled, Removed, Blocked, Failed, Offline }

const val FRIEND_CODE_LENGTH = 8

@HiltViewModel
class FriendsViewModel @Inject constructor(
    private val friendsRepository: FriendsRepository,
    private val profileRepository: ProfileRepository,
    private val networkMonitor: NetworkMonitor,
    chatRepository: ChatRepository,
) : ViewModel() {

    /** Held as Compose state so the text field never lags behind the flow. */
    var query by mutableStateOf("")
        private set

    val uiState: StateFlow<FriendsUiState> = combine(
        friendsRepository.friends,
        friendsRepository.requests,
        profileRepository.me,
        snapshotFlow { query },
        chatRepository.conversations,
    ) { friends, requests, me, rawQuery, conversations ->
        val unread = conversations.filter { it.unreadCount > 0 }.associate { it.friend.id to it.unreadCount }
        val lastMessageAt = conversations.associate { it.friend.id to it.lastMessageAt }
        val byUnread = compareByDescending<Friend> { (unread[it.user.id] ?: 0) > 0 }
            .thenByDescending { if ((unread[it.user.id] ?: 0) > 0) lastMessageAt[it.user.id] ?: 0L else 0L }
        val q = rawQuery.trim()
        fun matches(user: UserSummary) = q.isEmpty() || user.displayName.contains(q, ignoreCase = true)
        val visibleRequests = requests.filter { matches(it.user) }
        val visibleFriends = friends.filter { matches(it.user) }
        FriendsUiState.Success(
            me = me.user,
            myFriendCode = me.friendCode.orEmpty(),
            totalFriends = friends.size,
            received = visibleRequests.filter { it.direction == FriendRequest.Direction.Received },
            sent = visibleRequests.filter { it.direction == FriendRequest.Direction.Sent },
            online = visibleFriends
                .filter { it.presence.isOnline }
                .sortedWith(byUnread.thenBy { if (it.presence == Presence.InGame) 0 else 1 }),
            // Also friends whose presence is unknown, as when the list comes from the offline copy.
            offline = visibleFriends
                .filterNot { it.presence.isOnline }
                .sortedWith(byUnread.thenBy { it.user.displayName.lowercase() }),
            isFiltering = q.isNotEmpty(),
            unread = unread,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), FriendsUiState.Loading)

    private val _addFriendState = MutableStateFlow(AddFriendUiState())
    val addFriendState: StateFlow<AddFriendUiState> = _addFriendState.asStateFlow()

    private var lookupJob: Job? = null
    private val actionRunning = MutableStateFlow(false)

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    private val eventChannel = Channel<FriendsEvent>(Channel.BUFFERED)
    val events: Flow<FriendsEvent> = eventChannel.receiveAsFlow()

    fun onQueryChange(value: String) {
        query = value
    }

    fun pullToRefresh() {
        if (!refreshingState.compareAndSet(expect = false, update = true)) return
        viewModelScope.launch {
            try {
                friendsRepository.refresh()
            } finally {
                refreshingState.value = false
            }
        }
    }

    // Each action returns false, without trying, while offline.

    fun acceptRequest(requestId: String) = act(FriendsEvent.Accepted) { friendsRepository.acceptRequest(requestId) }

    fun refuseRequest(requestId: String) = act(FriendsEvent.Refused) { friendsRepository.refuseRequest(requestId) }

    fun cancelRequest(requestId: String) = act(FriendsEvent.Cancelled) { friendsRepository.cancelRequest(requestId) }

    fun undoFriendship(userId: String) = act(FriendsEvent.Removed) { friendsRepository.undoFriendship(userId) }

    fun blockUser(userId: String) = act(FriendsEvent.Blocked) { friendsRepository.blockUser(userId) }

    fun onFriendCodeChange(raw: String) {
        // Friend codes are user ids, which are case-sensitive.
        val code = raw.filter { it.isLetterOrDigit() }.take(FRIEND_CODE_LENGTH)
        if (code == _addFriendState.value.code) return
        lookupJob?.cancel()
        _addFriendState.value = AddFriendUiState(code = code)
        if (code.length == FRIEND_CODE_LENGTH) lookUpFriendCode()
    }

    fun lookUpFriendCode() {
        val code = _addFriendState.value.code
        if (code.length != FRIEND_CODE_LENGTH) return
        lookupJob?.cancel()
        lookupJob = viewModelScope.launch {
            _addFriendState.update { it.copy(lookup = FriendLookup.Searching, requestSent = false) }
            val user = friendsRepository.findByFriendCode(code)
            val me = profileRepository.me.first().user
            val lookup = when {
                user == null -> FriendLookup.NotFound
                user.id == me.id -> FriendLookup.Self
                else -> {
                    val isFriend = friendsRepository.friends.first().any { it.user.id == user.id }
                    val isPending = friendsRepository.requests.first().any { it.user.id == user.id }
                    FriendLookup.Found(
                        user = user,
                        relation = when {
                            isFriend -> FoundRelation.Friends
                            isPending -> FoundRelation.Pending
                            else -> FoundRelation.None
                        },
                    )
                }
            }
            _addFriendState.update { it.copy(lookup = lookup) }
        }
    }

    fun sendFriendRequest() {
        val found = _addFriendState.value.lookup as? FriendLookup.Found ?: return
        if (found.relation != FoundRelation.None) return
        if (!networkMonitor.isOnline.value) {
            eventChannel.trySend(FriendsEvent.Offline)
            return
        }
        if (!actionRunning.compareAndSet(expect = false, update = true)) return
        viewModelScope.launch {
            try {
                if (friendsRepository.sendRequest(found.user.id)) {
                    _addFriendState.update {
                        it.copy(requestSent = true, lookup = found.copy(relation = FoundRelation.Pending))
                    }
                } else {
                    eventChannel.send(FriendsEvent.Failed)
                }
            } finally {
                actionRunning.value = false
            }
        }
    }

    fun resetAddFriend() {
        lookupJob?.cancel()
        _addFriendState.value = AddFriendUiState()
    }

    private fun act(success: FriendsEvent, action: suspend () -> Boolean) {
        if (!networkMonitor.isOnline.value) {
            eventChannel.trySend(FriendsEvent.Offline)
            return
        }
        if (!actionRunning.compareAndSet(expect = false, update = true)) return
        viewModelScope.launch {
            try {
                eventChannel.send(if (action()) success else FriendsEvent.Failed)
            } finally {
                actionRunning.value = false
            }
        }
    }
}

private val Presence.isOnline: Boolean
    get() = this == Presence.Online || this == Presence.InGame
