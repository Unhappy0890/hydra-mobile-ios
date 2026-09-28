package gg.hydralauncher.mobile.core.data.repository

import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.ReviewPage
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow

/**
 * Public catalogue data (Hydra API, no account needed). Flows throw on network
 * failures and [NotFoundException] for unknown games; collect them with `asLoadState()`.
 */
interface CatalogueRepository {
    fun featured(): Flow<Game?>
    fun catalogue(category: CatalogueCategory, take: Int = 12): Flow<List<CatalogueEntry>>
    fun search(query: String): Flow<List<CatalogueEntry>>
    fun gameDetails(gameId: String): Flow<GameDetails>

    /** One page of reviews, [skip] reviews in. Throws like the flows above. */
    suspend fun reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int = REVIEW_PAGE_SIZE): ReviewPage

    /** Posts your review ([score] is 1–5 stars); false when it couldn't be posted, e.g. signed out. */
    suspend fun submitReview(gameId: String, score: Int, text: String): Boolean

    companion object {
        const val REVIEW_PAGE_SIZE = 20
    }
}

/** The signed-in user's library; empty when signed out. */
interface LibraryRepository {
    val games: Flow<List<LibraryGame>>
    val collections: Flow<List<GameCollection>>
    fun isInLibrary(gameId: String): Flow<Boolean>
    suspend fun addToLibrary(game: Game)
    suspend fun removeFromLibrary(gameId: String)
    suspend fun toggleFavorite(gameId: String)
    suspend fun createCollection(name: String)
    suspend fun setCollections(gameId: String, collectionIds: Set<String>)
    suspend fun sync()
}

/** The signed-in user's friends and requests; empty when signed out. */
interface FriendsRepository {
    val friends: Flow<List<Friend>>
    val requests: Flow<List<FriendRequest>>
    suspend fun acceptRequest(requestId: String)
    suspend fun refuseRequest(requestId: String)
    suspend fun cancelRequest(requestId: String)
    /** Looks a user up by friend code; null when the code matches nobody. */
    suspend fun findByFriendCode(code: String): UserSummary?
    suspend fun sendRequest(userId: String)
    suspend fun undoFriendship(userId: String)
    suspend fun blockUser(userId: String)
}

/**
 * Profiles. [me] is the signed-in user (a guest placeholder when signed out); [profile] reads
 * Hydra users, with [SELF] for your own. Throws [NotFoundException] for unknown ids.
 */
interface ProfileRepository {
    val me: Flow<UserProfile>
    fun profile(userId: String): Flow<UserProfile>

    companion object {
        const val SELF = "me"
    }
}

interface SearchHistoryRepository {
    val recentSearches: Flow<List<String>>
    suspend fun add(query: String)
    suspend fun clear()
}

interface SettingsRepository {
    val settings: Flow<UserSettings>
    suspend fun setProfileVisibility(visibility: ProfileVisibility)
}

/**
 * The Hydra account session. Sign-in and sign-up both happen on Hydra's hosted page in a
 * web view, which finishes by navigating to `hydralauncher://auth?payload=…` (as on desktop).
 * Tokens never leave the data layer; Hydra API calls are signed and refreshed underneath.
 */
interface SessionRepository {
    val signedIn: StateFlow<Boolean>

    /** Hosted sign-in page to load in the web view. */
    fun signInUrl(language: String): String

    /** Hosts the sign-in web view may browse; links anywhere else open in the browser. */
    fun isSignInHost(host: String): Boolean

    /** True for the auth page's final redirect, which carries the tokens. */
    fun isAuthCallback(url: String): Boolean

    /** Stores the tokens from [callbackUrl]; false when its payload can't be read. */
    suspend fun completeSignIn(callbackUrl: String): Boolean

    /** Ends the session here and on the server, then shows onboarding again. */
    suspend fun signOut()
}

/** Whether this install has been through the first-entrance splash and intro pages. */
interface OnboardingRepository {
    val completed: Flow<Boolean>
    suspend fun complete()

    /** Back to onboarding and its sign-in, e.g. after signing out. */
    suspend fun reset()
}

class NotFoundException(message: String) : Exception(message)
