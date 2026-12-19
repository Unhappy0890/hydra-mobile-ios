package gg.hydralauncher.mobile.push

import android.content.Context
import com.google.firebase.FirebaseApp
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
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.launch

@Singleton
class PushRegistrar @Inject constructor(
    @ApplicationContext private val context: Context,
    private val push: PushRepository,
    private val preferences: PushPreferences,
    private val notifier: PushNotifier,
    private val chats: ChatNotifications,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val installationIds = MutableSharedFlow<String>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    private val firebaseConfigured: Boolean get() = FirebaseApp.getApps(context).isNotEmpty()
    private val messaging: FirebaseMessaging get() = FirebaseMessaging.getInstance()

    fun start() {
        if (!firebaseConfigured) return
        chats.start()
        scope.launch {
            push.availability.filterNotNull().distinctUntilChanged().collectLatest { available ->
                if (available) {
                    register()
                    installationIds.collectLatest { installationId -> retrying { push.register(installationId) } }
                } else {
                    unregister()
                }
            }
        }
    }

    fun onRegistered(installationId: String) {
        installationIds.tryEmit(installationId)
    }

    private suspend fun register() {
        retrying {
            messaging.isAutoInitEnabled = true
            messaging.register().awaitResult()
            preferences.registered = true
            push.register(FirebaseInstallations.getInstance().id.awaitResult())
        }
    }

    private suspend fun unregister() {
        notifier.clearAll()
        chats.forgetAll()
        try {
            messaging.isAutoInitEnabled = false
            if (preferences.registered) {
                messaging.unregister().awaitResult()
                preferences.registered = false
            }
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
            backoff = (backoff * RETRY_BACKOFF_MULTIPLIER).coerceAtMost(MAX_RETRY_MILLIS)
        }
    }

    private companion object {
        const val INITIAL_RETRY_MILLIS = 5_000L
        const val MAX_RETRY_MILLIS = 5 * 60_000L
        const val RETRY_BACKOFF_MULTIPLIER = 2
    }
}
