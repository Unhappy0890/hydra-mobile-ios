package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.YouChip
import java.text.NumberFormat
import kotlin.math.abs
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop

private val PlayerWidth = 96.dp
private val LinkWidth = 64.dp
private val EdgeWidth = 104.dp
private val SidePadding = 24.dp
private val EdgeFade = 28.dp
/**
 * Extra room drawn above the row so your ring's glow fades out on its own: the row's edge fade
 * renders it offscreen, and that layer cuts off anything past its bounds. It sits over the gap
 * above the timeline (the hero's 28dp spacing) without moving the layout or covering anything tappable.
 */
private val GlowRoom = 28.dp
private val AvatarArea = 104.dp
private val LineTop = 51.5.dp
private val NearChipShift = 9.dp
private val EdgeShape = RoundedCornerShape(6.dp)
private val RingShape = RoundedCornerShape(7.dp)
private val AheadColor = Color(0xFFFF6B81)
private val BehindColor = Color(0xFF4ADE80)

private class Line(val color: Color, val dashed: Boolean = false)

private val Quiet = Line(Color(0x1FFFFFFF))
private val Dashed = Line(Color(0x38FFFFFF), dashed = true)
private val NearAhead = Line(AheadColor.copy(alpha = 0.5f))
private val NearBehind = Line(BehindColor.copy(alpha = 0.5f))

@Composable
internal fun BoardTimeline(
    timeline: Timeline,
    metric: LeaderboardMetric,
    onPlayerClick: (LeaderboardUser) -> Unit,
    modifier: Modifier = Modifier,
) {
    val stretch = with(LocalDensity.current) { (14.sp.toDp() / 14.dp).coerceAtLeast(1f) }
    val playerWidth = PlayerWidth * stretch
    val linkWidth = LinkWidth * stretch
    val edgeWidth = EdgeWidth * stretch
    val step = playerWidth + linkWidth
    val edgeSpan = edgeWidth + linkWidth
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val before = step * timeline.ahead.size + if (timeline.aheadCount > 0) edgeSpan else 0.dp
        val after = step * timeline.behind.size + if (timeline.behindCount > 0) edgeSpan else 0.dp
        val centered = (maxWidth - playerWidth) / 2
        val startPadding = (centered - before).coerceAtLeast(SidePadding)
        val endPadding = (centered - after).coerceAtLeast(SidePadding)
        val initial = with(LocalDensity.current) { (startPadding + before - centered).roundToPx() }
        val scroll = rememberSaveable(initial, saver = ScrollState.Saver) { ScrollState(initial) }
        val density = LocalDensity.current
        val haptics = rememberHydraHaptics()
        // Where each node's middle sits in the scrolled row, edges included, so scrolling steps
        // through them like notches: a tick as each one reaches the middle, a tap for yours.
        val notches = remember(timeline, startPadding, playerWidth, linkWidth, edgeWidth, density) {
            with(density) {
                val players = timeline.ahead.size + 1 + timeline.behind.size
                val first = startPadding + if (timeline.aheadCount > 0) edgeSpan else 0.dp
                buildList {
                    if (timeline.aheadCount > 0) add((startPadding + edgeWidth / 2).toPx())
                    repeat(players) { add((first + step * it + playerWidth / 2).toPx()) }
                    if (timeline.behindCount > 0) add((first + step * (players - 1) + playerWidth + linkWidth + edgeWidth / 2).toPx())
                }
            }
        }
        val viewerNotch = timeline.ahead.size + if (timeline.aheadCount > 0) 1 else 0
        val viewportMiddle = with(density) { maxWidth.toPx() } / 2
        LaunchedEffect(scroll, notches, viewportMiddle) {
            snapshotFlow {
                val middle = scroll.value + viewportMiddle
                notches.indices.minBy { abs(notches[it] - middle) }
            }
                .distinctUntilChanged()
                .drop(1)
                .collect { notch -> if (notch == viewerNotch) haptics.tap() else haptics.tick() }
        }
        Row(
            modifier = Modifier
                .layout { measurable, constraints ->
                    val room = GlowRoom.roundToPx()
                    val row = measurable.measure(constraints)
                    layout(row.width, row.height - room) { row.place(0, -room) }
                }
                .fillMaxWidth()
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    val fade = EdgeFade.toPx() / size.width
                    drawRect(
                        Brush.horizontalGradient(0f to Color.Transparent, fade to Color.Black, 1f - fade to Color.Black, 1f to Color.Transparent),
                        blendMode = BlendMode.DstIn,
                    )
                }
                .horizontalScroll(scroll)
                .padding(start = startPadding, end = endPadding, top = 8.dp + GlowRoom, bottom = 8.dp),
        ) {
            if (timeline.aheadCount > 0) {
                EdgeNode(timeline.aheadCount, stringResource(R.string.leaderboards_people_ahead), timeline.aheadFaces, edgeWidth, right = Dashed)
                Box(Modifier.size(linkWidth, AvatarArea).nodeLines(Dashed, Dashed))
            }
            timeline.ahead.forEachIndexed { index, player ->
                val near = index == timeline.ahead.lastIndex
                val line = if (near) NearAhead else Quiet
                val left = when {
                    index > 0 -> Quiet
                    timeline.aheadCount > 0 -> Dashed
                    else -> null
                }
                PlayerNode(player, metric, playerWidth, left = left, right = line, onClick = { onPlayerClick(player.user) })
                GapLink(gap(player, timeline.mine, metric), metric, linkWidth, line, AheadColor, near, chipShift = -NearChipShift)
            }
            PlayerNode(
                player = timeline.mine,
                metric = metric,
                width = playerWidth,
                left = NearAhead.takeIf { timeline.ahead.isNotEmpty() },
                right = NearBehind.takeIf { timeline.behind.isNotEmpty() },
                onClick = { onPlayerClick(timeline.mine.user) },
                isViewer = true,
            )
            timeline.behind.forEachIndexed { index, player ->
                val near = index == 0
                val line = if (near) NearBehind else Quiet
                val right = when {
                    index < timeline.behind.lastIndex -> Quiet
                    timeline.behindCount > 0 -> Dashed
                    else -> null
                }
                GapLink(gap(player, timeline.mine, metric), metric, linkWidth, line, BehindColor, near, chipShift = NearChipShift)
                PlayerNode(player, metric, playerWidth, left = line, right = right, onClick = { onPlayerClick(player.user) })
            }
            if (timeline.behindCount > 0) {
                Box(Modifier.size(linkWidth, AvatarArea).nodeLines(Dashed, Dashed))
                EdgeNode(timeline.behindCount, stringResource(R.string.leaderboards_people_behind), timeline.behindFaces, edgeWidth, left = Dashed)
            }
        }
    }
}

private fun gap(player: LeaderboardEntry, mine: LeaderboardEntry, metric: LeaderboardMetric): Long =
    abs(metric.kind.amount(player.value) - metric.kind.amount(mine.value))

@Composable
private fun PlayerNode(
    player: LeaderboardEntry,
    metric: LeaderboardMetric,
    width: Dp,
    left: Line?,
    right: Line?,
    onClick: () -> Unit,
    isViewer: Boolean = false,
) {
    Column(
        modifier = Modifier
            .width(width)
            .nodeLines(left, right)
            .clickable(interactionSource = null, indication = null, role = Role.Button, onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(Modifier.height(AvatarArea), contentAlignment = Alignment.Center) {
            if (isViewer) ViewerAvatar(player.user) else PlayerAvatar(player.user, 60.dp)
        }
        Text(
            player.user.displayName,
            style = MaterialTheme.typography.titleSmall.copy(fontSize = 15.sp),
            fontWeight = if (isViewer) FontWeight.Bold else FontWeight.SemiBold,
            color = Color.White,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 10.dp),
        )
        Text(
            metricValue(metric, player.value),
            style = MaterialTheme.typography.titleSmall,
            color = HydraColors.Muted,
            textAlign = TextAlign.Center,
        )
        RankText(
            text = rankText(player.rank),
            rank = player.rank,
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
            color = Dimmed,
        )
    }
}

@Composable
private fun PlayerAvatar(user: LeaderboardUser, size: Dp) {
    UserAvatar(
        user = user.toSummary(),
        size = size,
        modifier = Modifier
            .dropShadow(RowShape, Shadow(radius = 14.dp, color = Color(0x8C000000), offset = DpOffset(0.dp, 6.dp)))
            .border(1.dp, RowHighlight, RowShape),
    )
}

@Composable
private fun ViewerAvatar(user: LeaderboardUser) {
    Box(contentAlignment = Alignment.BottomCenter) {
        Box(
            Modifier
                .dropShadow(RingShape, Shadow(radius = 40.dp, color = HydraColors.Muted.copy(alpha = 0.06f), spread = 6.dp))
                .dropShadow(RingShape, Shadow(radius = 18.dp, color = HydraColors.Muted.copy(alpha = 0.14f), spread = 2.dp))
                .background(HydraColors.Background, RingShape)
                .border(3.dp, HydraColors.Muted, RingShape)
                .padding(6.dp),
        ) { PlayerAvatar(user, 84.dp) }
        YouChip(
            Modifier
                .offset(y = 8.dp)
                .dropShadow(CircleShape, Shadow(radius = 6.dp, color = Color(0x80000000), offset = DpOffset(0.dp, 2.dp))),
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 2.dp),
        )
    }
}

@Composable
private fun GapLink(gap: Long, metric: LeaderboardMetric, width: Dp, line: Line, color: Color, near: Boolean, chipShift: Dp) {
    Box(Modifier.zIndex(1f).size(width, AvatarArea).nodeLines(line, line), contentAlignment = Alignment.Center) {
        Text(
            if (gap == 0L) stringResource(R.string.leaderboards_tied) else metricAmount(metric, gap),
            style = MaterialTheme.typography.labelSmall,
            fontWeight = FontWeight.Bold,
            color = if (near) color else color.copy(alpha = 0.7f),
            maxLines = 1,
            softWrap = false,
            modifier = Modifier
                .wrapContentSize(unbounded = true)
                .offset(x = if (near) chipShift else 0.dp)
                .background(color.copy(alpha = if (near) 0.16f else 0.08f).compositeOver(HydraColors.Background), CircleShape)
                .padding(horizontal = 8.dp, vertical = 2.dp),
        )
    }
}

@Composable
private fun EdgeNode(count: Int, label: String, faces: List<LeaderboardUser>, width: Dp, left: Line? = null, right: Line? = null) {
    Column(
        modifier = Modifier.width(width).nodeLines(left, right),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(Modifier.height(AvatarArea), contentAlignment = Alignment.Center) {
            Box(
                modifier = Modifier
                    .size(60.dp)
                    .background(HydraColors.Background, EdgeShape)
                    .drawBehind { dashedOutline() },
                contentAlignment = Alignment.Center,
            ) {
                if (faces.isEmpty()) {
                    Icon(HydraIcons.Friends, contentDescription = null, tint = Dimmed, modifier = Modifier.size(22.dp))
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy((-9).dp)) {
                        faces.forEachIndexed { index, face ->
                            UserAvatar(
                                user = face.toSummary(),
                                size = 19.dp,
                                cornerRadius = 3.dp,
                                modifier = Modifier
                                    .alpha(if (index == 1) 0.75f else 0.55f)
                                    .background(HydraColors.Background, RowShape)
                                    .padding(1.5.dp),
                            )
                        }
                    }
                }
            }
        }
        Text(
            NumberFormat.getIntegerInstance().format(count),
            style = MaterialTheme.typography.titleSmall.copy(fontSize = 15.sp),
            fontWeight = FontWeight.Bold,
            color = Color.White,
            modifier = Modifier.padding(top = 10.dp),
        )
        Text(
            label,
            style = MaterialTheme.typography.labelMedium,
            fontWeight = FontWeight.Normal,
            color = Dimmed,
            textAlign = TextAlign.Center,
        )
    }
}

private fun Modifier.nodeLines(left: Line?, right: Line?): Modifier = drawBehind {
    val middle = size.width / 2
    left?.let { segment(it, 0f, middle) }
    right?.let { segment(it, middle, size.width) }
}

private fun DrawScope.segment(line: Line, from: Float, to: Float) {
    val y = LineTop.toPx()
    val dash = 4.dp.toPx()
    drawLine(
        color = line.color,
        start = Offset(from, y),
        end = Offset(to, y),
        strokeWidth = 1.dp.toPx(),
        pathEffect = if (line.dashed) PathEffect.dashPathEffect(floatArrayOf(dash, dash)) else null,
    )
}

private fun DrawScope.dashedOutline() {
    val stroke = 1.dp.toPx()
    drawRoundRect(
        color = Dashed.color,
        topLeft = Offset(stroke / 2, stroke / 2),
        size = Size(size.width - stroke, size.height - stroke),
        cornerRadius = CornerRadius(6.dp.toPx()),
        style = Stroke(stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(stroke * 3, stroke * 2))),
    )
}
