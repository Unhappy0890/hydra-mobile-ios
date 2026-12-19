package gg.hydralauncher.mobile.feature.game

import android.content.Context
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.core.graphics.ColorUtils
import androidx.palette.graphics.Palette
import coil3.SingletonImageLoader
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Primary-button colours for the game page. */
@Immutable
internal data class AccentColors(val container: Color, val content: Color)

internal val DefaultAccent = AccentColors(HydraColors.Muted, HydraColors.Background)

private const val MIN_CONTRAST = 4.5
private val DarkText = android.graphics.Color.rgb(0x15, 0x15, 0x15)

/**
 * Extracts an accent from the game artwork (Palette: vibrant → dark vibrant → dominant),
 * normalises it to a mid tone and picks a readable text colour. Starts with, and falls
 * back to, Hydra's white primary so the button never flashes an unreadable colour.
 */
@Composable
internal fun rememberArtworkAccent(imageUrl: String?): AccentColors {
    val context = LocalContext.current
    var target by remember(imageUrl) { mutableStateOf(DefaultAccent) }
    LaunchedEffect(imageUrl) {
        if (imageUrl != null) {
            target = runCatching { extractAccent(context, imageUrl) }.getOrNull() ?: DefaultAccent
        }
    }
    val container by animateColorAsState(target.container, tween(450), label = "accent-container")
    val content by animateColorAsState(target.content, tween(450), label = "accent-content")
    return AccentColors(container, content)
}

private suspend fun extractAccent(context: Context, url: String): AccentColors? {
    val request = ImageRequest.Builder(context)
        .data(url)
        .size(256)
        .allowHardware(false)
        .build()
    val result = SingletonImageLoader.get(context).execute(request) as? SuccessResult ?: return null
    return withContext(Dispatchers.Default) {
        val bitmap = result.image.toBitmap()
        val palette = Palette.from(bitmap).maximumColorCount(16).generate()
        val swatch = palette.vibrantSwatch ?: palette.darkVibrantSwatch ?: palette.dominantSwatch
        swatch?.rgb?.let(::normaliseAccent)
    }
}

/**
 * Keeps the hue, lifts saturation, clamps lightness to a mid tone, then chooses
 * white or dark text by WCAG contrast. Darkens step by step if neither passes.
 * Returns null for greyish artwork so the caller falls back to Hydra white.
 */
internal fun normaliseAccent(rgb: Int): AccentColors? {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(rgb, hsl)
    if (hsl[1] < 0.2f) return null
    hsl[1] = hsl[1].coerceAtLeast(0.45f)
    hsl[2] = hsl[2].coerceIn(0.40f, 0.55f)
    repeat(8) {
        val color = ColorUtils.HSLToColor(hsl)
        val onWhite = ColorUtils.calculateContrast(android.graphics.Color.WHITE, color)
        val onDark = ColorUtils.calculateContrast(DarkText, color)
        when {
            onWhite >= MIN_CONTRAST && onWhite >= onDark -> return AccentColors(Color(color), Color.White)
            onDark >= MIN_CONTRAST -> return AccentColors(Color(color), HydraColors.Background)
        }
        hsl[2] -= 0.03f
    }
    return null
}
