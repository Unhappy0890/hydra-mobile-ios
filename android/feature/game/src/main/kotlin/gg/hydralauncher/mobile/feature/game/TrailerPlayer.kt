package gg.hydralauncher.mobile.feature.game

import android.graphics.Color
import android.view.ViewGroup
import androidx.annotation.OptIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView

/**
 * Plays a trailer stream (Steam serves HLS, older titles MP4) with the stock
 * Media3 controls. The player lives as long as this composable and pauses
 * while the app is in the background.
 */
@OptIn(UnstableApi::class)
@Composable
internal fun TrailerPlayer(
    url: String,
    modifier: Modifier = Modifier,
    autoplay: Boolean = true,
    inline: Boolean = false,
    onFirstFrame: () -> Unit = {},
    onError: () -> Unit = {},
) {
    val latestOnFirstFrame by rememberUpdatedState(onFirstFrame)
    val latestOnError by rememberUpdatedState(onError)
    val context = LocalContext.current
    val player = remember(url) {
        ExoPlayer.Builder(context).build().apply {
            setMediaItem(MediaItem.fromUri(url))
            if (inline) {
                volume = 0f
                repeatMode = Player.REPEAT_MODE_ONE
            }
            playWhenReady = autoplay
            prepare()
        }
    }

    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(player, lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            when {
                event == Lifecycle.Event.ON_STOP -> player.pause()
                event == Lifecycle.Event.ON_START && inline && autoplay -> player.play()
            }
        }
        val listener = object : Player.Listener {
            override fun onRenderedFirstFrame() = latestOnFirstFrame()

            override fun onPlayerError(error: PlaybackException) = latestOnError()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        player.addListener(listener)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            player.removeListener(listener)
            player.release()
        }
    }

    AndroidView(
        factory = { viewContext ->
            PlayerView(viewContext).apply {
                layoutParams = ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                )
                setShowBuffering(if (inline) PlayerView.SHOW_BUFFERING_NEVER else PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
                if (inline) {
                    useController = false
                    setShutterBackgroundColor(Color.TRANSPARENT)
                }
            }
        },
        update = { it.player = player },
        onRelease = { it.player = null },
        modifier = modifier,
    )
}
