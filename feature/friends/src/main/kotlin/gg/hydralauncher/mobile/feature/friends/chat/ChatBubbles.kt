package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.zIndex
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ChatImage
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatReaction
import gg.hydralauncher.mobile.core.model.ChatReply
import gg.hydralauncher.mobile.feature.friends.R
import java.util.Date
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** A ring around a message: it's the one a sheet or the reply is about, or the one just jumped to. */
internal enum class Highlight { None, Active, Flash }

/**
 * One message with its images, reactions and, at the end of a group, its time. Long-press opens the
 * actions; swiping it toward the middle replies.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun MessageRow(
    row: ChatRow.Message,
    friendName: String,
    maxBubbleWidth: Dp,
    highlight: Highlight,
    canSend: Boolean,
    revealedImages: Set<String>,
    onLongPress: () -> Unit,
    onSwipeReply: () -> Unit,
    onQuoteClick: () -> Unit,
    onLinkClick: (String) -> Unit,
    onReactionClick: (String) -> Unit,
    onRevealImage: (String) -> Unit,
    onOpenImage: (ChatImage) -> Unit,
    onRetry: () -> Unit,
    onRemove: () -> Unit,
) {
    val message = row.message
    val mine = message.fromMe
    val emojiOnly = row.emojiCount > 0
    val delivered = message.status == ChatMessage.Status.Sent && message.seq != null
    // Replies keep their bubble to hold the quote, and captions sit under their images.
    val hasBubble = message.text.isNotEmpty() || message.isReply || (message.hidden && !message.hasImages)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = if (row.first) 12.dp else 2.dp),
        horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
    ) {
        SwipeToReply(enabled = delivered && canSend && !message.hidden, towardsStart = mine, onReply = onSwipeReply) {
            Column(
                horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                if (message.hasImages) {
                    MessageImages(
                        message = message,
                        highlight = highlight,
                        revealed = revealedImages,
                        onReveal = onRevealImage,
                        onOpen = onOpenImage,
                        onLongPress = onLongPress.takeIf { delivered && !message.hidden },
                        onRetry = onRetry,
                    )
                }
                if (hasBubble && !(message.hidden && message.hasImages)) {
                    Bubble(
                        message = message,
                        friendName = friendName,
                        first = row.first || message.hasImages,
                        last = row.last,
                        emojiCount = row.emojiCount,
                        maxWidth = maxBubbleWidth,
                        highlight = if (message.hasImages) Highlight.None else highlight,
                        onLongPress = onLongPress.takeIf { delivered && !message.hidden },
                        onQuoteClick = onQuoteClick,
                        onLinkClick = onLinkClick,
                    )
                }
            }
        }
        if (message.reactions.isNotEmpty() && !message.hidden) {
            ReactionPills(
                reactions = message.reactions,
                friendName = friendName,
                canSend = canSend && delivered,
                onClick = onReactionClick,
                modifier = Modifier
                    .zIndex(1f)
                    .padding(horizontal = 8.dp)
                    .then(if (emojiOnly) Modifier.padding(top = 2.dp) else Modifier.pullUp(8.dp)),
            )
        }
        when {
            message.hasImages && message.status != ChatMessage.Status.Sent -> ImagesStatusLine(message, onRetry, onRemove)
            message.status == ChatMessage.Status.Failed -> NotSentLine(onRetry)
            row.last -> Text(
                text = formatTime(message.createdAt),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                color = MetaText,
                modifier = Modifier.padding(top = 4.dp, start = 4.dp, end = 4.dp),
            )
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Bubble(
    message: ChatMessage,
    friendName: String,
    first: Boolean,
    last: Boolean,
    emojiCount: Int,
    maxWidth: Dp,
    highlight: Highlight,
    onLongPress: (() -> Unit)?,
    onQuoteClick: () -> Unit,
    onLinkClick: (String) -> Unit,
) {
    val mine = message.fromMe
    val emojiOnly = emojiCount > 0
    val shape = bubbleShape(mine, first, last)
    val failed = message.status == ChatMessage.Status.Failed && !message.hasImages
    val removed = stringResource(R.string.chat_message_removed)
    val shownText = if (message.hidden) removed else message.text
    val description = if (mine) {
        stringResource(R.string.chat_message_cd_mine, shownText)
    } else {
        stringResource(R.string.chat_message_cd_friend, friendName, shownText)
    }
    val actionsLabel = stringResource(R.string.chat_message_actions)
    Column(
        modifier = Modifier
            .widthIn(max = maxWidth)
            .ring(highlight)
            .alpha(if (message.status == ChatMessage.Status.Sent) 1f else 0.6f)
            .then(
                if (emojiOnly) {
                    Modifier
                } else {
                    Modifier
                        .clip(shape)
                        .background(if (mine) HydraColors.Muted else HydraColors.SurfaceLow)
                        .then(
                            when {
                                failed -> Modifier.dashedBorder(HydraColors.Error, shape)
                                mine -> Modifier
                                else -> Modifier.border(1.dp, HydraColors.Border, shape)
                            },
                        )
                },
            )
            .combinedClickable(
                interactionSource = null,
                indication = null,
                onClick = {},
                onLongClickLabel = actionsLabel,
                // combinedClickable buzzes on long press itself.
                onLongClick = onLongPress,
            )
            .semantics(mergeDescendants = true) { contentDescription = description }
            .padding(horizontal = if (emojiOnly) 2.dp else 12.dp, vertical = if (emojiOnly) 0.dp else 8.dp),
    ) {
        if (message.hidden) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(HydraIcons.Ban, contentDescription = null, tint = if (mine) HydraColors.Background else HydraColors.Secondary, modifier = Modifier.size(14.dp))
                Text(
                    removed,
                    fontSize = 14.sp,
                    lineHeight = 20.sp,
                    fontStyle = FontStyle.Italic,
                    color = if (mine) HydraColors.Background.copy(alpha = 0.75f) else HydraColors.Secondary,
                )
            }
            return@Column
        }
        if (message.isReply) Quote(message, friendName, onQuoteClick)
        if (message.text.isEmpty()) return@Column
        val textColor = if (mine && !emojiOnly) HydraColors.Background else HydraColors.Muted
        val linkColor = if (mine) OwnLink else FriendLink
        val text = remember(message.text, linkColor) {
            buildAnnotatedString {
                textParts(message.text).forEach { part ->
                    val url = part.url
                    if (url == null) {
                        append(part.text)
                    } else {
                        withLink(
                            LinkAnnotation.Clickable(
                                tag = url,
                                styles = TextLinkStyles(SpanStyle(color = linkColor, textDecoration = TextDecoration.Underline)),
                            ) { onLinkClick(url) },
                        ) { append(part.text) }
                    }
                }
            }
        }
        Text(
            text = text,
            color = textColor,
            fontSize = when {
                !emojiOnly -> 15.sp
                emojiCount <= 3 -> 40.sp
                else -> 28.sp
            },
            lineHeight = when {
                !emojiOnly -> 21.sp
                emojiCount <= 3 -> 48.sp
                else -> 36.sp
            },
        )
    }
}

@Composable
private fun Quote(message: ChatMessage, friendName: String, onClick: () -> Unit) {
    val mine = message.fromMe
    val reply = message.reply
    val shape = RoundedCornerShape(6.dp)
    val container = if (mine) Color(0x14121212) else Color(0x0FFFFFFF)
    val quoteText = if (mine) Color(0xA8121212) else HydraColors.Body.copy(alpha = 0.75f)
    Column(
        modifier = Modifier
            .padding(bottom = 6.dp)
            .clip(shape)
            .background(container)
            .then(if (reply != null) Modifier.clickable(onClickLabel = stringResource(R.string.chat_jump_to_original), onClick = onClick) else Modifier)
            .padding(horizontal = 8.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        if (reply == null) {
            Text(
                stringResource(R.string.chat_reply_unavailable),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontStyle = FontStyle.Italic,
                color = quoteText,
            )
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Icon(
                    HydraIcons.Reply,
                    contentDescription = null,
                    tint = if (mine) HydraColors.Background else HydraColors.Muted,
                    modifier = Modifier.size(12.dp),
                )
                Text(
                    if (reply.fromMe) stringResource(R.string.chat_you) else friendName,
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (mine) HydraColors.Background else HydraColors.Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Text(
                quotedText(reply),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontStyle = if (reply.hidden) FontStyle.Italic else FontStyle.Normal,
                color = quoteText,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** What a quote of [reply] says: its text, that it was removed, or how many images it had. */
@Composable
internal fun quotedText(reply: ChatReply): String = when {
    reply.hidden -> stringResource(R.string.chat_message_removed)
    reply.text.isNotEmpty() -> reply.text
    reply.imageCount > 0 -> pluralStringResource(R.plurals.chat_images, reply.imageCount, reply.imageCount)
    else -> ""
}

/** Yours and your friend's reactions: one pill each, or one with a 2 when they match. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ReactionPills(
    reactions: List<ChatReaction>,
    friendName: String,
    canSend: Boolean,
    onClick: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val mine = reactions.firstOrNull { it.fromMe }
    val theirs = reactions.firstOrNull { !it.fromMe }
    val pills = if (mine != null && theirs != null && mine.emoji == theirs.emoji) {
        listOf(Pill(mine.emoji, mine = true, friend = true, pending = mine.pending))
    } else {
        listOfNotNull(
            theirs?.let { Pill(it.emoji, mine = false, friend = true, pending = false) },
            mine?.let { Pill(it.emoji, mine = true, friend = false, pending = it.pending) },
        )
    }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        pills.forEach { pill ->
            ReactionPill(pill, friendName, myEmoji = mine?.emoji, canSend = canSend, onClick = { onClick(pill.emoji) })
        }
    }
}

private data class Pill(val emoji: String, val mine: Boolean, val friend: Boolean, val pending: Boolean)

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ReactionPill(pill: Pill, friendName: String, myEmoji: String?, canSend: Boolean, onClick: () -> Unit) {
    var explaining by remember { mutableStateOf(false) }
    val label = when {
        pill.mine && pill.friend -> stringResource(R.string.chat_reaction_both, friendName, pill.emoji)
        pill.mine -> stringResource(R.string.chat_reaction_mine, pill.emoji)
        else -> stringResource(R.string.chat_reaction_friend, friendName, pill.emoji)
    }
    val hint = when {
        !canSend -> null
        pill.mine && pill.friend -> stringResource(R.string.chat_reaction_remove_yours)
        pill.mine -> stringResource(R.string.chat_reaction_remove)
        myEmoji != null -> stringResource(R.string.chat_reaction_switch, pill.emoji)
        else -> stringResource(R.string.chat_reaction_add)
    }
    val pillShape = RoundedCornerShape(14.dp)
    Box(
        modifier = Modifier
            // The page-coloured ring cuts the pill out of the bubble edge it overlaps.
            .background(HydraColors.Background, RoundedCornerShape(16.dp))
            .padding(2.dp)
            .alpha(if (pill.pending) 0.6f else 1f),
    ) {
        Row(
            modifier = Modifier
                .height(28.dp)
                .clip(pillShape)
                .background(if (pill.mine) OwnPill else HydraColors.SurfaceLow)
                .border(1.dp, if (pill.mine) HydraColors.Muted.copy(alpha = 0.6f) else HydraColors.BorderStrong, pillShape)
                .combinedClickable(
                    onClick = { if (canSend) onClick() else explaining = true },
                    onLongClick = { explaining = true },
                )
                .clearAndSetSemantics { contentDescription = listOfNotNull(label, hint).joinToString(". ") }
                .padding(horizontal = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(pill.emoji, fontSize = 15.sp, lineHeight = 18.sp)
            if (pill.mine && pill.friend) Text("2", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = HydraColors.Muted)
        }
        if (explaining) {
            LaunchedEffect(Unit) {
                delay(2_500)
                explaining = false
            }
            val margin = with(LocalDensity.current) { 8.dp.roundToPx() }
            Popup(popupPositionProvider = remember(margin) { AboveAnchor(margin) }, onDismissRequest = { explaining = false }) {
                Column(
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .background(HydraColors.SurfaceHighest)
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                ) {
                    Text(label, fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
                    if (hint != null) Text(hint, fontSize = 12.sp, lineHeight = 16.sp, color = HydraColors.Secondary)
                }
            }
        }
    }
}

/** Places a popup centred above its anchor, or below when there's no room. */
private class AboveAnchor(private val margin: Int) : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset {
        val x = (anchorBounds.center.x - popupContentSize.width / 2)
            .coerceIn(margin, (windowSize.width - popupContentSize.width - margin).coerceAtLeast(margin))
        val above = anchorBounds.top - popupContentSize.height - margin
        return IntOffset(x, if (above >= 0) above else anchorBounds.bottom + margin)
    }
}

@Composable
private fun NotSentLine(onRetry: () -> Unit) {
    Row(
        modifier = Modifier.padding(top = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(HydraIcons.AlertCircle, contentDescription = null, tint = HydraColors.ErrorText, modifier = Modifier.size(14.dp))
        Text(stringResource(R.string.chat_send_failed) + " ·", fontSize = 12.sp, color = HydraColors.ErrorText)
        Box(
            modifier = Modifier
                .heightIn(min = 44.dp)
                .clickable(onClick = onRetry)
                .padding(horizontal = 4.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                stringResource(R.string.chat_retry),
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                color = HydraColors.ErrorText,
                textDecoration = TextDecoration.Underline,
            )
        }
    }
}

/** Drag a bubble toward the middle past 64dp to reply; it springs back either way. */
@Composable
private fun SwipeToReply(enabled: Boolean, towardsStart: Boolean, onReply: () -> Unit, content: @Composable () -> Unit) {
    val offset = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val density = LocalDensity.current
    val threshold = with(density) { 64.dp.toPx() }
    val limit = with(density) { 96.dp.toPx() }
    val direction = if (towardsStart) -1f else 1f
    var armed by remember { mutableStateOf(false) }
    Box(
        contentAlignment = if (towardsStart) Alignment.CenterEnd else Alignment.CenterStart,
        modifier = if (!enabled) {
            Modifier
        } else {
            Modifier.pointerInput(towardsStart) {
                detectHorizontalDragGestures(
                    onDragEnd = {
                        if (armed) onReply()
                        armed = false
                        scope.launch { offset.animateTo(0f) }
                    },
                    onDragCancel = {
                        armed = false
                        scope.launch { offset.animateTo(0f) }
                    },
                ) { change, amount ->
                    val next = (offset.value + amount) * direction
                    val clamped = next.coerceIn(0f, limit) * direction
                    if (!armed && abs(clamped) >= threshold) haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    armed = abs(clamped) >= threshold
                    change.consume()
                    scope.launch { offset.snapTo(clamped) }
                }
            }
        },
    ) {
        if (offset.value != 0f) {
            Icon(
                HydraIcons.Reply,
                contentDescription = null,
                tint = HydraColors.Secondary,
                modifier = Modifier
                    .size(20.dp)
                    .alpha((abs(offset.value) / threshold).coerceAtMost(1f)),
            )
        }
        Box(Modifier.offset { IntOffset(offset.value.roundToInt(), 0) }) { content() }
    }
}

/** Friend bubbles round the sender's (left) corners only at a group's ends; yours mirror that. */
private fun bubbleShape(mine: Boolean, first: Boolean, last: Boolean): Shape {
    val top = if (first) 12.dp else 4.dp
    val bottom = if (last) 12.dp else 4.dp
    return if (mine) {
        RoundedCornerShape(topStart = 12.dp, topEnd = top, bottomEnd = bottom, bottomStart = 12.dp)
    } else {
        RoundedCornerShape(topStart = top, topEnd = 12.dp, bottomEnd = 12.dp, bottomStart = bottom)
    }
}

internal fun Modifier.ring(highlight: Highlight): Modifier = if (highlight == Highlight.None) {
    this
} else {
    drawWithContent {
        drawContent()
        val gap = 3.dp.toPx()
        drawRoundRect(
            color = HydraColors.Muted.copy(alpha = if (highlight == Highlight.Flash) 0.9f else 0.5f),
            topLeft = Offset(-gap, -gap),
            size = Size(size.width + gap * 2, size.height + gap * 2),
            cornerRadius = CornerRadius(14.dp.toPx()),
            style = Stroke(width = if (highlight == Highlight.Flash) 2.dp.toPx() else 1.dp.toPx()),
        )
    }
}

private fun Modifier.dashedBorder(color: Color, shape: Shape): Modifier = drawWithContent {
    drawContent()
    val outline = shape.createOutline(size, layoutDirection, this)
    drawOutline(
        outline = outline,
        color = color,
        style = Stroke(width = 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
    )
}

/** Draws [by] higher and takes that much less room, so reactions overlap the bubble's edge. */
private fun Modifier.pullUp(by: Dp): Modifier = layout { measurable, constraints ->
    val placeable = measurable.measure(constraints)
    val shift = by.roundToPx()
    layout(placeable.width, (placeable.height - shift).coerceAtLeast(0)) { placeable.place(0, -shift) }
}

@Composable
internal fun formatTime(millis: Long): String {
    val context = LocalContext.current
    return remember(millis) { android.text.format.DateFormat.getTimeFormat(context).format(Date(millis)) }
}

internal val MetaText = Color(0x99D0D1D7)
private val OwnPill = Color(0xFF2D2D2D)
private val FriendLink = Color(0xFF7AA2FF)
private val OwnLink = Color(0xFF2350C8)
