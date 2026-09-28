package gg.hydralauncher.mobile.core.model

data class UserSummary(
    val id: String,
    val displayName: String,
    /** Remote avatar; null falls back to a monogram tile. */
    val avatarUrl: String?,
    val isCloudSubscriber: Boolean,
)

/** [Unknown] when we can't see it (anonymous access to someone else's profile). */
enum class Presence { InGame, Online, Offline, Unknown }

data class CurrentGame(
    val game: GameSummary,
    val sessionMinutes: Int,
)

data class Friend(
    val user: UserSummary,
    val presence: Presence,
    val currentGame: CurrentGame?,
)

data class FriendRequest(
    val id: String,
    val user: UserSummary,
    val direction: Direction,
    val createdAt: Long,
) {
    enum class Direction { Received, Sent }
}

/**
 * Relationship between the signed-in user and the profile being viewed.
 * [Unknown] for real Hydra users the mocked account can't befriend yet.
 */
enum class Relation { Self, Friends, None, RequestSent, RequestReceived, Unknown }

data class ProfileStats(
    val games: Int,
    val playtimeHours: Int,
    val friends: Int,
)

data class RecentGame(
    val game: GameSummary,
    val playtimeMinutes: Int,
    val lastPlayedAt: Long,
    val achievementsUnlocked: Int,
    val achievementsTotal: Int,
    val isPlayingNow: Boolean,
)

data class Souvenir(
    val id: String,
    val game: GameSummary,
    val achievementName: String,
    val achievementDescription: String?,
    val achievementIconUrl: String,
    val screenshotUrl: String,
    val likes: Int,
    val capturedAt: Long,
    val unlockedAt: Long,
)

data class UserProfile(
    val user: UserSummary,
    val backgroundUrl: String?,
    /** Only known for your own profile. */
    val friendCode: String?,
    val presence: Presence,
    val currentGame: CurrentGame?,
    val stats: ProfileStats,
    val relation: Relation,
    val recentGames: List<RecentGame>,
    val reviews: List<Review>,
    val souvenirs: List<Souvenir>,
    val bio: String = "",
    /** The owner hides library, reviews and souvenirs from this viewer. */
    val isPrivate: Boolean = false,
)

data class CloudSubscription(
    val renewsAt: Long,
)

enum class ProfileVisibility(val label: String) {
    Public("Public"),
    FriendsOnly("Friends only"),
    Private("Private"),
}

data class UserSettings(
    val profileVisibility: ProfileVisibility,
    val appVersion: String,
    val cloud: CloudSubscription?,
)
