package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.FriendStreak
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardFeatures
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardRankTarget
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardReportResult
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUnavailableException
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import gg.hydralauncher.mobile.core.model.LeaderboardViewer
import gg.hydralauncher.mobile.core.model.MyGameRanking
import gg.hydralauncher.mobile.core.model.PlayActivity
import gg.hydralauncher.mobile.core.model.PlayDay
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.LeaderboardBoardDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardBundleDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardEntryDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardMetricDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardRankTargetDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardReportContextDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardReportRequestDto
import gg.hydralauncher.mobile.core.network.model.LeaderboardUserDto
import java.time.Instant
import java.time.LocalDate
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import retrofit2.HttpException

@Singleton
internal class NetworkLeaderboardsRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    private val account: AccountRepository,
    featureFlags: FeatureFlags,
    @ApplicationScope scope: CoroutineScope,
) : LeaderboardsRepository {

    override val features: StateFlow<LeaderboardFeatures> = combine(featureFlags.enabled, featureFlags.known) { flags, known ->
        flags.toLeaderboardFeatures(known)
    }.stateIn(scope, SharingStarted.Eagerly, featureFlags.enabled.value.toLeaderboardFeatures(featureFlags.known.value))

    override suspend fun viewer(): LeaderboardUser? = account.current()?.let { me ->
        LeaderboardUser(me.id, me.displayName, me.profileImageUrl, bannerUrl = me.backgroundImageUrl.takeIf { me.cloudExpiresAt() != null })
    }

    override suspend fun globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope): LeaderboardBundle = boardsCall {
        api.leaderboards(period.apiValue, allowed(scope).apiValue, LeaderboardsRepository.FULL_BOARD_SIZE, LeaderboardsRepository.NEIGHBORS).toModel()
    }

    override suspend fun gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int): LeaderboardBundle {
        if (!LeaderboardsRepository.hasBoard(gameId)) return LeaderboardBundle(emptyList(), emptyMap())
        return boardsCall {
            api.gameLeaderboards(
                shop = gameId.substringBefore(':'),
                objectId = gameId.substringAfter(':'),
                range = period.apiValue,
                scope = allowed(scope).apiValue,
                take = take,
                neighbors = LeaderboardsRepository.NEIGHBORS,
            ).toModel()
        }
    }

    override suspend fun myGames(period: LeaderboardPeriod, scope: LeaderboardScope): List<MyGameRanking> = boardsCall {
        api.myLeaderboardGames(period.apiValue, allowed(scope).apiValue).games
            .filter { it.rank > 0 && it.objectId.isNotBlank() }
            .map { game ->
                MyGameRanking(
                    gameId = Game.id(game.shop, game.objectId),
                    title = game.title,
                    coverUrl = game.coverImageUrl,
                    heroUrl = game.heroImageUrl,
                    value = game.value,
                    rank = game.rank,
                    total = game.total?.takeIf { it >= game.rank },
                    leader = game.leader?.toModel(),
                    neighbors = game.neighbors.toEntries(),
                )
            }
            .distinctBy { it.gameId }
    }

    override suspend fun playActivity(): PlayActivity = boardsCall {
        val dto = api.playActivity(PLAY_ACTIVITY_WEEKS)
        PlayActivity(
            currentStreak = dto.currentStreak,
            bestStreak = dto.bestStreak,
            playedToday = dto.playedToday,
            days = dto.days.mapNotNull { day ->
                val date = runCatching { LocalDate.parse(day.date.take(DATE_LENGTH)) }.getOrNull() ?: return@mapNotNull null
                PlayDay(date, day.seconds, day.games)
            },
        )
    }

    override suspend fun friendStreaks(): List<FriendStreak> = boardsCall {
        api.friendStreaks().friends.map { friend ->
            FriendStreak(friend.user.toModel(), friend.days, friend.bestDays, friend.active, friend.online)
        }
    }

    override suspend fun report(
        entry: LeaderboardEntry,
        context: LeaderboardReportContext,
        description: String,
    ): LeaderboardReportResult = try {
        val game = context.gameId
        api.reportLeaderboardEntry(
            entry.user.id,
            LeaderboardReportRequestDto(
                reason = CHEATING,
                description = description.trim().ifBlank { null },
                context = LeaderboardReportContextDto(
                    source = REPORT_SOURCE,
                    metric = context.metric,
                    window = context.period.apiValue,
                    scope = context.scope.apiValue,
                    shop = game?.substringBefore(':'),
                    objectId = game?.substringAfter(':'),
                    rank = entry.rank,
                    value = entry.value,
                ),
            ),
        )
        LeaderboardReportResult.Sent
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (error: HttpException) {
        if (error.code() == 429) LeaderboardReportResult.RateLimited else LeaderboardReportResult.Failed
    } catch (_: Exception) {
        LeaderboardReportResult.Failed
    }

    private fun allowed(scope: LeaderboardScope): LeaderboardScope =
        if (session.signedIn.value) scope else LeaderboardScope.Global

    private suspend inline fun <T> boardsCall(block: () -> T): T = try {
        block()
    } catch (error: HttpException) {
        if (error.code() == 403) throw LeaderboardUnavailableException() else throw error
    }

    private companion object {
        const val PLAY_ACTIVITY_WEEKS = 53
        const val DATE_LENGTH = 10
        const val CHEATING = "cheating"
        const val REPORT_SOURCE = "leaderboard"
    }
}

private fun Set<String>.toLeaderboardFeatures(known: Boolean) = LeaderboardFeatures(
    known = known,
    enabled = FeatureFlags.GLOBAL_LEADERBOARDS in this,
    extended = FeatureFlags.GAME_LEADERBOARDS_EXTENDED in this,
    reports = FeatureFlags.LEADERBOARD_REPORTS in this,
)

private fun LeaderboardBundleDto.toModel() = LeaderboardBundle(
    metrics = metrics.distinctBy { it.id }.map { it.toModel() },
    boards = boards.mapValues { (_, board) -> board.toModel() },
)

private fun LeaderboardMetricDto.toModel() = LeaderboardMetric(
    id = id,
    label = label?.takeIf { it.isNotBlank() } ?: id,
    kind = when {
        id == LeaderboardMetric.STREAK || valueType == "days" -> LeaderboardValueKind.Days
        valueType == "duration" -> LeaderboardValueKind.Duration
        else -> LeaderboardValueKind.Count
    },
)

private fun LeaderboardBoardDto.toModel() = Leaderboard(
    entries = entries.toEntries(),
    viewer = viewer?.let {
        val rank = it.rank?.takeIf { rank -> rank > 0 }
        LeaderboardViewer(
            rank = rank,
            value = it.value,
            toNext = it.toNext?.toModel(),
            toTop = it.toTop?.toModel(),
            rankChange = rank?.let { current -> rankChange(it.previousRank, current) },
            neighbors = it.neighbors.toEntries(),
        )
    },
    total = total,
    weekStart = weekStart?.toInstant(),
    weekEnd = weekEnd?.toInstant(),
)

private fun List<LeaderboardEntryDto>.toEntries(): List<LeaderboardEntry> =
    filter { it.rank > 0 && it.value >= 0 && it.user.id.isNotBlank() }
        .distinctBy { it.user.id }
        .sortedBy { it.rank }
        .map { LeaderboardEntry(it.rank, it.value, it.user.toModel(), rankChange(it.previousRank, it.rank)) }

private fun LeaderboardRankTargetDto.toModel() = LeaderboardRankTarget(rank, value)

private fun rankChange(previousRank: Int?, rank: Int): Int? = previousRank?.takeIf { it > 0 }?.minus(rank)

private fun LeaderboardUserDto.toModel() = LeaderboardUser(
    id = id,
    displayName = displayName,
    avatarUrl = profileImageUrl,
    bannerUrl = backgroundImageUrl,
)

private fun String.toInstant(): Instant? = runCatching { Instant.parse(this) }.getOrNull()
