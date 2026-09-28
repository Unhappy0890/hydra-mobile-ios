package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/**
 * Hydra avatar: square with 4dp corners (desktop components/avatar), never a circle.
 * Falls back to a monogram tile when there's no image.
 */
@Composable
fun Avatar(
    name: String,
    background: Color,
    modifier: Modifier = Modifier,
    size: Dp = 40.dp,
    imageUrl: String? = null,
    cornerRadius: Dp = 4.dp,
    dimmed: Boolean = false,
) {
    val shape = RoundedCornerShape(cornerRadius)
    val tile = if (dimmed) background.desaturated() else background
    Box(
        modifier = modifier
            .size(size)
            .graphicsLayer { alpha = if (dimmed) 0.45f else 1f }
            .clip(shape)
            .background(tile)
            .border(1.dp, HydraColors.Border, shape),
        contentAlignment = Alignment.Center,
    ) {
        if (imageUrl != null) {
            AsyncImage(
                model = imageUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
                colorFilter = if (dimmed) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) else null,
            )
        } else {
            Text(
                text = name.firstOrNull()?.uppercase() ?: "?",
                color = if (tile.luminance() > 0.4f) HydraColors.Background else Color.White,
                fontSize = (size.value * 0.4f).sp,
                fontWeight = FontWeight.Bold,
                style = MaterialTheme.typography.titleMedium,
            )
        }
    }
}

/** Presence dot from the desktop friends window: 12dp, 2dp ring in the surface colour. */
@Composable
fun PresenceOrb(
    online: Boolean,
    modifier: Modifier = Modifier,
    size: Dp = 12.dp,
    ringColor: Color = HydraColors.Background,
) {
    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(ringColor)
            .padding(2.dp)
            .clip(CircleShape)
            .background(if (online) HydraColors.Success else HydraColors.Offline),
    )
}

/** Places a [PresenceOrb] on the bottom-end corner of [content]. */
@Composable
fun WithPresence(
    online: Boolean?,
    modifier: Modifier = Modifier,
    orbSize: Dp = 12.dp,
    ringColor: Color = HydraColors.Background,
    content: @Composable BoxScope.() -> Unit,
) {
    Box(modifier) {
        content()
        if (online != null) {
            PresenceOrb(
                online = online,
                size = orbSize,
                ringColor = ringColor,
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .offset(x = 3.dp, y = 3.dp),
            )
        }
    }
}

private val CloudSweep = listOf(
    HydraColors.CloudEnd,
    HydraColors.CloudStart,
    HydraColors.CloudBorder,
    HydraColors.CloudHighlight,
    HydraColors.CloudBorder,
    HydraColors.CloudStart,
    HydraColors.CloudEnd,
)

/**
 * Hydra Cloud frame: a rotating sweep gradient with a sweeping highlight.
 * Static when the system "remove animations" setting is on.
 */
@Composable
fun CloudRing(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 7.dp,
    ringWidth: Dp = 2.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    val shape = RoundedCornerShape(cornerRadius)
    val animate = rememberAnimationsEnabled()
    // Read in the draw phase only, so the rotation never recomposes.
    val rotation = rememberInfiniteTransition(label = "cloud-ring").animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(tween(3200, easing = LinearEasing), RepeatMode.Restart),
        label = "cloud-ring-rotation",
    )
    Box(
        modifier = modifier
            .shadow(10.dp, shape, ambientColor = HydraColors.CloudBorder, spotColor = HydraColors.CloudBorder)
            .clip(shape)
            .drawBehind {
                val extent = size.maxDimension
                rotate(if (animate) rotation.value else 0f) {
                    drawRect(
                        brush = Brush.sweepGradient(CloudSweep, center = center),
                        topLeft = Offset(-extent, -extent),
                        size = Size(size.width + 2 * extent, size.height + 2 * extent),
                    )
                }
            }
            .padding(ringWidth),
        contentAlignment = Alignment.Center,
        content = content,
    )
}

/** "Cloud" subscriber pill with the Hydra mark. Only shown on your own profile/settings. */
@Composable
fun CloudBadge(modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(6.dp)
    Row(
        modifier = modifier
            .height(22.dp)
            .background(HydraColors.CloudTint, shape)
            .border(1.dp, Brush.linearGradient(listOf(HydraColors.CloudStart, HydraColors.CloudEnd)), shape)
            .padding(start = 6.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(4.dp),
    ) {
        Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.CloudText, modifier = Modifier.size(width = 14.dp, height = 13.dp))
        Text("Cloud", color = HydraColors.CloudText, fontSize = 11.sp, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.labelSmall)
    }
}

private fun Color.desaturated(): Color {
    val grey = 0.2126f * red + 0.7152f * green + 0.0722f * blue
    return Color(grey, grey, grey, alpha)
}
