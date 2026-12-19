package gg.hydralauncher.mobile.core.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay

@Stable
class LaunchGuard internal constructor() {
    var pending: Any? by mutableStateOf(null)
        private set

    val busy: Boolean get() = pending != null

    private var leftApp = false

    fun launch(key: Any = Unit, start: () -> Unit) {
        if (pending != null) return
        pending = key
        leftApp = false
        try {
            start()
        } catch (failure: Exception) {
            pending = null
            throw failure
        }
    }

    fun release() {
        pending = null
        leftApp = false
    }

    internal fun onPause() {
        if (pending != null) leftApp = true
    }

    internal fun onResume() {
        if (leftApp) release()
    }

    internal fun releaseIfNeverLeft() {
        if (!leftApp) release()
    }
}

@Composable
fun rememberLaunchGuard(): LaunchGuard {
    val guard = remember { LaunchGuard() }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_PAUSE -> guard.onPause()
                Lifecycle.Event.ON_RESUME -> guard.onResume()
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val pending = guard.pending
    LaunchedEffect(pending) {
        if (pending == null) return@LaunchedEffect
        delay(UNANSWERED_LAUNCH_MS)
        guard.releaseIfNeverLeft()
    }
    return guard
}

private const val UNANSWERED_LAUNCH_MS = 2_000L
