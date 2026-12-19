package gg.hydralauncher.mobile.feature.onboarding

import android.os.Build
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

private const val HOP_MS = 700
private const val SQUINT_SHARE = 500f / HOP_MS
private const val BLINK_MS = 4_800f
private const val BAR_SCALE = 0.3f

private val HopLift = Track(EaseStage, 0f to 0f, 0.3f to -14f, 0.55f to 0f, 0.75f to -3f, 1f to 0f)
private val HopWidth = Track(EaseStage, 0f to 1f, 0.3f to 1.04f, 0.55f to 1.06f, 0.75f to 1f)
private val HopHeight = Track(EaseStage, 0f to 1f, 0.3f to 0.96f, 0.55f to 0.92f, 0.75f to 1f)
private val Squint = Track(EaseOut, 0f to 1f, 0.25f to 0.25f, 0.55f to 0.25f, 1f to 1f)
private val Blink = Track(EaseInOut, 0f to 1f, 0.93f to 1f, 0.955f to 0.08f, 1f to 1f)
private val DoubleBlink = Track(EaseInOut, 0f to 1f, 0.48f to 1f, 0.53f to 0.08f, 0.58f to 1f, 0.66f to 1f, 0.71f to 0.08f, 0.76f to 1f)
private val GlanceX = Track(EaseInOut, 0f to 0f, 0.18f to 0f, 0.28f to -1.8f, 0.46f to -1.8f, 0.56f to 1.8f, 0.74f to 1.8f, 0.84f to 0f)
private val GlanceY = Track(EaseInOut, 0f to 0f, 0.18f to 0f, 0.28f to 0.4f, 0.74f to 0.4f, 0.84f to 0f)

@Composable
internal fun Companion(step: Int, clock: FloatState, splashY: Float, barY: Float, modifier: Modifier = Modifier) {
    val docked by animateFloatAsState(if (step == 0) 0f else 1f, tween(1_000, easing = EaseStage), label = "companion")
    val gaze by animateFloatAsState(
        when (step) {
            0 -> 0f
            1 -> 1.3f
            2 -> 1.6f
            else -> 1.5f
        },
        tween(600, easing = EaseStage),
        label = "gaze",
    )
    val hop = remember { Animatable(1f) }
    var lastStep by remember { mutableIntStateOf(step) }
    LaunchedEffect(step) {
        if (lastStep != step) {
            lastStep = step
            hop.snapTo(0f)
            hop.animateTo(1f, tween(HOP_MS, easing = LinearEasing))
        }
    }
    val blink by remember {
        derivedStateOf {
            val time = clock.floatValue
            if (time < Splash.END) DoubleBlink.at(progress(time, 1_500f, 1_600f)) else Blink.at(((time - Splash.END) / BLINK_MS).mod(1f))
        }
    }
    val glance by remember {
        derivedStateOf {
            val progress = progress(clock.floatValue, 900f, 2_200f)
            Offset(GlanceX.at(progress), GlanceY.at(progress))
        }
    }
    val entrance by remember { derivedStateOf { eased(clock.floatValue, 100f, 900f, EaseStage) } }
    Canvas(
        modifier
            .size(120.dp, 110.dp)
            .graphicsLayer {
                translationY = lerp(splashY, barY, docked) - size.height / 2f
                scaleX = lerp(1f, BAR_SCALE, docked)
                scaleY = scaleX
            }
            .graphicsLayer {
                alpha = entrance
                translationY = (lerp(14f, 0f, entrance) + HopLift.at(hop.value)).dp.toPx()
                scaleX = lerp(0.86f, 1f, entrance) * HopWidth.at(hop.value)
                scaleY = lerp(0.86f, 1f, entrance) * HopHeight.at(hop.value)
            },
    ) {
        if (docked > 0f) {
            val reach = size.width * 0.75f
            drawCircle(
                Brush.radialGradient(listOf(Color.White.copy(alpha = 0.1f * docked.coerceAtMost(1f)), Color.Transparent), radius = reach),
                radius = reach,
            )
        }
        drawHydraMark(
            color = HydraColors.Muted,
            eyeColor = HydraColors.SurfaceLowest,
            look = glance + Offset(0f, gaze),
            squint = Squint.at((hop.value / SQUINT_SHARE).coerceAtMost(1f)),
            blink = blink,
        )
    }
}

@Composable
internal fun SplashWord(step: Int, clock: FloatState, top: Float, modifier: Modifier = Modifier) {
    val alpha by animateFloatAsState(if (step == 0) 1f else 0f, tween(500, easing = EaseStandard), label = "word")
    if (alpha <= 0f) return
    Text(
        buildAnnotatedString {
            append(stringResource(R.string.onboarding_hydra))
            append(" ")
            withStyle(SpanStyle(fontWeight = FontWeight.Light, color = HydraColors.Placeholder)) {
                append(stringResource(R.string.onboarding_companion))
            }
        },
        fontSize = 30.sp,
        lineHeight = 36.sp,
        letterSpacing = (-0.02).em,
        fontWeight = FontWeight.Bold,
        color = HydraColors.Muted,
        textAlign = TextAlign.Center,
        modifier = modifier.fillMaxWidth().graphicsLayer {
            val rise = eased(clock.floatValue, 1_900f, 1_000f, EaseStage)
            this.alpha = alpha * rise
            translationY = top + lerp(14f, 0f, rise).dp.toPx()
            val blur = lerp(17f, 0f, rise).dp.toPx()
            renderEffect = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && rise > 0f && blur >= 1f) BlurEffect(blur, blur, TileMode.Decal) else null
        },
    )
}
