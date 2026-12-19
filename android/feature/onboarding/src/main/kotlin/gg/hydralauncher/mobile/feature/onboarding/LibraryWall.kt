package gg.hydralauncher.mobile.feature.onboarding

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.core.graphics.createBitmap
import androidx.core.graphics.scale
import coil3.SingletonImageLoader
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.size.Scale
import coil3.toBitmap
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.ui.steamCoverUrls
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val TILE_WIDTH = 92f
private const val TILE_HEIGHT = 138f
private const val TILE_GAP = 10f
private const val TILE_RADIUS = 6f
private const val STEP_X = TILE_WIDTH + TILE_GAP
private const val STEP_Y = TILE_HEIGHT + TILE_GAP
private const val GRID = 8
private const val GRID_LEFT = -403f
private const val GRID_TOP = -587f
private const val SCROLL_MS = 42_000f
private const val PERSPECTIVE = 1_100f
private const val TILT_X = 22f
private const val TILT_Z = -24f
private const val RESIZE_SETTLE_MS = 200L

private class LargeTile(val column: Int, val row: Int)

private val LargeTiles = listOf(LargeTile(0, 0), LargeTile(5, 2), LargeTile(2, 5))

private class WallCover(val game: Game, val large: Boolean) {
    var bitmap by mutableStateOf<Bitmap?>(null)
    val reveal = Animatable(0f)
}

private class Wall(val large: List<WallCover>, private val small: List<WallCover>) {
    val covers = large + small

    private val cells = arrayOfNulls<WallCover>(GRID * GRID)
    private val covered = BooleanArray(GRID * GRID)

    init {
        LargeTiles.forEach { tile ->
            for (row in 0..1) for (column in 0..1) covered[(tile.row + row) * GRID + tile.column + column] = true
        }
        if (small.isNotEmpty()) {
            val stride = if (small.size % 7 == 0) 5 else 7
            covered.indices.filterNot { covered[it] }.forEachIndexed { order, cell ->
                cells[cell] = small[(2 + order * stride) % small.size]
            }
        }
    }

    fun isCovered(column: Int, row: Int) = covered[row * GRID + column]
    fun cover(column: Int, row: Int) = cells[row * GRID + column]
}

private fun wallOf(games: List<Game>, classics: List<Game>): Wall {
    val pool = buildList {
        val rest = classics.iterator()
        games.forEachIndexed { index, game ->
            add(game)
            if (index % 2 == 1 && rest.hasNext()) add(rest.next())
        }
        rest.forEach(::add)
    }
    val large = listOfNotNull(games.getOrNull(0), classics.firstOrNull() ?: games.getOrNull(2), games.getOrNull(1))
    return Wall(
        large = large.takeIf { it.size == LargeTiles.size }.orEmpty().map { WallCover(it, large = true) },
        small = pool.map { WallCover(it, large = false) },
    )
}

@Composable
internal fun LibraryWall(
    games: List<Game>,
    classics: List<Game>,
    clock: FloatState,
    frame: StageFrame,
    alpha: () -> Float,
    zoom: () -> Float,
    modifier: Modifier = Modifier,
) {
    if (!frame.isRoomy) return
    val wall = remember(games, classics) { wallOf(games, classics) }
    val context = LocalContext.current
    val density = LocalDensity.current.density
    val unit = density * frame.scale
    LaunchedEffect(wall, unit) {
        if (wall.covers.any { it.bitmap != null }) delay(RESIZE_SETTLE_MS)
        wall.covers.forEach { cover ->
            launch {
                val bitmap = loadTile(context, cover, unit) ?: return@launch
                cover.bitmap = bitmap
                cover.reveal.animateTo(1f, tween(500, easing = EaseStandard))
            }
        }
    }
    val painter = remember { WallPainter() }
    Box(
        modifier
            .graphicsLayer { this.alpha = alpha() }
            .drawBehind {
                if (alpha() <= 0f) return@drawBehind
                drawIntoCanvas { canvas ->
                    painter.draw(canvas.nativeCanvas, wall, size, frame, unit, zoom(), clock.floatValue)
                }
                drawWallShade(frame)
            },
    )
}

private fun DrawScope.drawWallShade(frame: StageFrame) {
    val background = HydraColors.SurfaceLowest
    drawRect(background, alpha = 0.22f)
    val topFade = frame.barTop + 118.dp.toPx()
    drawRect(
        Brush.verticalGradient(
            0f to background,
            (frame.barTop + 18.dp.toPx()) / topFade to background.copy(alpha = 0.85f),
            1f to background.copy(alpha = 0f),
            endY = topFade,
        ),
        size = Size(size.width, topFade),
    )
    val fadeStart = frame.panelTop - 118.dp.toPx()
    val fadeEnd = frame.panelTop + 18.dp.toPx()
    drawRect(
        Brush.verticalGradient(
            0f to background.copy(alpha = 0f),
            80f / 136f to background.copy(alpha = 0.8f),
            1f to background,
            startY = fadeStart,
            endY = fadeEnd,
        ),
        topLeft = Offset(0f, fadeStart),
        size = Size(size.width, size.height - fadeStart),
    )
}

private class WallPainter {
    private val matrix = Matrix()
    private val inverse = Matrix()
    private val tilt = Matrix()
    private val corners = FloatArray(8)
    private val target = RectF()
    private val surface = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = HydraColors.SurfaceLow.toArgb() }
    private val art = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)

    init {
        val angle = Math.toRadians(TILT_X.toDouble())
        tilt.setValues(
            floatArrayOf(
                1f, 0f, 0f,
                0f, cos(angle).toFloat(), 0f,
                0f, (-sin(angle) / PERSPECTIVE).toFloat(), 1f,
            ),
        )
    }

    fun draw(canvas: Canvas, wall: Wall, size: Size, frame: StageFrame, unit: Float, zoom: Float, time: Float) {
        matrix.setScale(zoom, zoom)
        matrix.postRotate(TILT_Z)
        matrix.postConcat(tilt)
        matrix.postScale(unit, unit)
        matrix.postTranslate(size.width / 2f, frame.centerY)
        if (!matrix.invert(inverse)) return
        val bottom = frame.panelTop + (size.height - frame.panelTop) * 0.1f
        floatArrayOf(0f, 0f, size.width, 0f, 0f, bottom, size.width, bottom).copyInto(corners)
        inverse.mapPoints(corners)
        val left = min(min(corners[0], corners[2]), min(corners[4], corners[6]))
        val right = max(max(corners[0], corners[2]), max(corners[4], corners[6]))
        val top = min(min(corners[1], corners[3]), min(corners[5], corners[7]))
        val end = max(max(corners[1], corners[3]), max(corners[5], corners[7]))

        val originY = GRID_TOP - (time / SCROLL_MS).mod(1f) * GRID * STEP_Y
        val columns = floor((left - GRID_LEFT) / STEP_X).toInt()..floor((right - GRID_LEFT) / STEP_X).toInt()
        val rows = floor((top - originY) / STEP_Y).toInt()..floor((end - originY) / STEP_Y).toInt()

        canvas.save()
        canvas.concat(matrix)
        for (row in rows) {
            for (column in columns) {
                val x = column.mod(GRID)
                val y = row.mod(GRID)
                if (!wall.isCovered(x, y)) drawTile(canvas, wall.cover(x, y), column, row, originY, span = 1)
            }
        }
        LargeTiles.forEachIndexed { index, tile ->
            for (row in (rows.first - 1)..rows.last) {
                if (row.mod(GRID) != tile.row) continue
                for (column in (columns.first - 1)..columns.last) {
                    if (column.mod(GRID) != tile.column) continue
                    drawTile(canvas, wall.large.getOrNull(index), column, row, originY, span = 2)
                }
            }
        }
        canvas.restore()
    }

    private fun drawTile(canvas: Canvas, cover: WallCover?, column: Int, row: Int, originY: Float, span: Int) {
        val x = GRID_LEFT + column * STEP_X
        val y = originY + row * STEP_Y
        target.set(x, y, x + span * STEP_X - TILE_GAP, y + span * STEP_Y - TILE_GAP)
        val bitmap = cover?.bitmap
        val reveal = cover?.reveal?.value ?: 0f
        if (bitmap == null || reveal < 1f) canvas.drawRoundRect(target, TILE_RADIUS, TILE_RADIUS, surface)
        if (bitmap != null) {
            art.alpha = (reveal * 255).roundToInt().coerceIn(0, 255)
            canvas.drawBitmap(bitmap, null, target, art)
        }
    }
}

private suspend fun loadTile(context: Context, cover: WallCover, unit: Float): Bitmap? {
    val span = if (cover.large) 2 else 1
    val width = ceil((span * STEP_X - TILE_GAP) * unit).toInt()
    val height = ceil((span * STEP_Y - TILE_GAP) * unit).toInt()
    val loader = SingletonImageLoader.get(context)
    val urls = with(cover.game) { if (isClassic) listOf(coverUrl) else steamCoverUrls(coverUrl, preferSmall = !cover.large) }
    for (url in urls) {
        val request = ImageRequest.Builder(context).data(url).size(width, height).scale(Scale.FILL).allowHardware(false).build()
        val image = (loader.execute(request) as? SuccessResult)?.image ?: continue
        return withContext(Dispatchers.Default) {
            val source = image.toBitmap()
            val art = if (cover.game.isClassic) classicArt(source, width, height, unit) else source
            roundedTile(art, width, height, TILE_RADIUS * unit)
        }
    }
    return null
}

private fun roundedTile(art: Bitmap, width: Int, height: Int, radius: Float): Bitmap {
    val tile = createBitmap(width, height)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    paint.shader = BitmapShader(art, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
        setLocalMatrix(cropMatrix(art, width.toFloat(), height.toFloat()))
    }
    Canvas(tile).drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), radius, radius, paint)
    tile.setHasMipMap(true)
    tile.prepareToDraw()
    return tile
}

private fun cropMatrix(art: Bitmap, width: Float, height: Float): Matrix {
    val scale = max(width / art.width, height / art.height)
    return Matrix().apply {
        setScale(scale, scale)
        postTranslate((width - art.width * scale) / 2f, (height - art.height * scale) / 2f)
    }
}

private fun classicArt(source: Bitmap, width: Int, height: Int, unit: Float): Bitmap {
    val result = createBitmap(width, height)
    val canvas = Canvas(result)
    val backdrop = cropMatrix(source, width * CLASSIC_BACKDROP_SCALE, height * CLASSIC_BACKDROP_SCALE)
    val blurred = blurred(source, (width / unit / CLASSIC_BLUR_CELL).roundToInt())
    backdrop.preScale(source.width.toFloat() / blurred.width, source.height.toFloat() / blurred.height)
    backdrop.postTranslate(-width * (CLASSIC_BACKDROP_SCALE - 1f) / 2f, -height * (CLASSIC_BACKDROP_SCALE - 1f) / 2f)
    val dim = ColorMatrix().apply {
        setSaturation(CLASSIC_BACKDROP_SATURATION)
        postConcat(ColorMatrix().apply { setScale(CLASSIC_BACKDROP_BRIGHTNESS, CLASSIC_BACKDROP_BRIGHTNESS, CLASSIC_BACKDROP_BRIGHTNESS, 1f) })
    }
    canvas.drawBitmap(blurred, backdrop, Paint(Paint.FILTER_BITMAP_FLAG).apply { colorFilter = ColorMatrixColorFilter(dim) })

    val fit = min(width * CLASSIC_ART_WIDTH / source.width, height * CLASSIC_ART_HEIGHT / source.height)
    val artWidth = source.width * fit
    val artHeight = source.height * fit
    val left = (width - artWidth) / 2f
    val top = (height - artHeight) / 2f
    val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    paint.shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
        setLocalMatrix(
            Matrix().apply {
                setScale(fit, fit)
                postTranslate(left, top)
            },
        )
    }
    val shadow = Paint(Paint.ANTI_ALIAS_FLAG).apply { setShadowLayer(10f * unit, 0f, 8f * unit, HydraColors.Scrim.toArgb()) }
    listOf(shadow, paint).forEach { canvas.drawRoundRect(left, top, left + artWidth, top + artHeight, 2f * unit, 2f * unit, it) }
    return result
}

private fun blurred(source: Bitmap, width: Int): Bitmap {
    var small = source
    while (small.width > width * 2) small = small.scale(small.width / 2, max(1, small.height / 2))
    return small.scale(width, max(1, width * source.height / source.width))
}

private const val CLASSIC_BLUR_CELL = 18f
private const val CLASSIC_BACKDROP_SCALE = 1.24f
private const val CLASSIC_BACKDROP_SATURATION = 1.1f
private const val CLASSIC_BACKDROP_BRIGHTNESS = 0.55f
private const val CLASSIC_ART_WIDTH = 0.7f
private const val CLASSIC_ART_HEIGHT = 0.76f
