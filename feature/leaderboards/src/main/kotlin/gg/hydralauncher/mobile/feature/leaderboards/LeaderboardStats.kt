package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.FriendStreak
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.PlayActivity
import gg.hydralauncher.mobile.core.model.PlayDay
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.leaderboardValue
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.time.temporal.TemporalAdjusters
import java.util.Locale

private val CardShape = RoundedCornerShape(4.dp)
private val CellShape = RoundedCornerShape(2.dp)
private const val STREAKS_PAGE = 5
private const val MAX_WEEKS = 53
private const val SECONDS_PER_MINUTE = 60L
private const val SECONDS_PER_HOUR = 3600L
private const val LOW_PLAY_SECONDS = SECONDS_PER_HOUR
private const val HIGH_PLAY_SECONDS = 3 * SECONDS_PER_HOUR
private const val MIN_MONTH_LABEL_GAP = 3
private val CellSize = 12.dp
private val CellGap = 6.dp
private val DayLabelWidth = 30.dp
private val HeatLevels = listOf(Color(0x0FFFFFFF), Color(0x4722C7EE), Color(0x9E6A8CFF), Color(0xFFC98DFF))

@Composable
internal fun StatsTab(
    state: LeaderboardsUiState,
    onMetricClick: (String) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onFindFriends: () -> Unit,
    onRetry: () -> Unit,
) {
    val listState = rememberLazyListState()
    ScrollToTopOnTabReselect(listState)
    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(24.dp),
    ) {
        item(key = "summary") {
            when (val boards = state.boards) {
                Load.Loading -> Box(Modifier.fillMaxWidth().height(240.dp).clip(CardShape).background(HydraColors.SurfaceLow))
                Load.Failed, Load.Unavailable -> BoardFailure(boards, onRetry)
                is Load.Ready -> SummaryCard(boards.value, state, onMetricClick)
            }
        }
        item(key = "streaks") {
            StatsCard {
                Text(stringResource(R.string.leaderboards_streaks_title), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                when (val streaks = state.streaks) {
                    Load.Loading -> repeat(3) { Box(Modifier.fillMaxWidth().height(72.dp).clip(CardShape).background(HydraColors.SurfaceLow)) }
                    Load.Failed, Load.Unavailable -> BoardFailure(streaks, onRetry)
                    is Load.Ready -> FriendStreaks(streaks.value.filter { it.user.id != state.me?.id }, onProfileClick, onFindFriends)
                }
            }
        }
        item(key = "activity") {
            StatsCard {
                when (val activity = state.activity) {
                    Load.Loading -> Box(Modifier.fillMaxWidth().height(180.dp).clip(CardShape).background(HydraColors.SurfaceLow))
                    Load.Failed, Load.Unavailable -> BoardFailure(activity, onRetry)
                    is Load.Ready -> ActivityHeatmap(activity.value)
                }
            }
        }
    }
}

@Composable
private fun StatsCard(content: @Composable () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(Color(0xFF121212))
            .border(1.dp, HydraColors.Border, CardShape)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) { content() }
}

@Composable
private fun SummaryCard(bundle: LeaderboardBundle, state: LeaderboardsUiState, onMetricClick: (String) -> Unit) {
    val me = state.me
    val banner = bundle.boards.values.firstNotNullOfOrNull { board -> board.entries.firstOrNull { it.user.id == me?.id }?.user?.bannerUrl }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(Color(0xFF121212))
            .border(1.dp, HydraColors.Border, CardShape),
    ) {
        Box(Modifier.fillMaxWidth()) {
            if (banner != null) {
                NetworkImage(url = banner, contentDescription = null, modifier = Modifier.matchParentSize(), placeholderColor = Color.Transparent)
                Box(Modifier.matchParentSize().background(Brush.verticalGradient(listOf(Color(0x26121212), Color(0xD9121212), Color(0xFF121212)))))
            }
            Row(
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 32.dp, bottom = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (me != null) UserAvatar(user = me.toSummary(), size = 48.dp)
                Column {
                    Text(
                        stringResource(if (state.filters.period == LeaderboardPeriod.Week) R.string.leaderboards_stats_this_week else R.string.leaderboards_stats_all_time),
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.Bold,
                    )
                    if (me != null) Text(me.displayName, style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
                }
            }
        }
        Column(Modifier.padding(horizontal = 16.dp)) {
            Row(Modifier.fillMaxWidth().height(36.dp), verticalAlignment = Alignment.CenterVertically) {
                val style = MaterialTheme.typography.labelSmall
                Text(stringResource(R.string.leaderboards_column_metric).uppercase(), style = style, fontWeight = FontWeight.Bold, color = HydraColors.Body, modifier = Modifier.weight(1f))
                Text(stringResource(R.string.leaderboards_column_value).uppercase(), style = style, fontWeight = FontWeight.Bold, color = HydraColors.Body, textAlign = TextAlign.End, modifier = Modifier.width(80.dp))
                Text(stringResource(R.string.leaderboards_column_rank).uppercase(), style = style, fontWeight = FontWeight.Bold, color = HydraColors.Body, textAlign = TextAlign.End, modifier = Modifier.width(72.dp))
            }
            bundle.metrics.forEach { metric ->
                HydraDivider(color = HydraColors.Border)
                val board = bundle.boards[metric.id]
                val listed = board?.entries?.firstOrNull { it.user.id == me?.id }
                val rank = listed?.rank ?: board?.viewer?.rank
                val value = listed?.value ?: board?.viewer?.value
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(44.dp)
                        .clickable(role = Role.Button) { onMetricClick(metric.id) },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(metricIcon(metric.id), contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(16.dp))
                        Text(metricTitle(metric), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(
                        if (rank != null && value != null) leaderboardValue(metric.kind, value) else UNRANKED,
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Body,
                        textAlign = TextAlign.End,
                        modifier = Modifier.width(80.dp),
                    )
                    Text(
                        rank?.let { "#" + java.text.NumberFormat.getIntegerInstance().format(it) } ?: UNRANKED,
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Body,
                        textAlign = TextAlign.End,
                        modifier = Modifier.width(72.dp),
                    )
                }
            }
        }
    }
}

private const val UNRANKED = "–"

@Composable
private fun FriendStreaks(friends: List<FriendStreak>, onProfileClick: (UserSummary) -> Unit, onFindFriends: () -> Unit) {
    if (friends.isEmpty()) {
        Text(stringResource(R.string.leaderboards_streaks_empty), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
        HydraButton(
            text = stringResource(R.string.leaderboards_find_friends),
            onClick = onFindFriends,
            style = HydraButtonStyle.Outline,
            height = 40.dp,
            modifier = Modifier.fillMaxWidth(),
        )
        return
    }
    var shown by rememberSaveable { mutableIntStateOf(STREAKS_PAGE) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        friends.take(shown).forEach { friend -> FriendStreakRow(friend, onClick = { onProfileClick(friend.user.toSummary()) }) }
    }
    if (friends.size > shown) {
        HydraButton(
            text = stringResource(R.string.leaderboards_show_more),
            onClick = { shown += STREAKS_PAGE },
            style = HydraButtonStyle.Outline,
            height = 40.dp,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun FriendStreakRow(friend: FriendStreak, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(72.dp)
            .clip(CardShape)
            .clickable(role = Role.Button, onClick = onClick),
    ) {
        friend.user.bannerUrl?.let { banner ->
            NetworkImage(url = banner, contentDescription = null, modifier = Modifier.matchParentSize(), placeholderColor = Color.Transparent)
            Box(Modifier.matchParentSize().background(Brush.horizontalGradient(listOf(Color(0xBF000000), Color(0x4D000000)))))
        }
        Row(
            modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            UserAvatar(
                user = friend.user.toSummary(),
                size = 40.dp,
                presence = if (friend.online) Presence.Online else Presence.Offline,
                ringColor = Color(0xFF121212),
            )
            Column(Modifier.weight(1f)) {
                Text(friend.user.displayName, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    stringResource(if (friend.online) R.string.leaderboards_online else R.string.leaderboards_offline),
                    style = MaterialTheme.typography.labelSmall,
                    color = HydraColors.Body.copy(alpha = 0.7f),
                )
            }
            Text(pluralStringResource(R.plurals.leaderboards_days, friend.days, friend.days), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun ActivityHeatmap(activity: PlayActivity) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.leaderboards_activity_title), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        StreakStat(stringResource(R.string.leaderboards_activity_current), activity.currentStreak)
        Box(Modifier.width(12.dp))
        StreakStat(stringResource(R.string.leaderboards_activity_best), activity.bestStreak)
    }
    val today = LocalDate.now(ZoneOffset.UTC)
    val byDate = remember(activity) { activity.days.associateBy { it.date } }
    var selected by remember { mutableStateOf(today) }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = ((maxWidth - DayLabelWidth - CellGap) / (CellSize + CellGap)).toInt().coerceIn(1, MAX_WEEKS)
        val firstMonday = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)).minusWeeks((columns - 1).toLong())
        val weeks = (0 until columns).map { firstMonday.plusWeeks(it.toLong()) }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            MonthLabels(weeks)
            Row(horizontalArrangement = Arrangement.spacedBy(CellGap)) {
                DayLabels()
                weeks.forEach { monday ->
                    Column(verticalArrangement = Arrangement.spacedBy(CellGap)) {
                        repeat(7) { offset ->
                            val date = monday.plusDays(offset.toLong())
                            if (date.isAfter(today)) {
                                Box(Modifier.size(CellSize))
                            } else {
                                val seconds = byDate[date]?.seconds ?: 0L
                                Box(
                                    Modifier
                                        .size(CellSize)
                                        .clip(CellShape)
                                        .background(HeatLevels[heatLevel(seconds)])
                                        .then(if (date == selected) Modifier.border(1.dp, HydraColors.Muted, CellShape) else Modifier)
                                        .clickable { selected = date },
                                )
                            }
                        }
                    }
                }
            }
            val shownDays = activity.days.filter { !it.date.isBefore(firstMonday) }
            HeatmapLegend(shownDays)
            SelectedDay(selected, today, byDate[selected])
        }
    }
}

@Composable
private fun StreakStat(label: String, days: Int) {
    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
        Text(days.toString(), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold)
        Text(pluralStringResource(R.plurals.leaderboards_days_word, days), style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
    }
}

@Composable
private fun MonthLabels(weeks: List<LocalDate>) {
    val labels = remember(weeks) {
        val starts = weeks.mapIndexedNotNull { index, monday ->
            val previous = weeks.getOrNull(index - 1)
            if (previous == null || previous.month != monday.month) index else null
        }
        starts.filterIndexed { position, index ->
            val next = starts.getOrNull(position + 1)
            next == null || next - index >= MIN_MONTH_LABEL_GAP
        }.toSet()
    }
    Row(horizontalArrangement = Arrangement.spacedBy(CellGap)) {
        Box(Modifier.width(DayLabelWidth))
        weeks.forEachIndexed { index, monday ->
            Box(Modifier.width(CellSize)) {
                if (index in labels) {
                    Text(
                        monday.month.getDisplayName(TextStyle.SHORT, Locale.getDefault()),
                        style = MaterialTheme.typography.labelSmall,
                        color = HydraColors.Body,
                        softWrap = false,
                        modifier = Modifier.wrapContentWidth(Alignment.Start, unbounded = true),
                    )
                }
            }
        }
    }
}

@Composable
private fun DayLabels() {
    Column(Modifier.width(DayLabelWidth), verticalArrangement = Arrangement.spacedBy(CellGap)) {
        DayOfWeek.entries.forEachIndexed { index, day ->
            Box(Modifier.height(CellSize), contentAlignment = Alignment.CenterStart) {
                if (index % 2 == 0 && index < 6) {
                    Text(
                        day.getDisplayName(TextStyle.SHORT, Locale.getDefault()),
                        style = MaterialTheme.typography.labelSmall,
                        color = HydraColors.Body,
                        softWrap = false,
                    )
                }
            }
        }
    }
}

@Composable
private fun HeatmapLegend(days: List<PlayDay>) {
    val played = days.filter { it.seconds > 0 }
    val seconds = played.sumOf { it.seconds }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(
            when {
                played.isEmpty() -> stringResource(R.string.leaderboards_activity_empty)
                seconds < SECONDS_PER_HOUR -> stringResource(
                    R.string.leaderboards_activity_total,
                    stringResource(R.string.leaderboards_duration_minutes, (seconds / SECONDS_PER_MINUTE).toInt()),
                    pluralStringResource(R.plurals.leaderboards_days, played.size, played.size),
                )
                else -> stringResource(
                    R.string.leaderboards_activity_total,
                    stringResource(R.string.leaderboards_duration_hours, (seconds / SECONDS_PER_HOUR).toInt()),
                    pluralStringResource(R.plurals.leaderboards_days, played.size, played.size),
                )
            },
            style = MaterialTheme.typography.labelSmall,
            color = HydraColors.Body,
            modifier = Modifier.weight(1f),
        )
        Text(stringResource(R.string.leaderboards_activity_less), style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
        HeatLevels.forEach { color -> Box(Modifier.size(CellSize).clip(CellShape).background(color)) }
        Text(stringResource(R.string.leaderboards_activity_more), style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
    }
}

@Composable
private fun SelectedDay(date: LocalDate, today: LocalDate, day: PlayDay?) {
    val dateLabel = when (date) {
        today -> stringResource(R.string.leaderboards_activity_today)
        today.minusDays(1) -> stringResource(R.string.leaderboards_activity_yesterday)
        else -> remember(date) { DateTimeFormatter.ofPattern("EEE, d MMM").format(date) }
    }
    val seconds = day?.seconds ?: 0L
    val hours = (seconds / SECONDS_PER_HOUR).toInt()
    val minutes = ((seconds % SECONDS_PER_HOUR) / SECONDS_PER_MINUTE).toInt()
    val played = when {
        seconds <= 0 -> stringResource(R.string.leaderboards_activity_no_play)
        hours == 0 -> stringResource(R.string.leaderboards_duration_minutes, minutes.coerceAtLeast(1))
        minutes == 0 -> stringResource(R.string.leaderboards_duration_hours, hours)
        else -> stringResource(R.string.leaderboards_duration_hours_minutes, hours, minutes)
    }
    val parts = listOfNotNull(dateLabel, played, day?.games?.takeIf { it.isNotEmpty() }?.joinToString(", "))
    Text(
        parts.joinToString(" · "),
        style = MaterialTheme.typography.labelSmall,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(6.dp))
            .background(HydraColors.SurfaceLowest)
            .border(1.dp, HydraColors.BorderStrong, RoundedCornerShape(6.dp))
            .padding(8.dp),
    )
}

private fun heatLevel(seconds: Long): Int = when {
    seconds <= 0 -> 0
    seconds < LOW_PLAY_SECONDS -> 1
    seconds < HIGH_PLAY_SECONDS -> 2
    else -> 3
}
