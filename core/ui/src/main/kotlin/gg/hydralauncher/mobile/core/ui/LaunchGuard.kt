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

    fun launch(key: Any = Unit, start: () -> Unit) {
        if (pending != null) return
        pending = key
        try {
            start()
        } catch (failure: Exception) {
            pending = null
            throw failure
        }
    }

    fun release() {
        pending = null
    }
}

@Composable
fun rememberLaunchGuard(): LaunchGuard {
    val guard = remember { LaunchGuard() }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) guard.release()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val pending = guard.pending
    LaunchedEffect(pending, lifecycle) {
        if (pending == null) return@LaunchedEffect
        delay(UNANSWERED_LAUNCH_MS)
        if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) guard.release()
    }
    return guard
}

private const val UNANSWERED_LAUNCH_MS = 2_000L
