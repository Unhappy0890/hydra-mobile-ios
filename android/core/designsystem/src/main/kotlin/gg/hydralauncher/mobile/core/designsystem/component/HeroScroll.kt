package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/** Scroll over which a top bar fills in before the hero's bottom edge reaches it. */
private val BarFillDistance = 48.dp

/** Scroll over which a top bar's title fades in as the page's own heading slides under it. */
private val TitleFadeDistance = 24.dp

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

/**
 * Where a top bar floating over a hero stands against the list under it. Its fractions follow
 * the scroll rather than flipping at a threshold, so the bar fills in and its title rises with
 * the finger; read them in draw or layer lambdas so scrolling doesn't recompose.
 */
@Stable
class HeroBarState internal constructor(
    private val listState: LazyListState,
    private val density: Density,
    /** The bar's bottom edge, from the top of the screen. */
    val bottom: Dp,
) {
    /** How far the hero has scrolled up, in px; see [firstItemScroll]. */
    fun scrolled(): Int = listState.firstItemScroll()

    /**
     * How far something [top] down the list has slid under the bar: 0 until its top edge meets
     * the bar, 1 once it has gone [length] further. Everything reads 1 once the hero is off screen.
     */
    fun slidUnder(top: Dp, length: Dp): Float = with(density) {
        ((scrolled() - (top - bottom).toPx()) / length.toPx()).coerceIn(0f, 1f)
    }

    /** The bar's background alpha: it fills in as the bottom of a hero [heroHeight] tall nears it. */
    fun fill(heroHeight: Dp): Float = slidUnder(heroHeight - BarFillDistance, BarFillDistance)

    /** The bar's title alpha: it fades in as the page's own heading, [top] down the list, slides under. */
    fun title(top: Dp): Float = slidUnder(top, TitleFadeDistance)
}

/** Tracks a top bar [height] tall, under the status bar, floating over the hero that starts [listState]. */
@Composable
fun rememberHeroBarState(listState: LazyListState, height: Dp): HeroBarState {
    val density = LocalDensity.current
    val bottom = WindowInsets.statusBars.asPaddingValues().calculateTopPadding() + height
    return remember(listState, density, bottom) { HeroBarState(listState, density, bottom) }
}
