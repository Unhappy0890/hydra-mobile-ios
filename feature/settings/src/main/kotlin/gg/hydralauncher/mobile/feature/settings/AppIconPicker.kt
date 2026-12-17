package gg.hydralauncher.mobile.feature.settings

import android.content.pm.PackageManager
import androidx.annotation.StringRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.graphics.drawable.toBitmap
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.AppIcon
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.launcherEntry
import kotlinx.coroutines.launch

private const val COLUMNS = 4
private val IconSize = 54.dp
private val RingGap = 3.dp
private val RingWidth = 2.5.dp
private val SpringEasing = CubicBezierEasing(0.34f, 1.56f, 0.64f, 1f)
private const val HOP_MILLIS = 620
private const val SHAKE_MILLIS = 450
private const val DIM_MILLIS = 300
private const val RING_DAMPING = 0.45f
private const val RING_START_SCALE = 0.85f
private const val LOCKED_DESATURATION = 0.85f
private const val LOCKED_DARKENING = 0.55f

private class Lock(val brush: Brush, val glyph: ImageVector, val tint: Color, @StringRes val reason: Int)

private val CloudLock = Lock(
    Brush.linearGradient(listOf(HydraColors.CloudStart, HydraColors.CloudEnd)),
    HydraIcons.Lock,
    Color.White,
    R.string.settings_app_icon_locked_cloud,
)
private val NeoLock = Lock(
    Brush.linearGradient(0f to HydraColors.Muted, 0.55f to Color(0xFF7D8190), 1f to HydraColors.Body),
    HydraIcons.Award,
    HydraColors.Background,
    R.string.settings_app_icon_locked_neo,
)
private val RecapLock = Lock(
    Brush.linearGradient(listOf(Color(0xFFF97316), Color(0xFFA855F7))),
    HydraIcons.Award,
    Color.White,
    R.string.settings_app_icon_locked_recap,
)

private val AppIcon.lock: Lock?
    get() = when (this) {
        AppIcon.Default, AppIcon.Hydra, AppIcon.Graphite, AppIcon.Bone, AppIcon.Christmas -> null
        AppIcon.Cloud, AppIcon.CloudTeal, AppIcon.CloudDesktop -> CloudLock
        AppIcon.Neo -> NeoLock
        AppIcon.Recap2026 -> RecapLock
    }

private val AppIcon.label: String
    @Composable get() = stringResource(
        when (this) {
            AppIcon.Default -> R.string.settings_app_icon_default
            AppIcon.Hydra -> R.string.settings_app_icon_hydra
            AppIcon.Graphite -> R.string.settings_app_icon_graphite
            AppIcon.Bone -> R.string.settings_app_icon_bone
            AppIcon.Christmas -> R.string.settings_app_icon_christmas
            AppIcon.Cloud -> R.string.settings_app_icon_cloud
            AppIcon.CloudTeal -> R.string.settings_app_icon_cloud_teal
            AppIcon.CloudDesktop -> R.string.settings_app_icon_cloud_desktop
            AppIcon.Neo -> R.string.settings_app_icon_neo
            AppIcon.Recap2026 -> R.string.settings_app_icon_recap_2026
        },
    )

private class Motion(val times: FloatArray, val easing: Easing, vararg val tracks: FloatArray) {
    fun value(track: Int, progress: Float): Float {
        val values = tracks[track]
        val end = (1 until times.size).firstOrNull { progress <= times[it] } ?: return values.last()
        val fraction = easing.transform((progress - times[end - 1]) / (times[end] - times[end - 1]))
        return values[end - 1] + (values[end] - values[end - 1]) * fraction
    }
}

private val Hop = Motion(
    floatArrayOf(0f, 0.25f, 0.55f, 0.8f, 1f),
    SpringEasing,
    floatArrayOf(1f, 1.06f, 0.96f, 1.03f, 1f),
    floatArrayOf(1f, 0.86f, 1.08f, 0.97f, 1f),
    floatArrayOf(0f, 4f, -12f, 0f, 0f),
)

private val Shake = Motion(
    floatArrayOf(0f, 0.2f, 0.4f, 0.6f, 0.8f, 1f),
    FastOutSlowInEasing,
    floatArrayOf(0f, -6f, 5f, -3f, 2f, 0f),
    floatArrayOf(0f, -4f, 3f, 0f, 0f, 0f),
)

@Composable
internal fun AppIconGrid(
    current: AppIcon,
    cloudMember: Boolean,
    badges: Set<String>,
    onPick: (AppIcon) -> Unit,
    onLockedTap: (AppIcon) -> Unit,
) {
    val animate = rememberAnimationsEnabled()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = 4.dp, vertical = 8.dp)) {
        AppIcon.entries.chunked(COLUMNS).forEach { row ->
            Row(Modifier.fillMaxWidth()) {
                row.forEach { icon ->
                    val lock = if (icon.isAvailable(cloudMember, badges)) null else icon.lock
                    val reason = lock?.let { stringResource(it.reason) }
                    AppIconCell(
                        icon = icon,
                        selected = icon == current,
                        lock = lock,
                        reason = reason,
                        animate = animate,
                        onClick = {
                            if (reason == null) {
                                onPick(icon)
                            } else {
                                onLockedTap(icon)
                                scope.launch {
                                    snackbar.currentSnackbarData?.dismiss()
                                    snackbar.showSnackbar(reason)
                                }
                            }
                        },
                        modifier = Modifier.weight(1f),
                    )
                }
                repeat(COLUMNS - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun AppIconCell(
    icon: AppIcon,
    selected: Boolean,
    lock: Lock?,
    reason: String?,
    animate: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val scope = rememberCoroutineScope()
    val hop = remember { Animatable(1f) }
    val shake = remember { Animatable(1f) }
    val ring by animateFloatAsState(
        targetValue = if (selected) 1f else 0f,
        animationSpec = if (animate) spring(dampingRatio = RING_DAMPING, stiffness = Spring.StiffnessMediumLow) else snap(),
        label = "ring",
    )
    val dim by animateFloatAsState(
        targetValue = if (lock != null) 1f else 0f,
        animationSpec = if (animate) tween(DIM_MILLIS) else snap(),
        label = "dim",
    )
    val label = icon.label
    val description = when {
        reason != null -> stringResource(R.string.settings_app_icon_locked, label, reason)
        selected -> stringResource(R.string.settings_app_icon_selected, label)
        else -> label
    }
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button) {
                if (animate) {
                    val (motion, millis) = if (lock == null) hop to HOP_MILLIS else shake to SHAKE_MILLIS
                    scope.launch {
                        motion.snapTo(0f)
                        motion.animateTo(1f, tween(millis, easing = LinearEasing))
                    }
                }
                onClick()
            }
            .semantics { contentDescription = description }
            .padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(
            Modifier
                .size(IconSize)
                .graphicsLayer {
                    translationX = Shake.value(0, shake.value).dp.toPx()
                    rotationZ = Shake.value(1, shake.value)
                }
                .drawBehind {
                    if (ring <= 0f) return@drawBehind
                    val width = RingWidth.toPx()
                    drawCircle(
                        color = HydraColors.Muted,
                        radius = (size.minDimension / 2 + RingGap.toPx() + width / 2) * (RING_START_SCALE + (1 - RING_START_SCALE) * ring),
                        alpha = ring.coerceIn(0f, 1f),
                        style = Stroke(width),
                    )
                },
        ) {
            Image(
                bitmap = rememberLauncherIcon(icon),
                contentDescription = null,
                colorFilter = dimmed(dim),
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = Hop.value(0, hop.value)
                        scaleY = Hop.value(1, hop.value)
                        translationY = Hop.value(2, hop.value).dp.toPx()
                    }
                    .clip(CircleShape),
            )
            if (lock != null) LockBadge(lock, Modifier.align(Alignment.TopEnd).offset(x = 6.dp, y = (-6).dp))
        }
        Text(
            text = label,
            style = MaterialTheme.typography.labelMedium,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            color = when {
                lock != null -> HydraColors.Disabled
                selected -> HydraColors.Muted
                else -> HydraColors.Secondary
            },
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.clearAndSetSemantics {},
        )
    }
}

@Composable
private fun LockBadge(lock: Lock, modifier: Modifier = Modifier) {
    Box(
        modifier
            .size(24.dp)
            .background(HydraColors.SurfaceLow, CircleShape)
            .padding(2.dp)
            .background(lock.brush, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(lock.glyph, contentDescription = null, tint = lock.tint, modifier = Modifier.size(12.dp))
    }
}

private fun dimmed(amount: Float): ColorFilter? {
    if (amount <= 0f) return null
    val matrix = ColorMatrix().apply { setToSaturation(1f - LOCKED_DESATURATION * amount) }
    val brightness = 1f - LOCKED_DARKENING * amount
    for (i in 0 until 15) matrix.values[i] *= brightness
    return ColorFilter.colorMatrix(matrix)
}

@Composable
private fun rememberLauncherIcon(icon: AppIcon): ImageBitmap {
    val context = LocalContext.current
    val pixels = with(LocalDensity.current) { IconSize.roundToPx() }
    return remember(icon, pixels) {
        context.packageManager
            .getActivityInfo(icon.launcherEntry(context), PackageManager.MATCH_DISABLED_COMPONENTS)
            .loadIcon(context.packageManager)
            .toBitmap(pixels, pixels)
            .asImageBitmap()
    }
}
