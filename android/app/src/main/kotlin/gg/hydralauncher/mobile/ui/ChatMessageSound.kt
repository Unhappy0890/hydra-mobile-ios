package gg.hydralauncher.mobile.ui

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.R
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class ChatMessageSound @Inject constructor(@ApplicationContext context: Context) {
    private val pool = SoundPool.Builder()
        .setMaxStreams(1)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
    private val soundId = pool.load(context, R.raw.chat_message, 1)

    fun play() {
        pool.play(soundId, VOLUME, VOLUME, 1, 0, 1f)
    }

    private companion object {
        const val VOLUME = 0.35f
    }
}
