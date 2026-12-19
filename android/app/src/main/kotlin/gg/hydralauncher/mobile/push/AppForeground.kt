package gg.hydralauncher.mobile.push

import android.app.Activity
import android.app.Application
import android.os.Bundle
import java.util.concurrent.atomic.AtomicInteger
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

@Singleton
class AppForeground @Inject constructor() : Application.ActivityLifecycleCallbacks {
    private val started = AtomicInteger(0)
    private val state = MutableStateFlow(false)

    val foreground: StateFlow<Boolean> = state.asStateFlow()

    val isForeground: Boolean get() = started.get() > 0

    override fun onActivityStarted(activity: Activity) {
        state.value = started.incrementAndGet() > 0
    }

    override fun onActivityStopped(activity: Activity) {
        state.value = started.updateAndGet { (it - 1).coerceAtLeast(0) } > 0
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit

    override fun onActivityResumed(activity: Activity) = Unit

    override fun onActivityPaused(activity: Activity) = Unit

    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit

    override fun onActivityDestroyed(activity: Activity) = Unit
}
