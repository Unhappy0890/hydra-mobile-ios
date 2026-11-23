package gg.hydralauncher.mobile.feature.leaderboards

import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import java.time.DayOfWeek
import java.time.Instant
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

internal const val BOARD_PAGE = 13
internal const val BOARD_STEP = 10
internal const val PODIUM_SIZE = 3
private const val PODIUM_GOAL_FROM = 5
private const val LEAD_GOAL_FROM = 3

sealed interface Load<out T> {
    data object Loading : Load<Nothing>
    data object Failed : Load<Nothing>
    data object Unavailable : Load<Nothing>
    data class Ready<T>(val value: T) : Load<T>
}

internal data class BoardRows(
    val podium: List<LeaderboardEntry>,
    val rows: List<LeaderboardEntry>,
    val viewerRow: LeaderboardEntry?,
    val gapBeforeViewer: Boolean,
    val hasMore: Boolean,
)

internal fun Leaderboard.rows(visible: Int, viewer: LeaderboardUser?): BoardRows {
    val shown = entries.take(visible)
    val viewerShown = viewer != null && shown.any { it.user.id == viewer.id }
    val viewerRow = viewer?.takeUnless { viewerShown }?.let { me ->
        entries.firstOrNull { it.user.id == me.id }
            ?: this.viewer?.let { standing -> standing.rank?.let { rank -> LeaderboardEntry(rank, standing.value, me, standing.rankChange) } }
    }
    return BoardRows(
        podium = shown.take(PODIUM_SIZE),
        rows = shown.drop(PODIUM_SIZE),
        viewerRow = viewerRow,
        gapBeforeViewer = viewerRow != null && viewerRow.rank > (shown.lastOrNull()?.rank ?: 0) + 1,
        hasMore = entries.size > visible,
    )
}

internal val Leaderboard.hasRankChanges: Boolean
    get() = viewer?.rankChange != null || entries.any { it.rankChange != null }

internal fun Leaderboard.othersThan(viewerId: String?): List<LeaderboardEntry> = entries.filter { it.user.id != viewerId }

sealed interface BoardInsight {
    data object Unranked : BoardInsight
    data object Alone : BoardInsight
    data class Ranked(val rank: Int) : BoardInsight
    data class Leading(val gap: Double, val over: LeaderboardUser) : BoardInsight
    data class Reach(val gap: Double, val rank: Int, val top: Boolean) : BoardInsight
    data class Behind(val gap: Double, val target: LeaderboardUser, val targetRank: Int, val next: NextGoal?) : BoardInsight
}

data class NextGoal(val podium: Boolean, val gap: Double)

internal fun Leaderboard.insight(viewerId: String?): BoardInsight? {
    viewerId ?: return null
    val listed = entries.firstOrNull { it.user.id == viewerId }
    val rank = listed?.rank ?: viewer?.rank ?: return BoardInsight.Unranked
    val value = listed?.value ?: viewer?.value ?: return BoardInsight.Unranked
    if (rank == 1) {
        val runnerUp = entries.firstOrNull { it.user.id != viewerId } ?: return BoardInsight.Alone
        val lead = value - runnerUp.value
        return if (lead > 0) BoardInsight.Leading(lead, runnerUp.user) else BoardInsight.Ranked(rank)
    }
    val above = entries.firstOrNull { it.rank == rank - 1 }
    if (above == null) {
        val top = viewer?.toTop
        val target = top ?: viewer?.toNext ?: return BoardInsight.Ranked(rank)
        val gap = target.value - value
        return if (gap > 0) BoardInsight.Reach(gap, target.rank, top = top != null) else BoardInsight.Ranked(rank)
    }
    val gap = above.value - value
    if (gap <= 0) return BoardInsight.Ranked(rank)
    val next = when {
        rank >= PODIUM_GOAL_FROM -> entries.firstOrNull { it.rank == PODIUM_SIZE }?.let { NextGoal(podium = true, gap = it.value - value) }
        rank >= LEAD_GOAL_FROM -> entries.firstOrNull { it.rank == 1 }?.let { NextGoal(podium = false, gap = it.value - value) }
        else -> null
    }?.takeIf { it.gap > 0 }
    return BoardInsight.Behind(gap, above.user, above.rank, next)
}

internal fun Leaderboard.viewerPosition(viewerId: String?): LeaderboardEntry? {
    viewerId ?: return null
    return entries.firstOrNull { it.user.id == viewerId }
}

data class WeekRange(val start: Instant, val end: Instant)

internal fun weekRange(boards: Collection<Leaderboard>, now: Instant = Instant.now()): WeekRange {
    boards.firstOrNull { it.weekStart != null && it.weekEnd != null }?.let { return WeekRange(it.weekStart!!, it.weekEnd!!) }
    val start = now.atZone(ZoneOffset.UTC).toLocalDate()
        .with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        .atStartOfDay(ZoneOffset.UTC)
        .toInstant()
    return WeekRange(start, start.plus(7, ChronoUnit.DAYS))
}
