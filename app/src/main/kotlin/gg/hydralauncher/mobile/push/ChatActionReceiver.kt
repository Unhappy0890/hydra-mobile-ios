package gg.hydralauncher.mobile.push

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.RemoteInput
import dagger.hilt.android.AndroidEntryPoint
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import gg.hydralauncher.mobile.core.model.ChatSendResult
import gg.hydralauncher.mobile.core.model.UserSummary
import javax.inject.Inject
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

@AndroidEntryPoint
class ChatActionReceiver : BroadcastReceiver() {
    @Inject lateinit var chat: ChatRepository
    @Inject lateinit var friends: FriendsRepository
    @Inject lateinit var push: PushRepository
    @Inject lateinit var notifications: ChatNotifications

    data class Target(val friendId: String, val displayName: String, val avatarUrl: String?, val recipientId: String, val seq: Int?)

    override fun onReceive(context: Context, intent: Intent) {
        val target = Target(
            friendId = intent.getStringExtra(EXTRA_FRIEND_ID) ?: return,
            displayName = intent.getStringExtra(EXTRA_DISPLAY_NAME).orEmpty(),
            avatarUrl = intent.getStringExtra(EXTRA_AVATAR_URL),
            recipientId = intent.getStringExtra(EXTRA_RECIPIENT_ID) ?: return,
            seq = intent.getIntExtra(EXTRA_SEQ, 0).takeIf { it > 0 },
        )
        val reply = if (intent.action == ACTION_REPLY) {
            RemoteInput.getResultsFromIntent(intent)?.getCharSequence(KEY_REPLY)?.toString()?.trim().orEmpty()
        } else {
            null
        }
        if (reply == null) notifications.cancel(target.friendId)
        val pending = goAsync()
        val work = scope.launch { handle(target, reply) }
        scope.launch {
            withTimeoutOrNull(BROADCAST_MILLIS) { work.join() }
            pending.finish()
        }
    }

    private suspend fun handle(target: Target, reply: String?) {
        val signedIn = withTimeoutOrNull(SIGNED_IN_LOOKUP_MILLIS) { push.signedInUserId() }
        when {
            signedIn != null && signedIn != target.recipientId -> notifications.cancel(target.friendId)
            reply == null -> if (signedIn != null && target.seq != null) chat.markRead(target.friendId, target.seq)
            reply.isEmpty() -> notifications.showReply(target.friendId, text = null, sent = true)
            else -> {
                val sent = signedIn != null && send(target, reply)
                notifications.showReply(target.friendId, reply, sent)
                if (sent && target.seq != null && push.isCurrentUser(target.recipientId)) chat.markRead(target.friendId, target.seq)
            }
        }
    }

    private suspend fun send(target: Target, text: String): Boolean {
        val friend = withTimeoutOrNull(FRIEND_LOOKUP_MILLIS) {
            friends.friends.first { list -> list.any { it.user.id == target.friendId } }
        }?.firstOrNull { it.user.id == target.friendId }?.user
            ?: UserSummary(target.friendId, target.displayName, target.avatarUrl, isCloudSubscriber = false)
        if (!push.isCurrentUser(target.recipientId)) return false
        return chat.send(friend, text, replyToSeq = null) == ChatSendResult.Sent
    }

    companion object {
        const val KEY_REPLY = "gg.hydralauncher.mobile.chat.reply"
        private const val ACTION_REPLY = "gg.hydralauncher.mobile.action.CHAT_REPLY"
        private const val ACTION_MARK_READ = "gg.hydralauncher.mobile.action.CHAT_MARK_READ"
        private const val EXTRA_FRIEND_ID = "friendId"
        private const val EXTRA_DISPLAY_NAME = "displayName"
        private const val EXTRA_AVATAR_URL = "avatarUrl"
        private const val EXTRA_RECIPIENT_ID = "recipientId"
        private const val EXTRA_SEQ = "seq"
        private const val SIGNED_IN_LOOKUP_MILLIS = 2_000L
        private const val FRIEND_LOOKUP_MILLIS = 1_000L
        private const val BROADCAST_MILLIS = 9_000L

        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        fun replyIntent(context: Context, target: Target): PendingIntent = pendingIntent(context, ACTION_REPLY, target, PendingIntent.FLAG_MUTABLE)

        fun markReadIntent(context: Context, target: Target): PendingIntent = pendingIntent(context, ACTION_MARK_READ, target, PendingIntent.FLAG_IMMUTABLE)

        private fun pendingIntent(context: Context, action: String, target: Target, mutability: Int): PendingIntent {
            val intent = Intent(context, ChatActionReceiver::class.java)
                .setAction(action)
                .putExtra(EXTRA_FRIEND_ID, target.friendId)
                .putExtra(EXTRA_DISPLAY_NAME, target.displayName)
                .putExtra(EXTRA_AVATAR_URL, target.avatarUrl)
                .putExtra(EXTRA_RECIPIENT_ID, target.recipientId)
                .putExtra(EXTRA_SEQ, target.seq ?: 0)
            return PendingIntent.getBroadcast(
                context,
                "$action:${target.friendId}".hashCode(),
                intent,
                mutability or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
    }
}
