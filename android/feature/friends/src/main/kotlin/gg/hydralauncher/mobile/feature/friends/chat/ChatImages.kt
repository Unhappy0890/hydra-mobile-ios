package gg.hydralauncher.mobile.feature.friends.chat

import android.os.Build
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImage
import gg.hydralauncher.mobile.core.model.ChatImageError
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.feature.friends.R
import java.io.File
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

internal data class ImageCell(val height: Dp, val wide: Boolean)

internal data class ImageLayout(val width: Dp, val columns: Int, val cells: List<ImageCell>)

/**
 * How a message's images sit, as on desktop: one keeps its shape, two to four fill a fixed-width
 * grid, with the first of three spanning the top.
 */
internal fun chatImageLayout(images: List<ChatImage>): ImageLayout = when (images.size) {
    0, 1 -> {
        val image = images.firstOrNull()
        val width = image?.width
        val height = image?.height
        val (fittedWidth, fittedHeight) = if (width != null && height != null && width > 0 && height > 0) {
            val scale = min(min(SINGLE_MAX / width, SINGLE_MAX / height), 1f)
            width * scale to height * scale
        } else {
            SINGLE_MAX to SINGLE_MAX / DEFAULT_ASPECT_RATIO
        }
        ImageLayout(
            width = max(fittedWidth.roundToInt(), SINGLE_MIN_WIDTH).dp,
            columns = 1,
            cells = listOf(ImageCell(max(fittedHeight.roundToInt(), SINGLE_MIN_HEIGHT).dp, wide = false)),
        )
    }
    2 -> ImageLayout(GROUP_WIDTH, 2, List(2) { ImageCell(160.dp, wide = false) })
    3 -> ImageLayout(GROUP_WIDTH, 2, listOf(ImageCell(156.dp, wide = true), ImageCell(104.dp, false), ImageCell(104.dp, false)))
    else -> ImageLayout(GROUP_WIDTH, 2, List(images.size) { ImageCell(120.dp, wide = false) })
}

private const val SINGLE_MAX = 280f
private const val SINGLE_MIN_WIDTH = 96
private const val SINGLE_MIN_HEIGHT = 64
private const val DEFAULT_ASPECT_RATIO = 16f / 9f
private val GROUP_WIDTH = 280.dp
private val CELL_GAP = 2.dp

/** A message's images. Tapping opens one, or uncovers it first when it's a spoiler. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun MessageImages(
    message: ChatMessage,
    highlight: Highlight,
    revealed: Set<String>,
    onReveal: (String) -> Unit,
    onOpen: (ChatImage) -> Unit,
    onLongPress: (() -> Unit)?,
    onRetry: () -> Unit,
) {
    val images = message.images
    val layout = chatImageLayout(images)
    val shape = RoundedCornerShape(12.dp)
    val actionsLabel = stringResource(R.string.chat_message_actions)
    if (message.hidden) {
        Column(
            modifier = Modifier
                .width(layout.width)
                .heightIn(min = max(layout.cells.first().height.value, REMOVED_MIN_HEIGHT).dp)
                .ring(highlight)
                .clip(shape)
                .background(HydraColors.SurfaceLow)
                .border(1.dp, HydraColors.Border, shape)
                .combinedClickable(interactionSource = null, indication = null, onClick = {}, onLongClickLabel = actionsLabel, onLongClick = onLongPress)
                .padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
        ) {
            Icon(HydraIcons.EyeOff, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
            Text(
                pluralStringResource(R.plurals.chat_image_removed, images.size),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = HydraColors.Body,
            )
            Text(stringResource(R.string.chat_image_removed_description), fontSize = 12.sp, color = HydraColors.Secondary, textAlign = TextAlign.Center)
        }
        return
    }

    val status = message.status
    val busy = status == ChatMessage.Status.Pending || status == ChatMessage.Status.Checking
    val blocked = status == ChatMessage.Status.Blocked
    val failed = status == ChatMessage.Status.Failed
    val delivered = status == ChatMessage.Status.Sent
    Box(
        modifier = Modifier
            .width(layout.width)
            .ring(highlight)
            .clip(shape),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(CELL_GAP)) {
            var index = 0
            while (index < images.size) {
                val cell = layout.cells[index]
                val perRow = if (layout.columns == 1 || cell.wide) 1 else 2
                val row = images.subList(index, min(index + perRow, images.size))
                val start = index
                Row(horizontalArrangement = Arrangement.spacedBy(CELL_GAP), modifier = Modifier.fillMaxWidth().height(cell.height)) {
                    row.forEachIndexed { offset, image ->
                        val position = start + offset
                        val covered = image.spoiler && !blocked && image.id !in revealed
                        val label = when {
                            images.size == 1 && covered -> stringResource(R.string.chat_show_spoiler_image)
                            images.size == 1 -> stringResource(R.string.chat_open_image)
                            covered -> stringResource(R.string.chat_show_spoiler_image_of, position + 1, images.size)
                            else -> stringResource(R.string.chat_open_image_of, position + 1, images.size)
                        }
                        ImageCellView(
                            image = image,
                            covered = covered,
                            blurred = blocked,
                            dimmed = busy || failed,
                            label = label,
                            onClick = when {
                                !delivered || image.url == null -> null
                                covered -> ({ onReveal(image.id) })
                                else -> ({ onOpen(image) })
                            },
                            onLongPress = onLongPress,
                            modifier = Modifier.weight(1f).fillMaxSize(),
                        )
                    }
                }
                index += perRow
            }
        }
        if (busy) {
            val progressModifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(3.dp)
            if (status == ChatMessage.Status.Checking) {
                LinearProgressIndicator(modifier = progressModifier, color = HydraColors.Muted, trackColor = Color(0x33FFFFFF))
            } else {
                LinearProgressIndicator(
                    progress = { message.uploadProgress },
                    modifier = progressModifier,
                    color = HydraColors.Muted,
                    trackColor = Color(0x33FFFFFF),
                    drawStopIndicator = {},
                )
            }
        }
        if (blocked) {
            Column(
                modifier = Modifier.matchParentSize().background(Color(0x99121212)),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
            ) {
                Icon(HydraIcons.EyeOff, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(20.dp))
                Text(stringResource(R.string.chat_image_not_sent), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
            }
        }
        if (failed) {
            Box(Modifier.matchParentSize(), contentAlignment = Alignment.Center) {
                Row(
                    modifier = Modifier
                        .heightIn(min = 44.dp)
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color(0xCC121212))
                        .clickable(role = Role.Button, onClick = onRetry)
                        .padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(HydraIcons.Sync, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(14.dp))
                    Text(stringResource(R.string.chat_retry), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
                }
            }
        }
    }
}

private const val REMOVED_MIN_HEIGHT = 112f

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ImageCellView(
    image: ChatImage,
    covered: Boolean,
    blurred: Boolean,
    dimmed: Boolean,
    label: String,
    onClick: (() -> Unit)?,
    onLongPress: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val actionsLabel = stringResource(R.string.chat_message_actions)
    Box(
        modifier = modifier
            .background(HydraColors.SurfaceHigh)
            .combinedClickable(
                enabled = onClick != null || onLongPress != null,
                onClickLabel = label,
                onClick = { onClick?.invoke() },
                onLongClickLabel = actionsLabel,
                onLongClick = onLongPress,
            )
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        if (image.url != null) {
            val hide = covered || blurred
            AsyncImage(
                model = image.url,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .then(if (hide) Modifier.blur(28.dp) else Modifier)
                    .alpha(if (dimmed) 0.6f else 1f),
            )
            // Blur needs Android 12; before that a dark veil hides the image instead.
            if (hide && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                Box(Modifier.fillMaxSize().background(HydraColors.SurfaceHigh.copy(alpha = 0.94f)))
            }
        }
        if (covered) {
            Text(
                stringResource(R.string.chat_spoiler).uppercase(),
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 0.5.sp,
                color = HydraColors.Muted,
                modifier = Modifier
                    .background(Color(0xB3121212), RoundedCornerShape(12.dp))
                    .padding(horizontal = 10.dp, vertical = 4.dp),
            )
        }
    }
}

/** The line under your own images until they're delivered. */
@Composable
internal fun ImagesStatusLine(message: ChatMessage, onRetry: () -> Unit, onRemove: () -> Unit) {
    val count = message.images.size
    val (text, actions) = when (message.status) {
        ChatMessage.Status.Pending -> stringResource(R.string.chat_sending_progress, (message.uploadProgress * 100).roundToInt()) to emptyList()
        ChatMessage.Status.Checking -> pluralStringResource(R.plurals.chat_checking_images, count) to emptyList()
        ChatMessage.Status.Blocked -> pluralStringResource(R.plurals.chat_images_blocked, count) to
            listOf(stringResource(R.string.chat_remove) to onRemove)
        ChatMessage.Status.Failed -> stringResource(
            if (message.failure == ChatMessage.Failure.DailyImageLimit) R.string.chat_images_daily_limit else R.string.chat_images_failed,
        ) to listOf(stringResource(R.string.chat_retry) to onRetry, stringResource(R.string.chat_remove) to onRemove)
        ChatMessage.Status.Sent -> return
    }
    val error = message.status == ChatMessage.Status.Blocked || message.status == ChatMessage.Status.Failed
    Row(
        modifier = Modifier.padding(top = 2.dp, start = 4.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (error) Icon(HydraIcons.AlertCircle, contentDescription = null, tint = HydraColors.ErrorText, modifier = Modifier.size(14.dp))
        Text(
            text,
            fontSize = 12.sp,
            lineHeight = 16.sp,
            color = if (error) HydraColors.ErrorText else MetaText,
            modifier = Modifier.weight(1f, fill = false).padding(vertical = if (actions.isEmpty()) 4.dp else 0.dp),
        )
        actions.forEach { (label, action) ->
            Box(
                modifier = Modifier
                    .heightIn(min = 44.dp)
                    .clickable(role = Role.Button, onClick = action)
                    .padding(horizontal = 4.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (error) HydraColors.ErrorText else HydraColors.Muted,
                    textDecoration = TextDecoration.Underline,
                )
            }
        }
    }
}

/** The images waiting in the composer, each with its spoiler and remove buttons. */
@Composable
internal fun ComposerImages(
    images: List<ChatDraftImage>,
    onToggleSpoiler: (String) -> Unit,
    onRemove: (String) -> Unit,
) {
    val listLabel = stringResource(R.string.chat_images_to_send)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .semantics { contentDescription = listLabel }
            .padding(start = 8.dp, end = 8.dp, top = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        images.forEachIndexed { index, image ->
            val name = stringResource(R.string.chat_image_number, index + 1)
            val shape = RoundedCornerShape(8.dp)
            Box(
                modifier = Modifier
                    .size(88.dp)
                    .clip(shape)
                    .background(HydraColors.SurfaceHigh)
                    .border(1.dp, HydraColors.Border, shape),
            ) {
                AsyncImage(
                    model = File(image.path),
                    contentDescription = name,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .fillMaxSize()
                        .then(if (image.spoiler) Modifier.blur(12.dp) else Modifier),
                )
                if (image.spoiler) {
                    Text(
                        stringResource(R.string.chat_spoiler).uppercase(),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = HydraColors.Muted,
                        modifier = Modifier
                            // Below the buttons, which fill the top corner.
                            .align(Alignment.BottomCenter)
                            .padding(bottom = 8.dp)
                            .background(Color(0xB3121212), RoundedCornerShape(8.dp))
                            .padding(horizontal = 6.dp, vertical = 2.dp)
                            .clearAndSetSemantics {},
                    )
                }
                Row(
                    modifier = Modifier.align(Alignment.TopEnd).padding(2.dp),
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    val spoilerLabel = stringResource(R.string.chat_mark_as_spoiler, name)
                    ImageTool(
                        icon = HydraIcons.EyeOff,
                        label = spoilerLabel,
                        selected = image.spoiler,
                        onClick = { onToggleSpoiler(image.id) },
                    )
                    ImageTool(
                        icon = HydraIcons.Close,
                        label = stringResource(R.string.chat_remove_image, name),
                        selected = null,
                        onClick = { onRemove(image.id) },
                    )
                }
            }
        }
    }
}

/** A small round button over a composer image; its touch area reaches 40dp. [selected] is null for a plain button. */
@Composable
private fun ImageTool(icon: ImageVector, label: String, selected: Boolean?, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(40.dp)
            .clickable(role = if (selected != null) Role.Switch else Role.Button, onClick = onClick)
            .semantics {
                contentDescription = label
                if (selected != null) this.selected = selected
            },
        contentAlignment = Alignment.TopEnd,
    ) {
        val on = selected == true
        Box(
            modifier = Modifier
                .padding(2.dp)
                .size(24.dp)
                .background(if (on) HydraColors.Muted else Color(0xCC121212), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = if (on) HydraColors.Background else HydraColors.Muted, modifier = Modifier.size(13.dp))
        }
    }
}

@Composable
internal fun imageErrorText(error: ChatImageError): String = when (error) {
    ChatImageError.TooMany -> pluralStringResource(R.plurals.chat_image_error_too_many, IMAGES_PER_MESSAGE, IMAGES_PER_MESSAGE)
    ChatImageError.Unsupported -> stringResource(R.string.chat_image_error_unsupported)
    ChatImageError.GifTooLarge -> stringResource(R.string.chat_image_error_gif_too_large)
    ChatImageError.TooLarge -> stringResource(R.string.chat_image_error_too_large)
    ChatImageError.Unreadable -> stringResource(R.string.chat_image_error_unreadable)
}

/** The API takes up to four images per message. */
internal const val IMAGES_PER_MESSAGE = 4
