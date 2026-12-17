package gg.hydralauncher.mobile.feature.game

import android.os.Build
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import coil3.compose.AsyncImagePainter
import coil3.compose.LocalPlatformContext
import coil3.compose.rememberAsyncImagePainter
import coil3.request.ImageRequest
import gg.hydralauncher.mobile.core.designsystem.component.DrawDialogUnderDisplayCutout
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.ui.classicsBadgeLabel
import gg.hydralauncher.mobile.core.ui.rememberDeviceTilt
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/** How far the card turns at the edge of a drag, either way. */
private const val MaxTiltDegrees = 16f

/** The card's size on the stage, as a share of the screen; the art's own ratio decides which one binds. */
private const val CardWidthShare = 0.78f
private const val CardHeightShare = 0.6f

/** Where the light rests when nothing touches the card: up and to the left, like a room's. */
private val RestLight = Offset(0.3f, 0.18f)

/** How much the phone's own tilt turns the card and moves the light, next to a drag's. */
private const val GyroShare = 0.6f

/** The art is loaded at most this big on its long side: sharp at the stage's size, without waiting for a draw to size it. */
private const val CoverArtPx = 1400

private val CardCorner = 8.dp
private val CardShadow = 24.dp
private val FlingVelocity = 900.dp
private val CoverBackColor = Color(0xFF0D0D0D)
private val OpenSpring = spring<Float>(dampingRatio = 0.8f, stiffness = 240f)
private val FlipSpring = spring<Float>(dampingRatio = 0.7f, stiffness = 150f)
private val SettleSpring = spring(dampingRatio = 0.45f, stiffness = 180f, visibilityThreshold = Offset(0.001f, 0.001f))
private val FollowSpring = spring(stiffness = Spring.StiffnessMedium, visibilityThreshold = Offset(0.001f, 0.001f))
private val CloseEasing = CubicBezierEasing(0.3f, 0f, 0.8f, 0.15f)

/**
 * A classic's cover, lifted out of the hero like a card in your hand. Dragging tilts it toward
 * the finger and the light follows (the phone's tilt does too); a tap or a sideways flick turns
 * it over to the back: screenshots, the blurb, the age rating and a barcode. It flies out of
 * [origin], the hero art's bounds on screen, and lands back there on close.
 * [onSourceHiddenChange] tells the hero to hide its own art while the card is out, so there's
 * only ever one.
 */
@Composable
internal fun ClassicsCoverViewer(
    game: Game,
    screenshots: List<String>,
    origin: Rect?,
    onSourceHiddenChange: (Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val animate = rememberAnimationsEnabled()
    val haptics = rememberHydraHaptics()
    val scope = rememberCoroutineScope()
    val open = remember { Animatable(0f) }
    val flip = remember { Animatable(0f) }
    val tilt = remember { Animatable(Offset.Zero, Offset.VectorConverter) }
    val light = remember { Animatable(RestLight, Offset.VectorConverter) }
    var closing by remember { mutableStateOf(false) }
    var touched by rememberSaveable { mutableStateOf(false) }
    val gyro = rememberDeviceTilt(enabled = animate && !closing)
    val currentDismiss by rememberUpdatedState(onDismiss)
    val currentHidden by rememberUpdatedState(onSourceHiddenChange)
    val accent = rememberArtworkAccent(game.coverUrl)

    val context = LocalPlatformContext.current
    val request = remember(game.coverUrl, context) { ImageRequest.Builder(context).data(game.coverUrl).size(CoverArtPx).build() }
    val painter = rememberAsyncImagePainter(request)
    val painterState by painter.state.collectAsState()
    val ratio = (painterState as? AsyncImagePainter.State.Success)?.painter?.intrinsicSize
        ?.takeIf { it.isSpecified && it.width > 0f && it.height > 0f }
        ?.let { it.width / it.height }
    // Without the art there's nothing to hold: leave before the invisible stage blocks the page.
    val failed = painterState is AsyncImagePainter.State.Error
    LaunchedEffect(failed) { if (failed) currentDismiss() }

    fun close() {
        if (closing) return
        closing = true
        scope.launch {
            // Lands face up, the way it left.
            launch { flip.animateTo((flip.value / 360f).roundToInt() * 360f, tween(if (animate) 340 else 0)) }
            launch { tilt.animateTo(Offset.Zero, tween(if (animate) 300 else 0)) }
            // The lift stops once closing starts, but if anything still pre-empts this animation
            // the viewer must leave anyway; only a real cancellation (the page going) stops it.
            runCatching { if (animate && origin != null) open.animateTo(0f, tween(340, easing = CloseEasing)) else open.snapTo(0f) }
            ensureActive()
            currentHidden(false)
            withFrameNanos {}
            currentDismiss()
        }
    }

    fun turnOver(direction: Float) {
        touched = true
        haptics.tick()
        val target = ((flip.targetValue / 180f).roundToInt() + if (direction < 0f) -1 else 1) * 180f
        scope.launch { if (animate) flip.animateTo(target, FlipSpring) else flip.snapTo(target) }
    }

    // Once the art is in, draw a frame of it over the hero's, hide the hero's and lift off; never
    // once closing has started, which also cancels a lift under way.
    LaunchedEffect(ratio != null, closing) {
        if (ratio == null || closing) return@LaunchedEffect
        withFrameNanos {}
        currentHidden(true)
        if (animate) open.animateTo(1f, OpenSpring) else open.snapTo(1f)
    }
    // The hero's art comes back if the viewer leaves some other way (the page goes away).
    DisposableEffect(Unit) { onDispose { currentHidden(false) } }

    Dialog(
        onDismissRequest = ::close,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DrawDialogUnderDisplayCutout()
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        DisposableEffect(window) {
            // The stage fades in itself, over the page, so the window neither dims nor animates.
            window?.setDimAmount(0f)
            window?.setWindowAnimations(0)
            onDispose {}
        }
        var rootOnScreen by remember { mutableStateOf(Offset.Zero) }
        BoxWithConstraints(
            Modifier
                .fillMaxSize()
                .onGloballyPositioned { rootOnScreen = it.localToScreen(Offset.Zero) },
        ) {
            val density = LocalDensity.current
            val stageWidth = constraints.maxWidth.toFloat()
            val stageHeight = constraints.maxHeight.toFloat()

            CoverBackdrop(
                url = game.coverUrl,
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer { alpha = open.value.coerceIn(0f, 1f) }
                    .pointerInput(Unit) { detectTapGestures { close() } },
            )

            if (ratio != null) {
                val cardWidth = min(stageWidth * CardWidthShare, stageHeight * CardHeightShare * ratio)
                val cardHeight = cardWidth / ratio
                val cardLeft = (stageWidth - cardWidth) / 2f
                val cardTop = (stageHeight - cardHeight) / 2f - stageHeight * 0.02f
                val cardCenter = Offset(cardLeft + cardWidth / 2f, cardTop + cardHeight / 2f)
                // The hero's art box fits the art inside it, centred, as ClassicsArt draws it.
                val start = origin?.let { box ->
                    val fitted = if (ratio > box.width / box.height) Size(box.width, box.width / ratio) else Size(box.height * ratio, box.height)
                    Rect(box.center - rootOnScreen - Offset(fitted.width / 2f, fitted.height / 2f), fitted)
                }

                val combinedTilt = {
                    val g = gyro.value
                    Offset((tilt.value.x + g.x * GyroShare).coerceIn(-1f, 1f), (tilt.value.y - g.y * GyroShare).coerceIn(-1f, 1f))
                }
                val lift = { sin(open.value.coerceIn(0f, 1f) * PI.toFloat()) }
                val flipRadians = { flip.value * PI.toFloat() / 180f }
                // A drag tilts the card toward the finger whichever face is up.
                val turnY = { flip.value + combinedTilt().x * MaxTiltDegrees * cos(flipRadians()) - lift() * 10f }
                val frontUp = { cos(turnY() * PI.toFloat() / 180f) >= 0f }
                val coverLight = remember {
                    CoverLight(
                        at = {
                            val g = gyro.value
                            Offset(light.value.x + g.x * 0.3f, light.value.y - g.y * 0.3f)
                        },
                        strength = {
                            val turned = min(1f, combinedTilt().getDistance() * 1.4f) + abs(sin(flipRadians())) * 0.4f
                            open.value.coerceIn(0f, 1f) * (0.4f + 0.6f * min(1f, turned))
                        },
                    )
                }
                val backUp by remember { derivedStateOf { cos(flip.targetValue * PI / 180.0) < 0.0 } }
                val flipLabel = stringResource(R.string.game_cover_flip)
                val description = stringResource(if (backUp) R.string.game_cover_back else R.string.game_cover_front, game.title)
                val flingPx = with(density) { FlingVelocity.toPx() }

                Box(
                    Modifier
                        .offset { IntOffset(cardLeft.roundToInt(), cardTop.roundToInt()) }
                        .size(with(density) { cardWidth.toDp() }, with(density) { cardHeight.toDp() })
                        .semantics {
                            role = Role.Button
                            contentDescription = description
                            onClick(label = flipLabel) {
                                turnOver(1f)
                                true
                            }
                        }
                        .pointerInput(animate) {
                            awaitEachGesture {
                                val down = awaitFirstDown()
                                touched = true
                                val velocity = VelocityTracker()
                                velocity.addPosition(down.uptimeMillis, down.position)
                                val aim = { position: Offset ->
                                    val at = Offset(position.x / size.width, position.y / size.height)
                                    val target = Offset((at.x * 2f - 1f).coerceIn(-1f, 1f), (at.y * 2f - 1f).coerceIn(-1f, 1f))
                                    scope.launch { if (animate) tilt.animateTo(target, FollowSpring) else tilt.snapTo(target) }
                                    scope.launch { if (animate) light.animateTo(at, FollowSpring) else light.snapTo(at) }
                                }
                                aim(down.position)
                                var moved = false
                                while (true) {
                                    val event = awaitPointerEvent()
                                    val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                    velocity.addPosition(change.uptimeMillis, change.position)
                                    if (!change.pressed) break
                                    if ((change.position - down.position).getDistance() > viewConfiguration.touchSlop) moved = true
                                    aim(change.position)
                                    change.consume()
                                }
                                val fling = velocity.calculateVelocity()
                                when {
                                    !moved -> turnOver(1f)
                                    abs(fling.x) > flingPx && abs(fling.x) > abs(fling.y) -> turnOver(fling.x)
                                }
                                scope.launch { if (animate) tilt.animateTo(Offset.Zero, SettleSpring) else tilt.snapTo(Offset.Zero) }
                                scope.launch { if (animate) light.animateTo(RestLight, SettleSpring) else light.snapTo(RestLight) }
                            }
                        },
                ) {
                    val shape = RoundedCornerShape(CardCorner)
                    Box(
                        Modifier
                            .fillMaxSize()
                            .graphicsLayer {
                                val p = open.value
                                if (start != null) {
                                    val scale = lerp(start.width / cardWidth, 1f, p)
                                    scaleX = scale
                                    scaleY = scale
                                    translationX = lerp(start.center.x - cardCenter.x, 0f, p)
                                    translationY = lerp(start.center.y - cardCenter.y, 0f, p)
                                } else {
                                    val scale = lerp(0.9f, 1f, p)
                                    scaleX = scale
                                    scaleY = scale
                                    alpha = p.coerceIn(0f, 1f)
                                }
                                rotationY = turnY()
                                rotationX = -combinedTilt().y * MaxTiltDegrees + lift() * 12f
                                cameraDistance = 12f * density.density
                                shadowElevation = CardShadow.toPx() * p.coerceIn(0f, 1f)
                                this.shape = shape
                                clip = true
                            },
                    ) {
                        Box(
                            Modifier
                                .fillMaxSize()
                                .graphicsLayer { alpha = if (frontUp()) 1f else 0f }
                                .coverLight(coverLight)
                                .clearAndSetSemantics {},
                        ) {
                            Image(painter, contentDescription = null, contentScale = ContentScale.FillBounds, modifier = Modifier.fillMaxSize())
                        }
                        Box(
                            Modifier
                                .fillMaxSize()
                                .graphicsLayer {
                                    // Drawn turned, so it reads the right way round once the card is.
                                    rotationY = 180f
                                    alpha = if (frontUp()) 0f else 1f
                                }
                                .coverLight(coverLight)
                                .clearAndSetSemantics {},
                        ) {
                            CoverBack(game, screenshots, accent)
                        }
                        Box(Modifier.fillMaxSize().border(1.dp, Color.White.copy(alpha = 0.1f), shape))
                    }
                }
            }

            // Where the page's back button was, so the way out stays under the same thumb.
            Box(
                Modifier
                    .align(Alignment.TopStart)
                    .statusBarsPadding()
                    .padding(HydraTopBar.ButtonPadding)
                    .graphicsLayer { alpha = open.value.coerceIn(0f, 1f) },
            ) {
                HydraTopBarButton(
                    icon = HydraIcons.Close,
                    contentDescription = stringResource(R.string.game_cover_close),
                    onClick = ::close,
                    style = HydraIconButtonStyle.Scrim,
                )
            }
            val hint by animateFloatAsState(if (touched) 0f else 1f, tween(400), label = "hint")
            Text(
                stringResource(R.string.game_cover_hint),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(bottom = 32.dp)
                    .graphicsLayer { alpha = open.value.coerceIn(0f, 1f) * hint },
            )
        }
    }
}

/** Where the light sits on the card (0..1 on both axes) and how much of it shows, read in draw. */
private class CoverLight(val at: () -> Offset, val strength: () -> Float)

/** One soft light on the card: a glare where it falls, fading off toward the far side. */
private fun Modifier.coverLight(light: CoverLight): Modifier = drawWithContent {
    drawContent()
    val strength = light.strength()
    if (strength <= 0f) return@drawWithContent
    val at = light.at()
    val center = Offset(at.x * size.width, at.y * size.height)
    val reach = max(size.width, size.height)
    drawRect(
        Brush.radialGradient(
            0f to Color.White.copy(alpha = 0.3f * strength),
            1f to Color.Transparent,
            center = center,
            radius = reach * 0.7f,
        ),
    )
    drawRect(
        Brush.radialGradient(
            0.4f to Color.Transparent,
            1f to Color.Black.copy(alpha = 0.22f * strength),
            center = center,
            radius = reach * 1.3f,
        ),
    )
}

/** The page behind the card: the art again, blurred to a wash of its colours, then darkened. */
@Composable
private fun CoverBackdrop(url: String, modifier: Modifier = Modifier) {
    Box(modifier.background(Color.Black)) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            NetworkImage(
                url = url,
                contentDescription = null,
                placeholderColor = Color.Transparent,
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = 1.2f
                        scaleY = 1.2f
                        alpha = 0.55f
                    }
                    .blur(48.dp),
            )
        }
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.55f)))
    }
}

/**
 * The back of the cover, laid out like the ones on the shelf: the console's band, the title, a
 * strip of screenshots, the blurb, then the small print with the age rating and the barcode.
 */
@Composable
private fun CoverBack(game: Game, screenshots: List<String>, accent: AccentColors) {
    val platform = classicsBadgeLabel(game.platform) ?: game.platform
    Column(Modifier.fillMaxSize().background(CoverBackColor)) {
        if (!platform.isNullOrBlank()) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(22.dp)
                    .background(accent.container)
                    .padding(horizontal = 12.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                Text(
                    platform.uppercase(),
                    style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold, letterSpacing = 0.14.em),
                    color = accent.content,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Column(
            Modifier
                .weight(1f)
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                game.title,
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                color = HydraColors.Muted,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (screenshots.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    screenshots.take(BackScreenshots).forEach { url ->
                        val shot = RoundedCornerShape(2.dp)
                        NetworkImage(
                            url = url,
                            contentDescription = null,
                            modifier = Modifier
                                .weight(1f)
                                .aspectRatio(4f / 3f)
                                .clip(shot)
                                .border(1.dp, HydraColors.Border, shot),
                        )
                    }
                }
            }
            val blurb = game.description?.takeIf { it.isNotBlank() }
            if (blurb != null) {
                Text(
                    blurb,
                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 10.sp, lineHeight = 14.sp),
                    color = HydraColors.Body,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
            } else {
                Spacer(Modifier.weight(1f))
            }
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                game.pegi?.let { CoverPegi(it.age) }
                Column(Modifier.weight(1f)) {
                    val credits = listOfNotNull(game.developer, game.publisher?.takeIf { it != game.developer })
                    credits.forEach { SmallPrint(it) }
                    val owner = game.publisher ?: game.developer
                    game.releaseYear?.let { SmallPrint(if (owner != null) "© $it $owner" else "© $it") }
                }
                CoverBarcode(coverBarcodeDigits(game.objectId))
            }
        }
    }
}

private const val BackScreenshots = 3

@Composable
private fun SmallPrint(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelSmall.copy(fontSize = 8.sp, lineHeight = 11.sp, fontWeight = FontWeight.Normal),
        color = HydraColors.Secondary,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** The age rating as it sits in a cover's corner: the number over "PEGI", on its tone. */
@Composable
private fun CoverPegi(age: Int) {
    Column(
        Modifier
            .size(width = 26.dp, height = 32.dp)
            .background(pegiTone(age), RoundedCornerShape(2.dp)),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(age.toString(), fontSize = 13.sp, lineHeight = 14.sp, fontWeight = FontWeight.Bold, color = Color.White)
        Text(stringResource(R.string.game_pegi), fontSize = 6.sp, lineHeight = 7.sp, fontWeight = FontWeight.Bold, color = Color.White)
    }
}

@Composable
private fun CoverBarcode(digits: String) {
    val modules = remember(digits) { ean13Modules(digits) }
    Column(
        Modifier
            .background(Color.White, RoundedCornerShape(1.dp))
            .padding(horizontal = 4.dp, vertical = 3.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Canvas(Modifier.size(width = 76.dp, height = 22.dp)) {
            val module = size.width / modules.size
            modules.forEachIndexed { index, bar ->
                if (bar) drawRect(Color.Black, topLeft = Offset(index * module, 0f), size = Size(module, size.height))
            }
        }
        Text(digits, fontSize = 7.sp, lineHeight = 8.sp, letterSpacing = 0.08.em, fontFamily = FontFamily.Monospace, color = Color.Black)
    }
}
