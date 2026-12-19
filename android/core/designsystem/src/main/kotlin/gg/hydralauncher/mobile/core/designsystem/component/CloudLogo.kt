package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

private val CloudTileColor = Color(0xFF0F2326)
private const val LOGO_WIDTH_RATIO = 0.65f
private const val LOGO_HEIGHT_RATIO = 0.575f

@Composable
fun CloudLogoTile(subscribed: Boolean, modifier: Modifier = Modifier, size: Dp = 40.dp) {
    val shape = RoundedCornerShape(8.dp)
    Box(
        modifier = modifier
            .size(size)
            .clip(shape)
            .background(if (subscribed) CloudTileColor else HydraColors.Background)
            .border(1.dp, if (subscribed) HydraColors.CloudBorder.copy(alpha = 0.35f) else HydraColors.Border, shape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = HydraIcons.HydraLogo,
            contentDescription = null,
            tint = HydraColors.CloudText,
            modifier = Modifier
                .size(width = size * LOGO_WIDTH_RATIO, height = size * LOGO_HEIGHT_RATIO)
                .then(if (subscribed) Modifier.gradientTint() else Modifier),
        )
    }
}

/** Paints the drawn content with the Hydra Cloud gradient (teal → light cyan). */
private fun Modifier.gradientTint(): Modifier = this
    .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
    .drawWithCache {
        val brush = Brush.linearGradient(
            colors = listOf(HydraColors.CloudStart, Color(0xFF7FF0F7)),
            start = androidx.compose.ui.geometry.Offset(0f, size.height),
            end = androidx.compose.ui.geometry.Offset(size.width, 0f),
        )
        onDrawWithContent {
            drawContent()
            drawRect(brush, blendMode = BlendMode.SrcIn)
        }
    }

