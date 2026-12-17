package gg.hydralauncher.mobile.feature.recompilations

import android.util.LruCache
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isUnspecified
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import coil3.compose.AsyncImagePainter
import coil3.compose.LocalPlatformContext
import coil3.compose.rememberAsyncImagePainter
import coil3.request.ImageRequest
import coil3.request.maxBitmapSize
import coil3.size.Size as CoilSize
import coil3.svg.Svg
import coil3.svg.SvgDecoder
import coil3.svg.height
import coil3.svg.width
import com.mikepenz.markdown.model.ImageData
import com.mikepenz.markdown.model.ImageTransformer
import com.mikepenz.markdown.model.ImageWidth
import com.mikepenz.markdown.model.PlaceholderConfig
import kotlin.math.roundToInt

internal object MarkdownImages : ImageTransformer {

    private val loadedSizes = LruCache<String, Size>(LOADED_SIZES_CAPACITY)

    private val FailedSize = Size(1f, 1f)

    private const val LOADED_SIZES_CAPACITY = 256

    private const val MAX_HEIGHT_PX = 4096

    private val NaturalSizeParser = Svg.Parser { source ->
        Svg.Parser.DEFAULT.parse(source).apply {
            val box = viewBox
            if (width <= 0f || height <= 0f) {
                if (box != null) {
                    width("${box.width}")
                    height("${box.height}")
                }
            } else if (box == null) {
                viewBox = Svg.ViewBox(0f, 0f, width, height)
            }
        }
    }

    private val NaturalSizeSvgs = SvgDecoder.Factory(
        parser = NaturalSizeParser,
        density = SvgDecoder.PLATFORM_DENSITY,
        useViewBoundsAsIntrinsicSize = false,
    )

    @Composable
    override fun transform(link: String): ImageData {
        val density = LocalDensity.current.density
        val widthPx = (LocalConfiguration.current.screenWidthDp * density).roundToInt()
        val context = LocalPlatformContext.current
        val request = remember(link, widthPx, context) {
            ImageRequest.Builder(context)
                .data(link)
                .size(CoilSize.ORIGINAL)
                .maxBitmapSize(CoilSize(widthPx, MAX_HEIGHT_PX))
                .decoderFactory(NaturalSizeSvgs)
                .build()
        }
        val painter = rememberAsyncImagePainter(
            model = request,
            transform = { state ->
                if (state !is AsyncImagePainter.State.Success) return@rememberAsyncImagePainter state
                val sized = if (state.result.isSampled) state.painter else DensityScaledPainter(state.painter, density)
                loadedSizes.put(link, sized.intrinsicSize)
                state.copy(painter = sized)
            },
        )
        return ImageData(painter, contentDescription = null)
    }

    @Composable
    override fun intrinsicSize(painter: Painter): Size {
        if (painter !is AsyncImagePainter) return painter.intrinsicSize
        val state by painter.state.collectAsState()
        return when (val current = state) {
            is AsyncImagePainter.State.Success -> current.painter.intrinsicSize
            is AsyncImagePainter.State.Error -> FailedSize
            else -> Size.Unspecified
        }
    }

    override fun placeholderConfig(
        link: String,
        density: Density,
        containerSize: Size,
        imageWidth: ImageWidth,
        imageSize: Size,
        imageSizeChanged: ((link: String, Size) -> Unit)?,
    ): PlaceholderConfig {
        val known = if (imageSize.isUnspecified) loadedSizes.get(link) ?: imageSize else imageSize
        return super.placeholderConfig(link, density, containerSize, imageWidth, known, imageSizeChanged)
    }

    private class DensityScaledPainter(private val image: Painter, density: Float) : Painter() {
        override val intrinsicSize = image.intrinsicSize * density

        override fun DrawScope.onDraw() = with(image) { draw(size) }
    }
}
