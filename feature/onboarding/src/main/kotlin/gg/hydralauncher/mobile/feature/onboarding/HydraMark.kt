package gg.hydralauncher.mobile.feature.onboarding

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import kotlin.math.min

/** The Hydra mark as separate sub-paths, so the splash can trace them one by one. */
internal object HydraMark {
    const val WIDTH = 55f
    const val HEIGHT = 49f

    val paths: List<Path> by lazy {
        HydraIcons.LOGO_PATH.split(" M")
            .mapIndexed { index, part -> if (index == 0) part else "M$part" }
            .map { PathParser().parsePathString(it).toPath() }
    }

    /** Trace start per sub-path (file order): the body first, then horns, upper, lower and bottom heads. */
    val traceDelays = floatArrayOf(550f, 550f, 450f, 450f, 650f, 650f, 150f, 350f, 350f, 280f, 280f)

    const val TRACE_DURATION = 1_300f

    /** Length of the traced dash, in viewport units (the design's stroke-dasharray). */
    const val DASH = 140f

    val TraceColor = Color(0xFF5FE0EA)
    val GlowColor = Color(0xFF3DD6E9)
}

/** Maps the 55×49 viewport onto [bounds], keeping the ratio and centring (like an <img> of hydra.svg). */
private inline fun DrawScope.inMark(bounds: Rect, block: DrawScope.() -> Unit) {
    val scale = min(bounds.width / HydraMark.WIDTH, bounds.height / HydraMark.HEIGHT)
    val dx = bounds.left + (bounds.width - HydraMark.WIDTH * scale) / 2f
    val dy = bounds.top + (bounds.height - HydraMark.HEIGHT * scale) / 2f
    withTransform({
        translate(dx, dy)
        scale(scale, scale, pivot = Offset.Zero)
    }, block)
}

/** Filled mark. The tile and the flying logo both draw through this, so the hand-off is pixel-identical. */
internal fun DrawScope.drawHydraMark(
    bounds: Rect = Rect(Offset.Zero, size),
    color: Color = Color.White,
    alpha: Float = 1f,
) {
    if (alpha <= 0f) return
    inMark(bounds) { HydraMark.paths.forEach { drawPath(it, color, alpha) } }
}

/**
 * Splash draw-in at [time] ms: each sub-path traces its outline (0–55%), fills in
 * while the outline dims (55–80%), then the outline fades out (80–100%).
 */
internal fun DrawScope.drawHydraMarkTrace(time: Float, measure: PathMeasure, segment: Path) {
    inMark(Rect(Offset.Zero, size)) {
        HydraMark.paths.forEachIndexed { index, path ->
            val p = progress(time, HydraMark.traceDelays[index], HydraMark.TRACE_DURATION)
            if (p <= 0f) return@forEachIndexed
            val trace = EaseDraw.transform(progress(p, 0f, 0.55f))
            val fillIn = EaseDraw.transform(progress(p, 0.55f, 0.25f))
            val fadeOut = EaseDraw.transform(progress(p, 0.8f, 0.2f))
            val fill = if (p < 0.55f) 0f else if (p < 0.8f) fillIn else 1f
            val strokeAlpha = when {
                p < 0.55f -> 1f
                p < 0.8f -> lerp(1f, 0.7f, fillIn)
                else -> lerp(0.7f, 0f, fadeOut)
            }
            if (fill > 0f) drawPath(path, Color.White, fill)
            if (strokeAlpha > 0f) {
                measure.setPath(path, false)
                segment.reset()
                measure.getSegment(0f, min(measure.length, HydraMark.DASH * trace), segment, true)
                drawPath(
                    segment,
                    HydraMark.TraceColor,
                    strokeAlpha,
                    style = Stroke(width = 0.5f, join = StrokeJoin.Round),
                )
            }
        }
    }
}

/** Fill-only version of the trace, for the blurred glow behind it. */
internal fun DrawScope.drawHydraMarkTraceFill(time: Float, color: Color) {
    inMark(Rect(Offset.Zero, size)) {
        HydraMark.paths.forEachIndexed { index, path ->
            val p = progress(time, HydraMark.traceDelays[index], HydraMark.TRACE_DURATION)
            val fill = if (p < 0.55f) 0f else if (p < 0.8f) EaseDraw.transform(progress(p, 0.55f, 0.25f)) else 1f
            if (fill > 0f) drawPath(path, color, fill)
        }
    }
}
