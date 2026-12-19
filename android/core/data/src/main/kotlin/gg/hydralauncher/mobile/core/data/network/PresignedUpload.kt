package gg.hydralauncher.mobile.core.data.network

import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

internal suspend fun OkHttpClient.putPresigned(url: String, bytes: ByteArray, mimeType: String) = withContext(Dispatchers.IO) {
    val request = Request.Builder().url(url).put(bytes.toRequestBody(mimeType.toMediaType())).build()
    newCall(request).execute().use { response ->
        if (!response.isSuccessful) throw IOException("Upload failed with ${response.code}")
    }
}
