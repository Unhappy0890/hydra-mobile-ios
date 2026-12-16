package gg.hydralauncher.mobile.feature.leaderboards

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarLogo
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.MyGameRanking
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.UserAvatar
import java.time.Duration
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

private val ScopeTabs = listOf(LeaderboardScope.Friends, LeaderboardScope.Global)
private val GamePlaytime = LeaderboardMetric(LeaderboardMetric.PLAYTIME, "", LeaderboardValueKind.Duration)
private const val METRIC_ROWS = 4
private const val METRIC_ROW_HEIGHT = 92
private const val GAME_ROW_HEIGHT = 86
private const val UNRANKED = "–"
private const val DITHER_ANGLE = -43f
private const val DITHER_PIXELS_PER_DP = 2f
private const val DITHER_LENGTH_DP = 148
private val DitherLeft = (-7).dp
private val DitherRise = 98.dp
private val DitherPivot = DpOffset(37.5.dp, 74.dp)

@Composable
internal fun LeaderboardsScreen(
    onBoardClick: (metricId: String, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onGameBoardClick: (gameId: String, title: String, coverUrl: String?, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onStatsClick: () -> Unit,
    onSearchClick: () -> Unit,
    onNotificationsClick: () -> Unit,
    onMyProfileClick: (UserSummary) -> Unit,
    notificationsBadge: Int,
    viewModel: LeaderboardsViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val filters = state.filters
    val listState = rememberLazyListState()
    ScrollToTopOnTabReselect(listState)

    Column(Modifier.fillMaxSize()) {
        LeaderboardsTopBar(
            signedIn = state.signedIn,
            notificationsBadge = notificationsBadge,
            onSearchClick = onSearchClick,
            onNotificationsClick = onNotificationsClick,
            sharesSearchHeader = true,
            me = state.me?.toSummary(),
            onMyProfileClick = onMyProfileClick,
        ) {
            HydraTopBarLogo(contentDescription = null)
        }
        RankingsHeader(
            period = filters.period,
            range = remember(state.boards) { weekRange((state.boards as? Load.Ready)?.value?.boards?.values.orEmpty()) },
            onPeriod = viewModel::setPeriod,
            onWeekEnd = viewModel::retry,
        )
        if (state.signedIn) {
            HydraTabRow(
                tabs = listOf(
                    HydraTab(stringResource(R.string.leaderboards_scope_friends)),
                    HydraTab(stringResource(R.string.leaderboards_scope_global)),
                ),
                selectedIndex = ScopeTabs.indexOf(filters.scope),
                onSelect = { viewModel.setScope(ScopeTabs[it]) },
            )
        } else {
            HydraDivider(color = HydraColors.Border)
        }
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            when (val boards = state.boards) {
                Load.Failed, Load.Unavailable -> item(key = "failed") { BoardFailure(boards, viewModel::retry) }
                Load.Loading -> {
                    item(key = "overall") { SectionTitle(stringResource(R.string.leaderboards_overall)) }
                    items(METRIC_ROWS) { SkeletonRow(METRIC_ROW_HEIGHT) }
                }
                is Load.Ready -> metricRows(boards.value, filters.scope, state.me, state.signedIn) { onBoardClick(it, filters.period, filters.scope) }
            }
            if (state.signedIn && state.boards is Load.Ready) {
                gameRows(state.games, filters.scope, state.me, viewModel::retry) { game ->
                    onGameBoardClick(game.gameId, game.title, game.coverUrl, filters.period, filters.scope)
                }
                item(key = "stats") { StatsRow(onStatsClick) }
            }
            if (!state.signedIn) {
                item(key = "signed-out") {
                    Text(
                        stringResource(R.string.leaderboards_signed_out_hint),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        modifier = Modifier.padding(8.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun RankingsHeader(period: LeaderboardPeriod, range: WeekRange, onPeriod: (LeaderboardPeriod) -> Unit, onWeekEnd: () -> Unit) {
    FlowRow(
        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp, top = 8.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(R.string.leaderboards_title),
            style = MaterialTheme.typography.headlineMedium.copy(lineHeight = 34.sp),
            fontWeight = FontWeight.Bold,
            color = Color.White,
            modifier = Modifier.padding(end = 12.dp).semantics { heading() },
        )
        PeriodMenu(period, range, onPeriod, onWeekEnd)
    }
}

@Composable
private fun PeriodMenu(period: LeaderboardPeriod, range: WeekRange, onPeriod: (LeaderboardPeriod) -> Unit, onWeekEnd: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    val stacked = isLargeText()
    Box {
        Column(
            modifier = Modifier
                .clip(RowShape)
                .clickable(role = Role.Button, onClickLabel = stringResource(R.string.leaderboards_change_period)) { open = true }
                .padding(start = if (stacked) 0.dp else 8.dp, end = 8.dp),
            horizontalAlignment = if (stacked) Alignment.Start else Alignment.End,
        ) {
            val title: String
            val detail: String
            if (period == LeaderboardPeriod.Week) {
                title = weekDates(range)
                detail = stringResource(R.string.leaderboards_resets_in, countdown(Duration.between(weekClock(range, onWeekEnd), range.end)))
            } else {
                title = stringResource(R.string.leaderboards_period_all)
                detail = stringResource(R.string.leaderboards_all_time_subtitle)
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold, color = HydraColors.Muted)
                Icon(HydraIcons.ChevronDown, contentDescription = null, tint = Dimmed, modifier = Modifier.size(14.dp))
            }
            Text(
                detail,
                style = MaterialTheme.typography.labelMedium,
                fontWeight = FontWeight.Normal,
                color = HydraColors.Body,
                textAlign = if (stacked) TextAlign.Start else TextAlign.End,
            )
        }
        DropdownMenu(
            expanded = open,
            onDismissRequest = { open = false },
            shape = RoundedCornerShape(8.dp),
            containerColor = HydraColors.SurfaceHigh,
        ) {
            LeaderboardPeriod.entries.forEach { option ->
                DropdownMenuItem(
                    text = { Text(periodLabel(option), style = MaterialTheme.typography.bodyMedium) },
                    onClick = {
                        open = false
                        onPeriod(option)
                    },
                    trailingIcon = if (option == period) {
                        { Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp)) }
                    } else {
                        null
                    },
                )
            }
        }
    }
}

@Composable
private fun weekDates(range: WeekRange): String {
    val locale = LocalConfiguration.current.locales[0]
    return remember(range, locale) {
        val first = range.start.atZone(ZoneOffset.UTC)
        val last = range.end.minusMillis(1).atZone(ZoneOffset.UTC)
        val monthDay = DateTimeFormatter.ofPattern("MMM d", locale)
        val end = if (first.month == last.month) last.dayOfMonth.toString() else monthDay.format(last)
        "${monthDay.format(first)} – $end"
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
        hours > 0 -> stringResource(R.string.leaderboards_duration_hours_minutes, hours, minutes)
        else -> stringResource(R.string.leaderboards_duration_minutes, minutes)
    }
}

@Composable
private fun SectionTitle(text: String) {
    SectionLabel(text, Modifier.padding(horizontal = 8.dp).semantics { heading() })
}

private fun LazyListScope.metricRows(
    bundle: LeaderboardBundle,
    scope: LeaderboardScope,
    me: LeaderboardUser?,
    signedIn: Boolean,
    onClick: (metricId: String) -> Unit,
) {
    val metrics = bundle.metrics.filter { it.id in bundle.boards }
    val standings = metrics.associate { it.id to bundle.boards.getValue(it.id).standing(me, it.kind, scope) }
    val closest = standings.closest(scope) { standing, race -> race.gap.toDouble() / standing.amount.coerceAtLeast(1) }
    item(key = "overall") { SectionTitle(stringResource(R.string.leaderboards_overall)) }
    items(metrics, key = { "metric-${it.id}" }) { metric ->
        val standing = standings[metric.id]
        val leader = bundle.boards.getValue(metric.id).entries.firstOrNull()
        val art = metricArt(metric.id)
        RankingRow(
            onClick = { onClick(metric.id) },
            title = metricTitle(metric),
            value = standing?.let { metricSummary(metric, it.amount) },
            standing = standing,
            scope = scope,
            highlighted = metric.id == closest && standing?.tied == true,
            modifier = if (art != null) Modifier.dither(art.dither) else Modifier,
            padding = PaddingValues(start = 14.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
            minHeight = METRIC_ROW_HEIGHT,
            titleSize = 15,
            lineGap = 4,
            art = {
                if (art != null) {
                    Image(
                        bitmap = ImageBitmap.imageResource(art.icon),
                        contentDescription = null,
                        filterQuality = FilterQuality.None,
                        modifier = Modifier.size(44.dp),
                    )
                }
            },
        ) {
            when {
                standing != null -> RaceLine(standing, metric, me, metric.id == closest)
                signedIn || leader == null -> RaceText(unrankedText(metric.id, nobodyYet = leader == null))
                else -> {
                    UserAvatar(user = leader.user.toSummary(), size = 16.dp)
                    RaceText(stringResource(R.string.leaderboards_race_leads, leader.user.displayName))
                }
            }
        }
    }
}

private fun LazyListScope.gameRows(
    games: Load<List<MyGameRanking>>,
    scope: LeaderboardScope,
    me: LeaderboardUser?,
    onRetry: () -> Unit,
    onClick: (MyGameRanking) -> Unit,
) {
    item(key = "games") {
        Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            HydraDivider(color = HydraColors.Border)
            SectionTitle(stringResource(R.string.leaderboards_playtime_by_game))
        }
    }
    when (games) {
        Load.Loading -> items(2) { SkeletonRow(GAME_ROW_HEIGHT) }
        Load.Failed, Load.Unavailable -> item(key = "games-failed") { BoardFailure(games, onRetry) }
        is Load.Ready -> {
            if (games.value.isEmpty()) {
                item(key = "games-empty") {
                    Text(
                        stringResource(R.string.leaderboards_games_empty),
                        style = MaterialTheme.typography.bodySmall,
                        color = Dimmed,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                }
            }
            val standings = games.value.associate { it.gameId to it.standing() }
            val closest = standings.closest(scope) { _, race -> race.gap.toDouble() }
            items(games.value, key = { "game-${it.gameId}" }) { game ->
                val standing = standings.getValue(game.gameId)
                RankingRow(
                    onClick = { onClick(game) },
                    title = game.title,
                    value = durationText(standing.amount),
                    standing = standing,
                    scope = scope,
                    highlighted = game.gameId == closest && standing.tied,
                    padding = PaddingValues(10.dp),
                    minHeight = GAME_ROW_HEIGHT,
                    titleSize = 14,
                    lineGap = 2,
                    art = {
                        GameCover(
                            url = game.coverUrl ?: game.heroUrl.orEmpty(),
                            width = 44.dp,
                            cornerRadius = 4.dp,
                            classic = game.gameId.substringBefore(':') == LibraryGame.CLASSICS_SHOP,
                        )
                    },
                ) { RaceLine(standing, GamePlaytime, me, game.gameId == closest) }
            }
        }
    }
}

@Composable
private fun RankingRow(
    onClick: () -> Unit,
    title: String,
    value: String?,
    standing: Standing?,
    scope: LeaderboardScope,
    highlighted: Boolean,
    padding: PaddingValues,
    minHeight: Int,
    titleSize: Int,
    lineGap: Int,
    modifier: Modifier = Modifier,
    art: @Composable () -> Unit,
    race: @Composable () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = minHeight.dp)
            .clip(RowShape)
            .background(if (highlighted) RowHighlight else RowSurface)
            .then(modifier)
            .border(1.dp, RowOutline, RowShape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(padding),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        art()
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(lineGap.dp)) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    title,
                    style = MaterialTheme.typography.titleSmall.copy(fontSize = titleSize.sp),
                    color = HydraColors.Muted,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.alignByBaseline(),
                )
                if (value != null) {
                    Text(
                        value,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.Normal,
                        color = Dimmed,
                        modifier = Modifier.alignByBaseline(),
                    )
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) { race() }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            val percent = standing?.topPercent(scope)
            RankText(
                text = when {
                    standing == null -> UNRANKED
                    percent != null -> stringResource(R.string.leaderboards_top_percent, percent)
                    else -> rankText(standing.rank)
                },
                rank = standing?.rank,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                color = HydraColors.Muted,
            )
            Icon(HydraIcons.ChevronRight, contentDescription = null, tint = Dimmed, modifier = Modifier.size(16.dp))
        }
    }
}

@Composable
private fun RaceLine(standing: Standing, metric: LeaderboardMetric, me: LeaderboardUser?, closest: Boolean) {
    val race = standing.race
    if (race == null) {
        if (standing.total == 1) RaceText(stringResource(R.string.leaderboards_race_alone))
        return
    }
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        UserAvatar(user = race.rival.toSummary(), size = 16.dp)
        if (me != null) UserAvatar(user = me.toSummary(), size = 16.dp)
    }
    val gap = metricGap(metric, race.gap)
    RaceText(
        text = when {
            standing.tied -> stringResource(R.string.leaderboards_race_tied, race.rival.displayName)
            race.leading -> stringResource(R.string.leaderboards_race_ahead, race.rival.displayName, gap)
            else -> stringResource(R.string.leaderboards_race_behind, gap, race.rival.displayName)
        },
        closest = closest,
    )
}

@Composable
private fun RaceText(text: String, closest: Boolean = false) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        fontWeight = if (closest) FontWeight.Bold else FontWeight.Normal,
        color = if (closest) HydraColors.Muted else Dimmed,
    )
}

@Composable
private fun metricSummary(metric: LeaderboardMetric, amount: Long): String =
    if (metric.id == LeaderboardMetric.ACHIEVEMENTS) {
        stringResource(R.string.leaderboards_achievements_unlocked, metricAmount(metric, amount))
    } else {
        metricAmount(metric, amount)
    }

@Composable
internal fun unrankedText(metricId: String, nobodyYet: Boolean, oneGame: Boolean = false): String = stringResource(
    when {
        metricId == LeaderboardMetric.ACHIEVEMENTS && nobodyYet -> R.string.leaderboards_nobody_yet
        metricId == LeaderboardMetric.ACHIEVEMENTS -> R.string.leaderboards_unranked_achievements
        nobodyYet -> R.string.leaderboards_nobody_here
        oneGame -> R.string.leaderboards_unranked_game
        else -> R.string.leaderboards_unranked
    },
)

@Composable
private fun StatsRow(onClick: () -> Unit) {
    Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        HydraDivider(color = HydraColors.Border)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .clip(RowShape)
                .background(RowSurface)
                .border(1.dp, RowOutline, RowShape)
                .clickable(role = Role.Button, onClick = onClick)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.leaderboards_stats_title), style = MaterialTheme.typography.titleSmall, color = HydraColors.Muted)
                RaceText(stringResource(R.string.leaderboards_stats_subtitle))
            }
            Icon(HydraIcons.ChevronRight, contentDescription = null, tint = Dimmed, modifier = Modifier.size(16.dp))
        }
    }
}

private class MetricArt(@DrawableRes val icon: Int, @DrawableRes val dither: Int)

private fun metricArt(id: String): MetricArt? = when (id) {
    LeaderboardMetric.PLAYTIME -> MetricArt(R.drawable.leaderboards_icon_playtime, R.drawable.leaderboards_dither_playtime)
    LeaderboardMetric.GAMES -> MetricArt(R.drawable.leaderboards_icon_games, R.drawable.leaderboards_dither_games)
    LeaderboardMetric.ACHIEVEMENTS -> MetricArt(R.drawable.leaderboards_icon_achievements, R.drawable.leaderboards_dither_achievements)
    LeaderboardMetric.STREAK -> MetricArt(R.drawable.leaderboards_icon_streak, R.drawable.leaderboards_dither_streak)
    else -> null
}

@Composable
private fun Modifier.dither(@DrawableRes tile: Int): Modifier {
    val bitmap = ImageBitmap.imageResource(tile)
    val brush = remember(bitmap) { ShaderBrush(ImageShader(bitmap, TileMode.Clamp, TileMode.Repeated)) }
    return drawBehind {
        val left = DitherLeft.toPx()
        val top = size.height - DitherRise.toPx()
        val pivot = Offset(left + DitherPivot.x.toPx(), top + DitherPivot.y.toPx())
        val zoom = density / DITHER_PIXELS_PER_DP
        withTransform({
            rotate(DITHER_ANGLE, pivot)
            translate(left, top)
            scale(zoom, zoom, Offset.Zero)
        }) {
            drawRect(brush, size = Size(bitmap.width.toFloat(), DITHER_LENGTH_DP * DITHER_PIXELS_PER_DP))
        }
    }
}
