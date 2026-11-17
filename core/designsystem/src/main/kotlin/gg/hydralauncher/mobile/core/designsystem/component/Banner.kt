package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import coil3.compose.AsyncImage

@Composable
fun BoxScope.BannerBackground(url: String?, scrim: Brush, imageAlpha: Float = 1f) {
    if (url == null) return
    var loaded by remember(url) { mutableStateOf(false) }
    val shown by animateFloatAsState(if (loaded) 1f else 0f, label = "banner")
    AsyncImage(
        model = url,
        contentDescription = null,
        contentScale = ContentScale.Crop,
        onSuccess = { loaded = true },
        modifier = Modifier
            .matchParentSize()
            .graphicsLayer { alpha = shown * imageAlpha },
    )
    Box(
        Modifier
            .matchParentSize()
            .graphicsLayer { alpha = shown }
            .background(scrim),
    )
}
