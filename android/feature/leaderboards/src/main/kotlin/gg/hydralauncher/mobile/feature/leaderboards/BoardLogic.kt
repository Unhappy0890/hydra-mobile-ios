package gg.hydralauncher.mobile.feature.leaderboards

import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import gg.hydralauncher.mobile.core.model.MyGameRanking
import java.time.DayOfWeek
import java.time.Instant
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.roundToLong

internal const val BOARD_STEP = 10
internal const val PODIUM_SIZE = 3
private const val TOP_ROWS_ON_PODIUM = 5
private const val TIMELINE_REACH = 3
private const val EDGE_FACES = 3
private const val HIGHEST_SHOWN_PERCENT = 50
private const val SECONDS_PER_MINUTE = 60

sealed interface Load<out T> {
    data object Loading : Load<Nothing>
    data object Failed : Load<Nothing>
    data object Unavailable : Load<Nothing>
    data class Ready<T>(val value: T) : Load<T>
}

internal fun LeaderboardValueKind.amount(value: Double): Long = when {
    this != LeaderboardValueKind.Duration -> value.roundToLong()
    value > 0 -> (value / SECONDS_PER_MINUTE).roundToLong().coerceAtLeast(1)
    else -> 0
}

internal fun Leaderboard.players(me: LeaderboardUser?): List<LeaderboardEntry> {
    val standing = viewer
    val rank = standing?.rank
    val mine = if (me != null && rank != null) LeaderboardEntry(rank, standing.value, me, standing.rankChange) else null
    return (entries + listOfNotNull(mine) + standing?.neighbors.orEmpty())
        .distinctBy { it.user.id }
        .sortedBy { it.rank }
}

internal fun Leaderboard.playerCount(scope: LeaderboardScope): Int = if (scope == LeaderboardScope.Global) total else entries.size

internal fun Leaderboard.othersThan(viewerId: String?): List<LeaderboardEntry> = entries.filter { it.user.id != viewerId }

internal fun List<LeaderboardEntry>.shownRows(myRank: Int?, extra: Int): List<LeaderboardEntry> {
    val top = extra + when {
        myRank == null -> BOARD_STEP
        myRank <= PODIUM_SIZE -> TOP_ROWS_ON_PODIUM
        else -> PODIUM_SIZE
    }
    return filterIndexed { index, entry -> index < top || (myRank != null && abs(entry.rank - myRank) <= 1) }
}

internal data class Timeline(
    val ahead: List<LeaderboardEntry>,
    val mine: LeaderboardEntry,
    val behind: List<LeaderboardEntry>,
    val aheadCount: Int,
    val behindCount: Int,
    val aheadFaces: List<LeaderboardUser>,
    val behindFaces: List<LeaderboardUser>,
)

internal fun timeline(players: List<LeaderboardEntry>, mine: LeaderboardEntry, total: Int): Timeline {
    val others = players.filter { it.user.id != mine.user.id }
    val ahead = others.filter { it.rank in mine.rank - TIMELINE_REACH..mine.rank }
    val behind = others.filter { it.rank in mine.rank + 1..mine.rank + TIMELINE_REACH }
    val first = ahead.firstOrNull() ?: mine
    val last = behind.lastOrNull() ?: mine
    return Timeline(
        ahead = ahead,
        mine = mine,
        behind = behind,
        aheadCount = first.rank - 1,
        behindCount = (total - last.rank).coerceAtLeast(0),
        aheadFaces = others.filter { it.rank < first.rank }.takeLast(EDGE_FACES).map { it.user },
        behindFaces = others.filter { it.rank > last.rank }.take(EDGE_FACES).map { it.user },
    )
}

internal data class Race(val rival: LeaderboardUser, val gap: Long, val leading: Boolean)

internal data class Standing(val rank: Int, val total: Int?, val amount: Long, val race: Race?) {
    val tied: Boolean get() = race?.gap == 0L
}

internal fun Leaderboard.standing(me: LeaderboardUser?, kind: LeaderboardValueKind, scope: LeaderboardScope): Standing? {
    val players = players(me)
    val mine = players.firstOrNull { it.user.id == me?.id }
    val rank = mine?.rank ?: viewer?.rank ?: return null
    return standing(rank, playerCount(scope), mine?.value ?: viewer?.value ?: 0.0, players, kind)
}

internal fun MyGameRanking.standing(): Standing = standing(rank, total, value, neighbors, LeaderboardValueKind.Duration)

private fun standing(rank: Int, total: Int?, value: Double, players: List<LeaderboardEntry>, kind: LeaderboardValueKind): Standing {
    val amount = kind.amount(value)
    val rival = players.firstOrNull { it.rank == rank - 1 } ?: players.firstOrNull { it.rank == rank + 1 }
    val race = rival?.let { Race(it.user, abs(kind.amount(it.value) - amount), leading = it.rank > rank) }
    return Standing(rank, total, amount, race)
}

internal fun Standing.topPercent(scope: LeaderboardScope): Int? {
    if (scope != LeaderboardScope.Global || !tied || rank <= PODIUM_SIZE || total == null || total < rank) return null
    return ceil(rank * 100.0 / total).toInt().takeIf { it <= HIGHEST_SHOWN_PERCENT }
}

internal fun <K> Map<K, Standing?>.closest(scope: LeaderboardScope, distance: (Standing, Race) -> Double): K? = entries
    .mapNotNull { (key, standing) ->
        val race = standing?.race?.takeUnless { standing.tied && scope == LeaderboardScope.Global } ?: return@mapNotNull null
        key to distance(standing, race)
    }
    .minByOrNull { it.second }
    ?.first

data class WeekRange(val start: Instant, val end: Instant)

internal fun weekRange(boards: Collection<Leaderboard>, now: Instant = Instant.now()): WeekRange {
    boards.firstOrNull { it.weekStart != null && it.weekEnd != null }?.let { return WeekRange(it.weekStart!!, it.weekEnd!!) }
    val start = now.atZone(ZoneOffset.UTC).toLocalDate()
        .with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        .atStartOfDay(ZoneOffset.UTC)
        .toInstant()
    return WeekRange(start, start.plus(7, ChronoUnit.DAYS))
}
