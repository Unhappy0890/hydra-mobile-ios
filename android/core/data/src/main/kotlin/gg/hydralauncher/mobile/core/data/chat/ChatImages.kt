package gg.hydralauncher.mobile.core.data.chat

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImageError
import gg.hydralauncher.mobile.core.model.ChatImagePick
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.util.UUID
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The API's image limits, mirrored so a file it would refuse never leaves the device (as on desktop). */
internal object ChatImageLimits {
    const val PER_MESSAGE = 4
    const val STILL_MAX_BYTES = 2L * 1024 * 1024
    const val GIF_MAX_BYTES = 8L * 1024 * 1024
    const val MESSAGE_MAX_BYTES = 16L * 1024 * 1024

    /** Longest side of a still after it's scaled down for sending. */
    const val MAX_SIDE = 1568
}

/** Scales [width] × [height] down so neither side passes [maxSide]. */
internal fun fitWithin(width: Int, height: Int, maxSide: Int): Pair<Int, Int> {
    val scale = min(min(maxSide.toFloat() / width, maxSide.toFloat() / height), 1f)
    return max(1, (width * scale).roundToInt()) to max(1, (height * scale).roundToInt())
}

internal class ChatImageException(val error: ChatImageError) : Exception(error.name)

/** Turns a picked image into one ready to send. */
internal interface ChatImagePreparer {
    /** Throws [ChatImageException] when the image can't be sent. */
    suspend fun prepare(uri: String): ChatDraftImage

    /** Deletes the prepared copy of an image that won't be sent. */
    fun discard(image: ChatDraftImage)

    /** Deletes every prepared copy, on sign-out. */
    fun clear()
}

/**
 * Adds the images at [uris] to a composer already holding [held]: up to four per message, and 16 MB
 * together. The pick says why any were left out, the first reason first.
 */
internal suspend fun ChatImagePreparer.pick(uris: List<String>, held: List<ChatDraftImage>): ChatImagePick {
    val room = max(ChatImageLimits.PER_MESSAGE - held.size, 0)
    var error: ChatImageError? = if (uris.size > room) ChatImageError.TooMany else null
    var total = held.sumOf { it.bytes }
    val added = mutableListOf<ChatDraftImage>()
    for (uri in uris.take(room)) {
        val image = try {
            prepare(uri)
        } catch (failure: ChatImageException) {
            error = error ?: failure.error
            continue
        }
        if (total + image.bytes > ChatImageLimits.MESSAGE_MAX_BYTES) {
            discard(image)
            error = error ?: ChatImageError.TooLarge
            continue
        }
        total += image.bytes
        added += image
    }
    return ChatImagePick(added, error)
}

/**
 * Prepares images like desktop: a still is redrawn upright as a JPEG, at most 1568px on its longest
 * side and 2 MB, which also drops its metadata, location included. A GIF goes as it is, so it stays
 * animated, up to 8 MB. Copies go to the app's cache until they're sent.
 */
@Singleton
internal class AndroidChatImagePreparer @Inject constructor(
    @ApplicationContext private val context: Context,
) : ChatImagePreparer {

    private val directory get() = File(context.cacheDir, "chat-images")

    override suspend fun prepare(uri: String): ChatDraftImage = withContext(Dispatchers.IO) {
        val source = Uri.parse(uri)
        val type = context.contentResolver.getType(source).orEmpty()
        if (!type.startsWith("image/")) throw ChatImageException(ChatImageError.Unsupported)
        try {
            if (type == GIF) prepareGif(source) else prepareStill(source)
        } catch (failure: ChatImageException) {
            throw failure
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (_: Exception) {
            throw ChatImageException(ChatImageError.Unreadable)
        } catch (_: OutOfMemoryError) {
            throw ChatImageException(ChatImageError.Unreadable)
        }
    }

    override fun discard(image: ChatDraftImage) {
        File(image.path).delete()
    }

    override fun clear() {
        directory.deleteRecursively()
    }

    private fun prepareGif(source: Uri): ChatDraftImage {
        val bytes = open(source).use { it.readAtMost(ChatImageLimits.GIF_MAX_BYTES) }
            ?: throw ChatImageException(ChatImageError.GifTooLarge)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw ChatImageException(ChatImageError.Unreadable)
        return save(bytes, GIF, "gif", bounds.outWidth, bounds.outHeight)
    }

    private fun prepareStill(source: Uri): ChatDraftImage {
        val decoded = decodeUpright(source)
        val (width, height) = fitWithin(decoded.width, decoded.height, ChatImageLimits.MAX_SIDE)
        val canvasBitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        // JPEG has no alpha: transparent pixels land on the chat's background.
        Canvas(canvasBitmap).apply {
            drawColor(STILL_BACKGROUND)
            drawBitmap(decoded, null, Rect(0, 0, width, height), Paint(Paint.FILTER_BITMAP_FLAG))
        }
        decoded.recycle()
        try {
            for (quality in JPEG_QUALITIES) {
                val bytes = ByteArrayOutputStream().also { canvasBitmap.compress(Bitmap.CompressFormat.JPEG, quality, it) }.toByteArray()
                if (bytes.size <= ChatImageLimits.STILL_MAX_BYTES) return save(bytes, JPEG, "jpg", width, height)
            }
        } finally {
            canvasBitmap.recycle()
        }
        throw ChatImageException(ChatImageError.TooLarge)
    }

    /** Decodes at most about twice the size it's sent at, turned the way the camera held it. */
    private fun decodeUpright(source: Uri): Bitmap {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // ImageDecoder applies the EXIF orientation itself.
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, source)) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSampleSize(sampleSize(info.size.width, info.size.height))
            }
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        open(source).use { BitmapFactory.decodeStream(it, null, bounds) }
        val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight) }
        val bitmap = open(source).use { BitmapFactory.decodeStream(it, null, options) }
            ?: throw ChatImageException(ChatImageError.Unreadable)
        val degrees = open(source).use { ExifInterface(it).rotationDegrees }
        if (degrees == 0) return bitmap
        val upright = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, Matrix().apply { postRotate(degrees.toFloat()) }, true)
        if (upright !== bitmap) bitmap.recycle()
        return upright
    }

    private fun sampleSize(width: Int, height: Int): Int {
        var sample = 1
        while (max(width, height) / (sample * 2) >= ChatImageLimits.MAX_SIDE) sample *= 2
        return sample
    }

    private fun open(source: Uri): InputStream =
        context.contentResolver.openInputStream(source) ?: throw ChatImageException(ChatImageError.Unreadable)

    private fun save(bytes: ByteArray, contentType: String, extension: String, width: Int, height: Int): ChatDraftImage {
        val id = UUID.randomUUID().toString()
        val file = File(directory.apply { mkdirs() }, "$id.$extension")
        file.writeBytes(bytes)
        return ChatDraftImage(id, file.absolutePath, contentType, width, height, bytes.size.toLong())
    }

    private companion object {
        const val GIF = "image/gif"
        const val JPEG = "image/jpeg"
        const val STILL_BACKGROUND = 0xFF121212.toInt()
        val JPEG_QUALITIES = listOf(85, 75, 65, 50)
    }
}

/** The whole stream, or null once it passes [limit] bytes. */
private fun InputStream.readAtMost(limit: Long): ByteArray? {
    val out = ByteArrayOutputStream()
    val buffer = ByteArray(64 * 1024)
    while (true) {
        val read = read(buffer)
        if (read < 0) return out.toByteArray()
        out.write(buffer, 0, read)
        if (out.size() > limit) return null
    }
}

private val ExifInterface.rotationDegrees: Int
    get() = when (getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
        ExifInterface.ORIENTATION_ROTATE_90 -> 90
        ExifInterface.ORIENTATION_ROTATE_180 -> 180
        ExifInterface.ORIENTATION_ROTATE_270 -> 270
        else -> 0
    }
