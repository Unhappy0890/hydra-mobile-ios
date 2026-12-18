package gg.hydralauncher.mobile.push

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import dagger.hilt.android.AndroidEntryPoint
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import javax.inject.Inject
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

@AndroidEntryPoint
class PushActionReceiver : BroadcastReceiver() {
    @Inject lateinit var notifier: PushNotifier
    @Inject lateinit var friends: FriendsRepository
    @Inject lateinit var session: SessionRepository

    override fun onReceive(context: Context, intent: Intent) {
        val tag = intent.getStringExtra(EXTRA_TAG) ?: return
        when (intent.action) {
            ACTION_DISMISSED -> notifier.refreshSummaries(tag)
            ACTION_ACCEPT, ACTION_DECLINE -> answer(intent, tag, accept = intent.action == ACTION_ACCEPT)
        }
    }

    private fun answer(intent: Intent, tag: String, accept: Boolean) {
        val requestId = intent.getStringExtra(EXTRA_REQUEST_ID) ?: return
        val data = intent.getBundleExtra(EXTRA_DATA)?.let { bundle ->
            bundle.keySet().mapNotNull { key -> bundle.getString(key)?.let { key to it } }.toMap()
        }.orEmpty()
        val pending = goAsync()
        scope.launch {
            try {
                val succeeded = withTimeoutOrNull(ANSWER_TIMEOUT_MILLIS) {
                    session.restored.first { it }
                    if (accept) friends.acceptRequest(requestId) else friends.refuseRequest(requestId)
                } == true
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
        private const val EXTRA_REQUEST_ID = "request_id"
        private const val EXTRA_DATA = "push_data"
        private const val ANSWER_TIMEOUT_MILLIS = 8_000L
        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        fun dismissed(context: Context, tag: String): PendingIntent = broadcast(context, ACTION_DISMISSED, tag) { }

        fun friendRequest(context: Context, tag: String, requestId: String, data: Map<String, String>, accept: Boolean): PendingIntent =
            broadcast(context, if (accept) ACTION_ACCEPT else ACTION_DECLINE, tag) {
                putExtra(EXTRA_REQUEST_ID, requestId)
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
