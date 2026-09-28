package gg.hydralauncher.mobile.core.data.network

import kotlin.coroutines.cancellation.CancellationException

/** Like runCatching for optional sections of a page, but never swallows cancellation. */
internal suspend inline fun <T> attempt(block: () -> T): T? = try {
    block()
} catch (cancellation: CancellationException) {
    throw cancellation
} catch (_: Exception) {
    null
}
