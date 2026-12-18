package gg.hydralauncher.mobile.push

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import gg.hydralauncher.mobile.HydraActivity

object PushIntents {
    private const val ACTION_OPEN = "gg.hydralauncher.mobile.action.OPEN_PUSH"
    private const val EXTRA_DATA = "push_data"
    private const val EXTRA_TAG = "push_tag"

    fun contentIntent(context: Context, tag: String, data: Map<String, String>): PendingIntent {
        val intent = Intent(context, HydraActivity::class.java)
            .setAction(ACTION_OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_DATA, Bundle().apply { data.forEach { (key, value) -> putString(key, value) } })
            .putExtra(EXTRA_TAG, tag)
        return PendingIntent.getActivity(
            context,
            tag.hashCode(),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    fun data(intent: Intent?): Map<String, String>? {
        if (intent?.action != ACTION_OPEN) return null
        return runCatching {
            val bundle: Bundle = intent.getBundleExtra(EXTRA_DATA) ?: return null
            bundle.keySet().mapNotNull { key -> bundle.getString(key)?.let { key to it } }.toMap()
        }.getOrNull()
    }

    fun tag(intent: Intent?): String? = intent?.takeIf { it.action == ACTION_OPEN }?.getStringExtra(EXTRA_TAG)
}
