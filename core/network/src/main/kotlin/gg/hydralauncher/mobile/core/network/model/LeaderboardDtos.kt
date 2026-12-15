package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

@Serializable
data class LeaderboardBundleDto(
    val metrics: List<LeaderboardMetricDto> = emptyList(),
    val boards: Map<String, LeaderboardBoardDto> = emptyMap(),
)

@Serializable
data class LeaderboardMetricDto(
    val id: String,
    val label: String? = null,
    val valueType: String? = null,
)

@Serializable
data class LeaderboardBoardDto(
    val entries: List<LeaderboardEntryDto> = emptyList(),
    val viewer: LeaderboardViewerDto? = null,
    val total: Int = 0,
    val weekStart: String? = null,
    val weekEnd: String? = null,
)

@Serializable
data class LeaderboardEntryDto(
    val rank: Int,
    val value: Double,
    val user: LeaderboardUserDto,
    val previousRank: Int? = null,
)

@Serializable
data class LeaderboardUserDto(
    val id: String,
    val displayName: String = "",
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
)

@Serializable
data class LeaderboardViewerDto(
    val rank: Int? = null,
    val value: Double = 0.0,
    val toNext: LeaderboardRankTargetDto? = null,
    val toTop: LeaderboardRankTargetDto? = null,
    val previousRank: Int? = null,
    val neighbors: List<LeaderboardEntryDto> = emptyList(),
)

@Serializable
data class LeaderboardRankTargetDto(
    val rank: Int,
    val value: Double,
)

@Serializable
data class LeaderboardMyGamesDto(
    val games: List<LeaderboardMyGameDto> = emptyList(),
)

@Serializable
data class LeaderboardMyGameDto(
    val shop: String,
    val objectId: String,
    val title: String = "",
    val coverImageUrl: String? = null,
    val heroImageUrl: String? = null,
    val value: Double = 0.0,
    val rank: Int,
    val total: Int? = null,
    val leader: LeaderboardUserDto? = null,
    val neighbors: List<LeaderboardEntryDto> = emptyList(),
)

@Serializable
data class PlayActivityDto(
    val currentStreak: Int = 0,
    val bestStreak: Int = 0,
    val playedToday: Boolean = false,
    val days: List<PlayActivityDayDto> = emptyList(),
)

@Serializable
data class PlayActivityDayDto(
    val date: String,
    val seconds: Long = 0,
    val games: List<String> = emptyList(),
)

@Serializable
data class FriendStreaksDto(
    val friends: List<FriendStreakDto> = emptyList(),
)

@Serializable
data class FriendStreakDto(
    val user: LeaderboardUserDto,
    val days: Int = 0,
    val bestDays: Int = 0,
    val active: Boolean = false,
    val online: Boolean = false,
)

@Serializable
data class LeaderboardReportRequestDto(
    val reason: String,
    val description: String? = null,
    val context: LeaderboardReportContextDto,
)

@Serializable
data class LeaderboardReportContextDto(
    val source: String,
    val metric: String,
    val window: String,
    val scope: String,
    val shop: String? = null,
    val objectId: String? = null,
    val rank: Int,
    val value: Double,
)
