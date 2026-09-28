package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.UserSummary
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.flowOf

/** A session that is always signed in or always signed out. */
internal class TestSession(signedIn: Boolean) : SessionRepository {
    override val signedIn: StateFlow<Boolean> = MutableStateFlow(signedIn)
    override fun signInUrl(language: String) = ""
    override fun isSignInHost(host: String) = false
    override fun isAuthCallback(url: String) = false
    override suspend fun completeSignIn(callbackUrl: String) = false
    override suspend fun signOut() = Unit
}

internal class EmptyLibrary : LibraryRepository {
    override val games: StateFlow<List<LibraryGame>> = MutableStateFlow(emptyList())
    override val collections: Flow<List<GameCollection>> = flowOf(emptyList())
    override fun isInLibrary(gameId: String): Flow<Boolean> = flowOf(false)
    override suspend fun addToLibrary(game: Game) = Unit
    override suspend fun removeFromLibrary(gameId: String) = Unit
    override suspend fun toggleFavorite(gameId: String) = Unit
    override suspend fun createCollection(name: String) = Unit
    override suspend fun setCollections(gameId: String, collectionIds: Set<String>) = Unit
    override suspend fun sync() = Unit
}

internal class FixedFriends(
    friends: List<Friend> = emptyList(),
    requests: List<FriendRequest> = emptyList(),
) : FriendsRepository {
    override val friends: StateFlow<List<Friend>> = MutableStateFlow(friends)
    override val requests: StateFlow<List<FriendRequest>> = MutableStateFlow(requests)
    override suspend fun acceptRequest(requestId: String) = Unit
    override suspend fun refuseRequest(requestId: String) = Unit
    override suspend fun cancelRequest(requestId: String) = Unit
    override suspend fun findByFriendCode(code: String): UserSummary? = null
    override suspend fun sendRequest(userId: String) = Unit
    override suspend fun undoFriendship(userId: String) = Unit
    override suspend fun blockUser(userId: String) = Unit
}
