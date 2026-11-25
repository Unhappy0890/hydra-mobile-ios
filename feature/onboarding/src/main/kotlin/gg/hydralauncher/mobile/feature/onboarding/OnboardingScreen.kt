package gg.hydralauncher.mobile.feature.onboarding

import androidx.activity.compose.BackHandler
import java.net.URI
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.ui.LegalLinks
import kotlin.math.min
import kotlinx.coroutines.launch

private const val PAGE_COUNT = 3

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
    // The intro plays once per launch; not again after rotation, never with animations off.
    var introPlayed by rememberSaveable { mutableStateOf(!animations) }
    val clock = remember { Animatable(if (introPlayed) Intro.END else 0f) }
    LaunchedEffect(state.ready) {
        if (!introPlayed && state.ready) {
            clock.animateTo(Intro.END, tween(Intro.END.toInt(), easing = LinearEasing))
            introPlayed = true
        }
    }
    val reveal = { clock.value - Intro.SPLASH }
    val overlayVisible by remember { derivedStateOf { clock.value < Intro.SPLASH + Intro.REVEAL } }
    val time = rememberFrameTime(running = animations)
    var tileBounds by remember { mutableStateOf<Rect?>(null) }

    val pagerState = rememberPagerState { PAGE_COUNT }
    val scope = rememberCoroutineScope()
    val goTo: (Int) -> Unit = { page -> scope.launch { pagerState.animateScrollToPage(page) } }

    BackHandler(enabled = pagerState.currentPage > 0 && !state.signInOpen) { goTo(pagerState.currentPage - 1) }

    Box(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HorizontalPager(
            state = pagerState,
            modifier = Modifier.fillMaxSize(),
            beyondViewportPageCount = 1,
            userScrollEnabled = !state.signInOpen,
        ) { page ->
            OnboardingPage(
                page = page,
                state = state,
                time = time,
                reveal = reveal,
                showTileLogo = { reveal() >= Intro.LANDING },
                onTileLogoPlaced = { tileBounds = it },
                onNext = { goTo(page + 1) },
                signInHost = remember(signInUrl) { URI(signInUrl).host.orEmpty() },
                onSignIn = onSignIn,
            )
        }

        OnboardingHeader(
            pagerState = pagerState,
            alpha = { eased(reveal(), 900f, 600f, EaseStandard) },
            onBack = { goTo(pagerState.currentPage - 1) },
            onStep = goTo,
            onSkip = { goTo(PAGE_COUNT - 1) },
        )

        AnimatedVisibility(
            visible = state.signInOpen,
            enter = fadeIn(tween(300)),
            exit = fadeOut(tween(260)),
        ) {
            Box(Modifier.fillMaxSize().background(HydraColors.Scrim))
        }
        AnimatedVisibility(
            visible = state.signInOpen,
            enter = slideInVertically(tween(420, easing = EasePop)) { it },
            exit = slideOutVertically(tween(260, easing = EaseIn)) { it },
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

        if (overlayVisible) {
            IntroOverlay(
                clock = { clock.value },
                games = state.games,
                tileBounds = { tileBounds },
                modifier = Modifier.blockTouchesWhile { clock.value < Intro.SPLASH },
            )
        }
    }
}

/** Swallows touches while [blocked] is true so the pager can't move under the splash. */
private fun Modifier.blockTouchesWhile(blocked: () -> Boolean): Modifier = pointerInput(Unit) {
    awaitPointerEventScope {
        while (true) {
            val event = awaitPointerEvent()
            if (blocked()) event.changes.forEach { it.consume() }
        }
    }
}

@Composable
private fun OnboardingPage(
    page: Int,
    state: OnboardingUiState,
    time: State<Long>,
    reveal: () -> Float,
    showTileLogo: () -> Boolean,
    onTileLogoPlaced: (Rect) -> Unit,
    onNext: () -> Unit,
    signInHost: String,
    onSignIn: () -> Unit,
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val scale = min(maxWidth / ArtWidth, maxHeight / 915.dp).coerceIn(0.7f, 1.2f)
        AmbientGlow(page, time, alpha = { if (page == 0) eased(reveal(), 200f, 1_400f, EaseStandard) else 1f })

        Box(
            Modifier
                .align(Alignment.TopCenter)
                .requiredSize(ArtWidth, ArtHeight)
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                    transformOrigin = TransformOrigin(0.5f, 0f)
                },
        ) {
            when (page) {
                0 -> LibraryArt(state.games, time, reveal, showTileLogo, onTileLogoPlaced)
                1 -> FriendsArt(state.games, time)
                else -> CoversMarquee(state.games, time)
            }
        }

        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 24.dp, end = 24.dp, bottom = if (page == 2) 16.dp else 32.dp)
                .graphicsLayer {
                    if (page == 0) {
                        val e = eased(reveal(), 700f, 700f, EasePop)
                        translationY = lerp(24.dp.toPx(), 0f, e)
                        alpha = e
                    }
                },
            verticalArrangement = Arrangement.spacedBy(28.dp),
        ) {
            when (page) {
                0 -> {
                    StepText(
                        title = stringResource(R.string.onboarding_library_title),
                        body = stringResource(R.string.onboarding_library_body),
                    )
                    HydraButton(stringResource(R.string.onboarding_next), onClick = onNext, height = 52.dp, modifier = Modifier.fillMaxWidth())
                }
                1 -> {
                    StepText(
                        title = stringResource(R.string.onboarding_friends_title),
                        body = stringResource(R.string.onboarding_friends_body),
                    )
                    HydraButton(stringResource(R.string.onboarding_next), onClick = onNext, height = 52.dp, modifier = Modifier.fillMaxWidth())
                }
                else -> {
                    StepText(
                        title = stringResource(R.string.onboarding_sign_in_title),
                        body = stringResource(R.string.onboarding_sign_in_body),
                    )
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        HydraButton(stringResource(R.string.onboarding_sign_in), onClick = onSignIn, height = 52.dp, modifier = Modifier.fillMaxWidth())
                        SignInNote(failed = state.signInFailed, host = signInHost)
                        LegalLinksRow()
                    }
                }
            }
        }
    }
}

@Composable
private fun StepText(title: String, body: String) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(
            title,
            style = MaterialTheme.typography.headlineMedium.copy(
                fontSize = 30.sp,
                lineHeight = 36.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.4).sp,
            ),
            color = HydraColors.Muted,
        )
        Text(
            body,
            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Normal),
            color = HydraColors.Body,
        )
    }
}

@Composable
private fun LegalLinksRow() {
    val uriHandler = LocalUriHandler.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        HydraTextButton(
            stringResource(R.string.onboarding_terms_of_use),
            onClick = { runCatching { uriHandler.openUri(LegalLinks.termsOfUse()) } },
            color = HydraColors.Secondary,
        )
        HydraTextButton(
            stringResource(R.string.onboarding_privacy_policy),
            onClick = { runCatching { uriHandler.openUri(LegalLinks.privacyPolicy()) } },
            color = HydraColors.Secondary,
        )
    }
}

@Composable
private fun SignInNote(failed: Boolean, host: String) {
    Row(
        Modifier.fillMaxWidth().height(28.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    ) {
        if (failed) {
            Text(stringResource(R.string.onboarding_sign_in_failed), fontSize = 12.sp, lineHeight = 16.sp, color = HydraColors.ErrorText)
        } else {
            Icon(HydraIcons.Lock, contentDescription = null, tint = HydraColors.Placeholder, modifier = Modifier.size(14.dp))
            Text(stringResource(R.string.onboarding_sign_in_note, host), fontSize = 12.sp, lineHeight = 16.sp, color = HydraColors.Placeholder)
        }
    }
}

@Composable
private fun OnboardingHeader(
    pagerState: PagerState,
    alpha: () -> Float,
    onBack: () -> Unit,
    onStep: (Int) -> Unit,
    onSkip: () -> Unit,
) {
    val page = pagerState.currentPage
    val statusBar = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    Box(Modifier.fillMaxWidth().graphicsLayer { this.alpha = alpha() }) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(statusBar + 96.dp)
                .background(Brush.verticalGradient(listOf(HydraColors.Background.copy(alpha = 0.8f), HydraColors.Background.copy(alpha = 0f)))),
        )
        Row(
            Modifier.fillMaxWidth().statusBarsPadding().height(64.dp).padding(horizontal = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.width(96.dp), contentAlignment = Alignment.CenterStart) {
                if (page > 0) {
                    HydraIconButton(
                        icon = HydraIcons.ArrowBack,
                        contentDescription = stringResource(R.string.onboarding_back),
                        onClick = onBack,
                        style = HydraIconButtonStyle.Plain,
                        size = 48.dp,
                        iconSize = 24.dp,
                        tint = HydraColors.Muted,
                    )
                } else {
                    Icon(
                        HydraIcons.HydraLogo,
                        contentDescription = stringResource(R.string.onboarding_hydra),
                        tint = HydraColors.Muted,
                        modifier = Modifier.padding(start = 10.dp).size(30.dp, 27.dp),
                    )
                }
            }
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.Center) {
                repeat(PAGE_COUNT) { step -> StepDot(step, selected = step == page, onClick = { onStep(step) }) }
            }
            Box(Modifier.width(96.dp), contentAlignment = Alignment.CenterEnd) {
                if (page < PAGE_COUNT - 1) HydraTextButton(stringResource(R.string.onboarding_skip), onClick = onSkip)
            }
        }
    }
}

@Composable
private fun StepDot(step: Int, selected: Boolean, onClick: () -> Unit) {
    val width by animateDpAsState(if (selected) 22.dp else 8.dp, tween(300), label = "dot")
    val color by animateColorAsState(
        if (selected) HydraColors.Muted else HydraColors.Muted.copy(alpha = 0.3f),
        tween(300),
        label = "dotColor",
    )
    val stepDescription = stringResource(R.string.onboarding_step, step + 1, PAGE_COUNT)
    Box(
        Modifier
            .size(30.dp, 44.dp)
            .semantics {
                contentDescription = stepDescription
                this.selected = selected
            }
            .clickable(role = Role.Tab, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(width, 6.dp).clip(RoundedCornerShape(3.dp)).background(color))
    }
}
