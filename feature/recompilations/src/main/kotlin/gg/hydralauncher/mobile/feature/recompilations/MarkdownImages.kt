package gg.hydralauncher.mobile.feature.recompilations

import android.util.LruCache
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isUnspecified
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImagePainter
import coil3.compose.LocalPlatformContext
import coil3.compose.rememberAsyncImagePainter
import coil3.request.ImageRequest
import coil3.size.Dimension
import com.mikepenz.markdown.model.ImageData
import com.mikepenz.markdown.model.ImageTransformer
import com.mikepenz.markdown.model.ImageWidth
import com.mikepenz.markdown.model.PlaceholderConfig

internal object MarkdownImages : ImageTransformer {

    private val loadedSizes = LruCache<String, Size>(LOADED_SIZES_CAPACITY)

    private val FailedSize = Size(1f, 1f)

    private const val LOADED_SIZES_CAPACITY = 256

    @Composable
    override fun transform(link: String): ImageData {
        val widthPx = with(LocalDensity.current) { LocalConfiguration.current.screenWidthDp.dp.roundToPx() }
        val context = LocalPlatformContext.current
        val request = remember(link, widthPx, context) {
            ImageRequest.Builder(context)
                .data(link)
                .size(coil3.size.Size(Dimension(widthPx), Dimension.Undefined))
                .listener(onSuccess = { _, result -> loadedSizes.put(link, Size(result.image.width.toFloat(), result.image.height.toFloat())) })
                .build()
        }
        return ImageData(rememberAsyncImagePainter(request), contentDescription = null)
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
}
