package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendPage
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileEditResult
import gg.hydralauncher.mobile.core.model.ProfileImageLimits
import gg.hydralauncher.mobile.core.model.ProfileTextLimits
import gg.hydralauncher.mobile.core.model.ProfileLibraryPage
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.ProfileStats
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReportReason
import gg.hydralauncher.mobile.core.model.SouvenirPage
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.model.SouvenirsHidden
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.BadgeDto
import gg.hydralauncher.mobile.core.network.model.ImageUploadRequestDto
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.ReportRequestDto
import gg.hydralauncher.mobile.core.network.model.SouvenirVisibilityRequestDto
import gg.hydralauncher.mobile.core.network.model.SouvenirsResponseDto
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import gg.hydralauncher.mobile.core.network.model.UserFriendDto
import gg.hydralauncher.mobile.core.network.model.UserLibraryDto
import gg.hydralauncher.mobile.core.network.model.UserProfileDto
import gg.hydralauncher.mobile.core.network.model.UserReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.UserStatsDto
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
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import okhttp3.OkHttpClient
import retrofit2.HttpException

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
    private val offline: OfflineStore,
    private val uploadClient: OkHttpClient,
) : ProfileRepository {

    /** The badge catalogue rarely changes, so it's fetched once per locale. */
    @Volatile
    private var cachedBadges: Pair<String, Map<String, BadgeDto>>? = null

    override val me: Flow<UserProfile> =
        combine(session.signedIn, account.me, friends.friends) { signedIn, me, friendList ->
            when {
                me != null -> me.toOwnProfile(friendCount = friendList.size)
                // Signed in, but /profile/me hasn't answered yet.
                signedIn -> placeholder(UserSummary(ProfileRepository.SELF, "", null, isCloudSubscriber = false))
                else -> placeholder(Guest)
            }
        }

    override suspend fun badgeNames(): Set<String>? {
        val me = account.current() ?: return null
        return attempt {
            offline.fetch(Shelf.Browse, "user/${me.id}/profile", UserProfileDto.serializer()) { api.user(me.id) }
        }?.badges?.toSet()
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
        /** One request of the profile; offline, the copy saved on the last visit stands in. */
        suspend fun <T> part(name: String, serializer: KSerializer<T>, request: suspend () -> T): T =
            offline.fetch(Shelf.Browse, "user/$userId/$name", serializer, request = request)

        val user = try {
            part("profile", UserProfileDto.serializer()) { api.user(userId) }
        } catch (error: Throwable) {
            if (error.isNotFound()) throw NotFoundException("Unknown user $userId") else throw error
        }
        val isPrivate = when {
            self != null -> false
            user.profileVisibility == "PRIVATE" -> true
            user.profileVisibility == "FRIENDS" -> user.relation?.status != "ACCEPTED"
            else -> false
        }
        val stats = async { if (isPrivate) null else attempt { part("stats", UserStatsDto.serializer()) { api.userStats(userId) } } }
        val reviews = async {
            if (isPrivate) null else attempt { part("reviews", UserReviewsResponseDto.serializer()) { api.userReviews(userId) } }
        }
        val souvenirs = async {
            if (isPrivate) null else attempt { souvenirs(userId, SouvenirSort.Recent, skip = 0, take = ProfileRepository.SOUVENIR_PAGE_SIZE) }
        }

        // Badges show even on private profiles, like desktop.
        val catalogue = async {
            if (user.badges.isEmpty()) null else attempt { badgeCatalogue(Locale.getDefault().language) }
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
                playtimeTopPercent = statsDto?.totalPlayTimeInSeconds?.topPercentile,
                achievementsUnlocked = statsDto?.unlockedAchievementSum,
                points = statsDto?.achievementsPointsEarnedSum?.value,
                pointsTopPercent = statsDto?.achievementsPointsEarnedSum?.topPercentile,
                karma = user.karma,
            ),
            relation = if (self != null) Relation.Self else Relation.Unknown,
            recentGames = user.recentGames.map { it.toRecentGame(currentGame?.game?.id) },
            reviews = reviews.await()?.reviews.orEmpty().map { it.toModel(null, meId = self?.id) },
            souvenirs = souvenirs.await()?.souvenirs.orEmpty(),
            bio = user.bio,
            isPrivate = isPrivate,
            badges = catalogue.await()?.let(user::toBadges).orEmpty(),
            friends = if (isPrivate) emptyList() else user.friends.map { it.toProfileFriend() },
            souvenirsTotal = souvenirs.await()?.total ?: 0,
            souvenirsHidden = souvenirs.await()?.hidden,
            souvenirsLimitReached = souvenirs.await()?.limitReached == true,
        )
    }

    override suspend fun libraryPage(
        userId: String,
        sort: ProfileLibrarySort,
        platform: ProfileLibraryPlatform,
        skip: Int,
        take: Int,
    ): ProfileLibraryPage {
        // The API rejects pages smaller than five.
        val size = take.coerceAtLeast(5)
        // The desktop's shop sets for each filter.
        val shops = when (platform) {
            ProfileLibraryPlatform.All -> HydraApi.DEFAULT_SHOPS
            ProfileLibraryPlatform.Pc -> listOf("steam", LibraryGame.EPIC_SHOP)
            ProfileLibraryPlatform.Classics -> listOf(LibraryGame.CLASSICS_SHOP)
        }
        val request = suspend {
            api.userLibrary(userId, take = size, skip = skip, sortBy = sort.apiValue, shops = shops)
        }
        // Only the first page is kept; offline, the rest of the library just doesn't load.
        val page = if (skip == 0) {
            offline.fetch(Shelf.Browse, "user/$userId/library-${sort.apiValue}-${platform.name}", UserLibraryDto.serializer(), request = request)
        } else {
            request()
        }
        val next = skip + page.library.size
        val total = page.totalCount
        return ProfileLibraryPage(
            games = page.library.map { it.toLibraryGame() },
            pinned = page.pinnedGames.map { it.toLibraryGame() },
            total = total,
            nextSkip = next.takeIf { page.library.size >= size && (total == null || it < total) },
        )
    }

    override suspend fun souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int): SouvenirPage =
        souvenirs(userId, sort, skip, take)

    /** The API answers with an empty body when the viewer can't see the souvenirs. */
    private suspend fun souvenirs(userId: String, sort: SouvenirSort, skip: Int, take: Int): SouvenirPage {
        val language = Locale.getDefault().language
        val request = suspend {
            api.userSouvenirs(userId, take = take, skip = skip, sortBy = sort.apiValue, language = language).string()
        }
        val body = if (skip == 0) {
            offline.fetch(Shelf.Browse, "user/$userId/souvenirs-${sort.apiValue}-$language", String.serializer(), request = request)
        } else {
            request()
        }
        val response = if (body.isBlank() || body == "null") null else HydraJson.decodeFromString<SouvenirsResponseDto>(body)
        val items = response?.items.orEmpty()
        val total = response?.total ?: 0
        val next = skip + items.size
        return SouvenirPage(
            souvenirs = items.mapNotNull { it.toModel() },
            total = maxOf(total, next),
            nextSkip = next.takeIf { items.size >= take && it < total },
            hidden = when (response?.hiddenReason) {
                "FRIENDS_ONLY" -> SouvenirsHidden.FriendsOnly
                "PRIVATE" -> SouvenirsHidden.Private
                else -> null
            },
            limitReached = response?.hasReachedLimit == true,
        )
    }

    override suspend fun friendPage(userId: String, skip: Int, take: Int): FriendPage {
        val size = take.coerceAtLeast(5)
        val page = api.userFriends(userId, take = size, skip = skip)
        val next = skip + page.friends.size
        return FriendPage(
            friends = page.friends.map { it.toProfileFriend() },
            total = maxOf(page.totalFriends, next),
            nextSkip = next.takeIf { page.friends.size >= size && it < page.totalFriends },
        )
    }

    override suspend fun toggleSouvenirLike(ownerId: String, souvenirId: String): Boolean =
        attempt { api.likeSouvenir(ownerId, souvenirId) } != null

    override suspend fun setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility): Boolean =
        attempt { api.setSouvenirVisibility(souvenirId, SouvenirVisibilityRequestDto(visibility.apiValue)) } != null

    override suspend fun deleteSouvenir(souvenirId: String): Boolean = attempt { api.deleteSouvenir(souvenirId) } != null

    override suspend fun updateProfileDetails(displayName: String?, bio: String?): ProfileEditResult {
        val name = displayName?.trim()
        val about = bio?.trim()
        if (name == null && about == null) return ProfileEditResult.Saved
        if (name != null && name.length !in DISPLAY_NAME_LENGTH) return ProfileEditResult.Failed
        if (about != null && about.length > ProfileTextLimits.BIO_LENGTH) return ProfileEditResult.Failed
        attempt { api.updateProfile(UpdateProfileRequestDto(displayName = name, bio = about)) } ?: return ProfileEditResult.Failed
        account.update { me -> me.copy(displayName = name ?: me.displayName, bio = about ?: me.bio) }
        return ProfileEditResult.Saved
    }

    override suspend fun uploadProfileImage(bytes: ByteArray, mimeType: String): ProfileEditResult {
        val extension = imageExtension(mimeType) ?: return ProfileEditResult.Unsupported
        if (bytes.size > ProfileImageLimits.AVATAR_BYTES) return ProfileEditResult.TooLarge
        val url = attemptResult {
            val upload = api.profileImageUploadUrl(ImageUploadRequestDto(extension, bytes.size.toLong()))
            uploadClient.putPresigned(upload.presignedUrl, bytes, "image/$extension")
            api.updateProfile(UpdateProfileRequestDto(profileImageUrl = upload.profileImageUrl))
            upload.profileImageUrl
        }.getOrNull() ?: return ProfileEditResult.Failed
        account.update { it.copy(profileImageUrl = url) }
        account.refresh()
        return ProfileEditResult.Saved
    }

    override suspend fun uploadBanner(bytes: ByteArray, mimeType: String): ProfileEditResult {
        val extension = imageExtension(mimeType) ?: return ProfileEditResult.Unsupported
        if (bytes.size > ProfileImageLimits.BANNER_BYTES) return ProfileEditResult.TooLarge
        val result = attemptResult {
            val upload = api.backgroundImageUploadUrl(ImageUploadRequestDto(extension, bytes.size.toLong()))
            uploadClient.putPresigned(upload.presignedUrl, bytes, "image/$extension")
            api.updateProfile(UpdateProfileRequestDto(backgroundImageUrl = upload.backgroundImageUrl))
            upload.backgroundImageUrl
        }
        val url = result.getOrElse { error ->
            return if (error.isSubscriptionError()) ProfileEditResult.NeedsCloud else ProfileEditResult.Failed
        }
        account.update { it.copy(backgroundImageUrl = url) }
        return ProfileEditResult.Saved
    }

    override suspend fun removeBanner(): ProfileEditResult {
        attempt { api.updateProfileFields(buildJsonObject { put("backgroundImageUrl", JsonNull) }) } ?: return ProfileEditResult.Failed
        account.update { it.copy(backgroundImageUrl = null) }
        return ProfileEditResult.Saved
    }

    private fun imageExtension(mimeType: String): String? = when (mimeType.lowercase()) {
        "image/png" -> "png"
        "image/jpeg", "image/jpg" -> "jpeg"
        "image/webp" -> "webp"
        "image/gif" -> "gif"
        else -> null
    }

    private fun Throwable.isSubscriptionError(): Boolean {
        val body = (this as? HttpException)?.let { runCatching { it.response()?.errorBody()?.string() }.getOrNull() }.orEmpty()
        return "subscription/" in body
    }

    override suspend fun reportUser(userId: String, reason: ReportReason, description: String): Boolean =
        attempt { api.reportUser(userId, ReportRequestDto(reason.apiValue, description.trim())) } != null

    override suspend fun reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String): Boolean =
        attempt {
            api.reportSouvenir(ownerId, souvenirId, ReportRequestDto(reason.apiValue, description.trim().takeIf { it.isNotEmpty() }))
        } != null

    /** Other users' friend lists don't always say who's online; no orb then, rather than a wrong one. */
    private fun UserFriendDto.toProfileFriend(): Friend {
        val friend = toFriend()
        return if (isOnline == null && currentGame == null) friend.copy(presence = Presence.Unknown) else friend
    }

    private suspend fun badgeCatalogue(locale: String): Map<String, BadgeDto> {
        cachedBadges?.let { (cachedLocale, entries) -> if (cachedLocale == locale) return entries }
        val entries = offline.fetch(Shelf.Browse, "badges-$locale", ListSerializer(BadgeDto.serializer())) { api.badges(locale) }
            .associateBy { it.name }
        cachedBadges = locale to entries
        return entries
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
        val Guest = UserSummary(id = ProfileRepository.GUEST, displayName = "Guest", avatarUrl = null, isCloudSubscriber = false)
        val DISPLAY_NAME_LENGTH = 3..50

        val ProfileLibrarySort.apiValue: String
            get() = when (this) {
                ProfileLibrarySort.PlayedRecently -> "playedRecently"
                ProfileLibrarySort.Playtime -> "playtime"
                ProfileLibrarySort.Achievements -> "achievementCount"
            }

        val SouvenirSort.apiValue: String
            get() = when (this) {
                SouvenirSort.Recent -> "recent"
                SouvenirSort.Oldest -> "oldest"
                SouvenirSort.Rarest -> "rare"
            }

        val ReportReason.apiValue: String
            get() = when (this) {
                ReportReason.Hate -> "hate"
                ReportReason.SexualContent -> "sexual_content"
                ReportReason.Violence -> "violence"
                ReportReason.Spam -> "spam"
                ReportReason.Other -> "other"
            }
    }
}
