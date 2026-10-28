package gg.hydralauncher.mobile

import android.app.Application
import coil3.ImageLoader
import coil3.PlatformContext
import coil3.SingletonImageLoader
import coil3.disk.DiskCache
import coil3.disk.directory
import dagger.hilt.android.HiltAndroidApp
import javax.inject.Inject
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

@HiltAndroidApp
class HydraApplication : Application(), SingletonImageLoader.Factory {

    @Inject lateinit var imagePrefetcher: ImagePrefetcher

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    override fun onCreate() {
        super.onCreate()
        imagePrefetcher.start(scope)
    }

    /**
     * Coil keeps every image it downloads on disk and serves it from there even offline. The
     * cache is sized for a large library's covers, heroes and logos (see [ImagePrefetcher]).
     */
    override fun newImageLoader(context: PlatformContext): ImageLoader = ImageLoader.Builder(context)
        .diskCache {
            DiskCache.Builder()
                .directory(context.cacheDir.resolve(IMAGE_CACHE_DIRECTORY))
                .maxSizeBytes(IMAGE_CACHE_BYTES)
                .build()
        }
        .build()

    private companion object {
        /** Coil's default location, so images cached before this loader existed are kept. */
        const val IMAGE_CACHE_DIRECTORY = "image_cache"
        const val IMAGE_CACHE_BYTES = 250L * 1024 * 1024
    }
}
