package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.unit.Dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/**
 * How far the first item of this list has scrolled up, in px, or [Int.MAX_VALUE] once it is
 * off screen. Read it in a draw or layer lambda so scrolling doesn't recompose.
 */
fun LazyListState.firstItemScroll(): Int =
    if (firstVisibleItemIndex == 0) firstVisibleItemScrollOffset else Int.MAX_VALUE

/**
 * Spotify-style hero artwork: it stays in place while the page scrolls over it and slowly fades
 * into [color], fully covered once the list has scrolled [fadeDistance] (usually the point where
 * the hero slides under the top bar). The artwork is clipped to its own bounds, so what's left
 * of it shrinks from the bottom.
 *
 * [scrolled] is how far the hero's list item has scrolled up, in px, and is only read at draw
 * time. [parallax] is how much of that scroll the artwork cancels: 1 pins it, 0.5 lets it move
 * at half the page's speed.
 */
fun Modifier.heroScrollFade(
    scrolled: () -> Int,
    fadeDistance: Dp,
    color: Color = HydraColors.Background,
    parallax: Float = 1f,
): Modifier = drawWithContent {
    val offset = scrolled().toFloat().coerceIn(0f, size.height)
    val fade = (offset / fadeDistance.toPx()).coerceIn(0f, 1f)
    clipRect {
        translate(top = offset * parallax) {
            this@drawWithContent.drawContent()
            if (fade > 0f) drawRect(color, alpha = fade)
        }
    }
}
