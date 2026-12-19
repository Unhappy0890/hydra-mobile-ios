package gg.hydralauncher.mobile.feature.game

import android.graphics.BlendMode
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.drawable.AnimatedImageDrawable
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.statusBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import kotlin.math.sqrt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val BookmarkBand = 10.dp
private val BookmarkInset = 36.dp
private val BookmarkShadow = Color(0x8C000000)
private val BookmarkColors = listOf(Color(0xFFF8C802), Color(0xFFFC5812), Color(0xFFFB0026), Color(0xFFC80078), Color(0xFF7300A4))
private val BandEasing = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)

/** Each band of the strip under the collapsed top bar. */
private val StripBand = 1.dp

/** The desktop's `inset 0 -1px 1px rgba(255,255,255,0.25)` along each band's inner edge. */
private val HighlightWidth = 1.5.dp
private val Highlight = Color.White.copy(alpha = 0.25f)

/**
 * How long the tv-effect strip is along a band. The asset is the clip's middle 488x30 px at the
 * desktop's scale (1164 px of video across a 382 px band), so the static is as fine as there.
 */
private val CrtStripWidth = 160.dp

/** The desktop blends the clip in with `overlay` at 0.3. */
private const val CrtAlpha = 0.3f

/** The bands run under the status bar, so its icons get a shade over them. */
private val StatusShade = Color(0x6B000000)
private val StatusShadeBelow = 16.dp

/**
 * The classics bookmark: five rainbow bands across the hero's top-right corner, from the screen's
 * own corner, sliding in one after another (320ms each, 120ms apart). Like the desktop, each band
 * plays tv-effect.mp4 (a CRT switching on, then static, looping) blended in with `overlay`, and
 * has a thin highlight along its inner edge. Android 9 and older get the plain bands.
 */
@Composable
internal fun ClassicsBookmark(played: Boolean, onPlayed: () -> Unit, modifier: Modifier = Modifier) {
    val reveal = remember { BookmarkColors.map { Animatable(if (played) 1f else 0f) } }
    LaunchedEffect(Unit) {
        if (played) return@LaunchedEffect
        coroutineScope {
            reveal.forEachIndexed { index, band ->
                launch {
                    delay(index * 120L)
                    band.animateTo(1f, tween(320, easing = BandEasing))
                }
            }
        }
        onPlayed()
    }
    val crt = rememberCrt()
    val shadeBottom = WindowInsets.statusBars.getTop(LocalDensity.current) + with(LocalDensity.current) { StatusShadeBelow.toPx() }
    Canvas(modifier.clipToBounds()) {
        val t = BookmarkBand.toPx()
        val step = t * sqrt(2f)
        val bands = BookmarkColors.indices.map { index ->
            val reach = BookmarkInset.toPx() + step * index
            val length = (reach + 2 * t) * sqrt(2f)
            val progress = reveal[index].value
            // Odd bands grow from their top-left end, even ones from the right edge.
            val fromStart = index % 2 == 1
            BandSlice(
                start = Offset(size.width - reach - t, -t),
                length = length,
                from = if (fromStart) 0f else length * (1f - progress),
                to = if (fromStart) length * progress else length,
                // The middle of the band's visible stretch, between the top and right edges.
                middle = (reach / 2 + t) * sqrt(2f),
            )
        }
        bands.forEachIndexed { index, band ->
            band.local(this) {
                drawRect(BookmarkShadow, Offset(0f, -t / 2), Size(band.length, t))
                if (band.to > band.from) {
                    drawRect(BookmarkColors[index], Offset(band.from, -t / 2), Size(band.to - band.from, t))
                    val highlight = HighlightWidth.toPx()
                    drawRect(
                        Brush.verticalGradient(listOf(Color.Transparent, Highlight), startY = t / 2 - highlight, endY = t / 2),
                        Offset(band.from, t / 2 - highlight),
                        Size(band.to - band.from, highlight),
                    )
                }
            }
        }
        if (crt != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) drawCrt(crt, bands, t)
        bands.forEach { band ->
            if (band.to <= band.from) return@forEach
            band.local(this) {
                // A vertical fade on screen: along the band's local diagonal.
                val top = (0f - band.start.y) / sqrt(2f)
                val bottom = (shadeBottom - band.start.y) / sqrt(2f)
                drawRect(
                    Brush.linearGradient(listOf(StatusShade, Color.Transparent), Offset(top, top), Offset(bottom, bottom)),
                    Offset(band.from, -t / 2),
                    Size(band.to - band.from, t),
                )
            }
        }
    }
}

/**
 * The bookmark's five bands again, 1dp each across the bottom of the collapsed top bar, so a
 * scrolled classic still reads as one. [fill] is how solid the bar is, read at draw time: once it
 * is solid (and the bookmark has faded with the hero) the bands draw in from alternating ends and
 * play the same tv-effect clip. Scrolling back, they fade with the bar itself, and once the bar is
 * clear they reset, so the next time it turns solid they draw in again.
 */
@Composable
internal fun ClassicsStrip(fill: () -> Float, modifier: Modifier = Modifier) {
    val currentFill by rememberUpdatedState(fill)
    val solid by remember { derivedStateOf { currentFill() >= 1f } }
    val clear by remember { derivedStateOf { currentFill() <= 0f } }
    val reveal = remember { BookmarkColors.map { Animatable(0f) } }
    LaunchedEffect(solid) {
        if (!solid) return@LaunchedEffect
        coroutineScope {
            reveal.forEachIndexed { index, band ->
                launch {
                    // A band cut short by a scroll back carries on from where it was.
                    if (band.value == 0f) delay(index * 120L)
                    band.animateTo(1f, tween(320, easing = BandEasing))
                }
            }
        }
    }
    LaunchedEffect(clear) {
        if (clear) reveal.forEach { it.snapTo(0f) }
    }
    // Draws nothing until a band shows, so the clip only plays while the strip is on screen.
    val crt = rememberCrt()
    Canvas(
        modifier
            .fillMaxWidth()
            .height(StripBand * BookmarkColors.size)
            .graphicsLayer { alpha = currentFill().coerceIn(0f, 1f) },
    ) {
        val t = StripBand.toPx()
        val spans = reveal.map { size.width * it.value }
        spans.forEachIndexed { index, width ->
            if (width <= 0f) return@forEachIndexed
            drawRect(BookmarkColors[index], Offset(stripLeft(index, width), index * t), Size(width, t))
        }
        if (crt != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) drawStripCrt(crt, spans, t)
    }
}

/** Even bands grow from the right edge, odd ones from the left, as in the bookmark. */
private fun DrawScope.stripLeft(index: Int, width: Float): Float = if (index % 2 == 1) 0f else size.width - width

/**
 * The clip across the strip, tiled at the bookmark's scale: each band shows its own fifth of the
 * strip's rows, in one layer blended on with `overlay`.
 */
@RequiresApi(Build.VERSION_CODES.Q)
private fun DrawScope.drawStripCrt(crt: Crt, spans: List<Float>, t: Float) {
    if (spans.none { it > 0f }) return
    val tile = CrtStripWidth.toPx()
    val height = t * spans.size
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        native.saveLayer(0f, 0f, size.width, height, crt.paint)
        spans.forEachIndexed { index, width ->
            if (width <= 0f) return@forEachIndexed
            val left = stripLeft(index, width)
            native.save()
            native.clipRect(left, index * t, left + width, (index + 1) * t)
            var x = 0f
            while (x < size.width) {
                native.save()
                native.translate(x, 0f)
                native.scale(tile / crt.drawable.intrinsicWidth, height / crt.drawable.intrinsicHeight)
                crt.drawable.draw(native)
                native.restore()
                x += tile
            }
            native.restore()
        }
        native.restore()
    }
}

/**
 * One band, in its own coordinates: x runs along it from [start] (down and right), y across it
 * with +y on the side away from the corner. [from] to [to] is the part drawn so far.
 */
private class BandSlice(val start: Offset, val length: Float, val from: Float, val to: Float, val middle: Float) {
    inline fun local(scope: DrawScope, crossinline draw: DrawScope.() -> Unit) {
        scope.withTransform({
            translate(start.x, start.y)
            rotate(45f, Offset.Zero)
        }) { draw() }
    }
}

/** The clip over every drawn band, in one layer blended onto them with `overlay`. */
@RequiresApi(Build.VERSION_CODES.Q)
private fun DrawScope.drawCrt(crt: Crt, bands: List<BandSlice>, t: Float) {
    if (bands.none { it.to > it.from }) return
    val strip = CrtStripWidth.toPx()
    val reach = bands.maxOf { it.length } / sqrt(2f)
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        native.saveLayer((size.width - reach - t).coerceAtLeast(0f), 0f, size.width, reach, crt.paint)
        for (band in bands) {
            if (band.to <= band.from) continue
            native.save()
            native.translate(band.start.x, band.start.y)
            native.rotate(45f)
            native.clipRect(band.from, -t / 2, band.to, t / 2)
            native.translate(band.middle - strip / 2, -t / 2)
            native.scale(strip / crt.drawable.intrinsicWidth, t / crt.drawable.intrinsicHeight)
            // On a hardware canvas the frames advance on the render thread, with no redraw here.
            crt.drawable.draw(native)
            native.restore()
        }
        native.restore()
    }
}

private class Crt(val drawable: AnimatedImageDrawable, val paint: Paint)

/** The looping tv-effect strip, decoded off the main thread; null until then, or before Android 10. */
@Composable
private fun rememberCrt(): Crt? {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
    val resources = LocalContext.current.resources
    val crt by produceState<Crt?>(null) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val drawable = ImageDecoder.decodeDrawable(ImageDecoder.createSource(resources, R.raw.classics_tv_effect))
                (drawable as? AnimatedImageDrawable)?.let { crtOf(it) }
            }.getOrNull()
        }
    }
    DisposableEffect(crt) {
        crt?.drawable?.start()
        onDispose { crt?.drawable?.stop() }
    }
    return crt
}

@RequiresApi(Build.VERSION_CODES.Q)
private fun crtOf(drawable: AnimatedImageDrawable): Crt {
    drawable.repeatCount = AnimatedImageDrawable.REPEAT_INFINITE
    drawable.setBounds(0, 0, drawable.intrinsicWidth, drawable.intrinsicHeight)
    val paint = Paint().apply {
        blendMode = BlendMode.OVERLAY
        alpha = (CrtAlpha * 255).toInt()
    }
    return Crt(drawable, paint)
}
