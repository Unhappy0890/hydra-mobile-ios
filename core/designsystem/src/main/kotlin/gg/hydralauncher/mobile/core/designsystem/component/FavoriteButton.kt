package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random
import kotlinx.coroutines.launch

// transitions.dev "Like button" (fill + pop + particle burst), tuned for a 20dp heart.
private val SmoothOut = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
private val PopEasing = CubicBezierEasing(0.34f, 1.96f, 0.64f, 1f)
private const val FillMillis = 150
private const val PopMillis = 350
private const val PopScale = 0.82f
private const val ParticleCount = 8
private const val ParticleMillis = 600f
private const val ParticleMaxDelay = 70f
private const val BurstMillis = ParticleMaxDelay + ParticleMillis * 1.22f // longest delay + slowest dot
private val ParticleDistance = 25.dp
private val ParticleSize = 3.dp

/** One burst dot: direction scaled by its reach, plus its own timing and size. */
private class LikeParticle(
    val x: Float,
    val y: Float,
    val delay: Float,
    val duration: Float,
    val endScale: Float,
    val size: Float,
)

/** Eight rays jittered ±16° with random reach, speed, delay and size, so no two bursts match. */
private fun rollParticles(): List<LikeParticle> = List(ParticleCount) { i ->
    val angle = Math.toRadians(360.0 / ParticleCount * i + Random.nextDouble(-16.0, 16.0))
    val reach = 0.68f + Random.nextFloat() * 0.5f
    LikeParticle(
        x = cos(angle).toFloat() * reach,
        y = sin(angle).toFloat() * reach,
        delay = Random.nextFloat() * ParticleMaxDelay,
        duration = ParticleMillis * (0.78f + Random.nextFloat() * 0.44f),
        endScale = 0.35f + Random.nextFloat() * 0.4f,
        size = 0.6f + Random.nextFloat() * 0.8f,
    )
}

private fun DrawScope.drawParticles(particles: List<LikeParticle>, elapsed: Float) {
    val distance = ParticleDistance.toPx()
    val radius = ParticleSize.toPx() / 2
    particles.forEach { particle ->
        val t = (elapsed - particle.delay) / particle.duration
        if (t <= 0f || t >= 1f) return@forEach
        // Two eased keyframe segments: pop in over the first 20% (to a quarter of the reach), then fly out and fade.
        val alpha: Float
        val reach: Float
        val scale: Float
        if (t < 0.2f) {
            val s = EaseOut.transform(t / 0.2f)
            alpha = s
            reach = 0.25f * s
            scale = 0.4f + 0.6f * s
        } else {
            val s = EaseOut.transform((t - 0.2f) / 0.8f)
            alpha = 1f - s
            reach = 0.25f + 0.75f * s
            scale = 1f + (particle.endScale - 1f) * s
        }
        drawCircle(
            color = HydraColors.Favorite,
            radius = radius * particle.size * scale,
            center = center + Offset(particle.x, particle.y) * (distance * reach),
            alpha = alpha,
        )
    }
}

/**
 * Outline heart toggle that plays the transitions.dev like animation: the heart fills red,
 * dips and springs back, and sprays a burst of dots. The pop and burst follow taps, not
 * [favorite], so a game that loads already favorited stays still. [enabled] false dims the
 * button but keeps it tappable so [onClick] can explain why. With [scrimAlpha] it is the round
 * scrim button used over artwork, like [HydraIconButtonStyle.Scrim], its backdrop faded at draw time.
 */
@Composable
fun HydraFavoriteButton(
    favorite: Boolean,
    contentDescription: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    size: Dp = 40.dp,
    iconSize: Dp = 20.dp,
    scrimAlpha: (() -> Float)? = null,
) {
    val animationsEnabled = rememberAnimationsEnabled()
    val haptics = rememberHydraHaptics()
    val scope = rememberCoroutineScope()
    val color by animateColorAsState(
        targetValue = if (favorite) HydraColors.Favorite else HydraColors.Muted,
        animationSpec = tween(FillMillis, easing = SmoothOut),
        label = "favoriteColor",
    )
    val fill = animateFloatAsState(
        targetValue = if (favorite) 1f else 0f,
        animationSpec = tween(FillMillis, easing = SmoothOut),
        label = "favoriteFill",
    )
    val pop = remember { Animatable(1f) }
    val burst = remember { Animatable(BurstMillis) }
    var particles by remember { mutableStateOf(emptyList<LikeParticle>()) }

    fun like() {
        particles = rollParticles()
        scope.launch {
            burst.snapTo(0f)
            burst.animateTo(BurstMillis, tween(BurstMillis.toInt(), easing = LinearEasing))
        }
        scope.launch {
            // Each keyframe segment gets the springy easing, so the dip and the release both overshoot.
            pop.snapTo(1f)
            pop.animateTo(PopScale, tween(PopMillis * 3 / 10, easing = PopEasing))
            pop.animateTo(1f, tween(PopMillis * 7 / 10, easing = PopEasing))
        }
    }

    fun unlike() {
        scope.launch { burst.snapTo(BurstMillis) }
        scope.launch { pop.snapTo(1f) }
    }

    Box(
        modifier = modifier
            .size(size)
            .alpha(if (enabled) 1f else 0.4f)
            // Drawn outside the Surface, which clips, so the dots can fly past the button's edge.
            .drawWithContent {
                drawContent()
                drawParticles(particles, burst.value)
            },
    ) {
        Surface(
            onClick = {
                if (enabled) haptics.toggle(on = !favorite)
                if (enabled && animationsEnabled) {
                    if (favorite) unlike() else like()
                }
                onClick()
            },
            modifier = Modifier
                .fillMaxSize()
                .semantics { if (!enabled) disabled() },
            shape = if (scrimAlpha != null) RoundedCornerShape(50) else ButtonShape,
            // The scrim is drawn below, so fading it doesn't recompose.
            color = if (scrimAlpha != null) Color.Transparent else HydraColors.SurfaceLow,
            border = if (scrimAlpha != null) null else BorderStroke(1.dp, HydraColors.Border),
        ) {
            Box(
                modifier = if (scrimAlpha != null) {
                    Modifier.fillMaxSize().drawBehind { drawRect(Color(0x990D0D0D), alpha = scrimAlpha()) }
                } else {
                    Modifier
                },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    Modifier.graphicsLayer {
                        scaleX = pop.value
                        scaleY = pop.value
                    },
                ) {
                    Icon(
                        imageVector = HydraIcons.HeartFilled,
                        contentDescription = null,
                        tint = color,
                        modifier = Modifier
                            .size(iconSize)
                            .graphicsLayer { alpha = fill.value },
                    )
                    Icon(
                        imageVector = HydraIcons.Heart,
                        contentDescription = contentDescription,
                        tint = color,
                        modifier = Modifier.size(iconSize),
                    )
                }
            }
        }
    }
}
