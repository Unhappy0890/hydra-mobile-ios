package gg.hydralauncher.mobile.core.model

import java.time.Instant
import java.time.LocalDate

enum class LeaderboardPeriod(val apiValue: String) {
    Week("week"),
    AllTime("all"),
}

enum class LeaderboardScope(val apiValue: String) {
    Global("global"),
    Friends("friends"),
}

enum class LeaderboardValueKind { Duration, Count, Days }

data class LeaderboardMetric(
    val id: String,
    val label: String,
    val kind: LeaderboardValueKind,
) {
    companion object {
        const val PLAYTIME = "playtime"
        const val GAMES = "games"
        const val ACHIEVEMENTS = "achievements"
        const val STREAK = "streak"
    }
}

data class LeaderboardUser(
    val id: String,
    val displayName: String,
    val avatarUrl: String?,
    val bannerUrl: String?,
) {
    fun toSummary() = UserSummary(id, displayName, avatarUrl, isCloudSubscriber = bannerUrl != null)
}

data class LeaderboardEntry(
    val rank: Int,
    val value: Double,
    val user: LeaderboardUser,
    val rankChange: Int? = null,
)

data class LeaderboardRankTarget(val rank: Int, val value: Double)

data class LeaderboardViewer(
    val rank: Int?,
    val value: Double,
    val toNext: LeaderboardRankTarget?,
    val toTop: LeaderboardRankTarget?,
    val rankChange: Int? = null,
    val neighbors: List<LeaderboardEntry> = emptyList(),
)

data class Leaderboard(
    val entries: List<LeaderboardEntry>,
    val viewer: LeaderboardViewer?,
    val total: Int,
    val weekStart: Instant?,
    val weekEnd: Instant?,
)

data class LeaderboardBundle(
    val metrics: List<LeaderboardMetric>,
    val boards: Map<String, Leaderboard>,
)

data class MyGameRanking(
    val gameId: String,
    val title: String,
    val coverUrl: String?,
    val heroUrl: String?,
    val value: Double,
    val rank: Int,
    val total: Int?,
    val leader: LeaderboardUser?,
    val neighbors: List<LeaderboardEntry>,
)

data class PlayActivity(
    val currentStreak: Int,
    val bestStreak: Int,
    val playedToday: Boolean,
    val days: List<PlayDay>,
)

data class PlayDay(
    val date: LocalDate,
    val seconds: Long,
    val games: List<String>,
)

data class FriendStreak(
    val user: LeaderboardUser,
    val days: Int,
    val bestDays: Int,
    val active: Boolean,
    val online: Boolean,
)

data class LeaderboardFeatures(
    val known: Boolean,
    val enabled: Boolean,
    val extended: Boolean,
    val reports: Boolean,
)

data class LeaderboardReportContext(
    val metric: String,
    val period: LeaderboardPeriod,
    val scope: LeaderboardScope,
    val gameId: String?,
)

enum class LeaderboardReportResult { Sent, RateLimited, Failed }

class LeaderboardUnavailableException : Exception("Leaderboards are not enabled for this account")
