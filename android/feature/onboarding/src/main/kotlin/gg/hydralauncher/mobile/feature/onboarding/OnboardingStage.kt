package gg.hydralauncher.mobile.feature.onboarding

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.ui.steamCoverUrls
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

private const val STAGE_WIDTH = 390f
private const val STAGE_HEIGHT = 432f
private const val STAGE_USED_HEIGHT = 372f
private const val MAX_STAGE_SCALE = 1.5f
private const val MIN_STAGE_SCALE = 0.4f

internal data class StageFrame(val width: Float, val barTop: Float, val panelTop: Float, private val density: Float) {
    private val top = barTop + 44f * density
    private val available = (panelTop + 10f * density - top).coerceAtLeast(0f)

    val scale = min(available / STAGE_USED_HEIGHT, width / STAGE_WIDTH).div(density).coerceIn(0.1f, MAX_STAGE_SCALE)
    val isRoomy = scale >= MIN_STAGE_SCALE
    val height = min(STAGE_HEIGHT * scale * density, available)
    val stageTop = top + (available - height) / 2f
    val centerY = stageTop + STAGE_HEIGHT / 2f * scale * density
}

private val ChipSurface = Color(0xFF121212)
private val ChipBorder = Color.White.copy(alpha = 0.16f)
private val Hairline = Color.White.copy(alpha = 0.1f)

@Composable
internal fun OnboardingStage(step: Int, games: List<Game>, clock: FloatState, frame: StageFrame, modifier: Modifier = Modifier) {
    if (!frame.isRoomy) return
    val density = LocalDensity.current
    CompositionLocalProvider(
        LocalDensity provides Density(density.density * frame.scale, fontScale = 1f),
        LocalLayoutDirection provides LayoutDirection.Ltr,
    ) {
        Box(
            modifier
                .clearAndSetSemantics {}
                .fillMaxWidth()
                .graphicsLayer { translationY = frame.stageTop }
                .height(with(LocalDensity.current) { frame.height.toDp() })
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    drawRect(
                        Brush.verticalGradient(
                            0f to Color.Transparent,
                            88.dp.toPx() / size.height to Color.Black,
                            312.dp.toPx() / size.height to Color.Black,
                            1f to Color.Transparent,
                        ),
                        blendMode = BlendMode.DstIn,
                    )
                },
            contentAlignment = Alignment.TopCenter,
        ) {
            StagePlate()
            StageSquares(step, clock)
            FriendsOrbit(step, games, clock)
            ConnectFlow(step, clock)
        }
    }
}

@Composable
private fun StagePlate() {
    Canvas(Modifier.fillMaxSize().graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
        val center = Offset(size.width / 2f, 216.dp.toPx())
        val reach = Size(215.dp.toPx(), 236.dp.toPx())
        val cell = 16.dp.toPx()
        for (row in -15..15) {
            for (column in -14..14) {
                val offset = Offset((column + 0.06f) * cell, row * cell)
                val distance = hypot(offset.x / reach.width, offset.y / reach.height)
                val alpha = 0.07f * ((1f - distance) / 0.7f).coerceIn(0f, 1f)
                if (alpha > 0f) drawCircle(Color.White, radius = 1.1.dp.toPx(), center = center + offset, alpha = alpha)
            }
        }
        val light = Offset(size.width / 2f, 130.dp.toPx())
        val radius = 239.dp.toPx()
        scale(1f, 190f / 260f, light) {
            drawCircle(
                Brush.radialGradient(0f to Color.White.copy(alpha = 0.08f), 1f to Color.Transparent, center = light, radius = radius),
                radius = radius,
                center = light,
            )
        }
    }
}

@Composable
private fun StageSquares(step: Int, clock: FloatState) {
    val alpha by animateFloatAsState(if (step >= 2) 0.3f else 0f, tween(800, easing = EaseStandard), label = "squares")
    Canvas(Modifier.fillMaxSize()) {
        if (alpha <= 0f) return@Canvas
        val time = clock.floatValue
        square(320.dp, 12f + turn(time, 60_000f), 0.06f * alpha)
        square(220.dp, 28f - turn(time, 48_000f), 0.09f * alpha)
    }
}

private fun DrawScope.square(side: Dp, degrees: Float, alpha: Float) {
    val center = Offset(size.width / 2f, 216.dp.toPx())
    val half = side.toPx() / 2f
    rotate(degrees, center) {
        drawRect(Color.White, center - Offset(half, half), Size(half * 2f, half * 2f), alpha, Stroke(1.dp.toPx()))
    }
}

private fun turn(time: Float, period: Float): Float = (time / period).mod(1f) * 360f

private class Ring(val radius: Dp, val period: Float, val direction: Int, val dashed: Boolean, val people: List<Person>)

private class Person(val pattern: Int, val angle: Float, val online: Boolean = false, val badge: Badge? = null, val chip: Chip? = null)

private enum class Badge { Featured, Second, Third, Trophy }

private enum class Chip { Playing, Achievement, Session }

private val Rings = listOf(
    Ring(
        92.dp, 44_000f, 1, dashed = false,
        listOf(
            Person(0x1A3B0, 200f, online = true, badge = Badge.Featured, chip = Chip.Playing),
            Person(0xEB1DD, 20f, badge = Badge.Trophy, chip = Chip.Achievement),
        ),
    ),
    Ring(
        148.dp, 68_000f, -1, dashed = true,
        listOf(
            Person(0x75C05, 300f, badge = Badge.Second, chip = Chip.Session),
            Person(0xCE25D, 70f, online = true, badge = Badge.Third),
            Person(0x59457, 160f),
        ),
    ),
    Ring(
        212.dp, 96_000f, 1, dashed = false,
        listOf(
            Person(0x2B529, 240f, online = true),
            Person(0xDF64B, 330f),
            Person(0xA632A, 120f, online = true),
            Person(0x342D3, 30f),
        ),
    ),
)
private const val YOU_PATTERN = 0xE6F49
private val AvatarHalf = 20.dp
private val YouHalf = 38.dp
private val ChipTop = 28.dp
private val ChipSpace = 6.dp
private val ChipNudge = 22.dp
private val InnerChip = DpSize(100.dp, 42.dp)

@Composable
private fun FriendsOrbit(step: Int, games: List<Game>, clock: FloatState) {
    val alpha by animateFloatAsState(if (step == 2) 1f else 0f, tween(700, easing = EaseStandard), label = "friends")
    val zoom by animateFloatAsState(
        when {
            step < 2 -> 0.7f
            step == 2 -> 1f
            else -> 1.3f
        },
        tween(1_100, easing = EaseStage),
        label = "friendsZoom",
    )
    val shown = remember(games) { games.sortedBy { it.title.length }.take(Badge.Trophy.ordinal) }
    var start by rememberSaveable { mutableFloatStateOf(0f) }
    LaunchedEffect(step) {
        if (step == 2 && alpha == 0f) start = clock.floatValue
    }
    val time = { if (alpha > 0f) clock.floatValue - start else 0f }
    Box(
        Modifier.wrapContentSize(Alignment.TopCenter, unbounded = true).size(STAGE_WIDTH.dp, STAGE_HEIGHT.dp).graphicsLayer {
            this.alpha = alpha
            scaleX = zoom
            scaleY = zoom
        },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            Rings.forEach { ring ->
                val stroke = 1.dp.toPx()
                val dash = if (ring.dashed) PathEffect.dashPathEffect(floatArrayOf(3 * stroke, 3 * stroke)) else null
                rotate(ring.turn(time())) {
                    drawCircle(
                        Color.White,
                        radius = ring.radius.toPx(),
                        alpha = if (ring.dashed) 0.12f else 0.08f,
                        style = Stroke(stroke, pathEffect = dash),
                    )
                }
            }
        }
        Rings.forEach { ring ->
            ring.people.forEach { person ->
                FriendAvatar(
                    person,
                    shown,
                    Modifier.graphicsLayer {
                        val center = place(ring, person, time())
                        translationX = center.x
                        translationY = center.y
                    },
                )
            }
        }
        Rings.forEach { ring ->
            ring.people.filter { it.chip != null }.forEach { person ->
                FriendChip(
                    person.chip ?: return@forEach,
                    shown,
                    Modifier.graphicsLayer {
                        val chip = chipBounds(place(ring, person, time()), size)
                        translationX = chip.center.x
                        translationY = chip.center.y
                        this.alpha = (chipRoom(ring, chip, time()) / ChipSpace.toPx()).coerceIn(0f, 1f)
                    },
                )
            }
        }
        You()
    }
}

private fun Ring.turn(time: Float): Float = direction * turn(time, period)

private fun Density.place(ring: Ring, person: Person, time: Float): Offset {
    val angle = (person.angle + ring.turn(time)) * (PI / 180.0).toFloat()
    return Offset(cos(angle), sin(angle)) * ring.radius.toPx()
}

private fun Density.chipBounds(avatar: Offset, chip: Size): Rect {
    val half = chip.width / 2f
    val wanted = half + (YouHalf + ChipSpace).toPx() - abs(avatar.x)
    val allowed = ChipNudge.toPx() * (abs(avatar.x) / avatar.getDistance())
    val nudge = wanted.coerceIn(0f, allowed)
    val edge = (STAGE_WIDTH / 2f).dp.toPx() - ChipSpace.toPx() - half
    val x = (avatar.x + if (avatar.x < 0f) -nudge else nudge).coerceIn(-edge, edge)
    return Rect(Offset(x - half, avatar.y + ChipTop.toPx()), chip)
}

private fun Density.chipRoom(ring: Ring, chip: Rect, time: Float): Float {
    val inner = Rings.first()
    if (ring === inner) return gap(chip, Rect(Offset.Zero, YouHalf.toPx()))
    return inner.people.minOf { person ->
        val avatar = place(inner, person, time)
        min(gap(chip, Rect(avatar, AvatarHalf.toPx())), gap(chip, chipBounds(avatar, InnerChip.toSize())))
    }
}

private fun gap(a: Rect, b: Rect): Float = maxOf(b.left - a.right, a.left - b.right, maxOf(b.top - a.bottom, a.top - b.bottom))

@Composable
private fun FriendAvatar(person: Person, games: List<Game>, modifier: Modifier) {
    val shape = RoundedCornerShape(8.dp)
    Box(modifier.size(40.dp)) {
        Box(
            Modifier
                .fillMaxSize()
                .dropShadow(shape, Shadow(radius = 24.dp, color = Color.Black, alpha = 0.55f, offset = DpOffset(0.dp, 10.dp)))
                .background(HydraColors.SurfaceLow, shape)
                .border(1.dp, Hairline, shape)
                .drawBehind { drawPattern(person.pattern, HydraColors.Body, HydraColors.Placeholder, 7.dp.toPx()) },
        )
        if (person.online) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .offset(4.dp, (-4).dp)
                    .size(12.dp)
                    .background(HydraColors.SurfaceLowest, CircleShape)
                    .padding(2.dp)
                    .background(HydraColors.Muted, CircleShape),
            )
        }
        when (person.badge) {
            null -> Unit
            Badge.Trophy -> Box(
                Modifier
                    .align(Alignment.BottomEnd)
                    .offset(11.dp, 9.dp)
                    .background(HydraColors.SurfaceLowest, RoundedCornerShape(8.dp))
                    .padding(2.dp)
                    .size(20.dp)
                    .background(HydraColors.Muted, RoundedCornerShape(6.dp)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.Trophy, contentDescription = null, tint = HydraColors.SurfaceLowest, modifier = Modifier.size(12.dp))
            }
            else -> games.getOrNull(person.badge.ordinal)?.let {
                CoverBadge(it, Modifier.align(Alignment.BottomEnd).offset(12.dp, 10.dp))
            }
        }
    }
}

@Composable
private fun CoverBadge(game: Game, modifier: Modifier) {
    val urls = remember(game) { steamCoverUrls(game.coverUrl, preferSmall = true) }
    var attempt by remember(game) { mutableIntStateOf(0) }
    var loaded by remember(game) { mutableStateOf(false) }
    AsyncImage(
        model = urls.getOrNull(attempt),
        contentDescription = null,
        contentScale = ContentScale.Crop,
        onSuccess = { loaded = true },
        onError = { if (attempt < urls.lastIndex) attempt++ },
        modifier = modifier
            .alpha(if (loaded) 1f else 0f)
            .background(HydraColors.SurfaceLowest, RoundedCornerShape(5.dp))
            .padding(2.dp)
            .size(18.dp, 26.dp)
            .clip(RoundedCornerShape(3.dp)),
    )
}

@Composable
private fun FriendChip(chip: Chip, games: List<Game>, modifier: Modifier) {
    val shape = RoundedCornerShape(6.dp)
    Column(
        modifier
            .widthIn(max = 132.dp)
            .dropShadow(shape, Shadow(radius = 24.dp, color = Color.Black, alpha = 0.55f, offset = DpOffset(0.dp, 10.dp)))
            .background(ChipSurface.copy(alpha = 0.92f), shape)
            .border(1.dp, HydraColors.Border, shape)
            .padding(horizontal = 9.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val name = when (chip) {
            Chip.Playing -> R.string.onboarding_friend_playing
            Chip.Achievement -> R.string.onboarding_friend_achievement
            Chip.Session -> R.string.onboarding_friend_session
        }
        Text(stringResource(name), fontSize = 11.sp, lineHeight = 14.sp, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted, maxLines = 1)
        when (chip) {
            Chip.Playing -> ChipLine(games.getOrNull(0)?.title ?: stringResource(R.string.onboarding_playing_now))
            Chip.Achievement -> ChipLine(stringResource(R.string.onboarding_new_achievement))
            Chip.Session -> Row {
                val title = games.getOrNull(1)?.title
                if (title != null) ChipLine(title, Modifier.weight(1f, fill = false))
                ChipLine(stringResource(if (title != null) R.string.onboarding_session_after_title else R.string.onboarding_session))
            }
        }
    }
}

@Composable
private fun ChipLine(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        fontSize = 10.sp,
        lineHeight = 14.sp,
        color = HydraColors.Placeholder,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier,
    )
}

@Composable
private fun BoxScope.You() {
    val shape = RoundedCornerShape(12.dp)
    Box(
        Modifier
            .align(Alignment.Center)
            .size(64.dp)
            .dropShadow(shape, Shadow(radius = 40.dp, color = Color.White, alpha = 0.18f))
            .drawBehind {
                val ring = 6.dp.toPx()
                drawRoundRect(
                    HydraColors.SurfaceLowest,
                    topLeft = Offset(-ring, -ring),
                    size = Size(size.width + 2 * ring, size.height + 2 * ring),
                    cornerRadius = CornerRadius(18.dp.toPx()),
                    alpha = 0.9f,
                )
            }
            .background(HydraColors.Muted, shape)
            .drawBehind { drawPattern(YOU_PATTERN, HydraColors.SurfaceLowest, Color(0xFF3A3A3D), 9.dp.toPx()) },
    )
    Text(
        stringResource(R.string.onboarding_you),
        fontSize = 11.sp,
        lineHeight = 15.sp,
        fontWeight = FontWeight.SemiBold,
        color = HydraColors.SurfaceLowest,
        maxLines = 1,
        modifier = Modifier
            .align(Alignment.TopCenter)
            .offset(y = 258.dp)
            .background(HydraColors.Muted, RoundedCornerShape(6.dp))
            .padding(horizontal = 8.dp, vertical = 2.dp),
    )
}

private const val PATTERN_CELLS = 5
private const val SEAM = 0.75f

private fun DrawScope.drawPattern(pattern: Int, main: Color, soft: Color, inset: Float) {
    val cell = (size.width - 2 * inset) / PATTERN_CELLS
    for (row in 0 until PATTERN_CELLS) {
        val color = if (pattern shr (15 + row) and 1 == 1) soft else main
        for (column in 0 until PATTERN_CELLS) {
            val mirrored = min(column, PATTERN_CELLS - 1 - column)
            if (pattern shr (row * 3 + mirrored) and 1 == 1) {
                drawRect(color, Offset(inset + column * cell, inset + row * cell), Size(cell + SEAM, cell + SEAM))
            }
        }
    }
}

@Composable
private fun ConnectFlow(step: Int, clock: FloatState) {
    val alpha by animateFloatAsState(if (step == 3) 1f else 0f, tween(600, 150, EaseStandard), label = "connect")
    val rise by animateFloatAsState(if (step == 3) 0f else 16f, tween(900, 150, EaseStage), label = "connectRise")
    val time = { if (alpha > 0f) clock.floatValue else 0f }
    Box(
        Modifier.wrapContentSize(Alignment.TopCenter, unbounded = true).size(STAGE_WIDTH.dp, STAGE_HEIGHT.dp).graphicsLayer {
            this.alpha = alpha
            translationY = rise.dp.toPx()
        },
        contentAlignment = Alignment.TopCenter,
    ) {
        ConnectLines(time)
        Text(
            stringResource(R.string.onboarding_sources),
            fontSize = 11.sp,
            lineHeight = 15.sp,
            color = HydraColors.Placeholder,
            maxLines = 1,
            modifier = Modifier.offset(y = 82.dp),
        )
        Row(Modifier.offset(y = 100.dp).width(324.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            SourceChip(HydraIcons.SteamLibrary, stringResource(R.string.onboarding_source_steam), 92.dp)
            SourceChip(HydraIcons.EpicLogo, stringResource(R.string.onboarding_source_epic), 116.dp)
            SourceChip(HydraIcons.Monitor, stringResource(R.string.onboarding_source_pc), 92.dp)
        }
        Box(Modifier.offset(y = 195.dp).size(116.dp, 40.dp), contentAlignment = Alignment.Center) {
            Box(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        val pulse = EaseOut.transform((time() / 2_400f).mod(1f))
                        scaleX = lerp(0.92f, 1.25f, pulse)
                        scaleY = scaleX
                        this.alpha = lerp(0.8f, 0f, pulse).coerceIn(0f, 1f)
                    }
                    .border(1.dp, Color.White.copy(alpha = 0.3f), RoundedCornerShape(12.dp)),
            )
            HydraPill()
        }
        PhoneChip(time, Modifier.offset(y = 285.dp))
    }
}

@Composable
private fun ConnectLines(time: () -> Float) {
    val paths = remember { List(4) { Path() } }
    Canvas(Modifier.fillMaxSize()) {
        val unit = 1.dp.toPx()
        paths.forEachIndexed { index, path ->
            path.rewind()
            when (index) {
                0, 2 -> {
                    val x = (if (index == 0) 79f else 311f) * unit
                    path.moveTo(x, 118 * unit)
                    path.cubicTo(x, 160 * unit, 195 * unit, 152 * unit, 195 * unit, 196 * unit)
                }
                else -> {
                    path.moveTo(195 * unit, (if (index == 1) 118 else 234) * unit)
                    path.lineTo(195 * unit, (if (index == 1) 196 else 288) * unit)
                }
            }
            drawPath(path, ChipBorder, style = Stroke(unit))
            drawPath(
                path,
                HydraColors.Muted,
                alpha = 0.7f,
                style = Stroke(
                    1.5f * unit,
                    cap = StrokeCap.Butt,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(3 * unit, 7 * unit), -(time() / 500f).mod(1f) * 10 * unit),
                ),
            )
        }
    }
}

@Composable
private fun SourceChip(icon: ImageVector, label: String, width: Dp) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        Modifier
            .size(width, 36.dp)
            .dropShadow(shape, Shadow(radius = 24.dp, color = Color.Black, alpha = 0.5f, offset = DpOffset(0.dp, 10.dp)))
            .background(ChipSurface, shape)
            .border(1.dp, ChipBorder, shape)
            .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp))
        Text(
            label,
            fontSize = 12.sp,
            lineHeight = 16.sp,
            fontWeight = FontWeight.SemiBold,
            color = HydraColors.Muted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun HydraPill() {
    val shape = RoundedCornerShape(10.dp)
    Row(
        Modifier
            .height(40.dp)
            .dropShadow(shape, Shadow(radius = 48.dp, color = Color.White, alpha = 0.16f))
            .background(HydraColors.Muted, shape)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Canvas(Modifier.size(20.dp, 18.dp)) { drawHydraMark(HydraColors.SurfaceLowest, eyeColor = HydraColors.Muted) }
        Text(
            stringResource(R.string.onboarding_hydra),
            fontSize = 14.sp,
            lineHeight = 19.sp,
            fontWeight = FontWeight.Bold,
            color = HydraColors.SurfaceLowest,
            maxLines = 1,
        )
    }
}

@Composable
private fun PhoneChip(time: () -> Float, modifier: Modifier) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier
            .height(42.dp)
            .dropShadow(shape, Shadow(radius = 32.dp, color = Color.Black, alpha = 0.55f, offset = DpOffset(0.dp, 12.dp)))
            .background(ChipSurface, shape)
            .border(1.dp, ChipBorder, shape)
            .padding(start = 13.dp, end = 15.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(HydraIcons.Smartphone, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp))
        Column(Modifier.padding(start = 10.dp, end = 14.dp)) {
            Text(
                stringResource(R.string.onboarding_this_phone),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = HydraColors.Muted,
                maxLines = 1,
            )
            Text(
                stringResource(R.string.onboarding_waiting),
                fontSize = 11.sp,
                lineHeight = 15.sp,
                color = HydraColors.Placeholder,
                maxLines = 1,
            )
        }
        Canvas(Modifier.size(15.dp)) {
            val stroke = 1.5.dp.toPx()
            val inset = stroke / 2f
            val arc = Size(size.width - stroke, size.height - stroke)
            drawArc(Color.White, 0f, 360f, false, Offset(inset, inset), arc, 0.18f, Stroke(stroke))
            rotate(turn(time(), 800f)) {
                drawArc(HydraColors.Muted, -135f, 90f, false, Offset(inset, inset), arc, style = Stroke(stroke))
            }
        }
    }
}
