package gg.hydralauncher.mobile.feature.home

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.currentStateAsState
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import gg.hydralauncher.mobile.core.model.Game

internal val HeroHeight = 640.dp

// The camera move: one leg glides from the right of the artwork to its middle while zooming in
// and swinging slightly; the next leg eases back. It runs on its own, like a screensaver.
private const val CAMERA_LEG_MILLIS = 38_000L
private val CameraEasing = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)

/** Artwork point held at the centre of the screen, 0 = left edge, 1 = right edge. */
private const val FOCUS_START = 0.68f
private const val FOCUS_END = 0.42f
private const val SCALE_START = 1.08f
private const val SCALE_END = 1.16f
private const val SWING_DEGREES = 2.5f
private val CameraRise = 12.dp

/** The artwork scrolls at under half the page's speed, so it sinks behind the content. */
private const val SCROLL_PARALLAX = 0.45f

// Tilting the phone shifts the artwork against the tilt and the logo slightly with it.
private val ArtworkTiltX = 14.dp
private val ArtworkTiltY = 10.dp
private val LogoTiltX = 5.dp
private val LogoTiltY = 4.dp
private val LogoDrift = 4.dp

private val CaptionFadeStart = 160.dp
private val CaptionFadeLength = 260.dp

/** Steam's library hero is 1920×620; used until the real artwork reports its size. */
private const val FALLBACK_ASPECT = 1920f / 620f

private val CaptionColor = Color(0xFFE2E3E9)

/**
 * Full-bleed featured game, like the launcher's hero: artwork with a slow camera move, the
 * logo, the whole description and the actions. [scrollOffset] is how far the hero has scrolled
 * up, in px; it drives the parallax and fades the text as it slides under the top bar.
 */
@Composable
internal fun FeaturedHero(
    game: Game,
    inLibrary: Boolean,
    scrollOffset: () -> Int,
    onOpen: () -> Unit,
    onAdd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val lifecycle by LocalLifecycleOwner.current.lifecycle.currentStateAsState()
    // Still while "Remove animations" is on, and paused in the background.
    val active = rememberAnimationsEnabled() && lifecycle.isAtLeast(Lifecycle.State.RESUMED)
    val camera = rememberCameraProgress(active)
    val tilt = rememberDeviceTilt(active)
    val density = LocalDensity.current
    val fadeStart = with(density) { CaptionFadeStart.toPx() }
    val fadeLength = with(density) { CaptionFadeLength.toPx() }
    // The artwork is gone by the time the bar turns solid over it.
    val artworkFade = HeroHeight - TopBarHeight - WindowInsets.statusBars.asPaddingValues().calculateTopPadding()

    Box(
        modifier
            .fillMaxWidth()
            .height(HeroHeight)
            .clipToBounds(),
    ) {
        HeroArtwork(
            url = game.heroUrl ?: game.coverUrl,
            camera = camera,
            tilt = tilt,
            modifier = Modifier.heroScrollFade(scrollOffset, artworkFade, parallax = SCROLL_PARALLAX),
        )
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        0f to Color(0xB8151515),
                        0.18f to Color.Transparent,
                        0.34f to Color.Transparent,
                        0.58f to Color(0xB3151515),
                        0.8f to Color(0xF0151515),
                        1f to HydraColors.Background,
                    ),
                ),
        )
        Column(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(start = 20.dp, end = 20.dp, bottom = 4.dp)
                .graphicsLayer { alpha = 1f - ((scrollOffset() - fadeStart) / fadeLength).coerceIn(0f, 1f) },
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(HydraIcons.StarFilled, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(14.dp))
                Text(
                    stringResource(R.string.home_featured).uppercase(),
                    style = OverlineStyle.copy(letterSpacing = 0.12.em),
                    color = HydraColors.Body,
                )
            }
            val logoMotion = Modifier.graphicsLayer {
                val progress = camera.value
                translationX = lerp(-LogoDrift.toPx(), LogoDrift.toPx(), progress) + tilt.value.x * LogoTiltX.toPx()
                translationY = tilt.value.y * LogoTiltY.toPx()
            }
            if (game.logoUrl != null) {
                AsyncImage(
                    model = game.logoUrl,
                    contentDescription = game.title,
                    contentScale = ContentScale.Fit,
                    alignment = Alignment.BottomStart,
                    modifier = Modifier
                        .padding(top = 14.dp)
                        .size(width = 264.dp, height = 92.dp)
                        .semantics { heading() }
                        .then(logoMotion),
                )
            } else {
                Text(
                    game.title,
                    style = MaterialTheme.typography.headlineMedium,
                    modifier = Modifier
                        .padding(top = 14.dp)
                        .semantics { heading() }
                        .then(logoMotion),
                )
            }
            // /catalogue/featured sends a description; fall back to developer + genre without one.
            val caption = game.description?.takeIf { it.isNotBlank() }
                ?: listOfNotNull(game.developer, game.genres.firstOrNull()).joinToString(" · ")
            if (caption.isNotEmpty()) {
                Text(
                    caption,
                    style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.sp, lineHeight = 23.sp, fontWeight = FontWeight.Normal),
                    color = CaptionColor,
                    modifier = Modifier.padding(top = 18.dp),
                )
            }
            Row(
                modifier = Modifier.padding(top = 24.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                HydraButton(
                    text = stringResource(R.string.home_view_game),
                    onClick = onOpen,
                    height = 52.dp,
                    modifier = Modifier.weight(1f),
                )
                if (inLibrary) {
                    HydraIconButton(
                        icon = HydraIcons.Check,
                        contentDescription = stringResource(R.string.home_in_library, game.title),
                        onClick = onOpen,
                        style = HydraIconButtonStyle.Success,
                        size = 52.dp,
                        iconSize = 22.dp,
                    )
                } else {
                    HydraIconButton(
                        icon = HydraIcons.Plus,
                        contentDescription = stringResource(R.string.home_add_to_library, game.title),
                        onClick = onAdd,
                        style = HydraIconButtonStyle.Outline,
                        size = 52.dp,
                        iconSize = 22.dp,
                    )
                }
            }
        }
    }
}

/**
 * The artwork at its own width (far wider than the screen), moved by the camera and the phone's
 * tilt. Both are read in the graphics layer, so the motion never recomposes.
 */
@Composable
private fun HeroArtwork(
    url: String?,
    camera: State<Float>,
    tilt: State<Offset>,
    modifier: Modifier = Modifier,
) {
    var aspect by remember(url) { mutableFloatStateOf(FALLBACK_ASPECT) }
    var model by remember(url) { mutableStateOf(highResHero(url)) }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val viewportWidth = constraints.maxWidth.toFloat()
        AsyncImage(
            model = model,
            contentDescription = null,
            contentScale = ContentScale.FillBounds,
            onSuccess = { state ->
                val image = state.result.image
                if (image.height > 0) aspect = image.width.toFloat() / image.height
            },
            // Not every game has the 2× artwork; fall back to the one the API sent.
            onError = { if (model != url) model = url },
            modifier = Modifier
                .align(Alignment.Center)
                .requiredSize(width = maxHeight * aspect, height = maxHeight)
                .graphicsLayer {
                    val progress = camera.value
                    val shift = tilt.value
                    val tiltX = ArtworkTiltX.toPx()
                    val imageWidth = size.width
                    // Narrow artwork is scaled up until it still covers the screen with room to tilt.
                    val scale = maxOf(lerp(SCALE_START, SCALE_END, progress), (viewportWidth + tiltX * 2) / imageWidth)
                    val halfVisible = ((viewportWidth / 2 + tiltX) / (imageWidth * scale)).coerceAtMost(0.5f)
                    val focus = lerp(FOCUS_START, FOCUS_END, progress).coerceIn(halfVisible, 1f - halfVisible)
                    scaleX = scale
                    scaleY = scale
                    rotationY = lerp(-SWING_DEGREES, SWING_DEGREES, progress)
                    cameraDistance = 12f * density
                    translationX = -(focus - 0.5f) * imageWidth * scale - shift.x * tiltX
                    translationY = -lerp(0f, CameraRise.toPx(), progress) - shift.y * ArtworkTiltY.toPx()
                },
        )
    }
}

/** 0..1 along the camera path, eased there and back; the clock only runs while [active]. */
@Composable
private fun rememberCameraProgress(active: Boolean): State<Float> {
    val elapsed = remember { mutableLongStateOf(0L) }
    LaunchedEffect(active) {
        if (!active) return@LaunchedEffect
        var last = withFrameMillis { it }
        while (true) {
            withFrameMillis { now ->
                elapsed.longValue += now - last
                last = now
            }
        }
    }
    return remember {
        derivedStateOf {
            val position = (elapsed.longValue % (2 * CAMERA_LEG_MILLIS)).toFloat() / CAMERA_LEG_MILLIS
            CameraEasing.transform(if (position <= 1f) position else 2f - position)
        }
    }
}

/** Steam keeps a 2× library hero beside the 1× one the API returns; the tall crop needs it to stay sharp. */
internal fun highResHero(url: String?): String? =
    url?.let { if (it.endsWith("/library_hero.jpg")) it.removeSuffix("library_hero.jpg") + "library_hero_2x.jpg" else it }

@Composable
internal fun FeaturedHeroPlaceholder(modifier: Modifier = Modifier) {
    Box(
        modifier
            .fillMaxWidth()
            .height(HeroHeight)
            .background(Brush.verticalGradient(listOf(HydraColors.SurfaceLow, HydraColors.Background))),
    )
}
