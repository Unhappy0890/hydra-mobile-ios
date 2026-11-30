package gg.hydralauncher.mobile.feature.profile

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import gg.hydralauncher.mobile.core.designsystem.component.DrawDialogUnderDisplayCutout
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

internal data class CropSpec(val outputWidth: Int, val outputHeight: Int) {
    val aspect: Float get() = outputWidth.toFloat() / outputHeight

    companion object {
        val Avatar = CropSpec(512, 512)
        val Banner = CropSpec(1600, 400)
    }
}

internal class CroppedImage(val bytes: ByteArray, val mimeType: String)

private const val DECODE_MAX_SIDE = 2048
private const val MAX_ZOOM = 5f
private const val JPEG_QUALITY = 90

internal suspend fun decodeForCrop(bytes: ByteArray): Bitmap? = withContext(Dispatchers.Default) {
    runCatching {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSampleSize(sampleSize(info.size.width, info.size.height))
            }
        } else {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight) }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.orientedBy(exifOrientation(bytes))
        }
    }.getOrNull()
}

private fun sampleSize(width: Int, height: Int): Int {
    var sample = 1
    while (max(width, height) / sample > DECODE_MAX_SIDE) sample *= 2
    return sample
}

private fun exifOrientation(bytes: ByteArray): Int =
    ExifInterface(bytes.inputStream()).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)

private fun Bitmap.orientedBy(orientation: Int): Bitmap {
    val matrix = Matrix()
    when (orientation) {
        ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
        ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
        ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
        ExifInterface.ORIENTATION_TRANSPOSE -> matrix.apply { postRotate(90f) }.postScale(-1f, 1f)
        ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
        ExifInterface.ORIENTATION_TRANSVERSE -> matrix.apply { postRotate(-90f) }.postScale(-1f, 1f)
        ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        else -> return this
    }
    return Bitmap.createBitmap(this, 0, 0, width, height, matrix, true)
}

private suspend fun crop(source: Bitmap, area: Rect, spec: CropSpec): CroppedImage = withContext(Dispatchers.Default) {
    val left = area.left.roundToInt().coerceIn(0, source.width - 1)
    val top = area.top.roundToInt().coerceIn(0, source.height - 1)
    val width = area.width.roundToInt().coerceIn(1, source.width - left)
    val height = area.height.roundToInt().coerceIn(1, source.height - top)
    val region = Bitmap.createBitmap(source, left, top, width, height)
    val scaled = Bitmap.createScaledBitmap(region, spec.outputWidth, spec.outputHeight, true)
    val png = scaled.hasAlpha()
    val out = ByteArrayOutputStream()
    scaled.compress(if (png) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)
    CroppedImage(out.toByteArray(), if (png) "image/png" else "image/jpeg")
}

@Composable
internal fun ImageCropDialog(
    bitmap: Bitmap,
    spec: CropSpec,
    title: String,
    onApply: (CroppedImage) -> Unit,
    onFailed: () -> Unit,
    onDismiss: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var applying by remember { mutableStateOf(false) }
    var cropArea by remember { mutableStateOf<Rect?>(null) }
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        DrawDialogUnderDisplayCutout()
        Column(
            Modifier
                .fillMaxSize()
                .background(HydraColors.Background)
                .statusBarsPadding()
                .navigationBarsPadding(),
        ) {
            Text(
                title,
                style = MaterialTheme.typography.titleMedium,
                color = HydraColors.Muted,
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 16.dp),
            )
            Text(
                stringResource(R.string.profile_crop_hint),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 4.dp),
            )
            CropStage(bitmap, spec, onAreaChange = { cropArea = it }, modifier = Modifier.weight(1f).fillMaxWidth())
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                HydraButton(
                    text = stringResource(R.string.profile_crop_cancel),
                    onClick = onDismiss,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier.weight(1f),
                )
                HydraButton(
                    text = stringResource(R.string.profile_crop_apply),
                    onClick = {
                        val area = cropArea ?: return@HydraButton
                        applying = true
                        scope.launch {
                            val image = try {
                                crop(bitmap, area, spec)
                            } catch (cancellation: CancellationException) {
                                throw cancellation
                            } catch (_: Throwable) {
                                null
                            }
                            if (image != null) onApply(image) else onFailed()
                        }
                    },
                    enabled = !applying && cropArea != null,
                    style = HydraButtonStyle.Primary,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
private fun CropStage(bitmap: Bitmap, spec: CropSpec, onAreaChange: (Rect) -> Unit, modifier: Modifier) {
    val image = remember(bitmap) { bitmap.asImageBitmap() }
    val margin = with(LocalDensity.current) { 24.dp.toPx() }
    BoxWithConstraints(modifier.clipToBounds()) {
        val stageWidth = constraints.maxWidth.toFloat()
        val stageHeight = constraints.maxHeight.toFloat()
        val frameWidth = min(stageWidth - margin * 2, (stageHeight - margin * 2) * spec.aspect)
        val frameHeight = frameWidth / spec.aspect
        val frame = Rect(Offset((stageWidth - frameWidth) / 2, (stageHeight - frameHeight) / 2), Size(frameWidth, frameHeight))
        val minScale = max(frameWidth / bitmap.width, frameHeight / bitmap.height)
        var scale by remember(bitmap, frame) { mutableFloatStateOf(minScale) }
        var offset by remember(bitmap, frame) {
            mutableStateOf(Offset((frameWidth - bitmap.width * minScale) / 2, (frameHeight - bitmap.height * minScale) / 2))
        }
        fun clamped(candidate: Offset, atScale: Float) = Offset(
            candidate.x.coerceIn(min(frameWidth - bitmap.width * atScale, 0f), 0f),
            candidate.y.coerceIn(min(frameHeight - bitmap.height * atScale, 0f), 0f),
        )
        SideEffect { onAreaChange(Rect(Offset(-offset.x / scale, -offset.y / scale), Size(frameWidth / scale, frameHeight / scale))) }
        Box(
            Modifier
                .fillMaxSize()
                .pointerInput(bitmap, frame) {
                    detectTransformGestures { centroid, pan, zoom, _ ->
                        val nextScale = (scale * zoom).coerceIn(minScale, minScale * MAX_ZOOM)
                        val anchor = centroid - frame.topLeft
                        val zoomed = (offset - anchor) * (nextScale / scale) + anchor + pan
                        scale = nextScale
                        offset = clamped(zoomed, nextScale)
                    }
                },
        ) {
            Canvas(Modifier.fillMaxSize()) {
                drawImage(
                    image = image,
                    dstOffset = IntOffset((frame.left + offset.x).roundToInt(), (frame.top + offset.y).roundToInt()),
                    dstSize = IntSize((bitmap.width * scale).roundToInt(), (bitmap.height * scale).roundToInt()),
                )
                val window = Path().apply { addRoundRect(RoundRect(frame, CornerRadius(8.dp.toPx()))) }
                clipPath(window, ClipOp.Difference) { drawRect(Color.Black.copy(alpha = 0.6f)) }
                drawPath(window, Color.White.copy(alpha = 0.8f), style = Stroke(1.dp.toPx()))
            }
        }
    }
}
