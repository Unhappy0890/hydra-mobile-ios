package gg.hydralauncher.mobile.feature.onboarding

import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Game
import kotlin.math.cos
import kotlin.math.sin

private val SplashLogoWidth = 132.dp
private val SplashLogoHeight = 117.6.dp // 132 × 49/55

/** One cover pulled into the logo: its direction, start delay and tilt. */
private data class Warp(val angle: Float, val delay: Float, val tilt: Float)

private val Warps = listOf(
    Warp(0f, 0f, -6f), Warp(30f, 180f, 4f), Warp(60f, 60f, -3f), Warp(90f, 300f, 7f),
    Warp(120f, 120f, -5f), Warp(150f, 360f, 3f), Warp(180f, 20f, 6f), Warp(210f, 240f, -4f),
    Warp(240f, 100f, 5f), Warp(270f, 330f, -7f), Warp(300f, 150f, 2f), Warp(330f, 270f, -2f),
)

/**
 * First-entrance splash and its hand-off to step 1, drawn over the onboarding pager.
 * Splash: covers warp into the centre while the Hydra mark traces itself, then two
 * shockwaves. Reveal: the black fades out and the mark flies into step 1's tile,
 * whose bounds come from [tileBounds] (root coordinates).
 */
@Composable
internal fun IntroOverlay(
    clock: () -> Float,
    games: List<Game>,
    tileBounds: () -> Rect?,
    modifier: Modifier = Modifier,
) {
    val splashing by remember { derivedStateOf { clock() < Intro.SPLASH } }
    var origin by remember { mutableStateOf(Offset.Zero) }

    Box(modifier.fillMaxSize().onGloballyPositioned { origin = it.positionInRoot() }) {
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { alpha = 1f - eased(clock() - Intro.SPLASH, 200f, 600f, EaseStandard) }
                .background(HydraColors.SurfaceLowest),
        )
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Bloom(clock)
            if (splashing) {
                Warps.forEachIndexed { index, warp ->
                    val game = games.getOrNull(index % games.size.coerceAtLeast(1))
                    if (game != null) WarpCover(game.thumbnailUrl, warp, clock)
                }
                Shockwave(clock, start = 1_350f, duration = 1_000f, color = HydraMark.GlowColor, width = 2f)
                Shockwave(clock, start = 1_550f, duration = 1_200f, color = HydraColors.BrandTeal, width = 1f)
                TracedLogo(clock)
            }
        }
        if (!splashing) FlyingLogo(clock, origin, tileBounds)
    }
}

@Composable
private fun Bloom(clock: () -> Float) {
    Canvas(
        Modifier
            .size(420.dp)
            .graphicsLayer {
                val t = clock()
                val p = progress(t, 1_100f, 1_200f)
                val grow = if (p < 0.45f) EaseOut.transform(p / 0.45f) else 1f
                val settle = EaseOut.transform(progress(p, 0.45f, 0.55f))
                val splashAlpha = if (p < 0.45f) grow else lerp(1f, 0.35f, settle)
                val revealFade = 1f - eased(t - Intro.SPLASH, 0f, 600f, EaseStandard)
                val scale = lerp(0.4f, 1f, EaseOut.transform(p))
                scaleX = scale
                scaleY = scale
                alpha = splashAlpha * revealFade
            },
    ) {
        drawCircle(
            Brush.radialGradient(
                0f to Color(0x473DD6E9),
                0.38f to Color(0x1F3E62C0),
                0.7f to Color.Transparent,
                radius = size.minDimension / 2f,
            ),
        )
    }
}

@Composable
private fun WarpCover(url: String, warp: Warp, clock: () -> Float) {
    val shape = RoundedCornerShape(8.dp)
    AsyncImage(
        model = url,
        contentDescription = null,
        contentScale = ContentScale.Crop,
        modifier = Modifier
            .size(96.dp, 144.dp)
            .graphicsLayer {
                val p = progress(clock(), warp.delay, 1_050f)
                val e = EaseWarp.transform(p)
                val radius = lerp(330.dp.toPx(), 0f, e)
                val angle = Math.toRadians(warp.angle.toDouble())
                translationX = radius * cos(angle).toFloat()
                translationY = radius * sin(angle).toFloat()
                val scale = lerp(1.25f, 0.06f, e)
                scaleX = scale
                scaleY = scale
                rotationZ = warp.tilt
                alpha = when {
                    p <= 0f || p >= 1f -> 0f
                    p < 0.18f -> 0.95f * EaseWarp.transform(p / 0.18f)
                    else -> lerp(0.95f, 0f, EaseWarp.transform((p - 0.18f) / 0.82f))
                }
                this.shape = shape
                clip = true
            },
        // No placeholder: a cover that hasn't loaded yet simply isn't part of the warp.
    )
}

@Composable
private fun Shockwave(clock: () -> Float, start: Float, duration: Float, color: Color, width: Float) {
    Canvas(Modifier.size(160.dp)) {
        val p = progress(clock(), start, duration)
        if (p <= 0f || p >= 1f) return@Canvas
        val e = EasePop.transform(p)
        val alpha = if (p < 0.1f) 0.9f * EasePop.transform(p / 0.1f) else lerp(0.9f, 0f, EasePop.transform((p - 0.1f) / 0.9f))
        val scale = lerp(0.5f, 3.4f, e)
        val stroke = width.dp.toPx()
        drawCircle(color, radius = (size.minDimension / 2f - stroke / 2f) * scale, alpha = alpha, style = Stroke(stroke * scale))
    }
}

@Composable
private fun TracedLogo(clock: () -> Float) {
    val measure = remember { PathMeasure() }
    val segment = remember { Path() }
    Box(contentAlignment = Alignment.Center) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The design's drop-shadow glow; RenderEffect blur needs Android 12.
            Canvas(
                Modifier
                    .size(SplashLogoWidth, SplashLogoHeight)
                    .graphicsLayer {
                        renderEffect = BlurEffect(10.dp.toPx(), 10.dp.toPx(), TileMode.Decal)
                        alpha = 0.45f
                    },
            ) { drawHydraMarkTraceFill(clock(), HydraMark.GlowColor) }
        }
        Canvas(Modifier.size(SplashLogoWidth, SplashLogoHeight)) {
            drawHydraMarkTrace(clock(), measure, segment)
        }
    }
}

/** The mark leaves the splash and lands exactly on the tile's logo, then hides so only one is ever visible. */
@Composable
private fun FlyingLogo(clock: () -> Float, origin: Offset, tileBounds: () -> Rect?) {
    val flight: androidx.compose.ui.graphics.drawscope.DrawScope.() -> Rect? = {
        val r = clock() - Intro.SPLASH
        val target = tileBounds()?.translate(-origin)
        if (r >= Intro.LANDING || target == null) {
            null
        } else {
            val startSize = Size(SplashLogoWidth.toPx(), SplashLogoHeight.toPx())
            val start = Rect(center - Offset(startSize.width / 2f, startSize.height / 2f), startSize)
            val e = EaseFlight.transform(progress(r, 0f, Intro.LANDING))
            Rect(
                left = lerp(start.left, target.left, e),
                top = lerp(start.top, target.top, e),
                right = lerp(start.right, target.right, e),
                bottom = lerp(start.bottom, target.bottom, e),
            )
        }
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        Canvas(
            Modifier
                .fillMaxSize()
                .graphicsLayer { renderEffect = BlurEffect(10.dp.toPx(), 10.dp.toPx(), TileMode.Decal) },
        ) {
            val bounds = flight() ?: return@Canvas
            val glow = 1f - eased(clock() - Intro.SPLASH, 0f, Intro.LANDING, EaseIn)
            drawHydraMark(bounds, HydraMark.GlowColor, alpha = 0.45f * glow)
        }
    }
    Canvas(Modifier.fillMaxSize()) {
        val bounds = flight() ?: return@Canvas
        drawHydraMark(bounds)
    }
}
