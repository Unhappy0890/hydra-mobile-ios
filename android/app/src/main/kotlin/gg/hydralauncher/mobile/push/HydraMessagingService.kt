package gg.hydralauncher.mobile.push

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import dagger.hilt.android.AndroidEntryPoint
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import javax.inject.Inject
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeoutOrNull

@AndroidEntryPoint
class HydraMessagingService : FirebaseMessagingService() {
    @Inject lateinit var registrar: PushRegistrar
    @Inject lateinit var notifier: PushNotifier
    @Inject lateinit var push: PushRepository
    @Inject lateinit var foreground: AppForeground

    override fun onRegistered(installationId: String) {
        registrar.onRegistered(installationId)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        if (foreground.isForeground) return
        val recipientId = message.data[PushMessage.RECIPIENT_ID] ?: return
        runBlocking {
            withTimeoutOrNull(RENDER_TIMEOUT_MILLIS) {
                if (push.signedInUserId() == recipientId) notifier.show(message.data, recipientId)
            }
        }
    }

    private companion object {
        const val RENDER_TIMEOUT_MILLIS = 8_000L
    }
}
