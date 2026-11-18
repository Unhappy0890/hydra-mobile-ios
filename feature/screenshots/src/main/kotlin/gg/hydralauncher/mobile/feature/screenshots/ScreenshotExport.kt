package gg.hydralauncher.mobile.feature.screenshots

import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal val canSaveToGallery: Boolean get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

private class ScreenshotFile(val bytes: ByteArray, val mimeType: String, val extension: String)

private const val CONNECT_TIMEOUT_MS = 15_000
private const val READ_TIMEOUT_MS = 30_000
private const val MAX_IMAGE_BYTES = 32 * 1024 * 1024
private const val SHARED_FILE_MAX_AGE_MS = 24L * 60 * 60 * 1000

private suspend fun download(url: String): ScreenshotFile = withContext(Dispatchers.IO) {
    val connection = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout = CONNECT_TIMEOUT_MS
        readTimeout = READ_TIMEOUT_MS
    }
    val bytes = try {
        check(connection.responseCode in 200..299)
        connection.inputStream.use { input ->
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                out.write(buffer, 0, count)
                check(out.size() <= MAX_IMAGE_BYTES)
            }
            out.toByteArray()
        }
    } finally {
        connection.disconnect()
    }
    when {
        bytes.size > 3 && bytes[0] == 0x89.toByte() && bytes[1] == 'P'.code.toByte() -> ScreenshotFile(bytes, "image/png", "png")
        bytes.size > 11 && String(bytes, 8, 4, Charsets.US_ASCII) == "WEBP" -> ScreenshotFile(bytes, "image/webp", "webp")
        else -> ScreenshotFile(bytes, "image/jpeg", "jpg")
    }
}

internal suspend fun shareScreenshot(context: Context, url: String, id: String, chooserTitle: String) {
    val file = download(url)
    val uri = withContext(Dispatchers.IO) {
        val folder = File(context.cacheDir, "shared").apply { mkdirs() }
        val cutoff = System.currentTimeMillis() - SHARED_FILE_MAX_AGE_MS
        folder.listFiles()?.filter { it.lastModified() < cutoff }?.forEach { it.delete() }
        val target = File(folder, "screenshot-$id.${file.extension}").apply { writeBytes(file.bytes) }
        FileProvider.getUriForFile(context, "${context.packageName}.files", target)
    }
    val send = Intent(Intent.ACTION_SEND).apply {
        type = file.mimeType
        putExtra(Intent.EXTRA_STREAM, uri)
        clipData = ClipData.newRawUri(null, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(send, chooserTitle).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}

internal suspend fun saveScreenshotToGallery(context: Context, url: String, id: String) {
    check(canSaveToGallery)
    val file = download(url)
    withContext(Dispatchers.IO) {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "hydra-$id.${file.extension}")
            put(MediaStore.Images.Media.MIME_TYPE, file.mimeType)
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Hydra")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
        try {
            checkNotNull(resolver.openOutputStream(uri)).use { it.write(file.bytes) }
            resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        } catch (failure: Exception) {
            resolver.delete(uri, null, null)
            throw failure
        }
    }
}
