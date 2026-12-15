package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import gg.hydralauncher.mobile.core.ui.RankMedal
import gg.hydralauncher.mobile.core.ui.sharedSearchHeader
import java.text.NumberFormat
import java.time.Instant
import kotlinx.coroutines.delay

internal val RowShape = RoundedCornerShape(4.dp)
internal val RowSurface = Color(0x08FFFFFF)
internal val RowHighlight = Color(0x1AFFFFFF)
internal val RowOutline = Color(0x0FFFFFFF)
internal val Dimmed = Color(0xFF8E919B)
private val IconColumn = 48.dp
private val ShinePositions = listOf(0f, 0.11f, 0.16f, 0.34f, 0.45f, 0.56f, 0.82f, 0.97f)
private const val LARGE_TEXT_SCALE = 1.3f
private const val COUNT_BADGE_MAX = 99
private const val MINUTES_PER_HOUR = 60
private const val COUNTDOWN_TICK_MILLIS = 30_000L
private const val FIRST_ROLLOVER_RETRY_MILLIS = 30_000L
private const val MAX_ROLLOVER_RETRY_MILLIS = 300_000L
private const val MAX_ROLLOVER_DOUBLINGS = 4

@Composable
internal fun metricTitle(metric: LeaderboardMetric): String = metricTitle(metric.id, metric.label)

@Composable
internal fun metricTitle(id: String, label: String): String = when (id) {
    LeaderboardMetric.PLAYTIME -> stringResource(R.string.leaderboards_metric_playtime)
    LeaderboardMetric.GAMES -> stringResource(R.string.leaderboards_metric_games)
    LeaderboardMetric.ACHIEVEMENTS -> stringResource(R.string.leaderboards_metric_achievements)
    LeaderboardMetric.STREAK -> stringResource(R.string.leaderboards_metric_streak)
    else -> label
}

@Composable
internal fun periodLabel(period: LeaderboardPeriod): String = stringResource(
    when (period) {
        LeaderboardPeriod.Week -> R.string.leaderboards_period_week
        LeaderboardPeriod.AllTime -> R.string.leaderboards_period_all
    },
)

internal fun rankText(rank: Int): String = "#" + NumberFormat.getIntegerInstance().format(rank)

@Composable
internal fun metricValue(metric: LeaderboardMetric, value: Double): String = metricAmount(metric, metric.kind.amount(value))

@Composable
internal fun metricAmount(metric: LeaderboardMetric, amount: Long): String = when {
    metric.kind == LeaderboardValueKind.Duration -> durationText(amount)
    metric.kind == LeaderboardValueKind.Days -> pluralStringResource(R.plurals.leaderboards_days, amount.toInt(), amount.toInt())
    metric.id == LeaderboardMetric.GAMES -> countText(R.plurals.leaderboards_games_count, amount)
    else -> NumberFormat.getIntegerInstance().format(amount)
}

@Composable
internal fun metricGap(metric: LeaderboardMetric, amount: Long): String =
    if (metric.id == LeaderboardMetric.ACHIEVEMENTS) countText(R.plurals.leaderboards_achievements_count, amount) else metricAmount(metric, amount)

@Composable
private fun countText(plural: Int, amount: Long): String =
    pluralStringResource(plural, amount.toInt(), NumberFormat.getIntegerInstance().format(amount))

@Composable
internal fun durationText(minutes: Long): String {
    val hours = (minutes / MINUTES_PER_HOUR).toInt()
    val rest = (minutes % MINUTES_PER_HOUR).toInt()
    return when {
        hours == 0 -> stringResource(R.string.leaderboards_duration_minutes, rest)
        rest == 0 -> stringResource(R.string.leaderboards_duration_hours, hours)
        else -> stringResource(R.string.leaderboards_duration_hours_minutes, hours, rest)
    }
}

internal fun RankMedal.shine(): Brush = Brush.verticalGradient(
    *when (this) {
        RankMedal.Gold -> shineStops(0xFFE8AD15, 0xFFD5900F, 0xFFE8AD15, 0xFFCA890E, 0xFFECBE1A, 0xFFB3790D, 0xFF664710, 0xFF3E2D08)
        RankMedal.Silver -> shineStops(0xFFE3E3E3, 0xFFCDCDCD, 0xFFE8E8E8, 0xFFBEBEBE, 0xFFEEEEEE, 0xFFA7A7A7, 0xFF626262, 0xFF363636)
        RankMedal.Bronze -> shineStops(0xFFE86615, 0xFFD5790F, 0xFFE87F15, 0xFFCA5D0E, 0xFFEC831A, 0xFFB33F0D, 0xFF662A0A, 0xFF3E1408)
    },
)

private fun shineStops(vararg colors: Long): Array<Pair<Float, Color>> =
    Array(colors.size) { index -> ShinePositions[index] to Color(colors[index]) }

@Composable
internal fun isLargeText(): Boolean = LocalDensity.current.fontScale > LARGE_TEXT_SCALE

@Composable
internal fun RankText(text: String, rank: Int?, style: TextStyle, color: Color, modifier: Modifier = Modifier) {
    val medal = rank?.let(RankMedal::of)
    Text(
        text,
        modifier = modifier,
        style = if (medal != null) style.copy(brush = medal.shine(), fontWeight = FontWeight.Bold) else style.copy(color = color),
        maxLines = 1,
        softWrap = false,
    )
}

@Composable
internal fun LeaderboardsTopBar(
    signedIn: Boolean,
    notificationsBadge: Int,
    onSearchClick: () -> Unit,
    onNotificationsClick: () -> Unit,
    sharesSearchHeader: Boolean = false,
    navigation: @Composable () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(HydraColors.Background)
            .statusBarsPadding()
            .height(56.dp)
            .padding(start = 4.dp, end = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        navigation()
        Spacer(Modifier.weight(1f))
        HydraIconButton(
            icon = HydraIcons.Search,
            contentDescription = stringResource(R.string.leaderboards_search),
            onClick = onSearchClick,
            modifier = if (sharesSearchHeader) Modifier.sharedSearchHeader() else Modifier,
            style = HydraIconButtonStyle.Plain,
            size = IconColumn,
            tint = HydraColors.Muted,
        )
        if (signedIn) {
            Box(contentAlignment = Alignment.TopEnd) {
                HydraIconButton(
                    icon = HydraIcons.Bell,
                    contentDescription = if (notificationsBadge > 0) {
                        pluralStringResource(R.plurals.leaderboards_notifications_unread, notificationsBadge, notificationsBadge)
                    } else {
                        stringResource(R.string.leaderboards_notifications)
                    },
                    onClick = onNotificationsClick,
                    style = HydraIconButtonStyle.Plain,
                    size = IconColumn,
                    tint = HydraColors.Muted,
                )
                if (notificationsBadge > 0) {
                    CountBadge(count = notificationsBadge.coerceAtMost(COUNT_BADGE_MAX), modifier = Modifier.padding(top = 6.dp, end = 6.dp))
                }
            }
        }
    }
}

@Composable
internal fun BackButton(onBack: () -> Unit) {
    HydraIconButton(
        icon = HydraIcons.ArrowBack,
        contentDescription = stringResource(R.string.leaderboards_back),
        onClick = onBack,
        style = HydraIconButtonStyle.Plain,
        size = IconColumn,
        tint = HydraColors.Muted,
    )
}

@Composable
internal fun weekClock(range: WeekRange, onWeekEnd: () -> Unit): Instant {
    var now by remember { mutableStateOf(Instant.now()) }
    val rollover = remember { WeekRollover() }
    LaunchedEffect(range) {
        while (true) {
            now = Instant.now()
            if (!now.isBefore(range.end) && rollover.shouldRetry(range.end, now)) onWeekEnd()
            delay(COUNTDOWN_TICK_MILLIS)
        }
    }
    return now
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
internal fun SkeletonRow(height: Int, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(height.dp).clip(RowShape).background(RowSurface))
}

@Composable
internal fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(text, style = MaterialTheme.typography.labelMedium, color = HydraColors.Body, modifier = modifier)
}
