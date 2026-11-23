package gg.hydralauncher.mobile.core.ui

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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.BannerBackground
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import java.text.NumberFormat
import kotlin.math.roundToInt
import kotlin.math.roundToLong

enum class RankMedal(val stops: List<Color>) {
    Gold(listOf(Color(0xFFE8AD15), Color(0xFFD5900F), Color(0xFFECBE1A), Color(0xFFB3790D), Color(0xFF66470A), Color(0xFFA37A13), Color(0xFF3E2D08))),
    Silver(listOf(Color(0xFFE3E3E3), Color(0xFFCDCDCD), Color(0xFFEEEEEE), Color(0xFFA7A7A7), Color(0xFF626262), Color(0xFFAFAFAF), Color(0xFF363636))),
    Bronze(listOf(Color(0xFFE86615), Color(0xFFD5790F), Color(0xFFEC831A), Color(0xFFB33F0D), Color(0xFF662A0A), Color(0xFFA33E13), Color(0xFF3E1408))),
    ;

    val brush: Brush get() = Brush.verticalGradient(stops)

    companion object {
        fun of(rank: Int): RankMedal? = when (rank) {
            1 -> Gold
            2 -> Silver
            3 -> Bronze
            else -> null
        }
    }
}

val MedalInk = Color(0xE6000000)
private val RowShape = RoundedCornerShape(4.dp)
private val RowSurface = Color(0xFF121212)
private val RowTinted = Color(0x08FFFFFF)
private val ViewerSurface = Color(0xFF222222)
private const val SECONDS_PER_MINUTE = 60.0
private const val SECONDS_PER_HOUR = 3600.0
private const val MINUTES_SHOWN_UP_TO = 120
private const val FRACTIONAL_HOURS_BELOW = 10

@Composable
fun RankMedal.label(): String = stringResource(
    when (this) {
        RankMedal.Gold -> R.string.core_ui_medal_gold
        RankMedal.Silver -> R.string.core_ui_medal_silver
        RankMedal.Bronze -> R.string.core_ui_medal_bronze
    },
)

@Composable
fun leaderboardValue(kind: LeaderboardValueKind, value: Double): String = when (kind) {
    LeaderboardValueKind.Duration -> durationValue(value)
    LeaderboardValueKind.Days -> value.roundToInt().let { pluralStringResource(R.plurals.core_ui_leaderboard_days, it, it) }
    LeaderboardValueKind.Count -> NumberFormat.getIntegerInstance().format(value.roundToLong())
}

@Composable
private fun durationValue(seconds: Double): String {
    val minutes = seconds / SECONDS_PER_MINUTE
    if (minutes < MINUTES_SHOWN_UP_TO) {
        val amount = if (seconds > 0) minutes.roundToInt().coerceAtLeast(1) else 0
        return stringResource(R.string.core_ui_value_minutes, amount.toString())
    }
    val hours = seconds / SECONDS_PER_HOUR
    val format = NumberFormat.getNumberInstance().apply { maximumFractionDigits = if (hours < FRACTIONAL_HOURS_BELOW) 1 else 0 }
    return stringResource(R.string.core_ui_value_hours, format.format(hours))
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LeaderboardRow(
    entry: LeaderboardEntry,
    value: String,
    isViewer: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    medal: Boolean = false,
    tinted: Boolean = false,
    subtitle: String? = null,
    onLongClick: (() -> Unit)? = null,
    showRankChange: Boolean = false,
) {
    val surface = when {
        isViewer -> ViewerSurface
        tinted -> RowTinted
        else -> RowSurface
    }
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(56.dp)
            .clip(RowShape)
            .background(surface)
            .border(1.dp, if (tinted) HydraColors.Divider else Color(0x0AFFFFFF), RowShape)
            .combinedClickable(onClick = onClick, onLongClick = onLongClick),
    ) {
        BannerBackground(entry.user.bannerUrl, Brush.horizontalGradient(listOf(Color(0xF00D0D0D), Color(0xB80D0D0D), Color(0x660D0D0D))))
        Row(
            modifier = Modifier.fillMaxHeight().padding(end = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            RankStrip(rank = entry.rank, medal = if (medal) RankMedal.of(entry.rank) else null)
            UserAvatar(user = entry.user.toSummary(), size = 40.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        entry.user.displayName,
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (isViewer) YouChip()
                }
                if (subtitle != null) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Icon(HydraIcons.TrendingUp, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(12.dp))
                        Text(subtitle, style = MaterialTheme.typography.labelSmall, color = HydraColors.Body, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            if (showRankChange) {
                Box(Modifier.width(RankChangeColumnWidth), contentAlignment = Alignment.Center) {
                    entry.rankChange?.let { RankChange(it) }
                }
            }
            Text(
                value,
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.End,
                maxLines = 1,
                modifier = Modifier.widthIn(min = 56.dp),
            )
        }
    }
}

val RankChangeColumnWidth = 40.dp

@Composable
fun RankChange(change: Int, modifier: Modifier = Modifier) {
    val (text, color) = when {
        change > 0 -> "\u25B2$change" to RankUp
        change < 0 -> "\u25BC${-change}" to RankDown
        else -> "\u2013" to HydraColors.Body
    }
    val description = stringResource(R.string.core_ui_rank_change, if (change > 0) "+$change" else change.toString())
    Text(
        text,
        color = color,
        fontSize = 11.sp,
        lineHeight = 13.sp,
        fontWeight = FontWeight.Bold,
        maxLines = 1,
        modifier = modifier.semantics { contentDescription = description },
    )
}

private val RankUp = Color(0xFF4ADE80)
private val RankDown = Color(0xFFFF6B81)

@Composable
private fun RankStrip(rank: Int, medal: RankMedal?) {
    Box(
        modifier = Modifier
            .width(40.dp)
            .fillMaxHeight()
            .then(if (medal != null) Modifier.background(medal.brush) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            rank.toString(),
            fontSize = if (medal != null) 16.sp else 13.sp,
            fontWeight = if (medal != null) FontWeight.Bold else FontWeight.Medium,
            color = if (medal != null) MedalInk else HydraColors.Body,
            maxLines = 1,
        )
    }
}

@Composable
fun YouChip(modifier: Modifier = Modifier) {
    Text(
        stringResource(R.string.core_ui_you),
        modifier = modifier
            .clip(CircleShape)
            .background(Color.White)
            .padding(horizontal = 8.dp, vertical = 1.dp),
        color = Color.Black,
        fontSize = 11.sp,
        fontWeight = FontWeight.Bold,
    )
}

@Composable
fun RankGapMarker(modifier: Modifier = Modifier) {
    Row(
        modifier = modifier.fillMaxWidth().height(20.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        repeat(3) { Box(Modifier.size(3.dp).clip(CircleShape).background(Color(0x4DF0F1F7))) }
    }
}

@Composable
fun LeaderboardLeader(user: LeaderboardUser?, emptyText: String, modifier: Modifier = Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (user != null) UserAvatar(user = user.toSummary(), size = 20.dp)
        Text(
            user?.displayName ?: emptyText,
            style = MaterialTheme.typography.labelSmall,
            color = HydraColors.Body,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
