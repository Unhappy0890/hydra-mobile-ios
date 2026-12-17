package gg.hydralauncher.mobile.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/**
 * Fades the Hydra background in behind the transparent system navigation bar, so
 * content scrolling under it stays readable. It starts [ScrimFade] above the bar,
 * reaches 55% where the bar begins and 85% at the screen edge. It takes no touches.
 */
@Composable
internal fun NavigationBarScrim(visible: Boolean, modifier: Modifier = Modifier) {
    val inset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    // A navigation bar on the side (phone landscape) leaves nothing to cover at the bottom.
    if (inset == 0.dp) return
    val alpha by animateFloatAsState(if (visible) 1f else 0f, label = "navigationBarScrim")
    val height = inset + ScrimFade
    val start = ScrimFade / height
    val brush = remember(start) {
        Brush.verticalGradient(
            0f to HydraColors.Background.copy(alpha = 0f),
            start to HydraColors.Background.copy(alpha = 0.55f),
            1f to HydraColors.Background.copy(alpha = 0.85f),
        )
    }
    Box(
        modifier
            .fillMaxWidth()
            .height(height)
            .graphicsLayer { this.alpha = alpha }
            .background(brush),
    )
}

private val ScrimFade = 32.dp
