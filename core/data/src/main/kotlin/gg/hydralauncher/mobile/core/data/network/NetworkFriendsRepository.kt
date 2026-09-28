package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.AnswerFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.SendFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.UserFriendDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * Your friends and friend requests (`/profile/friends`, `/profile/friend-requests`). Empty when
 * signed out. A friend request is addressed by the other user's id, which is also their friend code.
 */
@Singleton
internal class NetworkFriendsRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    @ApplicationScope scope: CoroutineScope,
) : FriendsRepository {

    private val friendState = MutableStateFlow<List<Friend>>(emptyList())
    private val requestState = MutableStateFlow<List<FriendRequest>>(emptyList())

    override val friends: StateFlow<List<Friend>> = friendState.asStateFlow()
    override val requests: StateFlow<List<FriendRequest>> = requestState.asStateFlow()

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                friendState.value = emptyList()
                requestState.value = emptyList()
                if (signedIn) {
                    coroutineScope {
                        launch { loadFriends() }
                        launch { loadRequests() }
                    }
                }
            }
        }
    }

    override suspend fun acceptRequest(requestId: String) {
        requestState.update { list -> list.filterNot { it.id == requestId } }
        attempt { api.answerFriendRequest(requestId, AnswerFriendRequestDto(ACCEPTED)) }
        loadFriends()
        loadRequests()
    }

    override suspend fun refuseRequest(requestId: String) {
        requestState.update { list -> list.filterNot { it.id == requestId } }
        if (attempt { api.answerFriendRequest(requestId, AnswerFriendRequestDto(REFUSED)) } == null) loadRequests()
    }

    override suspend fun cancelRequest(requestId: String) {
        requestState.update { list -> list.filterNot { it.id == requestId } }
        if (attempt { api.deleteFriendship(requestId) } == null) loadRequests()
    }

    override suspend fun findByFriendCode(code: String): UserSummary? {
        val trimmed = code.trim()
        if (trimmed.isEmpty()) return null
        return attempt { api.user(trimmed) }?.let {
            UserSummary(it.id, it.displayName, it.profileImageUrl, it.hasActiveSubscription)
        }
    }

    override suspend fun sendRequest(userId: String) {
        attempt { api.sendFriendRequest(SendFriendRequestDto(friendCode = userId)) }
        loadRequests()
    }

    override suspend fun undoFriendship(userId: String) {
        friendState.update { list -> list.filterNot { it.user.id == userId } }
        if (attempt { api.deleteFriendship(userId) } == null) loadFriends()
    }

    override suspend fun blockUser(userId: String) {
        friendState.update { list -> list.filterNot { it.user.id == userId } }
        requestState.update { list -> list.filterNot { it.user.id == userId } }
        attempt { api.blockUser(userId) }
    }

    private suspend fun loadFriends() {
        if (!session.signedIn.value) return
        attempt { allFriends() }?.let { list -> friendState.value = list.map { it.toFriend() } }
    }

    private suspend fun allFriends(): List<UserFriendDto> {
        val friends = mutableListOf<UserFriendDto>()
        while (true) {
            val page = api.myFriends(take = PAGE_SIZE, skip = friends.size)
            friends += page.friends
            if (page.friends.size < PAGE_SIZE || friends.size >= page.totalFriends) return friends
        }
    }

    private suspend fun loadRequests() {
        if (!session.signedIn.value) return
        attempt { api.friendRequests() }?.let { list -> requestState.value = list.map { it.toModel() } }
    }

    private companion object {
        /** The API's largest page. */
        const val PAGE_SIZE = 100
        const val ACCEPTED = "ACCEPTED"
        const val REFUSED = "REFUSED"
    }
}
