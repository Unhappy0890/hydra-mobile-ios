package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

/*
 * Wire models for the public Hydra API (same endpoints the desktop launcher calls
 * without a session). Only fields the app uses are declared; unknown keys are ignored.
 */

@Serializable
data class ShopAssetsDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val logoImageUrl: String? = null,
    val coverImageUrl: String? = null,
    val genres: List<String> = emptyList(),
    val description: String? = null,
    val shortUrl: String? = null,
)

@Serializable
data class CatalogueSearchRequestDto(
    val title: String,
    val sortBy: String = "popularity",
    val sortOrder: String = "desc",
    val downloadSourceFingerprints: List<String> = emptyList(),
    val tags: List<Int> = emptyList(),
    val publishers: List<String> = emptyList(),
    val genres: List<String> = emptyList(),
    val developers: List<String> = emptyList(),
    val protondbSupportBadges: List<String> = emptyList(),
    val deckCompatibility: List<String> = emptyList(),
    val downloadSourceIds: List<String> = emptyList(),
    val take: Int,
    val skip: Int,
)

@Serializable
data class CatalogueSearchResponseDto(
    val edges: List<CatalogueSearchResultDto> = emptyList(),
    val count: Int = 0,
)

@Serializable
data class CatalogueSearchResultDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val genres: List<String> = emptyList(),
    val releaseYear: Int? = null,
    val libraryImageUrl: String? = null,
    val developers: List<String> = emptyList(),
    val publishers: List<String> = emptyList(),
)

@Serializable
data class SearchSuggestionDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
)

@Serializable
data class GameStatsDto(
    val downloadCount: Long = 0,
    val playerCount: Long = 0,
    val averageScore: Double? = null,
    val reviewCount: Int = 0,
)

@Serializable
data class HowLongToBeatDto(
    val title: String,
    val duration: String,
    val accuracy: String? = null,
)

@Serializable
data class AchievementDto(
    val name: String,
    val displayName: String,
    val description: String? = null,
    val icon: String? = null,
    val icongray: String? = null,
    val hidden: Boolean = false,
    val points: Int? = null,
)

@Serializable
data class ReviewsResponseDto(
    val reviews: List<GameReviewDto> = emptyList(),
    val totalCount: Int = 0,
)

@Serializable
data class ReviewUserDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
)

@Serializable
data class ReviewGameDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
)

@Serializable
data class GameReviewDto(
    val id: String,
    val reviewHtml: String = "",
    val score: Int,
    val playTimeInSeconds: Long? = null,
    val upvotes: Int = 0,
    val downvotes: Int = 0,
    val answerCount: Int = 0,
    val createdAt: String,
    val user: ReviewUserDto,
    val game: ReviewGameDto? = null,
    val translations: Map<String, String> = emptyMap(),
    val detectedLanguage: String? = null,
    val isBlocked: Boolean = false,
)

@Serializable
data class UserReviewsResponseDto(
    val reviews: List<GameReviewDto> = emptyList(),
    val totalCount: Int = 0,
)

@Serializable
data class CurrentGameDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
    val coverImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val sessionDurationInSeconds: Long = 0,
)

@Serializable
data class UserFriendDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val currentGame: CurrentGameDto? = null,
    val isOnline: Boolean? = null,
)

@Serializable
data class UserGameDto(
    val objectId: String,
    val shop: String,
    val title: String,
    val iconUrl: String? = null,
    val coverImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
    val logoImageUrl: String? = null,
    val customLibraryImageUrl: String? = null,
    val playTimeInSeconds: Long = 0,
    val lastTimePlayed: String? = null,
    val unlockedAchievementCount: Int = 0,
    val achievementCount: Int = 0,
    val isFavorite: Boolean = false,
)

@Serializable
data class UserRelationDto(
    val AId: String,
    val BId: String,
    val status: String,
)

@Serializable
data class UserProfileDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
    val bio: String = "",
    val profileVisibility: String = "PUBLIC",
    val souvenirsVisibility: String = "PUBLIC",
    val recentGames: List<UserGameDto> = emptyList(),
    val friends: List<UserFriendDto> = emptyList(),
    val totalFriends: Int? = null,
    val relation: UserRelationDto? = null,
    val currentGame: CurrentGameDto? = null,
    val hasActiveSubscription: Boolean = false,
    val badges: List<String> = emptyList(),
)

@Serializable
data class StatValueDto(
    val value: Long = 0,
    val topPercentile: Double? = null,
)

@Serializable
data class UserStatsDto(
    val libraryCount: Int = 0,
    val friendsCount: Int = 0,
    val totalPlayTimeInSeconds: StatValueDto = StatValueDto(),
    val unlockedAchievementSum: Int? = null,
)

@Serializable
data class UserLibraryDto(
    val library: List<UserGameDto> = emptyList(),
    val pinnedGames: List<UserGameDto> = emptyList(),
    val totalCount: Int? = null,
)

@Serializable
data class UserFriendsDto(
    val totalFriends: Int = 0,
    val friends: List<UserFriendDto> = emptyList(),
)

@Serializable
data class SouvenirsResponseDto(
    val items: List<SouvenirDto> = emptyList(),
    val total: Int = 0,
    val hiddenReason: String? = null,
)

@Serializable
data class SouvenirAchievementDto(
    val name: String,
    val displayName: String,
    val description: String? = null,
    val achievementIcon: String? = null,
    val unlockTime: Long? = null,
    val isRare: Boolean? = null,
)

@Serializable
data class SouvenirDto(
    val id: String? = null,
    val imageUrl: String? = null,
    val capturedAt: Long = 0,
    val primaryAchievementName: String? = null,
    val achievements: List<SouvenirAchievementDto> = emptyList(),
    val objectId: String? = null,
    val shop: String? = null,
    val gameTitle: String? = null,
    val gameIconUrl: String? = null,
    val likeCount: Int = 0,
)
