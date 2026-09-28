package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileStats
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.SouvenirsResponseDto
import java.io.IOException
import java.util.Locale
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.flow
import kotlinx.serialization.decodeFromString

/**
 * Profiles from the Hydra API. Requests carry your session, so profiles shared with friends open
 * once you're friends, and your own shows everything. Signed out, [me] is a guest placeholder.
 */
@Singleton
internal class NetworkProfileRepository @Inject constructor(
    private val api: HydraApi,
    private val account: AccountRepository,
    private val friends: FriendsRepository,
    private val session: SessionRepository,
) : ProfileRepository {

    override val me: Flow<UserProfile> =
        combine(session.signedIn, account.me, friends.friends) { signedIn, me, friendList ->
            when {
                me != null -> me.toOwnProfile(friendCount = friendList.size)
                // Signed in, but /profile/me hasn't answered yet.
                signedIn -> placeholder(UserSummary(ProfileRepository.SELF, "", null, isCloudSubscriber = false))
                else -> placeholder(Guest)
            }
        }

    override fun profile(userId: String): Flow<UserProfile> = flow {
        val me = account.current()
        if (userId == ProfileRepository.SELF || userId == me?.id) {
            emit(ownProfile(me))
        } else {
            emitAll(otherProfile(userId, signedIn = me != null))
        }
    }

    private suspend fun ownProfile(me: MeDto?): UserProfile {
        if (me == null) {
            if (session.signedIn.value) throw IOException("Couldn't load your account")
            return placeholder(Guest)
        }
        return fetchProfile(me.id, self = me)
    }

    /** The relation follows your friend lists, so accepting or cancelling shows at once. */
    private fun otherProfile(userId: String, signedIn: Boolean): Flow<UserProfile> = combine(
        flow { emit(fetchProfile(userId, self = null)) },
        friends.friends,
        friends.requests,
    ) { profile, friendList, requests ->
        val request = requests.firstOrNull { it.user.id == userId }
        val relation = when {
            !signedIn -> Relation.Unknown
            friendList.any { it.user.id == userId } -> Relation.Friends
            request?.direction == FriendRequest.Direction.Sent -> Relation.RequestSent
            request?.direction == FriendRequest.Direction.Received -> Relation.RequestReceived
            else -> Relation.None
        }
        profile.copy(relation = relation)
    }

    private suspend fun fetchProfile(userId: String, self: MeDto?): UserProfile = coroutineScope {
        val user = try {
            api.user(userId)
        } catch (error: Throwable) {
            if (error.isNotFound()) throw NotFoundException("Unknown user $userId") else throw error
        }
        val isPrivate = when {
            self != null -> false
            user.profileVisibility == "PRIVATE" -> true
            user.profileVisibility == "FRIENDS" -> user.relation?.status != "ACCEPTED"
            else -> false
        }
        val stats = async { if (isPrivate) null else attempt { api.userStats(userId) } }
        val library = async { if (isPrivate) null else attempt { api.userLibrary(userId, take = 6) } }
        val reviews = async { if (isPrivate) null else attempt { api.userReviews(userId) } }
        val souvenirs = async {
            if (isPrivate) return@async null
            attempt {
                val body = api.userSouvenirs(userId, language = Locale.getDefault().language).string()
                if (body.isBlank() || body == "null") null else HydraJson.decodeFromString<SouvenirsResponseDto>(body)
            }
        }

        val currentGame = user.currentGame?.toModel()
        val summary = self?.toSummary()
            ?: UserSummary(user.id, user.displayName, user.profileImageUrl, user.hasActiveSubscription)
        val statsDto = stats.await()
        UserProfile(
            user = summary,
            backgroundUrl = user.backgroundImageUrl,
            friendCode = self?.id,
            presence = when {
                currentGame != null -> Presence.InGame
                self != null -> Presence.Online
                else -> Presence.Unknown
            },
            currentGame = currentGame,
            stats = ProfileStats(
                games = statsDto?.libraryCount ?: 0,
                playtimeHours = ((statsDto?.totalPlayTimeInSeconds?.value ?: 0L) / 3600).toInt(),
                friends = statsDto?.friendsCount ?: user.totalFriends ?: user.friends.size,
            ),
            relation = if (self != null) Relation.Self else Relation.Unknown,
            recentGames = (library.await()?.library ?: user.recentGames)
                .map { it.toRecentGame(currentGame?.game?.id) },
            reviews = reviews.await()?.reviews.orEmpty().filterNot { it.isBlocked }.map { it.toModel(null) },
            souvenirs = souvenirs.await()?.items.orEmpty().mapNotNull { it.toModel() },
            bio = user.bio,
            isPrivate = isPrivate,
        )
    }

    private fun MeDto.toOwnProfile(friendCount: Int) = placeholder(toSummary()).copy(
        backgroundUrl = backgroundImageUrl,
        friendCode = id,
        presence = Presence.Online,
        stats = ProfileStats(games = 0, playtimeHours = 0, friends = friendCount),
        bio = bio,
    )

    private fun placeholder(user: UserSummary) = UserProfile(
        user = user,
        backgroundUrl = null,
        friendCode = null,
        presence = Presence.Unknown,
        currentGame = null,
        stats = ProfileStats(games = 0, playtimeHours = 0, friends = 0),
        relation = Relation.Self,
        recentGames = emptyList(),
        reviews = emptyList(),
        souvenirs = emptyList(),
    )

    private companion object {
        val Guest = UserSummary(id = "guest", displayName = "Guest", avatarUrl = null, isCloudSubscriber = false)
    }
}
