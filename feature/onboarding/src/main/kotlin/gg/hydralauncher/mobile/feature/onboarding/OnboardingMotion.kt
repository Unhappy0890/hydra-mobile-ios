package gg.hydralauncher.mobile.feature.onboarding

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameMillis
import kotlin.math.PI
import kotlin.math.cos

/**
 * Timings of the first-entrance intro, in ms from the moment the splash starts.
 * They mirror the approved design canvas: the splash runs for [SPLASH], then the
 * reveal hands the logo over to step 1 while its art bursts in.
 */
internal object Intro {
    const val SPLASH = 2_300f
    const val REVEAL = 1_100f

    /** Reveal-relative: the flying logo lands on the tile and the tile's own logo takes over. */
    const val LANDING = 800f

    /** Past this every entrance animation of step 1 has finished. */
    const val END = SPLASH + 1_800f
}

internal val EaseOut = CubicBezierEasing(0f, 0f, 0.58f, 1f)
internal val EaseIn = CubicBezierEasing(0.42f, 0f, 1f, 1f)
internal val EaseStandard = CubicBezierEasing(0.25f, 0.1f, 0.25f, 1f)
internal val EaseExpoOut = CubicBezierEasing(0.16f, 1f, 0.3f, 1f)
internal val EasePop = CubicBezierEasing(0.2f, 0.8f, 0.2f, 1f)
internal val EaseFlight = CubicBezierEasing(0.65f, 0f, 0.35f, 1f)
internal val EaseDraw = CubicBezierEasing(0.45f, 0f, 0.25f, 1f)
private val WarpCurve = CubicBezierEasing(0.55f, 0f, 0.9f, 0.4f)
private const val WarpCurveSolvableBelow = 0.9999f
internal val EaseWarp = Easing { fraction ->
    if (fraction < WarpCurveSolvableBelow) WarpCurve.transform(fraction) else fraction
}

/** 0 before [start], 1 after [start] + [duration]. */
internal fun progress(time: Float, start: Float, duration: Float): Float =
    ((time - start) / duration).coerceIn(0f, 1f)

internal fun eased(time: Float, start: Float, duration: Float, easing: Easing): Float =
    easing.transform(progress(time, start, duration))

internal fun lerp(from: Float, to: Float, fraction: Float): Float = from + (to - from) * fraction

/** Gentle up-and-down float, 0 → -[amplitude] → 0 every [period] ms (like an ease-in-out keyframe loop). */
internal fun bob(timeMs: Long, period: Float, phase: Float, amplitude: Float): Float {
    val cycle = ((timeMs + phase) / period).mod(1f)
    return -amplitude * (1f - cos(2f * PI.toFloat() * cycle)) / 2f
}

/** Back-and-forth 0 → 1 → 0 over 2 × [halfPeriod] ms, eased at both ends. */
internal fun pingPong(timeMs: Long, halfPeriod: Float, phase: Float = 0f): Float {
    val cycle = ((timeMs + phase) / (2f * halfPeriod)).mod(1f)
    return (1f - cos(2f * PI.toFloat() * cycle)) / 2f
}

/** Milliseconds since this composable appeared, updated every frame. Stays 0 when [running] is false. */
@Composable
internal fun rememberFrameTime(running: Boolean): State<Long> {
    val time = remember { mutableLongStateOf(0L) }
    if (running) {
        LaunchedEffect(Unit) {
            val start = withFrameMillis { it }
            while (true) withFrameMillis { time.longValue = it - start }
        }
    }
    return time
}
