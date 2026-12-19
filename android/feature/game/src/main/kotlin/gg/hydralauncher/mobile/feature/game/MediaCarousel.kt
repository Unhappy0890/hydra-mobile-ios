package gg.hydralauncher.mobile.feature.game

import android.content.pm.ActivityInfo
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.DrawDialogUnderDisplayCutout
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.OverlayPill
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

private val MediaShape = RoundedCornerShape(8.dp)
private val ThumbShape = RoundedCornerShape(4.dp)
private val ThumbWidth = 72.dp
private val ThumbSpacing = 6.dp
private val ThumbStripPadding = 16.dp

/**
 * Trailer-first media pager (desktop gallery-slider order) with a synced
 * thumbnail strip and a full-screen viewer.
 */
@Composable
internal fun MediaCarousel(
    media: List<GameMedia>,
    unmetered: Boolean,
    modifier: Modifier = Modifier,
) {
    val pagerState = rememberPagerState { media.size }
    val scope = rememberCoroutineScope()
    var fullscreenPage by rememberSaveable { mutableStateOf<Int?>(null) }
    val mode = LocalDisplayPreferences.current.autoplayTrailers
    val autoplay = mode == TrailerAutoplay.Always || (mode == TrailerAutoplay.WifiOnly && unmetered)
    var failedTrailers by remember { mutableStateOf(setOf<Int>()) }

    Column(modifier.fillMaxWidth()) {
        HorizontalPager(
            state = pagerState,
            contentPadding = PaddingValues(start = 16.dp, end = 40.dp),
            pageSpacing = 8.dp,
        ) { page ->
            val item = media[page]
            val openLabel = stringResource(R.string.game_media_open)
            Box(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(16f / 9f)
                    .clip(MediaShape)
                    .background(HydraColors.SurfaceLowest)
                    .clickable(role = Role.Button, onClickLabel = openLabel) { fullscreenPage = page },
            ) {
                val playsInline = autoplay && fullscreenPage == null && page == pagerState.settledPage && page !in failedTrailers
                var frameShown by remember(page, playsInline) { mutableStateOf(false) }
                if (item.type == GameMedia.Type.Video && playsInline) {
                    TrailerPlayer(
                        url = item.fullUrl,
                        inline = true,
                        onFirstFrame = { frameShown = true },
                        onError = { failedTrailers = failedTrailers + page },
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                if (!frameShown || item.type != GameMedia.Type.Video || !playsInline) {
                    NetworkImage(
                        url = item.imageUrl,
                        contentDescription = media.titleAt(page),
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                if (item.type == GameMedia.Type.Video && playsInline) {
                    OverlayPill(
                        text = media.titleAt(page),
                        modifier = Modifier.align(Alignment.BottomStart).padding(10.dp),
                    )
                } else if (item.type == GameMedia.Type.Video) {
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(Color(0x40000000)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            Modifier
                                .size(56.dp)
                                .clip(CircleShape)
                                .background(Color(0xB30D0D0D))
                                .border(1.dp, Color(0x33FFFFFF), CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                HydraIcons.Play,
                                contentDescription = stringResource(R.string.game_play_trailer),
                                tint = HydraColors.Muted,
                                modifier = Modifier.size(22.dp),
                            )
                        }
                    }
                    OverlayPill(
                        text = media.titleAt(page),
                        modifier = Modifier.align(Alignment.BottomStart).padding(10.dp),
                    )
                }
                OverlayPill(
                    text = stringResource(R.string.game_media_counter, page + 1, media.size),
                    modifier = Modifier.align(Alignment.TopStart).padding(10.dp),
                )
                HydraIconButton(
                    icon = HydraIcons.Maximize,
                    contentDescription = stringResource(R.string.game_fullscreen),
                    onClick = { fullscreenPage = page },
                    style = HydraIconButtonStyle.Scrim,
                    size = 40.dp,
                    iconSize = 18.dp,
                    modifier = Modifier.align(Alignment.TopEnd).padding(6.dp),
                )
            }
        }

        if (media.size > 1) {
            val stripState = rememberScrollState()
            var stripWidth by remember { mutableIntStateOf(0) }
            val density = LocalDensity.current
            LaunchedEffect(pagerState, stripWidth, density) {
                if (stripWidth == 0) return@LaunchedEffect
                var animate = false
                snapshotFlow { pagerState.currentPage }.collectLatest { page ->
                    val center = with(density) { (ThumbStripPadding + (ThumbWidth + ThumbSpacing) * page + ThumbWidth / 2).toPx() }
                    val target = (center - stripWidth / 2f).roundToInt().coerceIn(0, stripState.maxValue)
                    val animated = animate
                    animate = true
                    if (animated) stripState.animateScrollTo(target) else stripState.scrollTo(target)
                }
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .onSizeChanged { stripWidth = it.width }
                    .horizontalScroll(stripState)
                    .padding(start = ThumbStripPadding, end = ThumbStripPadding, top = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(ThumbSpacing),
            ) {
                val haptics = rememberHydraHaptics()
                media.forEachIndexed { index, item ->
                    val active = pagerState.currentPage == index
                    Box(
                        modifier = Modifier
                            .width(ThumbWidth)
                            .height(48.dp)
                            .clip(ThumbShape)
                            .border(if (active) 2.dp else 1.dp, if (active) HydraColors.Muted else HydraColors.Border, ThumbShape)
                            .semantics { selected = active }
                            .clickable(role = Role.Tab, onClickLabel = media.titleAt(index)) {
                                if (!active) haptics.tap()
                                scope.launch { pagerState.showPage(index) }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        NetworkImage(
                            url = item.thumbnailUrl,
                            contentDescription = media.titleAt(index),
                            modifier = Modifier
                                .fillMaxSize()
                                .alpha(if (active) 1f else 0.35f),
                        )
                        if (item.type == GameMedia.Type.Video) {
                            Icon(HydraIcons.Play, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                        }
                    }
                }
            }
        }
    }

    fullscreenPage?.let { start ->
        FullscreenMedia(media = media, initialPage = start, autoplay = mode != TrailerAutoplay.Off, onDismiss = { fullscreenPage = null })
    }
}

/** The store's title for a trailer or screenshot, or "Trailer" / "Screenshot 2" when it has none. */
@Composable
private fun List<GameMedia>.titleAt(index: Int): String {
    val item = this[index]
    return item.title ?: when (item.type) {
        GameMedia.Type.Video -> stringResource(R.string.game_media_trailer)
        GameMedia.Type.Screenshot -> stringResource(R.string.game_media_screenshot, take(index + 1).count { it.type == item.type })
    }
}

@Composable
private fun FullscreenMedia(
    media: List<GameMedia>,
    initialPage: Int,
    autoplay: Boolean,
    onDismiss: () -> Unit,
) {
    val activity = LocalActivity.current
    DisposableEffect(activity) {
        val previous = activity?.requestedOrientation
        activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        onDispose {
            if (activity != null && previous != null) activity.requestedOrientation = previous
        }
    }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DrawDialogUnderDisplayCutout()
        val pagerState = rememberPagerState(initialPage = initialPage) { media.size }
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            HorizontalPager(state = pagerState, modifier = Modifier.fillMaxSize()) { page ->
                val item = media[page]
                // Only the settled page holds a player, so swiping away stops the trailer.
                if (item.type == GameMedia.Type.Video && page == pagerState.settledPage) {
                    TrailerPlayer(url = item.fullUrl, autoplay = autoplay, modifier = Modifier.fillMaxSize())
                } else {
                    AsyncImage(
                        model = item.imageUrl,
                        contentDescription = media.titleAt(page),
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .safeDrawingPadding()
                    .padding(8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                HydraIconButton(
                    icon = HydraIcons.Close,
                    contentDescription = stringResource(R.string.game_close),
                    onClick = onDismiss,
                    style = HydraIconButtonStyle.Scrim,
                    size = 40.dp,
                )
                Text(
                    text = stringResource(R.string.game_media_counter, pagerState.currentPage + 1, media.size),
                    style = MaterialTheme.typography.titleSmall,
                    color = HydraColors.Muted,
                )
            }
        }
    }
}

private suspend fun PagerState.showPage(index: Int) {
    if (abs(index - currentPage) > 1) scrollToPage(index) else animateScrollToPage(index)
}

/** Videos carry a stream URL in fullUrl; images always come from the thumbnail or full-size still. */
private val GameMedia.imageUrl: String
    get() = if (type == GameMedia.Type.Video) thumbnailUrl else fullUrl
