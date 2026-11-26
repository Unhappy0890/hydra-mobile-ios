package gg.hydralauncher.mobile.feature.game

import android.os.Build
import android.text.format.DateUtils
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.fromHtml
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraFavoriteButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.component.HydraTag
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.MinCoverWidth
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.StatItem
import gg.hydralauncher.mobile.core.designsystem.component.StatsCard
import gg.hydralauncher.mobile.core.designsystem.component.StatusBadge
import gg.hydralauncher.mobile.core.designsystem.component.WideLayoutMinWidth
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.component.rememberAnimationsEnabled
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.rowItemWidth
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.GameRegion
import gg.hydralauncher.mobile.core.model.HowLongToBeatEntry
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.SystemRequirements
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.MatureGameDialog
import gg.hydralauncher.mobile.core.ui.ReviewActions
import gg.hydralauncher.mobile.core.ui.ReviewActionsHost
import gg.hydralauncher.mobile.core.ui.ReviewCard
import gg.hydralauncher.mobile.core.ui.ReviewHeader
import gg.hydralauncher.mobile.core.ui.RowPageButtons
import gg.hydralauncher.mobile.core.ui.classicsBadgeLabel
import gg.hydralauncher.mobile.core.ui.formatCompact
import gg.hydralauncher.mobile.core.ui.formatPercent
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRating
import gg.hydralauncher.mobile.core.ui.matureCover
import gg.hydralauncher.mobile.core.ui.rememberReviewActions
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import kotlin.math.sqrt
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val HeroHeight = 280.dp
private val BookmarkBand = 10.dp
private val BookmarkInset = 36.dp
private val BookmarkShadow = Color(0x8C000000)
private val BookmarkColors = listOf(Color(0xFFF8C802), Color(0xFFFC5812), Color(0xFFFB0026), Color(0xFFC80078), Color(0xFF7300A4))

/** Scroll at which the hero is under the top bar: the artwork has faded out and the bar turns solid. */
private val HeroCollapse = HeroHeight - 96.dp
private val HeroLogoHeight = 96.dp

/** Where the logo starts in the list; it fades out as it slides under the top bar. */
private val HeroLogoTop = HeroHeight - 8.dp - HeroLogoHeight

/** Where the title starts in the list: below the hero and [GameTitle]'s top padding. */
private val TitleTop = HeroHeight + 12.dp

/** Height of [GameTopBar] below the status bar. */
internal val GameTopBarHeight = 64.dp
private val TitleRise = 8.dp
private val LibraryToggleHeight = 44.dp
private val ManualPillFill = Color(0xFF1F1F1F)
private val ManualPillBorder = Color(0xFF333333)
private const val LibraryToggleMillis = 250
private const val LibraryCheckMillis = 320
private val LibraryEasing = CubicBezierEasing(0.2f, 0f, 0f, 1f)

/** Overshoots a little, so the check pops in. */
private val LibraryCheckEasing = CubicBezierEasing(0.34f, 1.56f, 0.64f, 1f)
private val SimilarCoverWidth = 112.dp
private const val PREVIEW_ACHIEVEMENTS = 4
private const val PREVIEW_REVIEWS = 3
private val HeroAlignment = BiasAlignment(0f, -0.4f)

@Composable
internal fun GameScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onAchievementsClick: (gameId: String) -> Unit,
    onReviewsClick: (gameId: String) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onScreenshotsClick: (gameId: String, title: String, mine: Boolean) -> Unit,
    onRankingClick: (gameId: String, title: String, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onCloudSavesClick: (gameId: String, title: String) -> Unit,
    onRecompilationClick: (objectId: String, slug: String) -> Unit,
    onNextSuggestion: (gameId: String) -> Unit = {},
    viewModel: GameViewModel = hiltViewModel(),
    rankingViewModel: GameRankingViewModel = hiltViewModel(),
    recompilationsViewModel: GameRecompilationsViewModel = hiltViewModel(),
) {
    val recompilations by recompilationsViewModel.recompilations.collectAsStateWithLifecycle()
    val ranking by rankingViewModel.uiState.collectAsStateWithLifecycle()
    val cloudActive by viewModel.cloudActive.collectAsStateWithLifecycle()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val screenshots by viewModel.screenshots.collectAsStateWithLifecycle()
    val unmetered by viewModel.unmetered.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()

    val addedMessage = stringResource(R.string.game_added_snackbar)
    val removedMessage = stringResource(R.string.game_removed_snackbar)
    val offlineMessage = stringResource(R.string.game_offline)
    val undoLabel = stringResource(R.string.game_undo)
    val submittedMessage = stringResource(R.string.game_review_submitted)
    val submitFailedMessage = stringResource(R.string.game_review_submit_failed)
    LaunchedEffect(viewModel) {
        viewModel.reviewResults.collect { posted -> snackbar.showSnackbar(if (posted) submittedMessage else submitFailedMessage) }
    }
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()
    val signInToAdd = stringResource(R.string.game_sign_in_to_add)
    val signInToFavorite = stringResource(R.string.game_sign_in_to_favorite)
    val signInToReview = stringResource(R.string.game_sign_in_to_review)

    val heroUrl = (uiState as? GameUiState.Success)?.details?.game?.heroUrl
    val accent = rememberArtworkAccent(heroUrl)

    fun showSnackbar(message: String, undo: (() -> Unit)? = null) {
        scope.launch {
            val result = snackbar.showSnackbar(
                message = message,
                actionLabel = if (undo != null) undoLabel else null,
                duration = SnackbarDuration.Short,
            )
            if (result == SnackbarResult.ActionPerformed) undo?.invoke()
        }
    }

    val reviewActions = rememberReviewActions(onVote = viewModel::voteReview, onDelete = viewModel::deleteReview, onReport = viewModel::reportReview)
    ReviewActionsHost(reviewActions)
    val hasReviewed by viewModel.hasReviewed.collectAsStateWithLifecycle()
    LifecycleResumeEffect(account.signedIn) {
        viewModel.loadReviewed(account.signedIn)
        onPauseOrDispose {}
    }
    val promptDismissedAt by viewModel.reviewPromptDismissedAt.collectAsStateWithLifecycle()
    val reviewGate = (uiState as? GameUiState.Success)?.details
        ?.let { reviewGateOf(it, account.signedIn, hasReviewed, promptDismissedAt) }
        ?: ReviewGate()
    Box(Modifier.fillMaxSize()) {
        GameContent(
            uiState = uiState,
            accent = accent,
            reviewActions = reviewActions,
            screenshots = screenshots,
            unmetered = unmetered,
            onScreenshotClick = onScreenshotClick,
            onScreenshotsClick = { title, mine -> onScreenshotsClick(viewModel.gameId, title, mine) },
            recompilationsSection = if (recompilations.isNotEmpty()) {
                { GameRecompilationsSection(recompilations, onClick = { onRecompilationClick(it.objectId, it.slug) }) }
            } else {
                null
            },
            cloudSection = if (cloudActive) {
                { title -> GameCloudEntry(onClick = { onCloudSavesClick(viewModel.gameId, title) }) }
            } else {
                null
            },
            rankingSection = if (ranking.visible) {
                { title ->
                    GameRankingSection(
                        state = ranking,
                        onPeriod = rankingViewModel::setPeriod,
                        onScope = rankingViewModel::setScope,
                        onRetry = rankingViewModel::retry,
                        onMetric = rankingViewModel::selectMetric,
                        onProfileClick = { onProfileClick(it.toSummary()) },
                        onViewFull = { onRankingClick(rankingViewModel.gameId, title, ranking.period, ranking.scope) },
                    )
                }
            } else {
                null
            },
            onBack = onBack,
            onRetry = {
                viewModel.retry()
                recompilationsViewModel.retry()
            },
            onGameClick = onGameClick,
            onAddToLibrary = {
                if (!account.signedIn) {
                    promptSignIn(signInToAdd)
                } else if (viewModel.isOffline) {
                    showSnackbar(offlineMessage)
                } else if (viewModel.addToLibrary()) {
                    showSnackbar(addedMessage) { viewModel.undoAdd() }
                }
            },
            onRemoveFromLibrary = {
                if (viewModel.isOffline) {
                    showSnackbar(offlineMessage)
                } else if (viewModel.removeFromLibrary()) {
                    showSnackbar(removedMessage) { viewModel.undoRemove() }
                }
            },
            onToggleFavorite = { if (viewModel.isOffline) showSnackbar(offlineMessage) else viewModel.toggleFavorite() },
            // Favoriting a game that isn't in the library adds it first, so the heart always works.
            onAddAsFavorite = {
                if (!account.signedIn) {
                    promptSignIn(signInToFavorite)
                } else if (viewModel.isOffline) {
                    showSnackbar(offlineMessage)
                } else if (viewModel.addToLibrary(favorite = true)) {
                    showSnackbar(addedMessage) { viewModel.undoAdd() }
                }
            },
            onProfileClick = onProfileClick,
            onSeeAllAchievements = { onAchievementsClick(viewModel.gameId) },
            onSeeAllReviews = { onReviewsClick(viewModel.gameId) },
            onReviewClick = { reviewId -> onReviewClick(viewModel.gameId, reviewId) },
            onRate = { score -> if (account.signedIn) viewModel.openReview(score) else promptSignIn(signInToReview) },
            onReviewScoreChange = viewModel::setReviewScore,
            onReviewTextChange = viewModel::setReviewText,
            onSubmitReview = viewModel::submitReview,
            onDismissReview = viewModel::dismissReview,
            reviewGate = reviewGate,
            onDismissReviewPrompt = viewModel::dismissReviewPrompt,
        )
        if (viewModel.fromSurprise) {
            HydraButton(
                text = stringResource(R.string.game_next_suggestion),
                onClick = { viewModel.takeSuggestion(onNextSuggestion) },
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.Shuffle,
                height = 44.dp,
                containerColor = HydraColors.Background,
                modifier = Modifier.align(Alignment.BottomEnd).navigationBarsPadding().padding(16.dp),
            )
        }
    }
}

@Composable
internal fun GameContent(
    uiState: GameUiState,
    accent: AccentColors,
    reviewActions: ReviewActions,
    screenshots: GameScreenshotPreview?,
    unmetered: Boolean,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onScreenshotsClick: (title: String, mine: Boolean) -> Unit,
    rankingSection: (@Composable (title: String) -> Unit)?,
    cloudSection: (@Composable (title: String) -> Unit)?,
    recompilationsSection: (@Composable () -> Unit)?,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onGameClick: (String) -> Unit,
    onAddToLibrary: () -> Unit,
    onRemoveFromLibrary: () -> Unit,
    onToggleFavorite: () -> Unit,
    onAddAsFavorite: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onSeeAllAchievements: () -> Unit,
    onSeeAllReviews: () -> Unit,
    onReviewClick: (reviewId: String) -> Unit,
    onRate: (Int) -> Unit,
    onReviewScoreChange: (Int) -> Unit,
    onReviewTextChange: (String) -> Unit,
    onSubmitReview: () -> Unit,
    onDismissReview: () -> Unit,
    modifier: Modifier = Modifier,
    reviewGate: ReviewGate = ReviewGate(),
    onDismissReviewPrompt: () -> Unit = {},
) {
    Box(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        when (uiState) {
            GameUiState.Loading -> {
                GameLoading()
                GameTopBar(title = "", onBack = onBack)
            }

            GameUiState.NotFound -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = 64.dp)) {
                    EmptyState(
                        icon = HydraIcons.Search,
                        title = stringResource(R.string.game_not_found),
                        message = stringResource(R.string.game_not_found_message),
                        action = {
                            HydraButton(stringResource(R.string.game_back), onBack, style = HydraButtonStyle.Outline)
                        },
                    )
                }
                GameTopBar(title = "", onBack = onBack)
            }

            GameUiState.Error -> {
                Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = 64.dp)) {
                    EmptyState(
                        icon = HydraIcons.Info,
                        title = stringResource(R.string.game_error),
                        message = stringResource(R.string.game_error_message),
                        action = { HydraButton(stringResource(R.string.game_retry), onRetry) },
                    )
                }
                GameTopBar(title = "", onBack = onBack)
            }

            is GameUiState.Success -> {
                val listState = rememberLazyListState()
                val bar = rememberHeroBarState(listState, GameTopBarHeight)
                var ratingOpen by rememberSaveable { mutableStateOf(false) }
                val display = LocalDisplayPreferences.current
                var matureRevealed by rememberSaveable(uiState.details.game.id) { mutableStateOf(false) }
                val matureBlocked = uiState.details.game.isAdultOnly && !display.disableMatureContentAlert && !matureRevealed
                Box(Modifier.fillMaxSize().matureCover(matureBlocked, radius = 20.dp, dim = 0.3f)) {
                    CompositionLocalProvider(LocalDisplayPreferences provides if (matureBlocked) display.copy(autoplayTrailers = TrailerAutoplay.Off) else display) {
                        GameDetailsList(
                            state = uiState,
                            accent = accent,
                            reviewActions = reviewActions,
                            screenshots = screenshots,
                            unmetered = unmetered,
                            onScreenshotClick = onScreenshotClick,
                            onScreenshotsClick = onScreenshotsClick,
                            rankingSection = rankingSection,
                            cloudSection = cloudSection,
                            recompilationsSection = recompilationsSection,
                            listState = listState,
                            bar = bar,
                            onAddToLibrary = onAddToLibrary,
                            onRemoveFromLibrary = onRemoveFromLibrary,
                            onProfileClick = onProfileClick,
                            onSeeAllAchievements = onSeeAllAchievements,
                            onSeeAllReviews = onSeeAllReviews,
                            onReviewClick = onReviewClick,
                            onRate = onRate,
                            reviewGate = reviewGate,
                            onDismissReviewPrompt = onDismissReviewPrompt,
                            onGameClick = onGameClick,
                            onRatingClick = { ratingOpen = true },
                        )
                    }
                }
                if (matureBlocked) {
                    MatureGameDialog(uiState.details.game.title, onContinue = { matureRevealed = true }, onGoBack = onBack)
                }
                val details = uiState.details
                val signedIn = LocalAccountAccess.current.signedIn
                GameTopBar(
                    title = details.game.title,
                    onBack = onBack,
                    fill = { bar.fill(HeroHeight) },
                    titleShown = { bar.title(TitleTop) },
                    action = { scrimAlpha ->
                        HydraFavoriteButton(
                            favorite = details.isFavorite,
                            contentDescription = stringResource(
                                if (details.isFavorite) R.string.game_favorite_remove else R.string.game_favorite_add,
                            ),
                            onClick = if (details.inLibrary) onToggleFavorite else onAddAsFavorite,
                            enabled = signedIn,
                            scrimAlpha = scrimAlpha,
                        )
                    },
                )
                if (uiState.draft.isOpen) {
                    ReviewSheet(
                        gameTitle = uiState.details.game.title,
                        draft = uiState.draft,
                        onScoreChange = onReviewScoreChange,
                        onTextChange = onReviewTextChange,
                        onSubmit = onSubmitReview,
                        onDismiss = onDismissReview,
                    )
                }
                val pegi = uiState.details.game.pegi
                if (ratingOpen && pegi != null) {
                    PegiSheet(pegi, onDismiss = { ratingOpen = false })
                }
            }
        }
    }
}

@Composable
private fun GameDetailsList(
    state: GameUiState.Success,
    accent: AccentColors,
    reviewActions: ReviewActions,
    screenshots: GameScreenshotPreview?,
    unmetered: Boolean,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onScreenshotsClick: (title: String, mine: Boolean) -> Unit,
    rankingSection: (@Composable (title: String) -> Unit)?,
    cloudSection: (@Composable (title: String) -> Unit)?,
    recompilationsSection: (@Composable () -> Unit)?,
    listState: androidx.compose.foundation.lazy.LazyListState,
    bar: HeroBarState,
    onAddToLibrary: () -> Unit,
    onRemoveFromLibrary: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onSeeAllAchievements: () -> Unit,
    onSeeAllReviews: () -> Unit,
    onReviewClick: (reviewId: String) -> Unit,
    onRate: (Int) -> Unit,
    onGameClick: (String) -> Unit,
    onRatingClick: () -> Unit,
    reviewGate: ReviewGate = ReviewGate(),
    onDismissReviewPrompt: () -> Unit = {},
) {
    val details = state.details
    // The logo nearly always spells out the title, so the text title only stands in for a missing logo.
    var logoFailed by remember(details.game.logoUrl) { mutableStateOf(false) }
    val display = LocalDisplayPreferences.current
    val classic = details.game.shop == LibraryGame.CLASSICS_SHOP
    val classicsLayout = classic && !display.classicsUseHeroLayout
    var bookmarkPlayed by rememberSaveable(details.game.id) { mutableStateOf(false) }
    val bookmark: (@Composable () -> Unit)? = if (classic && !display.hideClassicsBookmark) {
        { ClassicsBookmark(played = bookmarkPlayed, onPlayed = { bookmarkPlayed = true }, modifier = Modifier.fillMaxSize().statusBarsPadding()) }
    } else {
        null
    }
    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        // Drawn over the bottom bar, so it clears the system navigation bar itself.
        contentPadding = PaddingValues(bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
    ) {
        item(key = "hero") {
            if (classicsLayout) {
                ClassicsHero(details.game, bar, bookmark)
            } else {
                GameHero(details.game, bar, onLogoError = { logoFailed = true }, bookmark = bookmark)
            }
        }
        item(key = "title") {
            GameTitle(
                game = details.game,
                showTitle = !classicsLayout && (details.game.logoUrl == null || logoFailed),
                inLibrary = details.inLibrary,
                accent = accent,
                onAddToLibrary = onAddToLibrary,
                onRemoveFromLibrary = onRemoveFromLibrary,
                playtimeMinutes = details.playtimeMinutes,
                lastPlayedAt = details.lastPlayedAt,
                manualPlaytime = details.manualPlaytime,
            )
        }
        if (details.media.isNotEmpty()) {
            item(key = "media") { MediaCarousel(details.media, unmetered, Modifier.padding(top = 24.dp)) }
        }
        if (reviewGate.showPrompt && details.reviews.none { it.isOwn }) {
            item(key = "review-prompt") {
                ReviewPromptCard(
                    onLater = onDismissReviewPrompt,
                    onYes = { onRate(0) },
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                )
            }
        }
        details.stats?.let { stats ->
            item(key = "stats") {
                StatsCard(
                    items = listOf(
                        StatItem(stringResource(R.string.game_stat_players), formatCompact(stats.activePlayers), HydraIcons.Players),
                        StatItem(
                            stringResource(R.string.game_stat_rating),
                            stats.rating?.let(::formatRating) ?: stringResource(R.string.game_no_value),
                            HydraIcons.Star,
                        ),
                    ),
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                )
            }
        }
        val description = details.game.description?.takeIf { it.isNotBlank() }
        if (description != null || details.game.genres.isNotEmpty()) {
            item(key = "about") { AboutSection(description, details.game.genres) }
        }
        recompilationsSection?.let { section ->
            item(key = "recompilations") { section() }
        }
        if (details.howLongToBeat.isNotEmpty()) {
            item(key = "hltb") { HowLongToBeatSection(details.howLongToBeat) }
        }
        details.protonDb?.let { rating ->
            item(key = "protondb") { ProtonDbSection(rating, details.game.id.substringAfter(':')) }
        }
        details.controllerSupport?.let { support ->
            item(key = "controller") { ControllerSupportSection(support) }
        }
        if (details.languages.isNotEmpty()) {
            item(key = "languages") { LanguagesSection(details.languages) }
        }
        if (details.achievementsTotal > 0) {
            item(key = "achievements") {
                AchievementsSection(
                    achievements = details.achievements,
                    total = details.achievementsTotal,
                    inLibrary = details.inLibrary,
                    onSeeAll = onSeeAllAchievements,
                )
            }
        }
        rankingSection?.let { section ->
            item(key = "ranking") { section(details.game.title) }
        }
        cloudSection?.let { section ->
            item(key = "cloud") { section(details.game.title) }
        }
        screenshots?.let { preview ->
            item(key = "screenshots") {
                GameScreenshotsSection(
                    preview = preview,
                    onScreenshotClick = onScreenshotClick,
                    onSeeAll = { onScreenshotsClick(details.game.title, preview.mine) },
                )
            }
        }
        item(key = "reviews-header") {
            ReviewsHeader(
                summary = details.reviewSummary,
                onRate = onRate.takeIf { reviewGate.canRate && details.reviews.none { it.isOwn } },
                locked = reviewGate.locked && details.reviews.none { it.isOwn },
                modifier = Modifier.padding(top = 16.dp),
            )
        }
        if (details.reviews.isEmpty()) {
            item(key = "reviews-empty") {
                EmptyState(
                    icon = HydraIcons.Message,
                    title = stringResource(R.string.game_no_reviews),
                    message = stringResource(R.string.game_no_reviews_message),
                )
            }
        } else {
            items(details.reviews.take(PREVIEW_REVIEWS), key = { it.id }) { review ->
                ReviewCard(
                    review = review,
                    header = ReviewHeader.Author,
                    onHeaderClick = { onProfileClick(review.author) },
                    onClick = { onReviewClick(review.id) },
                    onVote = reviewActions.voteOn(review),
                    onDelete = reviewActions.deleteOf(review),
                    onReport = reviewActions.reportOf(review),
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
                )
            }
            item(key = "reviews-all") {
                val reviewCount = maxOf(details.reviewSummary.count, details.reviews.size)
                HydraButton(
                    text = pluralStringResource(R.plurals.game_see_all_reviews, reviewCount, reviewCount),
                    onClick = onSeeAllReviews,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 16.dp, end = 16.dp, top = 8.dp),
                )
            }
        }
        if (details.similar.isNotEmpty()) {
            item(key = "similar") { SimilarGamesSection(details.similar, onGameClick) }
        }
        details.requirements?.let { requirements ->
            item(key = "requirements") { RequirementsSection(requirements) }
        }
        item(key = "details") { DetailsSection(details.game, onRatingClick, regions = details.regions) }
    }
}

/**
 * Back, title and an optional trailing [action] over the hero. [fill] is how solid the bar is and
 * [titleShown] how far its title has faded in, both 0 to 1 and read at draw time so they follow
 * the scroll; the scrim behind the buttons fades out as the bar fills in, and [action] gets that
 * scrim's alpha for its own button.
 */
@Composable
internal fun GameTopBar(
    title: String,
    onBack: () -> Unit,
    fill: () -> Float = { 0f },
    titleShown: () -> Float = { 0f },
    action: @Composable (scrimAlpha: () -> Float) -> Unit = {},
) {
    val buttonScrim = { 1f - fill() }
    Column(Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .drawBehind { drawRect(HydraColors.Background, alpha = fill()) }
                .statusBarsPadding()
                .height(GameTopBarHeight)
                .padding(horizontal = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            HydraIconButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.game_back),
                onClick = onBack,
                style = HydraIconButtonStyle.Scrim,
                size = 40.dp,
                iconSize = 22.dp,
                tint = HydraColors.Muted,
                scrimAlpha = buttonScrim,
            )
            Text(
                text = title,
                style = MaterialTheme.typography.titleMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .weight(1f)
                    // Rises into place as the page's own title slides under the bar.
                    .graphicsLayer {
                        val shown = titleShown()
                        alpha = shown
                        translationY = (1f - shown) * TitleRise.toPx()
                    },
            )
            action(buttonScrim)
        }
        Box(
            Modifier
                .fillMaxWidth()
                .height(TopBarFade)
                .drawBehind { drawRect(TopBarFadeBrush, alpha = fill()) },
        )
    }
}

private val TopBarFade = 12.dp
private const val DescriptionCollapsedLines = 5
private val DescriptionFade = 24.dp
private val TopBarFadeBrush = Brush.verticalGradient(listOf(HydraColors.Background, Color.Transparent))

/**
 * Artwork pinned under the page, fading out as it scrolls; the logo scrolls with the content and
 * fades out as it slides under the top bar.
 */
@Composable
private fun GameHero(game: Game, bar: HeroBarState, onLogoError: () -> Unit, bookmark: (@Composable () -> Unit)?) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight),
    ) {
        Box(Modifier.fillMaxSize().heroScrollFade(bar::scrolled, HeroCollapse)) {
            NetworkImage(
                url = game.heroUrl,
                contentDescription = null,
                alignment = HeroAlignment,
                modifier = Modifier.fillMaxSize(),
            )
            // Status bar scrim stays with the artwork.
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Brush.verticalGradient(0f to Color(0x8C151515), 0.3f to Color.Transparent)),
            )
            bookmark?.invoke()
        }
        // The bottom fade rides with the item, so the artwork always melts into the content.
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to HydraColors.Background)),
        )
        if (game.logoUrl != null) {
            AsyncImage(
                model = game.logoUrl,
                contentDescription = game.title,
                contentScale = ContentScale.Fit,
                alignment = Alignment.BottomStart,
                onError = { onLogoError() },
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .padding(start = 16.dp, bottom = 8.dp)
                    .size(width = 200.dp, height = HeroLogoHeight)
                    .graphicsLayer { alpha = 1f - bar.slidUnder(HeroLogoTop, HeroLogoHeight) }
                    .semantics { heading() },
            )
        }
    }
}

@Composable
private fun ClassicsHero(game: Game, bar: HeroBarState, bookmark: (@Composable () -> Unit)?) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight),
    ) {
        Box(Modifier.fillMaxSize().heroScrollFade(bar::scrolled, HeroCollapse)) {
            NetworkImage(
                url = game.coverUrl.takeIf { it.isNotBlank() },
                contentDescription = null,
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = 1.1f
                        scaleY = 1.1f
                    }
                    .blur(24.dp),
            )
            val blurs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
            Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = if (blurs) 0.48f else 0.72f)))
            bookmark?.invoke()
        }
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0.6f to Color.Transparent, 1f to HydraColors.Background)),
        )
        Row(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(start = 16.dp, end = 64.dp, top = 48.dp, bottom = 12.dp)
                .graphicsLayer { alpha = 1f - bar.slidUnder(HeroLogoTop, HeroLogoHeight) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            val coverShape = RoundedCornerShape(4.dp)
            Box(
                Modifier
                    .size(width = 110.dp, height = 132.dp)
                    .shadow(6.dp, coverShape)
                    .clip(coverShape)
                    .border(1.dp, Color.White.copy(alpha = 0.12f), coverShape),
                contentAlignment = Alignment.Center,
            ) {
                NetworkImage(
                    url = game.coverUrl.takeIf { it.isNotBlank() },
                    contentDescription = null,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.fillMaxSize(),
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    game.title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    color = HydraColors.Muted,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.semantics { heading() },
                )
                val platform = classicsBadgeLabel(game.platform) ?: game.platform
                if (!platform.isNullOrBlank()) {
                    Box(
                        Modifier
                            .height(24.dp)
                            .background(Color.Black.copy(alpha = 0.24f), RoundedCornerShape(4.dp))
                            .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(4.dp))
                            .padding(horizontal = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(platform, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1)
                    }
                }
            }
        }
    }
}

@Composable
private fun ClassicsBookmark(played: Boolean, onPlayed: () -> Unit, modifier: Modifier = Modifier) {
    val reveal = remember { BookmarkColors.map { Animatable(if (played) 1f else 0f) } }
    LaunchedEffect(Unit) {
        if (played) return@LaunchedEffect
        coroutineScope {
            reveal.forEachIndexed { index, band ->
                launch {
                    delay(index * 120L)
                    band.animateTo(1f, tween(320, easing = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)))
                }
            }
        }
        onPlayed()
    }
    Canvas(modifier.clipToBounds()) {
        val thickness = BookmarkBand.toPx()
        val first = BookmarkInset.toPx()
        val step = thickness * sqrt(2f)
        BookmarkColors.forEachIndexed { index, color ->
            val reach = first + step * index
            val start = Offset(size.width - reach - thickness, -thickness)
            val end = Offset(size.width + thickness, reach + thickness)
            drawLine(BookmarkShadow, start, end, strokeWidth = thickness)
            val progress = reveal[index].value
            if (progress > 0f) {
                val fromStart = index % 2 == 1
                val from = if (fromStart) start else end
                val to = if (fromStart) end else start
                drawLine(color, from, from + (to - from) * progress, strokeWidth = thickness)
            }
        }
    }
}

/**
 * The text title when there's no logo, then one line: the library toggle and the byline. The
 * toggle keeps one size in both states, so adding the game moves nothing.
 */
@Composable
private fun GameTitle(
    game: Game,
    showTitle: Boolean,
    inLibrary: Boolean,
    accent: AccentColors,
    onAddToLibrary: () -> Unit,
    onRemoveFromLibrary: () -> Unit,
    playtimeMinutes: Int = 0,
    lastPlayedAt: Long? = null,
    manualPlaytime: Boolean = false,
) {
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (showTitle) {
            Text(
                game.title,
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.semantics { heading() },
            )
        }
        if (game.byline.isNotEmpty()) {
            Text(
                game.byline,
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Row(
            modifier = Modifier.padding(vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            LibraryToggle(inLibrary, accent, onClick = if (inLibrary) onRemoveFromLibrary else onAddToLibrary)
            if (inLibrary) PlaytimeLine(playtimeMinutes, lastPlayedAt, manualPlaytime, Modifier.weight(1f))
        }
    }
}

@Composable
private fun PlaytimeLine(playtimeMinutes: Int, lastPlayedAt: Long?, manualPlaytime: Boolean, modifier: Modifier = Modifier) {
    val text = if (playtimeMinutes <= 0) {
        stringResource(R.string.game_not_played_yet)
    } else {
        val played = stringResource(R.string.game_played_for, formatPlaytime(playtimeMinutes))
        val last = lastPlayedAt?.let {
            stringResource(R.string.game_last_played, DateUtils.getRelativeTimeSpanString(it, System.currentTimeMillis(), DateUtils.DAY_IN_MILLIS).toString())
        }
        listOfNotNull(played, last).joinToString(" · ")
    }
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(HydraIcons.Clock, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(14.dp))
        Text(
            text,
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Body,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        if (manualPlaytime && playtimeMinutes > 0) ManualPlaytimePill()
    }
}

@Composable
private fun ManualPlaytimePill() {
    Box(
        Modifier
            .height(22.dp)
            .background(ManualPillFill, RoundedCornerShape(11.dp))
            .border(1.dp, ManualPillBorder, RoundedCornerShape(11.dp))
            .padding(horizontal = 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            stringResource(R.string.game_playtime_manual),
            style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Medium),
            color = HydraColors.Secondary,
            maxLines = 1,
        )
    }
}

/**
 * "Add to library" in the artwork accent, turning into the teal "In your library" mark: the fills
 * crossfade, the plus turns away and the check pops in. Both faces are always laid out, so the
 * toggle is as wide as the wider one whatever the state. Tapping the mark removes the game.
 */
@Composable
private fun LibraryToggle(inLibrary: Boolean, accent: AccentColors, onClick: () -> Unit) {
    val animate = rememberAnimationsEnabled()
    // Read in graphicsLayer, so the animation redraws without recomposing.
    val added = animateFloatAsState(
        targetValue = if (inLibrary) 1f else 0f,
        animationSpec = if (animate) tween(LibraryToggleMillis, easing = LibraryEasing) else snap(),
        label = "libraryToggle",
    )
    val check = animateFloatAsState(
        targetValue = if (inLibrary) 1f else 0.5f,
        animationSpec = if (animate) tween(LibraryCheckMillis, easing = LibraryCheckEasing) else snap(),
        label = "libraryCheck",
    )
    val shape = RoundedCornerShape(8.dp)
    Box(
        modifier = Modifier
            .height(LibraryToggleHeight)
            .clip(shape)
            .clickable(
                role = Role.Button,
                onClickLabel = if (inLibrary) stringResource(R.string.game_remove_from_library) else null,
                onClick = onClick,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .matchParentSize()
                .graphicsLayer { alpha = 1f - added.value }
                .background(accent.container),
        )
        Box(
            Modifier
                .matchParentSize()
                .graphicsLayer { alpha = added.value }
                .background(HydraColors.BrandTeal.copy(alpha = 0.14f))
                .border(1.dp, HydraColors.BrandTeal.copy(alpha = 0.5f), shape),
        )
        Row(
            modifier = Modifier
                .padding(horizontal = 14.dp)
                .graphicsLayer { alpha = 1f - added.value }
                .then(if (inLibrary) Modifier.clearAndSetSemantics {} else Modifier),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(
                HydraIcons.Plus,
                contentDescription = null,
                tint = accent.content,
                modifier = Modifier
                    .size(16.dp)
                    .graphicsLayer {
                        rotationZ = 90f * added.value
                        scaleX = 1f - 0.4f * added.value
                        scaleY = 1f - 0.4f * added.value
                    },
            )
            Text(
                stringResource(R.string.game_add_to_library),
                style = MaterialTheme.typography.labelLarge,
                color = accent.content,
                maxLines = 1,
            )
        }
        Row(
            modifier = Modifier
                .padding(horizontal = 14.dp)
                .graphicsLayer { alpha = added.value }
                .then(if (inLibrary) Modifier else Modifier.clearAndSetSemantics {}),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(
                HydraIcons.Check,
                contentDescription = null,
                tint = HydraColors.BrandTeal,
                modifier = Modifier
                    .size(16.dp)
                    .graphicsLayer {
                        scaleX = check.value
                        scaleY = check.value
                    },
            )
            Text(
                stringResource(R.string.game_in_library),
                style = MaterialTheme.typography.labelLarge,
                color = HydraColors.BrandTeal,
                maxLines = 1,
            )
        }
    }
}

/** The genres head the section, which keeps the top of the page to the logo and the library toggle. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AboutSection(description: String?, genres: List<String>) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    var overflowing by remember { mutableStateOf(false) }
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp)) {
        SectionTitle(stringResource(R.string.game_about))
        if (genres.isNotEmpty()) {
            FlowRow(
                modifier = Modifier.padding(top = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                genres.forEach { HydraTag(it) }
            }
        }
        if (description != null) {
            val fades = overflowing && !expanded
            Text(
                text = description,
                style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
                color = HydraColors.Body,
                maxLines = if (expanded) Int.MAX_VALUE else DescriptionCollapsedLines,
                overflow = TextOverflow.Clip,
                onTextLayout = { if (!expanded) overflowing = it.hasVisualOverflow },
                modifier = Modifier
                    .padding(top = 10.dp)
                    .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                    .drawWithContent {
                        drawContent()
                        if (fades) {
                            val fade = DescriptionFade.toPx()
                            drawRect(
                                Brush.verticalGradient(listOf(Color.Black, Color.Transparent), startY = size.height - fade, endY = size.height),
                                topLeft = Offset(0f, size.height - fade),
                                blendMode = BlendMode.DstIn,
                            )
                        }
                    },
            )
            if (overflowing || expanded) {
                HydraTextButton(
                    text = stringResource(if (expanded) R.string.game_show_less else R.string.game_read_more),
                    onClick = { expanded = !expanded },
                    color = HydraColors.Muted,
                    trailingIcon = if (expanded) HydraIcons.ChevronUp else HydraIcons.ChevronDown,
                    modifier = Modifier.offset(x = (-12).dp),
                )
            }
        }
    }
}

@Composable
private fun HowLongToBeatSection(entries: List<HowLongToBeatEntry>) {
    val uriHandler = LocalUriHandler.current
    val longest = entries.mapNotNull { it.hours }.maxOrNull()?.takeIf { it > 0 }
    Column(Modifier.padding(start = 16.dp, end = 16.dp)) {
        Row(Modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.game_hltb_title),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier
                    .weight(1f)
                    .semantics { heading() },
            )
            Row(
                modifier = Modifier
                    .height(48.dp)
                    .clickable(role = Role.Button) { uriHandler.openUri("https://howlongtobeat.com") }
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(stringResource(R.string.game_hltb_link), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
                Icon(HydraIcons.ExternalLink, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(12.dp))
            }
        }
        HydraCard(Modifier.fillMaxWidth()) {
            entries.forEachIndexed { index, entry ->
                if (index > 0) HydraDivider()
                Column(
                    Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Row {
                        Text(entry.category, style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f))
                        Text(entry.durationLabel, style = MaterialTheme.typography.titleSmall)
                    }
                    val progress = entry.hours?.let { hours -> longest?.let { (hours / it).toFloat() } }
                    if (progress != null || entry.accuracyPercent != null) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (progress != null) {
                                HydraProgressBar(
                                    progress = progress,
                                    modifier = Modifier.weight(1f),
                                    color = HydraColors.Body,
                                    trackColor = Color(0x14FFFFFF),
                                )
                            } else {
                                Spacer(Modifier.weight(1f))
                            }
                            entry.accuracyPercent?.let { accuracy ->
                                Text(
                                    stringResource(R.string.game_hltb_accuracy, accuracy),
                                    style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                                    color = HydraColors.Secondary,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AchievementsSection(
    achievements: List<Achievement>,
    total: Int,
    inLibrary: Boolean,
    onSeeAll: () -> Unit,
) {
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
        Row(Modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.game_achievements),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.semantics { heading() },
            )
            Text(
                pluralStringResource(R.plurals.game_achievements_count, total, total),
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Medium),
                color = HydraColors.Secondary,
                modifier = Modifier.padding(start = 8.dp),
            )
        }
        val unlocked = achievements.count { it.isUnlocked }
        val showHidden = LocalDisplayPreferences.current.showHiddenAchievementDescriptions
        Row(
            modifier = Modifier.padding(bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            HydraProgressBar(
                progress = if (inLibrary && total > 0) unlocked.toFloat() / total else 0f,
                modifier = Modifier.weight(1f),
                trackColor = Color(0x14FFFFFF),
            )
            Text(
                text = if (inLibrary) {
                    pluralStringResource(R.plurals.achievements_unlocked_of, total, unlocked, total)
                } else if (LocalAccountAccess.current.signedIn) {
                    stringResource(R.string.game_achievements_track_hint)
                } else {
                    stringResource(R.string.game_achievements_sign_in_hint)
                },
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
            )
        }
        // Latest unlocks first when owned; spoilers stay on the full page.
        achievements
            .filterNot { it.hidden && !it.isUnlocked && !showHidden }
            .let { visible -> if (inLibrary) visible.sortedByDescending { it.unlockedAt ?: Long.MIN_VALUE } else visible }
            .take(PREVIEW_ACHIEVEMENTS)
            .forEach { AchievementRow(it, locked = inLibrary && !it.isUnlocked, unlocked = inLibrary && it.isUnlocked) }
        HydraButton(
            text = stringResource(R.string.game_see_all_achievements),
            onClick = onSeeAll,
            style = HydraButtonStyle.Outline,
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 8.dp),
        )
    }
}

@Composable
private fun AchievementRow(achievement: Achievement, locked: Boolean, unlocked: Boolean = false) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(64.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(44.dp)) {
            AsyncImage(
                model = achievement.iconUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                colorFilter = if (locked) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0.2f) }) else null,
                modifier = Modifier
                    .fillMaxSize()
                    .clip(RoundedCornerShape(4.dp))
                    .background(HydraColors.SurfaceLow)
                    .alpha(if (locked) 0.6f else 1f),
            )
            if (locked || unlocked) {
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .offset(x = 4.dp, y = 4.dp)
                        .size(18.dp)
                        .background(HydraColors.Background, RoundedCornerShape(4.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        if (locked) HydraIcons.Lock else HydraIcons.Check,
                        contentDescription = stringResource(if (locked) R.string.game_achievement_locked else R.string.game_achievement_unlocked),
                        tint = if (locked) HydraColors.Secondary else HydraColors.Muted,
                        modifier = Modifier.size(11.dp),
                    )
                }
            }
        }
        Column(Modifier.weight(1f)) {
            Text(achievement.name, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val secondary = achievement.rarityPercent?.let { stringResource(R.string.game_achievement_rarity, formatPercent(it)) }
                ?: achievement.description
            if (!secondary.isNullOrBlank()) {
                Text(
                    secondary,
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        when {
            achievement.isRare -> StatusBadge(
                text = stringResource(R.string.game_achievement_rare),
                tone = HydraColors.Warning,
            )
            achievement.rarityPercent == null && achievement.points != null -> StatusBadge(
                text = stringResource(R.string.game_achievement_points, achievement.points!!),
                tone = HydraColors.Muted,
                textColor = HydraColors.Body,
            )
        }
    }
}

@Composable
private fun DetailsSection(game: Game, onRatingClick: () -> Unit, regions: List<GameRegion> = emptyList()) {
    val regionNames = regions.map { stringResource(it.labelRes) }.joinToString(", ").takeIf { it.isNotEmpty() }
    val rows = listOf(
        // Classics only: the console this release is for.
        stringResource(R.string.game_platform) to game.platform,
        stringResource(R.string.game_regions) to regionNames,
        stringResource(R.string.game_developer) to game.developer,
        stringResource(R.string.game_publisher) to game.publisher,
        stringResource(R.string.game_release_date) to game.releaseDate,
    ).mapNotNull { (label, value) -> value?.takeIf { it.isNotBlank() }?.let { label to it } }
    if (rows.isEmpty() && game.pegi == null) return
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp)) {
        SectionTitle(stringResource(R.string.game_details))
        HydraCard(
            Modifier
                .fillMaxWidth()
                .padding(top = 8.dp),
        ) {
            rows.forEachIndexed { index, (label, value) ->
                if (index > 0) HydraDivider()
                Row(
                    Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text(label, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                    Spacer(Modifier.weight(1f))
                    Text(value, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
            game.pegi?.let { pegi ->
                if (rows.isNotEmpty()) HydraDivider()
                AgeRatingRow(pegi, onClick = onRatingClick)
            }
        }
    }
}

private val GameRegion.labelRes: Int
    get() = when (this) {
        GameRegion.Usa -> R.string.game_region_usa
        GameRegion.Europe -> R.string.game_region_europe
        GameRegion.Japan -> R.string.game_region_japan
        GameRegion.Korea -> R.string.game_region_korea
        GameRegion.Asia -> R.string.game_region_asia
    }

private enum class RequirementLevel { Minimum, Recommended }

@Composable
private fun RequirementsSection(requirements: SystemRequirements) {
    val levels = listOfNotNull(
        RequirementLevel.Minimum.takeIf { requirements.minimumHtml != null },
        RequirementLevel.Recommended.takeIf { requirements.recommendedHtml != null },
    )
    var level by rememberSaveable { mutableStateOf(levels.first()) }
    val html = (if (level == RequirementLevel.Minimum) requirements.minimumHtml else requirements.recommendedHtml).orEmpty()
    val text = remember(html) { AnnotatedString.fromHtml(html.trim()) }
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle(stringResource(R.string.game_requirements))
        if (levels.size > 1) {
            HydraSegmented(
                options = levels,
                selected = level,
                label = { stringResource(if (it == RequirementLevel.Minimum) R.string.game_requirements_minimum else R.string.game_requirements_recommended) },
                onSelect = { level = it },
            )
        }
        HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(14.dp)) {
            Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
        }
    }
}

/** Horizontal row of 2:3 covers, like the desktop's "Similar games". */
@Composable
private fun SimilarGamesSection(games: List<Game>, onGameClick: (String) -> Unit) {
    val rowState = rememberLazyListState()
    BoxWithConstraints(Modifier.padding(top = 16.dp)) {
        // Tablets size covers from the width so a page of them fills the row, with ‹ › to page.
        val wide = maxWidth >= WideLayoutMinWidth
        val coverWidth = rowItemWidth(maxWidth, SimilarCoverWidth, MinCoverWidth, edgePadding = 16.dp, spacing = 12.dp)
        Column {
            SectionHeader(
                title = stringResource(R.string.game_similar),
                action = if (wide) {
                    { RowPageButtons(rowState, Modifier.padding(end = 12.dp)) }
                } else {
                    null
                },
            )
            LazyRow(
                state = rowState,
                contentPadding = PaddingValues(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                items(games, key = { it.id }) { game ->
                    Column(
                        modifier = Modifier
                            .width(coverWidth)
                            .clip(RoundedCornerShape(6.dp))
                            .clickable(role = Role.Button, onClickLabel = game.title) { onGameClick(game.id) },
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        GameCover(url = game.coverUrl, width = coverWidth)
                        Text(
                            game.title,
                            style = MaterialTheme.typography.bodySmall,
                            fontWeight = FontWeight.SemiBold,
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
internal fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.titleMedium,
        modifier = modifier.semantics { heading() },
    )
}

/** Shimmer-free skeleton that mirrors the page layout while details load. */
@Composable
private fun GameLoading() {
    val block = HydraColors.SurfaceLow
    Column(Modifier.fillMaxSize()) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(HeroHeight)
                .background(block),
        )
        Column(
            Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(Modifier.width(220.dp).height(28.dp).background(block, RoundedCornerShape(6.dp)))
            Box(Modifier.width(160.dp).height(18.dp).background(block, RoundedCornerShape(4.dp)))
            Box(Modifier.fillMaxWidth().height(48.dp).background(block, RoundedCornerShape(8.dp)))
            Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(block, RoundedCornerShape(8.dp)))
            Box(Modifier.fillMaxWidth().height(72.dp).background(block, RoundedCornerShape(8.dp)))
        }
    }
}
