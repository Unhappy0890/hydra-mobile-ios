package gg.hydralauncher.mobile.feature.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.tappableElement
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.ui.LegalLinks
import java.net.URI
import kotlin.math.abs
import kotlinx.coroutines.flow.first

private const val LAST_STEP = 3
private val SwipeDistance = 56.dp
private val SwipeVelocity = 400.dp
private val PanelMaxWidth = 480.dp
private val CopySlide = 12.dp
private val BarHeight = 48.dp

private class StepCopy(val eyebrow: Int, val title: Int, val titleEnd: Int, val body: Int)

private val ArtTextStyle = TextStyle(
    fontWeight = FontWeight.Normal,
    lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
    textMotion = TextMotion.Animated,
)

private val Copies = listOf(
    StepCopy(R.string.onboarding_library, R.string.onboarding_library_title, R.string.onboarding_library_title_end, R.string.onboarding_library_body),
    StepCopy(R.string.onboarding_friends, R.string.onboarding_friends_title, R.string.onboarding_friends_title_end, R.string.onboarding_friends_body),
    StepCopy(R.string.onboarding_account, R.string.onboarding_account_title, R.string.onboarding_account_title_end, R.string.onboarding_account_body),
)

/**
 * First-entrance flow: an animated splash that hands off to three swipeable steps
 * (library, friends and progress, sign in). Signing in flips the onboarding flag and
 * the app moves on to Home.
 */
@Composable
fun OnboardingRoute(viewModel: OnboardingViewModel = hiltViewModel()) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    OnboardingScreen(
        state = state,
        signInUrl = viewModel.signInUrl,
        onSignIn = viewModel::openSignIn,
        onCloseSignIn = viewModel::closeSignIn,
        isAuthCallback = viewModel::isAuthCallback,
        isSignInHost = viewModel::isSignInHost,
        onAuthCallback = viewModel::onAuthCallback,
    )
}

@Composable
internal fun OnboardingScreen(
    state: OnboardingUiState,
    signInUrl: String,
    onSignIn: () -> Unit,
    onCloseSignIn: () -> Unit,
    isAuthCallback: (String) -> Boolean,
    isSignInHost: (String) -> Boolean,
    onAuthCallback: (String) -> Unit,
) {
    val animations = rememberAnimationsEnabled()
    var step by rememberSaveable { mutableIntStateOf(if (animations) 0 else 1) }
    val clock = rememberStageClock(animations, running = !state.signInOpen)
    LaunchedEffect(Unit) {
        snapshotFlow { clock.floatValue >= Splash.END }.first { it }
        if (step == 0) step = 1
    }
    val enabled = step > 0 && !state.signInOpen
    val goTo: (Int) -> Unit = { if (enabled) step = it.coerceIn(1, LAST_STEP) }

    BackHandler(enabled = enabled && step > 1) { goTo(step - 1) }

    Box(Modifier.fillMaxSize().background(HydraColors.SurfaceLowest)) {
        ProvideTextStyle(ArtTextStyle) {
            BoxWithConstraints(
                Modifier
                    .fillMaxSize()
                    .then(if (state.signInOpen) Modifier.clearAndSetSemantics {} else Modifier)
                    .swipeSteps(enabled = enabled, onNext = { goTo(step + 1) }, onBack = { goTo(step - 1) }),
                contentAlignment = Alignment.TopCenter,
            ) {
                val density = LocalDensity.current
                val height = constraints.maxHeight.toFloat()
                val barTop = WindowInsets.statusBars.getTop(density).toFloat()
                val splashCenter = height * SPLASH_CENTER
                var panelTop by remember { mutableFloatStateOf(height * 0.6f) }
                val frame = StageFrame(constraints.maxWidth.toFloat(), barTop, panelTop, density.density)
                val barPadding = with(density) { barTop.toDp() } - 2.dp
                val splashing by remember { derivedStateOf { clock.floatValue < Splash.GONE } }

                StepArt(step, state, clock, frame)
                if (splashing) SplashTunnel(clock, Modifier.fillMaxSize().clearAndSetSemantics {})
                StepPanel(
                    step = step,
                    failed = state.signInFailed,
                    host = remember(signInUrl) { URI(signInUrl).host.orEmpty() },
                    enabled = enabled,
                    onNext = { goTo(step + 1) },
                    onSignIn = onSignIn,
                    modifier = Modifier.padding(top = barPadding + BarHeight),
                    copyModifier = Modifier.onGloballyPositioned {
                        panelTop = it.positionInParent().y + with(density) { (barPadding + BarHeight + CopySlide).toPx() }
                    },
                )
                Companion(step, clock, splashCenter, barTop + with(density) { 22.dp.toPx() })
                SplashWord(step, clock, top = splashCenter + with(density) { 70.dp.toPx() })
                StepBar(
                    step = step,
                    enabled = enabled,
                    onBack = { goTo(step - 1) },
                    onSkip = { goTo(LAST_STEP) },
                    modifier = Modifier.offset(y = barPadding),
                )
            }
        }

        AnimatedVisibility(
            visible = state.signInOpen,
            enter = fadeIn(tween(300)),
            exit = fadeOut(tween(260)),
        ) {
            Box(Modifier.fillMaxSize().background(HydraColors.Scrim))
        }
        AnimatedVisibility(
            visible = state.signInOpen,
            enter = slideInVertically(tween(420, easing = EaseStage)) { it },
            exit = slideOutVertically(tween(260, easing = EaseInOut)) { it },
        ) {
            SignInSheet(
                url = signInUrl,
                returning = state.returning,
                isAuthCallback = isAuthCallback,
                isSignInHost = isSignInHost,
                onAuthCallback = onAuthCallback,
                onClose = onCloseSignIn,
            )
        }
    }
}

@Composable
private fun Modifier.swipeSteps(enabled: Boolean, onNext: () -> Unit, onBack: () -> Unit): Modifier {
    var dragged by remember { mutableFloatStateOf(0f) }
    val density = LocalDensity.current
    val forward = if (LocalLayoutDirection.current == LayoutDirection.Ltr) -1f else 1f
    return draggable(
        state = rememberDraggableState { dragged += it },
        orientation = Orientation.Horizontal,
        enabled = enabled,
        onDragStarted = { dragged = 0f },
        onDragStopped = { velocity ->
            val flung = abs(velocity) > with(density) { SwipeVelocity.toPx() }
            val travel = if (flung) velocity else dragged
            if (flung || abs(dragged) > with(density) { SwipeDistance.toPx() }) {
                if (travel * forward > 0f) onNext() else onBack()
            }
        },
    )
}

@Composable
private fun StepArt(step: Int, state: OnboardingUiState, clock: FloatState, frame: StageFrame) {
    val wallAlpha by animateFloatAsState(if (step == 1) 1f else 0f, tween(900, easing = EaseStandard), label = "wall")
    val wallZoom by animateFloatAsState(
        when (step) {
            0 -> 0.82f
            1 -> 1f
            else -> 1.25f
        },
        tween(1_300, easing = EaseStage),
        label = "wallZoom",
    )
    LibraryWall(state.games, state.classics, clock, frame, { wallAlpha }, { wallZoom }, Modifier.fillMaxSize().clearAndSetSemantics {})
    OnboardingStage(step, state.games, clock, frame)
}

@Composable
private fun StepPanel(
    step: Int,
    failed: Boolean,
    host: String,
    enabled: Boolean,
    onNext: () -> Unit,
    onSignIn: () -> Unit,
    modifier: Modifier,
    copyModifier: Modifier,
) {
    val density = LocalDensity.current
    val navigation = with(density) { WindowInsets.navigationBars.getBottom(this).toDp() }
    val tappable = with(density) { WindowInsets.tappableElement.getBottom(this).toDp() }
    val shown by animateFloatAsState(if (step == 0) 0f else 1f, tween(500, easing = EaseStandard), label = "panel")
    val note by animateFloatAsState(if (step == LAST_STEP) 1f else 0f, tween(500, easing = EaseStandard), label = "note")
    Column(
        modifier
            .fillMaxHeight()
            .widthIn(max = PanelMaxWidth)
            .fillMaxWidth()
            .padding(horizontal = 24.dp)
            .padding(bottom = maxOf(navigation, tappable + 8.dp, 14.dp))
            .then(if (step == 0) Modifier.clearAndSetSemantics {} else Modifier),
        verticalArrangement = Arrangement.Bottom,
    ) {
        CopyStack(step, copyModifier)
        HydraButton(
            text = stringResource(if (step == LAST_STEP) R.string.onboarding_sign_in else R.string.onboarding_continue),
            onClick = {
                when {
                    !enabled -> Unit
                    step < LAST_STEP -> onNext()
                    note == 1f -> onSignIn()
                }
            },
            enabled = step > 0,
            height = 52.dp,
            contentColor = HydraColors.SurfaceLowest,
            textStyle = LocalTextStyle.current.merge(MaterialTheme.typography.labelLarge.copy(fontSize = 15.sp)),
            modifier = Modifier.padding(top = 42.dp - CopySlide).fillMaxWidth().alpha(shown),
        )
        Footnote(
            failed = failed,
            host = host,
            visible = step == LAST_STEP,
            enabled = enabled,
            modifier = Modifier.padding(top = 10.dp).graphicsLayer { alpha = note },
        )
    }
}

@Composable
private fun ColumnScope.CopyStack(step: Int, modifier: Modifier) {
    val density = LocalDensity.current
    val heights = remember { mutableStateListOf(0, 0, 0) }
    val current = (step - 1).coerceAtLeast(0)
    val indicatorTop by animateFloatAsState(
        (heights.max() - heights[current]).toFloat() + with(density) { (CopySlide + 4.dp).toPx() },
        tween(500, easing = EaseStage),
        label = "indicatorTop",
    )
    Box(modifier.weight(1f, fill = false), contentAlignment = Alignment.BottomStart) {
        Copies.forEachIndexed { index, copy ->
            StepText(copy, position = index + 1, step = step, modifier = Modifier.onSizeChanged { heights[index] = it.height })
        }
        StepIndicator(step, Modifier.align(Alignment.TopEnd).zIndex(2f).graphicsLayer { translationY = indicatorTop })
    }
}

@Composable
private fun StepText(copy: StepCopy, position: Int, step: Int, modifier: Modifier) {
    val shown = step == position
    val alpha by animateFloatAsState(if (shown) 1f else 0f, tween(500, easing = EaseStandard), label = "copy")
    val slide by animateFloatAsState(
        when {
            shown -> 0f
            step < position -> 1f
            else -> -1f
        },
        tween(700, easing = EaseStage),
        label = "copySlide",
    )
    val title = stringResource(copy.title)
    val titleEnd = stringResource(copy.titleEnd)
    Column(
        modifier
            .zIndex(if (shown) 1f else 0f)
            .fillMaxWidth()
            .then(if (shown) Modifier.semantics { paneTitle = "$title $titleEnd" } else Modifier.clearAndSetSemantics {})
            .verticalScroll(rememberScrollState())
            .padding(vertical = CopySlide)
            .graphicsLayer {
                this.alpha = alpha
                translationY = slide * CopySlide.toPx()
            },
    ) {
        Text(
            stringResource(copy.eyebrow),
            style = LocalTextStyle.current.merge(MaterialTheme.typography.labelMedium),
            color = HydraColors.Secondary,
            modifier = Modifier.padding(end = 72.dp),
        )
        Text(
            buildAnnotatedString {
                append(title)
                append("\n")
                withStyle(SpanStyle(fontWeight = FontWeight.Light, color = HydraColors.Placeholder)) { append(titleEnd) }
            },
            fontSize = 28.sp,
            lineHeight = 34.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = (-0.01).em,
            color = HydraColors.Muted,
            modifier = Modifier.padding(top = 10.dp).semantics { heading() },
        )
        Text(
            stringResource(copy.body),
            style = LocalTextStyle.current.merge(MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Normal)),
            color = HydraColors.Secondary,
            modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun StepIndicator(step: Int, modifier: Modifier) {
    val alpha by animateFloatAsState(if (step == 0) 0f else 1f, tween(600, easing = EaseStandard), label = "indicator")
    val description = stringResource(R.string.onboarding_step, step, LAST_STEP)
    Row(
        modifier.alpha(alpha).semantics { contentDescription = description },
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        for (position in 1..LAST_STEP) {
            val width by animateDpAsState(if (position == step) 22.dp else 10.dp, tween(400, easing = EaseStandard), label = "segment")
            val color by animateColorAsState(
                if (position <= step) HydraColors.Muted else Color.White.copy(alpha = 0.16f),
                tween(400, easing = EaseStandard),
                label = "segmentColor",
            )
            Box(Modifier.size(width, 3.dp).clip(RoundedCornerShape(2.dp)).background(color))
        }
    }
}

@Composable
private fun Footnote(failed: Boolean, host: String, visible: Boolean, enabled: Boolean, modifier: Modifier) {
    val uriHandler = LocalUriHandler.current
    val style = LocalTextStyle.current.merge(
        MaterialTheme.typography.labelSmall.copy(
            fontWeight = FontWeight.Normal,
            color = HydraColors.Placeholder,
            textAlign = TextAlign.Center,
        ),
    )
    Column(
        modifier.fillMaxWidth().then(if (visible) Modifier else Modifier.clearAndSetSemantics {}),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(contentAlignment = Alignment.Center) {
            Row(
                if (failed) Modifier.alpha(0f).clearAndSetSemantics {} else Modifier,
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(HydraIcons.Lock, contentDescription = null, tint = HydraColors.Placeholder, modifier = Modifier.size(11.dp))
                Text(stringResource(R.string.onboarding_sign_in_note, host), style = style)
            }
            Text(
                stringResource(R.string.onboarding_sign_in_failed),
                style = style,
                color = HydraColors.ErrorText,
                modifier = if (failed) Modifier.semantics { liveRegion = LiveRegionMode.Polite } else Modifier.alpha(0f).clearAndSetSemantics {},
            )
        }
        FlowRow(horizontalArrangement = Arrangement.Center) {
            FootnoteLink(stringResource(R.string.onboarding_terms_of_use), style, visible && enabled) {
                runCatching { uriHandler.openUri(LegalLinks.termsOfUse()) }
            }
            Text(" · ", style = style, modifier = Modifier.clearAndSetSemantics {})
            FootnoteLink(stringResource(R.string.onboarding_privacy_policy), style, visible && enabled) {
                runCatching { uriHandler.openUri(LegalLinks.privacyPolicy()) }
            }
        }
    }
}

@Composable
private fun FootnoteLink(text: String, style: TextStyle, enabled: Boolean, onClick: () -> Unit) {
    Text(
        text,
        style = style.copy(color = HydraColors.Body, textDecoration = TextDecoration.Underline),
        modifier = Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick),
    )
}

@Composable
private fun StepBar(step: Int, enabled: Boolean, onBack: () -> Unit, onSkip: () -> Unit, modifier: Modifier) {
    val alpha by animateFloatAsState(if (step == 0) 0f else 1f, tween(600, easing = EaseStandard), label = "bar")
    val backIcon = if (LocalLayoutDirection.current == LayoutDirection.Ltr) HydraIcons.ChevronLeft else HydraIcons.ChevronRight
    Box(modifier.fillMaxWidth().height(BarHeight).alpha(alpha).padding(start = 10.dp, end = 4.dp)) {
        if (step > 1) {
            Box(Modifier.align(Alignment.CenterStart)) {
                HydraTopBarButton(backIcon, stringResource(R.string.onboarding_back), onBack)
            }
        }
        if (step in 1 until LAST_STEP) {
            Box(
                Modifier
                    .align(Alignment.CenterEnd)
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(enabled = enabled, role = Role.Button, onClick = onSkip)
                    .sizeIn(minWidth = BarHeight, minHeight = BarHeight)
                    .padding(horizontal = 12.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(stringResource(R.string.onboarding_skip), style = LocalTextStyle.current.merge(MaterialTheme.typography.bodyMedium), color = HydraColors.Body)
            }
        }
    }
}
