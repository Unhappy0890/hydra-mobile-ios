package gg.hydralauncher.mobile.core.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import gg.hydralauncher.mobile.core.designsystem.component.DrawDialogUnderDisplayCutout
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Souvenir
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.launch

private const val MAX_ZOOM = 5f
private const val DOUBLE_TAP_ZOOM = 2.5f

/** How far from the end the viewer asks for the next page of souvenirs. */
private const val LOAD_MORE_THRESHOLD = 3

/**
 * Full-screen souvenir pager. The screenshot stays centred on black; pinch or double-tap to
 * zoom, drag to pan while zoomed, swipe between souvenirs at 1×. Every action sits in the top
 * bar (close, counter, like, more); a compact caption at the bottom names the
 * achievement and expands into its description. Tapping the screenshot hides the chrome.
 */
@Composable
fun SouvenirViewer(
    souvenirs: List<Souvenir>,
    initialIndex: Int,
    onDismiss: () -> Unit,
    onLikeClick: ((Souvenir) -> Unit)? = null,
    onReportClick: ((Souvenir) -> Unit)? = null,
    onGameClick: ((gameId: String) -> Unit)? = null,
    onLoadMore: () -> Unit = {},
    onVisibilityClick: ((Souvenir) -> Unit)? = null,
    onDeleteClick: ((Souvenir) -> Unit)? = null,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DrawDialogUnderDisplayCutout()
        val pagerState = rememberPagerState(initialPage = initialIndex.coerceIn(0, (souvenirs.size - 1).coerceAtLeast(0))) { souvenirs.size }
        var chromeVisible by rememberSaveable { mutableStateOf(true) }
        val zoom = remember { ZoomState() }
        val toggleLabel = stringResource(if (chromeVisible) R.string.core_ui_souvenir_hide_details else R.string.core_ui_souvenir_show_details)
        val warnMature = !LocalDisplayPreferences.current.disableMatureContentAlert
        val revealed = remember { mutableStateListOf<String>() }
        val isCovered = { souvenir: Souvenir -> warnMature && souvenir.isAdultOnly && souvenir.id !in revealed }
        var lastUncoveredPage by remember { mutableStateOf<Int?>(null) }
        val scope = rememberCoroutineScope()

        // A new page always opens at 1×; nearing the end asks for more.
        val currentSouvenirs by rememberUpdatedState(souvenirs)
        val currentOnLoadMore by rememberUpdatedState(onLoadMore)
        LaunchedEffect(pagerState) {
            snapshotFlow { pagerState.currentPage }.collect { zoom.reset() }
        }
        LaunchedEffect(pagerState) {
            snapshotFlow { pagerState.currentPage to currentSouvenirs.size }
                .collect { (page, size) -> if (page >= size - LOAD_MORE_THRESHOLD) currentOnLoadMore() }
        }
        val currentIsCovered by rememberUpdatedState(isCovered)
        LaunchedEffect(pagerState) {
            snapshotFlow { pagerState.settledPage to currentSouvenirs.getOrNull(pagerState.settledPage)?.let(currentIsCovered) }
                .collect { (page, covered) -> if (covered == false) lastUncoveredPage = page }
        }

        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            HorizontalPager(
                state = pagerState,
                key = { souvenirs[it].id },
                userScrollEnabled = !zoom.zoomed,
                modifier = Modifier.fillMaxSize(),
            ) { page ->
                val souvenir = souvenirs[page]
                val covered = isCovered(souvenir)
                val current = page == pagerState.currentPage && !covered
                NetworkImage(
                    url = souvenir.screenshotUrl,
                    contentDescription = stringResource(R.string.core_ui_souvenir_screenshot, souvenir.achievementName),
                    contentScale = ContentScale.Fit,
                    placeholderColor = Color.Transparent,
                    modifier = Modifier
                        .fillMaxSize()
                        .then(if (current) Modifier.zoomable(zoom, onTap = { chromeVisible = !chromeVisible }, tapLabel = toggleLabel) else Modifier)
                        .graphicsLayer {
                            if (current) {
                                scaleX = zoom.scale
                                scaleY = zoom.scale
                                translationX = zoom.offset.x
                                translationY = zoom.offset.y
                            }
                        }
                        .matureCover(covered, radius = 24.dp, dim = 0.45f),
                )
            }

            val souvenir = souvenirs.getOrNull(pagerState.currentPage)
            AnimatedVisibility(visible = chromeVisible, enter = fadeIn(), exit = fadeOut()) {
                Column(
                    Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    ViewerTopBar(
                        souvenir = souvenir,
                        position = pagerState.currentPage + 1,
                        count = souvenirs.size,
                        onDismiss = onDismiss,
                        onLikeClick = onLikeClick,
                        onReportClick = onReportClick,
                        onVisibilityClick = onVisibilityClick,
                        onDeleteClick = onDeleteClick,
                    )
                    if (zoom.zoomed) ZoomPill(zoom.scale)
                }
            }

            if (souvenir != null) {
                AnimatedVisibility(
                    visible = chromeVisible,
                    enter = fadeIn(),
                    exit = fadeOut(),
                    modifier = Modifier.align(Alignment.BottomCenter),
                ) {
                    SouvenirCaption(souvenir, onGameClick = onGameClick?.let { open -> { open(souvenir.game.id) } })
                }
            }

            souvenirs.getOrNull(pagerState.settledPage)?.takeIf(isCovered)?.let { pending ->
                MatureContentDialog(
                    title = stringResource(R.string.core_ui_mature_souvenir_title),
                    message = stringResource(
                        R.string.core_ui_mature_souvenir_message,
                        pending.game.title.ifBlank { stringResource(R.string.core_ui_mature_unknown_game) },
                    ),
                    onContinue = { revealed += pending.id },
                    onGoBack = {
                        val back = lastUncoveredPage
                        if (back == null) onDismiss() else scope.launch { pagerState.animateScrollToPage(back) }
                    },
                )
            }
        }
    }
}

@Stable
private class ZoomState {
    var scale by mutableFloatStateOf(1f)
    var offset by mutableStateOf(Offset.Zero)
    val zoomed: Boolean get() = scale > 1.01f

    fun reset() {
        scale = 1f
        offset = Offset.Zero
    }

    /** Keeps the zoomed image covering the frame it sits in. */
    fun set(newScale: Float, newOffset: Offset, frame: IntSize) {
        scale = newScale.coerceIn(1f, MAX_ZOOM)
        val maxX = frame.width * (scale - 1f) / 2f
        val maxY = frame.height * (scale - 1f) / 2f
        offset = if (scale > 1f) Offset(newOffset.x.coerceIn(-maxX, maxX), newOffset.y.coerceIn(-maxY, maxY)) else Offset.Zero
    }
}

/**
 * Two fingers zoom; one finger pans only while zoomed, so at 1× it is left to the pager's swipe.
 * Double-tap zooms towards the finger, or back out.
 */
private fun Modifier.zoomable(zoom: ZoomState, onTap: () -> Unit, tapLabel: String): Modifier = this
    .pointerInput(zoom) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false)
            do {
                val event = awaitPointerEvent()
                val fingers = event.changes.count { it.pressed }
                if (fingers > 1 || zoom.zoomed) {
                    zoom.set(zoom.scale * event.calculateZoom(), zoom.offset + event.calculatePan(), size)
                    event.changes.forEach { if (it.positionChanged()) it.consume() }
                }
            } while (event.changes.any { it.pressed })
        }
    }
    .pointerInput(zoom) {
        detectTapGestures(
            onTap = { onTap() },
            onDoubleTap = { tap ->
                if (zoom.zoomed) {
                    zoom.reset()
                } else {
                    val centre = Offset(size.width / 2f, size.height / 2f)
                    zoom.set(DOUBLE_TAP_ZOOM, (centre - tap) * (DOUBLE_TAP_ZOOM - 1f), size)
                }
            },
        )
    }
    .semantics {
        onClick(label = tapLabel) {
            onTap()
            true
        }
    }

@Composable
private fun ViewerTopBar(
    souvenir: Souvenir?,
    position: Int,
    count: Int,
    onDismiss: () -> Unit,
    onLikeClick: ((Souvenir) -> Unit)?,
    onReportClick: ((Souvenir) -> Unit)?,
    onVisibilityClick: ((Souvenir) -> Unit)?,
    onDeleteClick: ((Souvenir) -> Unit)?,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        HydraIconButton(
            icon = HydraIcons.Close,
            contentDescription = stringResource(R.string.core_ui_close),
            onClick = onDismiss,
            style = HydraIconButtonStyle.Scrim,
            size = 44.dp,
        )
        Text(
            text = if (count > 1) stringResource(R.string.core_ui_souvenir_counter, position, count) else "",
            style = MaterialTheme.typography.labelLarge,
            color = HydraColors.Secondary,
            modifier = Modifier.weight(1f).padding(start = 4.dp),
        )
        if (souvenir == null) return@Row
        if (onLikeClick != null) ViewerLikeButton(souvenir, onClick = { onLikeClick(souvenir) })
        if (onReportClick != null || onVisibilityClick != null || onDeleteClick != null) {
            var menuOpen by remember { mutableStateOf(false) }
            Box {
                HydraIconButton(
                    icon = HydraIcons.MoreVertical,
                    contentDescription = stringResource(R.string.core_ui_souvenir_more),
                    onClick = { menuOpen = true },
                    style = HydraIconButtonStyle.Scrim,
                    size = 44.dp,
                )
                DropdownMenu(
                    expanded = menuOpen,
                    onDismissRequest = { menuOpen = false },
                    containerColor = HydraColors.SurfaceHigh,
                ) {
                    if (onVisibilityClick != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.core_ui_souvenir_visibility), color = HydraColors.Muted) },
                            leadingIcon = { Icon(HydraIcons.Lock, contentDescription = null, tint = HydraColors.Body) },
                            onClick = {
                                menuOpen = false
                                onVisibilityClick(souvenir)
                            },
                        )
                    }
                    if (onDeleteClick != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.core_ui_souvenir_delete), color = HydraColors.ErrorText) },
                            leadingIcon = { Icon(HydraIcons.Trash, contentDescription = null, tint = HydraColors.ErrorText) },
                            onClick = {
                                menuOpen = false
                                onDeleteClick(souvenir)
                            },
                        )
                    }
                    if (onReportClick != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.core_ui_souvenir_report), color = HydraColors.Muted) },
                            leadingIcon = { Icon(HydraIcons.Flag, contentDescription = null, tint = HydraColors.Body) },
                            onClick = {
                                menuOpen = false
                                onReportClick(souvenir)
                            },
                        )
                    }
                }
            }
        }
    }
}

/** Pink pill with the heart and count once liked; a dark one before. */
@Composable
private fun ViewerLikeButton(souvenir: Souvenir, onClick: () -> Unit) {
    val liked = souvenir.likedByMe
    val label = stringResource(if (liked) R.string.core_ui_souvenir_unlike else R.string.core_ui_souvenir_like)
    val likes = pluralStringResource(R.plurals.core_ui_souvenir_likes, souvenir.likes, souvenir.likes)
    Row(
        modifier = Modifier
            .height(44.dp)
            .clip(CircleShape)
            .background(if (liked) HydraColors.Favorite.copy(alpha = 0.18f) else HydraColors.OverlayPill)
            .toggleable(value = liked, role = Role.Switch, onValueChange = { onClick() })
            .semantics(mergeDescendants = true) { contentDescription = "$label, $likes" }
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(
            if (liked) HydraIcons.HeartFilled else HydraIcons.Heart,
            contentDescription = null,
            tint = if (liked) HydraColors.Favorite else HydraColors.Muted,
            modifier = Modifier.size(18.dp),
        )
        Text(souvenir.likes.toString(), style = MaterialTheme.typography.labelLarge, color = if (liked) Color(0xFFFF5C8F) else HydraColors.Muted)
    }
}

@Composable
private fun ZoomPill(scale: Float) {
    val locale = LocalConfiguration.current.locales[0]
    Row(
        modifier = Modifier
            .height(32.dp)
            .background(HydraColors.OverlayPill, CircleShape)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(HydraIcons.Maximize, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(14.dp))
        Text(
            stringResource(R.string.core_ui_souvenir_zoom, String.format(locale, "%.1f", scale)),
            style = MaterialTheme.typography.labelMedium,
            color = HydraColors.Muted,
        )
        Text(stringResource(R.string.core_ui_souvenir_zoom_reset), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
    }
}

/**
 * Achievement icon, name with its Rare or Platinum pill, then game, unlock date and how many
 * other achievements came with it. Tapping expands the description and the link to the game.
 */
@Composable
private fun SouvenirCaption(souvenir: Souvenir, onGameClick: (() -> Unit)?) {
    val locale: Locale = LocalConfiguration.current.locales[0]
    val dates = remember(locale) { DateFormat.getDateInstance(DateFormat.MEDIUM, locale) }
    var expanded by rememberSaveable(souvenir.id) { mutableStateOf(false) }
    val others = if (souvenir.otherAchievements > 0) {
        pluralStringResource(R.plurals.core_ui_souvenir_others, souvenir.otherAchievements, souvenir.otherAchievements)
    } else {
        null
    }
    val subtitle = listOfNotNull(souvenir.game.title, dates.format(Date(souvenir.unlockedAt)), others).joinToString(" · ")
    val iconShape = RoundedCornerShape(6.dp)
    Column(
        Modifier
            .fillMaxWidth()
            .background(Color.Black.copy(alpha = 0.6f))
            .clickable(role = Role.Button, onClickLabel = stringResource(if (expanded) R.string.core_ui_souvenir_hide_details else R.string.core_ui_souvenir_show_details)) {
                expanded = !expanded
            }
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            NetworkImage(
                url = souvenir.achievementIconUrl,
                contentDescription = null,
                modifier = Modifier
                    .size(40.dp)
                    .clip(iconShape)
                    .border(1.dp, HydraColors.Border, iconShape),
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        souvenir.achievementName,
                        style = MaterialTheme.typography.titleSmall,
                        color = HydraColors.Muted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    SouvenirTierPill(souvenir)
                }
                Text(
                    subtitle,
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Normal),
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Icon(
                if (expanded) HydraIcons.ChevronDown else HydraIcons.ChevronUp,
                contentDescription = null,
                tint = HydraColors.Secondary,
                modifier = Modifier.size(18.dp),
            )
        }
        if (expanded) {
            souvenir.achievementDescription?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
            }
            if (onGameClick != null) {
                Row(
                    modifier = Modifier
                        .height(36.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .clickable(role = Role.Button, onClick = onGameClick)
                        .padding(end = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    NetworkImage(souvenir.game.coverUrl, contentDescription = null, modifier = Modifier.size(20.dp).clip(RoundedCornerShape(4.dp)))
                    Text(souvenir.game.title, style = MaterialTheme.typography.labelLarge, color = HydraColors.Muted)
                    Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
                }
            }
        }
    }
}
