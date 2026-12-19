package gg.hydralauncher.mobile.feature.onboarding

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.runtime.Composable
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.withFrameMillis

internal object Splash {
    const val TUNNEL_START = 500f
    const val TUNNEL_FADE = 800f
    const val END = 3_300f
    const val GONE = END + TUNNEL_FADE
}

internal val EaseStage = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
internal val EaseStandard = CubicBezierEasing(0.25f, 0.1f, 0.25f, 1f)
internal val EaseInOut = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)
internal val EaseOut = CubicBezierEasing(0f, 0f, 0.58f, 1f)

internal fun progress(time: Float, start: Float, duration: Float): Float =
    ((time - start) / duration).coerceIn(0f, 1f)

internal fun eased(time: Float, start: Float, duration: Float, easing: Easing): Float =
    easing.transform(progress(time, start, duration)).coerceIn(0f, 1f)

internal fun lerp(from: Float, to: Float, fraction: Float): Float = from + (to - from) * fraction

internal class Track(private val easing: Easing, private vararg val stops: Pair<Float, Float>) {
    fun at(progress: Float): Float {
        val next = stops.indexOfFirst { it.first > progress }
        if (next < 0) return stops.last().second
        if (next == 0) return stops.first().second
        val (start, from) = stops[next - 1]
        val (end, to) = stops[next]
        return lerp(from, to, eased(progress, start, end - start, easing))
    }
}

private const val MAX_FRAME_MS = 50f

@Composable
internal fun rememberStageClock(animations: Boolean, running: Boolean): FloatState {
    val clock = rememberSaveable { mutableFloatStateOf(if (animations) 0f else Splash.GONE) }
    LaunchedEffect(animations, running) {
        if (!animations) clock.floatValue = clock.floatValue.coerceAtLeast(Splash.GONE)
        if (!animations || !running) return@LaunchedEffect
        var last = withFrameMillis { it }
        while (true) {
            withFrameMillis { now ->
                clock.floatValue += (now - last).toFloat().coerceAtMost(MAX_FRAME_MS)
                last = now
            }
        }
    }
    return clock
}
