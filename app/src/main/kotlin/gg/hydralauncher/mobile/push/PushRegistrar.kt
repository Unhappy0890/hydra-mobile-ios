package gg.hydralauncher.mobile.push

import android.content.Context
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.installations.FirebaseInstallations
import com.google.firebase.messaging.FirebaseMessaging
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.launch

@Singleton
class PushRegistrar @Inject constructor(
    @ApplicationContext private val context: Context,
    private val push: PushRepository,
    private val preferences: PushPreferences,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val messaging: FirebaseMessaging get() = FirebaseMessaging.getInstance()

    fun start() {
        scope.launch {
            push.availability.filterNotNull().distinctUntilChanged().collectLatest { available ->
                if (available) register() else unregister()
            }
        }
    }

    fun onRegistered(installationId: String) {
        if (push.availability.value == true) scope.launch { retrying { push.register(installationId) } }
    }

    private suspend fun register() {
        retrying {
            messaging.isAutoInitEnabled = true
            messaging.register().awaitResult()
            push.register(FirebaseInstallations.getInstance().id.awaitResult())
        }
        preferences.registered = true
    }

    private suspend fun unregister() {
        NotificationManagerCompat.from(context).cancelAll()
        if (!preferences.registered) return
        try {
            messaging.isAutoInitEnabled = false
            messaging.unregister().awaitResult()
            preferences.registered = false
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            return
        }
    }

    private suspend fun retrying(attempt: suspend () -> Boolean) {
        var backoff = INITIAL_RETRY_MILLIS
        while (true) {
            val done = try {
                attempt()
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
                false
            }
            if (done) return
            delay(backoff)
            backoff = (backoff * 2).coerceAtMost(MAX_RETRY_MILLIS)
        }
    }

    private companion object {
        const val INITIAL_RETRY_MILLIS = 5_000L
        const val MAX_RETRY_MILLIS = 5 * 60_000L
    }
}
