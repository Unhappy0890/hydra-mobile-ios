package gg.hydralauncher.mobile.push

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import dagger.hilt.android.AndroidEntryPoint
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import java.util.concurrent.ConcurrentHashMap
import javax.inject.Inject
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

@AndroidEntryPoint
class PushActionReceiver : BroadcastReceiver() {
    @Inject lateinit var notifier: PushNotifier
    @Inject lateinit var friends: FriendsRepository
    @Inject lateinit var push: PushRepository

    override fun onReceive(context: Context, intent: Intent) {
        val tag = intent.getStringExtra(EXTRA_TAG) ?: return
        when (intent.action) {
            ACTION_DISMISSED -> notifier.refreshSummaries(tag)
            ACTION_ACCEPT, ACTION_DECLINE -> answer(intent, tag, accept = intent.action == ACTION_ACCEPT)
        }
    }

    private fun answer(intent: Intent, tag: String, accept: Boolean) {
        val senderId = intent.getStringExtra(EXTRA_SENDER_ID) ?: return
        val data = intent.getBundleExtra(EXTRA_DATA)?.let { bundle ->
            bundle.keySet().mapNotNull { key -> bundle.getString(key)?.let { key to it } }.toMap()
        }.orEmpty()
        val recipientId = data[PushMessage.RECIPIENT_ID] ?: return
        if (!answered.add(tag)) return
        val pending = goAsync()
        val started = SystemClock.elapsedRealtime()
        scope.launch {
            try {
                if (withTimeoutOrNull(SESSION_TIMEOUT_MILLIS) { push.signedInUserId() } != recipientId) {
                    answered.remove(tag)
                    return@launch
                }
                val succeeded = withTimeoutOrNull(ANSWER_DEADLINE_MILLIS - (SystemClock.elapsedRealtime() - started)) {
                    if (accept) friends.acceptRequest(senderId) else friends.refuseRequest(senderId)
                }
                notifier.friendRequestAnswered(tag, data, accept, succeeded)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        private const val ACTION_DISMISSED = "gg.hydralauncher.mobile.action.PUSH_DISMISSED"
        private const val ACTION_ACCEPT = "gg.hydralauncher.mobile.action.ACCEPT_FRIEND_REQUEST"
        private const val ACTION_DECLINE = "gg.hydralauncher.mobile.action.DECLINE_FRIEND_REQUEST"
        private const val EXTRA_TAG = "tag"
        private const val EXTRA_SENDER_ID = "sender_id"
        private const val EXTRA_DATA = "push_data"
        private const val SESSION_TIMEOUT_MILLIS = 3_000L
        private const val ANSWER_DEADLINE_MILLIS = 7_000L
        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        private val answered = ConcurrentHashMap.newKeySet<String>()

        fun dismissed(context: Context, tag: String): PendingIntent = broadcast(context, ACTION_DISMISSED, tag) { }

        fun friendRequest(context: Context, tag: String, senderId: String, data: Map<String, String>, accept: Boolean): PendingIntent =
            broadcast(context, if (accept) ACTION_ACCEPT else ACTION_DECLINE, tag) {
                putExtra(EXTRA_SENDER_ID, senderId)
                putExtra(EXTRA_DATA, Bundle().apply { data.forEach { (key, value) -> putString(key, value) } })
            }

        private fun broadcast(context: Context, action: String, tag: String, extras: Intent.() -> Unit): PendingIntent {
            val intent = Intent(context, PushActionReceiver::class.java)
                .setAction(action)
                .putExtra(EXTRA_TAG, tag)
                .apply(extras)
            return PendingIntent.getBroadcast(
                context,
                "$action:$tag".hashCode(),
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
    }
}
