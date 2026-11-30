package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.R
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import kotlin.math.abs
import kotlinx.coroutines.launch

private const val MAX_ZOOM = 5f
private const val DOUBLE_TAP_ZOOM = 2.5f
private const val DISMISS_DRAG_PX = 280f

/**
 * Full-screen image viewer (desktop: FullscreenMediaModal). Pinch or double-tap to zoom,
 * drag to pan while zoomed, swipe down (or back / ✕) to close.
 */
@Composable
fun FullscreenImageViewer(
    url: String,
    contentDescription: String?,
    onDismiss: () -> Unit,
    closeLabel: String = stringResource(R.string.designsystem_close),
    cacheKey: String? = null,
) {
    val model = rememberImageModel(url, cacheKey)
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DrawDialogUnderDisplayCutout()
        val scope = rememberCoroutineScope()
        var scale by remember { mutableFloatStateOf(1f) }
        var offset by remember { mutableStateOf(Offset.Zero) }
        val dismissDrag = remember { Animatable(0f) }
        val backdropAlpha = 1f - (abs(dismissDrag.value) / (DISMISS_DRAG_PX * 2.5f)).coerceIn(0f, 0.7f)

        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = backdropAlpha)),
        ) {
            AsyncImage(
                model = model,
                contentDescription = contentDescription,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .fillMaxSize()
                    .pointerInput(Unit) {
                        detectTransformGestures { _, pan, zoom, _ ->
                            scale = (scale * zoom).coerceIn(1f, MAX_ZOOM)
                            offset = if (scale > 1f) offset + pan else Offset.Zero
                        }
                    }
                    .pointerInput(Unit) {
                        detectTapGestures(
                            onDoubleTap = { tap ->
                                if (scale > 1f) {
                                    scale = 1f
                                    offset = Offset.Zero
                                } else {
                                    scale = DOUBLE_TAP_ZOOM
                                    // Zoom towards the tapped point.
                                    offset = (Offset(size.width / 2f, size.height / 2f) - tap) * (DOUBLE_TAP_ZOOM - 1f)
                                }
                            },
                        )
                    }
                    .pointerInput(Unit) {
                        detectVerticalDragGestures(
                            onVerticalDrag = { change, amount ->
                                if (scale == 1f) {
                                    change.consume()
                                    scope.launch { dismissDrag.snapTo(dismissDrag.value + amount) }
                                }
                            },
                            onDragEnd = {
                                if (abs(dismissDrag.value) > DISMISS_DRAG_PX) {
                                    onDismiss()
                                } else {
                                    scope.launch { dismissDrag.animateTo(0f) }
                                }
                            },
                        )
                    }
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                        translationX = offset.x
                        translationY = offset.y + dismissDrag.value
                    },
            )
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = closeLabel,
                onClick = onDismiss,
                style = HydraIconButtonStyle.Scrim,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .statusBarsPadding()
                    .padding(12.dp),
            )
        }
    }
}
