package gg.hydralauncher.mobile.feature.onboarding

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.Avatar
import gg.hydralauncher.mobile.core.designsystem.component.PresenceOrb
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Game
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin

/** The art of every step is laid out on the design's 412dp-wide phone and scaled to the screen. */
internal val ArtWidth = 412.dp
internal val ArtHeight = 620.dp

private val CardBorder = Color.White.copy(alpha = 0.1f)
private val ChipSurface = Color(0xF01C1C1C)

/** Places a [width]×[height] box centred on ([x], [y]) of the art. */
private fun Modifier.centeredAt(x: Dp, y: Dp, width: Dp, height: Dp): Modifier =
    offset(x - width / 2, y - height / 2).size(width, height)

private fun List<Game>.cover(index: Int): String? =
    if (isEmpty()) null else this[index % size].thumbnailUrl

// region Ambient light

/**
 * Soft white light over the black, fading to solid background behind the text.
 * Each step places its light differently; it drifts slowly.
 */
@Composable
internal fun AmbientGlow(page: Int, time: State<Long>, alpha: () -> Float) {
    Box(Modifier.fillMaxSize().graphicsLayer { this.alpha = alpha() }) {
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer {
                    val (half, phase) = when (page) {
                        0 -> 22_000f to 0f
                        1 -> 24_000f to 8_000f
                        else -> 26_000f to 14_000f
                    }
                    val f = pingPong(time.value, half, phase)
                    translationX = lerp(-14f, 16f, f).dp.toPx()
                    translationY = lerp(6f, -18f, f).dp.toPx()
                    scaleX = lerp(1f, 1.08f, f)
                    scaleY = scaleX
                }
                .drawBehind {
                    fun light(cx: Float, cy: Float, stops: Array<Pair<Float, Color>>) {
                        val center = Offset(size.width * cx, size.height * cy)
                        // CSS radial-gradient default: the radius reaches the farthest corner.
                        val radius = max(
                            max(hypot(center.x, center.y), hypot(size.width - center.x, center.y)),
                            max(hypot(center.x, size.height - center.y), hypot(size.width - center.x, size.height - center.y)),
                        )
                        drawRect(Brush.radialGradient(*stops, center = center, radius = radius))
                    }
                    val white = HydraColors.Muted
                    when (page) {
                        0 -> {
                            light(0.5f, 0.36f, arrayOf(0f to white.copy(0.11f), 0.32f to white.copy(0.04f), 0.62f to Color.Transparent))
                            light(0.1f, 0f, arrayOf(0f to white.copy(0.07f), 0.45f to Color.Transparent))
                        }
                        1 -> {
                            light(0.5f, 0.38f, arrayOf(0f to white.copy(0.10f), 0.30f to white.copy(0.035f), 0.60f to Color.Transparent))
                            light(0.92f, 0.04f, arrayOf(0f to white.copy(0.07f), 0.45f to Color.Transparent))
                        }
                        else -> light(0.5f, 0.30f, arrayOf(0f to white.copy(0.10f), 0.34f to white.copy(0.035f), 0.64f to Color.Transparent))
                    }
                },
        )
        val (mid, solid) = if (page == 2) 0.55f to 0.86f else 0.48f to 0.82f
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        0f to HydraColors.Background.copy(alpha = 0.1f),
                        mid to HydraColors.Background.copy(alpha = 0.35f),
                        solid to HydraColors.Background,
                    ),
                ),
        )
    }
}

// endregion

// region Step 1: library orbit

private data class OrbitCard(val angle: Float, val tilt: Float, val period: Float, val phase: Float, val burstDelay: Float)

private val InnerOrbit = listOf(
    OrbitCard(90f, 4f, 5_500f, -1_200f, 300f),
    OrbitCard(210f, -5f, 6_200f, -3_400f, 380f),
    OrbitCard(330f, 6f, 5_800f, -2_100f, 340f),
)

private val OuterOrbit = listOf(
    OrbitCard(-90f, -6f, 6_500f, -600f, 420f),
    OrbitCard(-18f, 5f, 7_000f, -2_400f, 500f),
    OrbitCard(54f, -4f, 6_000f, -4_100f, 460f),
    OrbitCard(126f, 7f, 7_400f, -1_500f, 540f),
    OrbitCard(198f, -8f, 6_800f, -3_000f, 580f),
)

private val OrbitX = 206.dp
private val OrbitY = 330.dp

/** Size of the tile's logo: 50dp wide at the mark's 55:49 ratio. */
internal val TileLogoWidth = 50.dp
internal val TileLogoHeight = 44.545.dp

/**
 * Step 1: the Hydra tile with the library's covers circling it on two counter-rotating
 * rings. [reveal] is the reveal clock (ms); on first entrance everything bursts out of the
 * centre as the splash logo lands on the tile.
 */
@Composable
internal fun LibraryArt(
    games: List<Game>,
    time: State<Long>,
    reveal: () -> Float,
    showTileLogo: () -> Boolean,
    onTileLogoPlaced: (Rect) -> Unit,
) {
    Box(Modifier.fillMaxSize()) {
        OrbitRing(380.dp, alpha = 0.06f, reveal = reveal, start = 300f, duration = 900f)
        OrbitRing(236.dp, alpha = 0.08f, reveal = reveal, start = 200f, duration = 800f)
        TilePulse(HydraColors.BrandTeal.copy(alpha = 0.7f), phase = 0f, time = time, reveal = reveal)
        TilePulse(HydraColors.BrandBlue.copy(alpha = 0.7f), phase = 1_600f, time = time, reveal = reveal)

        val tileShape = RoundedCornerShape(24.dp)
        Box(
            Modifier
                .centeredAt(OrbitX, OrbitY, 96.dp, 96.dp)
                .graphicsLayer {
                    val e = eased(reveal(), 300f, 400f, EasePop)
                    scaleX = lerp(0.6f, 1f, e)
                    scaleY = scaleX
                    alpha = e
                    shadowElevation = 16.dp.toPx()
                    shape = tileShape
                }
                .background(HydraColors.SurfaceLow, tileShape)
                .border(1.dp, CardBorder, tileShape),
        )
        // A sibling of the tile, not a child, so its bounds don't move with the tile's pop.
        Canvas(
            Modifier
                .centeredAt(OrbitX, OrbitY, TileLogoWidth, TileLogoHeight)
                .onGloballyPositioned { onTileLogoPlaced(it.boundsInRoot()) },
        ) {
            if (showTileLogo()) drawHydraMark()
        }

        InnerOrbit.forEachIndexed { index, card ->
            OrbitCover(
                url = games.cover(12 + index),
                card = card,
                radius = 118.dp,
                width = 62.dp,
                height = 93.dp,
                corner = 6.dp,
                opacity = 0.9f,
                spin = { -it / 95_000f * 360f },
                burstDuration = 900f,
                time = time,
                reveal = reveal,
            )
        }
        OuterOrbit.forEachIndexed { index, card ->
            OrbitCover(
                url = games.cover(15 + index),
                card = card,
                radius = 190.dp,
                width = 84.dp,
                height = 126.dp,
                corner = 8.dp,
                opacity = 1f,
                spin = { it / 140_000f * 360f },
                burstDuration = 1_000f,
                time = time,
                reveal = reveal,
            )
        }
    }
}

@Composable
private fun OrbitRing(diameter: Dp, alpha: Float, reveal: () -> Float, start: Float, duration: Float) {
    Box(
        Modifier
            .centeredAt(OrbitX, OrbitY, diameter, diameter)
            .graphicsLayer {
                val e = eased(reveal(), start, duration, EaseExpoOut)
                scaleX = lerp(0.6f, 1f, e)
                scaleY = scaleX
                this.alpha = e
            }
            .border(1.dp, Color.White.copy(alpha = alpha), CircleShape),
    )
}

@Composable
private fun TilePulse(color: Color, phase: Float, time: State<Long>, reveal: () -> Float) {
    val shape = RoundedCornerShape(24.dp)
    Box(
        Modifier
            .centeredAt(OrbitX, OrbitY, 96.dp, 96.dp)
            .graphicsLayer {
                val cycle = EaseOut.transform(((time.value + phase) / 3_200f).mod(1f))
                scaleX = lerp(1f, 1.6f, cycle)
                scaleY = scaleX
                // Only once the tile has popped in.
                alpha = lerp(0.5f, 0f, cycle) * eased(reveal(), 1_000f, 400f, EaseStandard)
            }
            .border(1.dp, color, shape),
    )
}

@Composable
private fun OrbitCover(
    url: String?,
    card: OrbitCard,
    radius: Dp,
    width: Dp,
    height: Dp,
    corner: Dp,
    opacity: Float,
    spin: (Float) -> Float,
    burstDuration: Float,
    time: State<Long>,
    reveal: () -> Float,
) {
    val shape = RoundedCornerShape(corner)
    Cover(
        url = url,
        shape = shape,
        modifier = Modifier
            .centeredAt(OrbitX, OrbitY, width, height)
            .graphicsLayer {
                val t = time.value
                val e = eased(reveal(), card.burstDelay, burstDuration, EaseExpoOut)
                val angle = Math.toRadians((card.angle + spin(t.toFloat())).toDouble())
                val r = radius.toPx() * e
                translationX = r * cos(angle).toFloat()
                translationY = r * sin(angle).toFloat() + bob(t, card.period, card.phase, 12.dp.toPx())
                scaleX = lerp(0.1f, 1f, e)
                scaleY = scaleX
                rotationZ = card.tilt
                alpha = e * opacity
                shadowElevation = 14.dp.toPx()
                this.shape = shape
                clip = true
            },
    )
}

// endregion

// region Step 2: friends and progress

/** Step 2: three fanned covers with friend and achievement cards floating over them. */
@Composable
internal fun FriendsArt(games: List<Game>, time: State<Long>) {
    val cardShape = RoundedCornerShape(8.dp)
    Box(Modifier.fillMaxSize()) {
        FanCover(games.cover(2), 98.dp, 350.dp, 128.dp, 192.dp, tilt = -11f, alpha = 0.85f, period = 7_000f, phase = -2_000f, time = time)
        FanCover(games.cover(3), 314.dp, 350.dp, 128.dp, 192.dp, tilt = 11f, alpha = 0.85f, period = 6_400f, phase = -4_000f, time = time)
        // The front cover is the largest on screen: use the sharper 2× art.
        FanCover(games.getOrNull(1)?.coverUrl, 206.dp, 330.dp, 152.dp, 228.dp, tilt = 0f, alpha = 1f, period = 6_000f, phase = -800f, time = time, elevation = 28.dp)

        Floating(16.dp, 160.dp, period = 5_600f, phase = -1_400f, time = time) {
            FriendChip(
                name = "Mariana",
                avatarColor = Color(0xFFC084FC),
                session = "1h 12m",
                game = games.getOrNull(1),
                width = 224.dp,
                height = 60.dp,
                avatarSize = 36.dp,
            )
        }
        Floating(184.dp, 418.dp, period = 6_600f, phase = -3_200f, time = time) {
            AchievementChip(game = games.getOrNull(0), shape = cardShape)
        }
        Floating(28.dp, 528.dp, period = 7_200f, phase = -5_000f, time = time) {
            FriendChip(
                name = "kaique",
                avatarColor = Color(0xFF2DD4BF),
                session = "24m",
                game = games.getOrNull(4),
                width = 196.dp,
                height = 56.dp,
                avatarSize = 32.dp,
            )
        }
    }
}

@Composable
private fun FanCover(
    url: String?,
    x: Dp,
    y: Dp,
    width: Dp,
    height: Dp,
    tilt: Float,
    alpha: Float,
    period: Float,
    phase: Float,
    time: State<Long>,
    elevation: Dp = 18.dp,
) {
    val shape = RoundedCornerShape(8.dp)
    Cover(
        url = url,
        shape = shape,
        modifier = Modifier
            .centeredAt(x, y, width, height)
            .graphicsLayer {
                translationY = bob(time.value, period, phase, 12.dp.toPx())
                rotationZ = tilt
                this.alpha = alpha
                shadowElevation = elevation.toPx()
                this.shape = shape
                clip = true
            },
    )
}

@Composable
private fun Floating(x: Dp, y: Dp, period: Float, phase: Float, time: State<Long>, content: @Composable () -> Unit) {
    Box(
        Modifier
            .offset(x, y)
            .graphicsLayer { translationY = bob(time.value, period, phase, 12.dp.toPx()) },
    ) { content() }
}

@Composable
private fun ChipSurface(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Box(
        modifier
            .graphicsLayer {
                shadowElevation = 12.dp.toPx()
                this.shape = shape
                clip = true
            }
            .background(ChipSurface)
            .border(1.dp, CardBorder, shape),
    ) { content() }
}

@Composable
private fun FriendChip(
    name: String,
    avatarColor: Color,
    session: String,
    game: Game?,
    width: Dp,
    height: Dp,
    avatarSize: Dp,
) {
    ChipSurface(Modifier.size(width, height)) {
        Row(
            Modifier.fillMaxSize().padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box {
                Avatar(name = name, background = avatarColor, size = avatarSize)
                PresenceOrb(
                    online = true,
                    ringColor = HydraColors.SurfaceLow,
                    modifier = Modifier.align(Alignment.BottomEnd).offset(4.dp, 4.dp),
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(name, fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
                    Text(
                        session,
                        fontSize = 11.sp,
                        lineHeight = 18.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = HydraColors.SuccessText,
                        modifier = Modifier
                            .clip(RoundedCornerShape(9.dp))
                            .background(HydraColors.Success.copy(alpha = 0.18f))
                            .padding(horizontal = 6.dp),
                    )
                }
                if (game != null) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        AsyncImage(
                            model = game.thumbnailUrl,
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            alignment = Alignment.TopCenter,
                            modifier = Modifier.size(14.dp).clip(RoundedCornerShape(2.dp)),
                        )
                        Text(
                            game.title,
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            fontWeight = FontWeight.Medium,
                            color = HydraColors.Body,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AchievementChip(game: Game?, shape: Shape) {
    ChipSurface(Modifier.width(212.dp)) {
        Row(
            Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                Modifier.size(36.dp).clip(RoundedCornerShape(6.dp)).background(HydraColors.SurfaceHighest),
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.Trophy, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(20.dp))
            }
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(stringResource(R.string.onboarding_achievement_unlocked), fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
                if (game != null) {
                    Text(
                        game.title,
                        fontSize = 12.sp,
                        lineHeight = 16.sp,
                        color = HydraColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Box(
                    Modifier
                        .padding(top = 3.dp)
                        .fillMaxWidth()
                        .height(4.dp)
                        .clip(shape)
                        .background(Color.White.copy(alpha = 0.1f)),
                ) {
                    Box(Modifier.fillMaxWidth(0.81f).height(4.dp).clip(shape).background(HydraColors.Muted))
                }
            }
        }
    }
}

// endregion

// region Step 3: covers marquee

private val MarqueeCover = 88.dp
private val MarqueeGap = 14.dp
private const val MarqueeRowLength = 7

/** Step 3: three tilted rows of covers drifting in alternate directions, fading out at both ends. */
@Composable
internal fun CoversMarquee(games: List<Game>, time: State<Long>) {
    val rows = listOf(0, 1, 2).map { row ->
        val slice = List(MarqueeRowLength) { games.cover(row * MarqueeRowLength + it) }
        if (row == 1) slice.reversed() else slice
    }
    Box(
        Modifier
            .fillMaxWidth()
            .height(600.dp)
            .graphicsLayer {
                compositingStrategy = CompositingStrategy.Offscreen
                clip = true
            }
            .drawWithContent {
                drawContent()
                drawRect(
                    Brush.verticalGradient(0f to Color.Transparent, 0.2f to Color.Black, 0.68f to Color.Black, 1f to Color.Transparent),
                    blendMode = BlendMode.DstIn,
                )
            },
    ) {
        Column(
            Modifier
                .offset((-110).dp, 70.dp)
                .requiredWidth(632.dp)
                .graphicsLayer { rotationZ = -8f },
            verticalArrangement = Arrangement.spacedBy(MarqueeGap),
        ) {
            MarqueeRow(rows[0], period = 70_000f, reverse = false, time = time)
            MarqueeRow(rows[1], period = 84_000f, reverse = true, time = time)
            MarqueeRow(rows[2], period = 76_000f, reverse = false, time = time)
        }
    }
}

@Composable
private fun MarqueeRow(covers: List<String?>, period: Float, reverse: Boolean, time: State<Long>) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        Modifier
            .wrapContentWidth(Alignment.Start, unbounded = true)
            .graphicsLayer {
                // One loop = one copy of the row, so the doubled row wraps seamlessly.
                val loop = (MarqueeCover + MarqueeGap).toPx() * covers.size
                val f = (time.value / period).mod(1f)
                translationX = -loop * (if (reverse) 1f - f else f)
            },
    ) {
        (covers + covers).forEach { url ->
            Cover(url = url, shape = shape, modifier = Modifier.size(MarqueeCover, 132.dp).clip(shape))
            Spacer(Modifier.width(MarqueeGap))
        }
    }
}

// endregion

@Composable
private fun Cover(url: String?, shape: Shape, modifier: Modifier) {
    AsyncImage(
        model = url,
        contentDescription = null,
        contentScale = ContentScale.Crop,
        modifier = modifier
            .background(HydraColors.SurfaceLow)
            .border(1.dp, CardBorder, shape),
    )
}
