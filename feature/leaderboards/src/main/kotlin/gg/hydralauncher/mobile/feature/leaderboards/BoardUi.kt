package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.BannerBackground
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import gg.hydralauncher.mobile.core.ui.LeaderboardRow
import gg.hydralauncher.mobile.core.ui.MedalInk
import gg.hydralauncher.mobile.core.ui.RankChange
import gg.hydralauncher.mobile.core.ui.RankChangeColumnWidth
import gg.hydralauncher.mobile.core.ui.RankGapMarker
import gg.hydralauncher.mobile.core.ui.RankMedal
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.YouChip
import gg.hydralauncher.mobile.core.ui.label
import gg.hydralauncher.mobile.core.ui.leaderboardValue
import java.time.Duration
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.delay

private val CardShape = RoundedCornerShape(4.dp)
private const val COUNTDOWN_TICK_MILLIS = 30_000L
private const val FIRST_ROLLOVER_RETRY_MILLIS = 30_000L
private const val MAX_ROLLOVER_RETRY_MILLIS = 300_000L
private const val MAX_ROLLOVER_DOUBLINGS = 4
private const val FIRST_PLACE_AVATAR = 64
private const val PODIUM_AVATAR = 56

internal data class BoardCallbacks(
    val onProfileClick: (LeaderboardUser) -> Unit,
    val onReport: ((LeaderboardEntry) -> Unit)?,
    val onShowMore: () -> Unit,
    val onSeeAllTime: () -> Unit,
    val onFindFriends: () -> Unit,
    val onOpenLibrary: (() -> Unit)? = null,
    val onOpenGame: (() -> Unit)? = null,
    val onSeeGlobal: (() -> Unit)? = null,
)

internal fun metricIcon(id: String): ImageVector = when (id) {
    LeaderboardMetric.PLAYTIME -> HydraIcons.Clock
    LeaderboardMetric.GAMES -> HydraIcons.Gamepad
    LeaderboardMetric.ACHIEVEMENTS -> HydraIcons.Trophy
    LeaderboardMetric.STREAK -> HydraIcons.Flame
    else -> HydraIcons.Star
}

@Composable
internal fun metricTitle(metric: LeaderboardMetric): String = when (metric.id) {
    LeaderboardMetric.PLAYTIME -> stringResource(R.string.leaderboards_metric_playtime)
    LeaderboardMetric.GAMES -> stringResource(R.string.leaderboards_metric_games)
    LeaderboardMetric.ACHIEVEMENTS -> stringResource(R.string.leaderboards_metric_achievements)
    LeaderboardMetric.STREAK -> stringResource(R.string.leaderboards_metric_streak)
    else -> metric.label
}

@Composable
private fun metricDescription(id: String, gameTitle: String?): String? = when {
    gameTitle != null && id == LeaderboardMetric.PLAYTIME -> stringResource(R.string.leaderboards_metric_playtime_game_description, gameTitle)
    gameTitle != null && id == LeaderboardMetric.ACHIEVEMENTS -> stringResource(R.string.leaderboards_metric_achievements_game_description, gameTitle)
    else -> metricDescription(id)
}

@Composable
private fun metricDescription(id: String): String? = when (id) {
    LeaderboardMetric.PLAYTIME -> stringResource(R.string.leaderboards_metric_playtime_description)
    LeaderboardMetric.GAMES -> stringResource(R.string.leaderboards_metric_games_description)
    LeaderboardMetric.ACHIEVEMENTS -> stringResource(R.string.leaderboards_metric_achievements_description)
    LeaderboardMetric.STREAK -> stringResource(R.string.leaderboards_metric_streak_description)
    else -> null
}

@Composable
internal fun periodLabel(period: LeaderboardPeriod): String = stringResource(
    when (period) {
        LeaderboardPeriod.Week -> R.string.leaderboards_period_week
        LeaderboardPeriod.AllTime -> R.string.leaderboards_period_all
    },
)

@Composable
internal fun BoardPeriodHeader(period: LeaderboardPeriod, range: WeekRange, onWeekEnd: () -> Unit) {
    if (period == LeaderboardPeriod.AllTime) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.leaderboards_all_time), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.leaderboards_all_time_subtitle), style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
        }
    } else {
        Row(verticalAlignment = Alignment.CenterVertically) {
            val dayMonth = remember { DateTimeFormatter.ofPattern("d MMM").withZone(ZoneOffset.UTC) }
            val lastDay = range.end.minusMillis(1)
            Text(
                "${dayMonth.format(range.start)} – ${dayMonth.format(lastDay)}",
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f),
            )
            var now by remember { mutableStateOf(Instant.now()) }
            val rollover = remember { WeekRollover() }
            LaunchedEffect(range) {
                while (true) {
                    now = Instant.now()
                    if (!now.isBefore(range.end) && rollover.shouldRetry(range.end, now)) onWeekEnd()
                    delay(COUNTDOWN_TICK_MILLIS)
                }
            }
            ResetPill(stringResource(R.string.leaderboards_resets_in, countdown(Duration.between(now, range.end))))
        }
    }
}

@Composable
private fun ResetPill(text: String) {
    val shape = RoundedCornerShape(13.dp)
    Row(
        modifier = Modifier
            .height(26.dp)
            .border(1.dp, HydraColors.BorderStrong, shape)
            .padding(start = 8.dp, end = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(13.dp))
        Text(text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Body, maxLines = 1)
    }
}

private class WeekRollover {
    private var end: Instant? = null
    private var attempts = 0
    private var nextAt: Instant = Instant.MIN

    fun shouldRetry(weekEnd: Instant, now: Instant): Boolean {
        if (weekEnd != end) {
            end = weekEnd
            attempts = 0
            nextAt = now
        }
        if (now.isBefore(nextAt)) return false
        val backoff = (FIRST_ROLLOVER_RETRY_MILLIS shl attempts.coerceAtMost(MAX_ROLLOVER_DOUBLINGS)).coerceAtMost(MAX_ROLLOVER_RETRY_MILLIS)
        nextAt = now.plusMillis(backoff)
        attempts++
        return true
    }
}

@Composable
private fun countdown(left: Duration): String {
    val safe = if (left.isNegative) Duration.ZERO else left
    val days = safe.toDays().toInt()
    val hours = (safe.toHours() % 24).toInt()
    val minutes = (safe.toMinutes() % 60).toInt()
    return when {
        days > 0 -> stringResource(R.string.leaderboards_countdown_days, days, hours)
        hours > 0 -> stringResource(R.string.leaderboards_countdown_hours, hours, minutes)
        else -> stringResource(R.string.leaderboards_countdown_minutes, minutes)
    }
}

@Composable
internal fun BoardFilterRow(
    filters: BoardFilters,
    showScope: Boolean,
    onPeriod: (LeaderboardPeriod) -> Unit,
    onScope: (LeaderboardScope) -> Unit,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (showScope) {
            HydraSegmented(
                options = LeaderboardScope.entries,
                selected = filters.scope,
                label = { scope ->
                    when (scope) {
                        LeaderboardScope.Global -> stringResource(R.string.leaderboards_scope_global)
                        LeaderboardScope.Friends -> stringResource(R.string.leaderboards_scope_friends)
                    }
                },
                onSelect = onScope,
                modifier = Modifier.weight(1f),
            )
        }
        HydraSegmented(
            options = LeaderboardPeriod.entries,
            selected = filters.period,
            label = { periodLabel(it) },
            onSelect = onPeriod,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
internal fun BoardTitle(icon: @Composable () -> Unit, title: String, description: String?, players: Int?) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            icon()
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                if (description != null) {
                    Text(description, style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
                }
            }
        }
        if (players != null) {
            Text(
                pluralStringResource(R.plurals.leaderboards_players, players, java.text.NumberFormat.getIntegerInstance().format(players)),
                style = MaterialTheme.typography.labelSmall,
                color = HydraColors.Body,
            )
        }
    }
}

@Composable
internal fun MetricTile(icon: ImageVector) {
    Box(
        Modifier
            .size(44.dp)
            .clip(CardShape)
            .background(HydraColors.Border),
        contentAlignment = Alignment.Center,
    ) { Icon(icon, contentDescription = null, modifier = Modifier.size(20.dp)) }
}

@Composable
internal fun MetricBoardTitle(metric: LeaderboardMetric, players: Int?, gameTitle: String? = null) {
    BoardTitle(
        icon = { MetricTile(metricIcon(metric.id)) },
        title = metricTitle(metric),
        description = metricDescription(metric.id, gameTitle),
        players = players,
    )
}

@Composable
internal fun InsightCard(insight: BoardInsight, kind: LeaderboardValueKind, byWeekEnd: Boolean) {
    val main: String
    var detail: String? = null
    when (insight) {
        BoardInsight.Unranked -> main = stringResource(R.string.leaderboards_insight_unranked)
        BoardInsight.Alone -> main = stringResource(R.string.leaderboards_insight_alone)
        is BoardInsight.Ranked -> main = stringResource(R.string.leaderboards_insight_ranked, insight.rank)
        is BoardInsight.Leading -> main = stringResource(R.string.leaderboards_insight_leading, leaderboardValue(kind, insight.gap), insight.over.displayName)
        is BoardInsight.Reach -> main = if (insight.top) {
            stringResource(R.string.leaderboards_insight_reach_top, leaderboardValue(kind, insight.gap), insight.rank)
        } else {
            stringResource(R.string.leaderboards_insight_reach_rank, leaderboardValue(kind, insight.gap), insight.rank)
        }
        is BoardInsight.Behind -> {
            val gap = leaderboardValue(kind, insight.gap)
            main = if (byWeekEnd) {
                stringResource(R.string.leaderboards_insight_behind_week, gap, insight.target.displayName, insight.targetRank)
            } else {
                stringResource(R.string.leaderboards_insight_behind, gap, insight.target.displayName, insight.targetRank)
            }
            detail = insight.next?.let { next ->
                if (next.podium) {
                    stringResource(R.string.leaderboards_insight_next_podium, leaderboardValue(kind, next.gap))
                } else {
                    stringResource(R.string.leaderboards_insight_next_lead, leaderboardValue(kind, next.gap))
                }
            }
        }
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(Color(0x0AFFFFFF))
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(HydraIcons.Star, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(24.dp))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(main, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body)
            if (detail != null) Text(detail, style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun PodiumCard(
    entry: LeaderboardEntry,
    value: String,
    isViewer: Boolean,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
    showRankChange: Boolean = false,
) {
    val medal = RankMedal.of(entry.rank) ?: return
    val banner = entry.user.bannerUrl
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(148.dp)
            .clip(CardShape)
            .background(Color(0xFF1A1A1A))
            .border(1.dp, if (isViewer) Color(0x66FFFFFF) else HydraColors.Border, CardShape)
            .combinedClickable(onClick = onClick, onLongClick = onLongClick),
    ) {
        Column(
            modifier = Modifier
                .width(48.dp)
                .fillMaxHeight()
                .background(medal.brush)
                .padding(vertical = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(entry.rank.toString(), fontSize = 32.sp, fontWeight = FontWeight.Bold, color = MedalInk)
            VerticalLabel(medal.label().uppercase())
        }
        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
            if (banner == null) {
                Box(Modifier.matchParentSize().background(Brush.verticalGradient(listOf(Color(0xFF1F1F1F), Color(0xFF161616)))))
            } else {
                BannerBackground(banner, Brush.verticalGradient(listOf(Color(0x73121212), Color(0xF5121212))))
            }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.padding(12.dp),
            ) {
                UserAvatar(user = entry.user.toSummary(), size = (if (entry.rank == 1) FIRST_PLACE_AVATAR else PODIUM_AVATAR).dp)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(entry.user.displayName, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (isViewer) YouChip()
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(value, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    entry.rankChange?.takeIf { showRankChange && entry.rank > 1 }?.let { RankChange(it) }
                }
            }
        }
    }
}

@Composable
private fun VerticalLabel(text: String) {
    Layout(
        content = {
            Text(
                text,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 2.6.sp,
                color = MedalInk,
                maxLines = 1,
                modifier = Modifier.rotate(-90f),
            )
        },
    ) { measurables, _ ->
        val placeable = measurables.first().measure(Constraints())
        layout(placeable.height, placeable.width) {
            placeable.place(-(placeable.width - placeable.height) / 2, (placeable.width - placeable.height) / 2)
        }
    }
}

@Composable
internal fun TableHeader(valueColumn: String, showRankChange: Boolean = false) {
    Row(
        modifier = Modifier.fillMaxWidth().height(24.dp).padding(end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val style = MaterialTheme.typography.labelSmall
        Text("#", style = style, color = HydraColors.Body, textAlign = TextAlign.Center, modifier = Modifier.width(40.dp))
        Text(stringResource(R.string.leaderboards_column_player).uppercase(), style = style, color = HydraColors.Body, modifier = Modifier.weight(1f))
        if (showRankChange) {
            Text(
                stringResource(R.string.leaderboards_column_change).uppercase(),
                style = style,
                color = HydraColors.Body,
                textAlign = TextAlign.Center,
                maxLines = 1,
                modifier = Modifier.width(RankChangeColumnWidth),
            )
        }
        Text(valueColumn.uppercase(), style = style, color = HydraColors.Body, textAlign = TextAlign.End)
    }
}

@Composable
internal fun valueColumnTitle(metric: LeaderboardMetric): String = when (metric.kind) {
    LeaderboardValueKind.Duration -> stringResource(R.string.leaderboards_column_hours)
    LeaderboardValueKind.Days -> stringResource(R.string.leaderboards_column_days)
    LeaderboardValueKind.Count -> metricTitle(metric)
}

internal fun LazyListScope.boardItems(
    board: Leaderboard,
    metric: LeaderboardMetric,
    filters: BoardFilters,
    me: LeaderboardUser?,
    signedIn: Boolean,
    visible: Int,
    callbacks: BoardCallbacks,
) {
    val others = board.othersThan(me?.id)
    when {
        filters.scope == LeaderboardScope.Friends && others.isEmpty() -> padded("empty-friends") {
            val seeGlobal = callbacks.onSeeGlobal
            if (seeGlobal != null) {
                BoardEmpty(
                    title = stringResource(R.string.leaderboards_empty_game_friends_title),
                    message = stringResource(R.string.leaderboards_empty_game_friends_message),
                    action = stringResource(R.string.leaderboards_see_global),
                    onAction = seeGlobal,
                )
            } else {
                BoardEmpty(
                    title = stringResource(R.string.leaderboards_empty_friends_title),
                    message = stringResource(R.string.leaderboards_empty_friends_message),
                    action = stringResource(R.string.leaderboards_find_friends),
                    onAction = callbacks.onFindFriends,
                )
            }
        }
        board.entries.isEmpty() && filters.period == LeaderboardPeriod.Week -> padded("empty-week") {
            BoardEmpty(
                title = stringResource(R.string.leaderboards_empty_week_title),
                message = stringResource(R.string.leaderboards_empty_week_message),
                action = stringResource(R.string.leaderboards_see_all_time),
                onAction = callbacks.onSeeAllTime,
            )
        }
        board.entries.isEmpty() -> padded("empty-all") {
            val openGame = callbacks.onOpenGame
            val openLibrary = callbacks.onOpenLibrary
            when {
                openGame != null -> BoardEmpty(
                    title = stringResource(R.string.leaderboards_empty_all_title),
                    message = stringResource(R.string.leaderboards_empty_all_game_message),
                    action = stringResource(R.string.leaderboards_open_game),
                    onAction = openGame,
                )
                openLibrary != null -> BoardEmpty(
                    title = stringResource(R.string.leaderboards_empty_all_title),
                    message = stringResource(R.string.leaderboards_empty_all_library_message),
                    action = stringResource(R.string.leaderboards_go_to_library),
                    onAction = openLibrary,
                )
                else -> BoardEmpty(
                    title = stringResource(R.string.leaderboards_empty_all_title),
                    message = stringResource(R.string.leaderboards_empty_all_message),
                )
            }
        }
        else -> {
            val rows = board.rows(visible, me)
            val byWeekEnd = filters.period == LeaderboardPeriod.Week && metric.id != LeaderboardMetric.STREAK
            val showRankChange = filters.period == LeaderboardPeriod.Week && board.hasRankChanges
            board.insight(me?.id?.takeIf { signedIn })?.let { insight ->
                padded("insight") { InsightCard(insight, metric.kind, byWeekEnd) }
            }
            padded("podium") {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    rows.podium.forEach { entry ->
                        val report = callbacks.onReport?.takeIf { entry.user.id != me?.id }
                        PodiumCard(
                            entry = entry,
                            value = leaderboardValue(metric.kind, entry.value),
                            isViewer = entry.user.id == me?.id,
                            onClick = { callbacks.onProfileClick(entry.user) },
                            onLongClick = report?.let { { it(entry) } },
                            showRankChange = showRankChange,
                        )
                    }
                }
            }
            if (rows.rows.isNotEmpty() || rows.viewerRow != null) {
                padded("table-header") { TableHeader(valueColumnTitle(metric), showRankChange) }
            }
            items(rows.rows.size, key = { "row-" + rows.rows[it].user.id }) { index ->
                val entry = rows.rows[index]
                val report = callbacks.onReport?.takeIf { entry.user.id != me?.id }
                LeaderboardRow(
                    entry = entry,
                    value = leaderboardValue(metric.kind, entry.value),
                    isViewer = entry.user.id == me?.id,
                    onClick = { callbacks.onProfileClick(entry.user) },
                    onLongClick = report?.let { { it(entry) } },
                    modifier = Modifier.padding(horizontal = 16.dp),
                    showRankChange = showRankChange,
                )
            }
            rows.viewerRow?.let { viewerRow ->
                if (rows.gapBeforeViewer) padded("gap") { RankGapMarker() }
                padded("viewer") {
                    LeaderboardRow(
                        entry = viewerRow,
                        value = leaderboardValue(metric.kind, viewerRow.value),
                        isViewer = true,
                        onClick = { callbacks.onProfileClick(viewerRow.user) },
                        showRankChange = showRankChange,
                    )
                }
            }
            if (rows.hasMore) {
                padded("more") {
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        HydraButton(
                            text = stringResource(R.string.leaderboards_load_more),
                            onClick = callbacks.onShowMore,
                            style = HydraButtonStyle.Outline,
                            height = 40.dp,
                        )
                    }
                }
            }
        }
    }
}

private fun LazyListScope.padded(key: String, content: @Composable () -> Unit) = item(key = key) {
    Box(Modifier.padding(horizontal = 16.dp)) { content() }
}

@Composable
internal fun BoardEmpty(title: String, message: String, action: String? = null, onAction: () -> Unit = {}) {
    EmptyState(
        icon = HydraIcons.Trophy,
        title = title,
        message = message,
        action = action?.let {
            {
                HydraButton(text = it, onClick = onAction, height = 40.dp)
            }
        },
    )
}

@Composable
internal fun BoardFailure(load: Load<*>, onRetry: () -> Unit) {
    if (load == Load.Unavailable) {
        BoardEmpty(
            title = stringResource(R.string.leaderboards_unavailable_title),
            message = stringResource(R.string.leaderboards_unavailable_message),
        )
    } else {
        BoardEmpty(
            title = stringResource(R.string.leaderboards_error_title),
            message = stringResource(R.string.leaderboards_error_message),
            action = stringResource(R.string.leaderboards_retry),
            onAction = onRetry,
        )
    }
}

@Composable
internal fun BoardSkeleton() {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        repeat(PODIUM_SIZE) {
            Box(Modifier.fillMaxWidth().height(148.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        }
        repeat(5) {
            Box(Modifier.fillMaxWidth().height(56.dp).clip(CardShape).background(Color(0xFF121212)))
        }
    }
}
