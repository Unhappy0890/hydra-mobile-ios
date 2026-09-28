package gg.hydralauncher.mobile.feature.game

import android.content.Intent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.runtime.derivedStateOf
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTag
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.StatItem
import gg.hydralauncher.mobile.core.designsystem.component.StatsCard
import gg.hydralauncher.mobile.core.designsystem.component.StatusBadge
import gg.hydralauncher.mobile.core.designsystem.component.firstItemScroll
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.HowLongToBeatEntry
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ReviewCard
import gg.hydralauncher.mobile.core.ui.ReviewHeader
import gg.hydralauncher.mobile.core.ui.formatCompact
import gg.hydralauncher.mobile.core.ui.formatPercent
import gg.hydralauncher.mobile.core.ui.formatRating
import kotlinx.coroutines.launch

private val HeroHeight = 280.dp

/** Scroll at which the hero is under the top bar: the artwork has faded out and the bar turns solid. */
private val HeroCollapse = HeroHeight - 96.dp
private val SimilarCoverWidth = 112.dp
private const val PREVIEW_ACHIEVEMENTS = 4
private const val PREVIEW_REVIEWS = 3
private val HeroAlignment = BiasAlignment(0f, -0.4f)

@Composable
internal fun GameScreen(
    onBack: () -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onAchievementsClick: (gameId: String) -> Unit,
    onReviewsClick: (gameId: String) -> Unit,
    viewModel: GameViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val resources = LocalResources.current

    val addedMessage = stringResource(R.string.game_added_snackbar)
    val removedMessage = stringResource(R.string.game_removed_snackbar)
    val undoLabel = stringResource(R.string.game_undo)
    val submittedMessage = stringResource(R.string.game_review_submitted)
    val favoriteHint = stringResource(R.string.game_favorite_requires_library)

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

    GameContent(
        uiState = uiState,
        accent = accent,
        onBack = onBack,
        onRetry = viewModel::retry,
        onGameClick = onGameClick,
        onShare = { game ->
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, resources.getString(R.string.game_share_text, game.title))
            }
            context.startActivity(Intent.createChooser(send, null))
        },
        onAddToLibrary = {
            viewModel.addToLibrary()
            showSnackbar(addedMessage) { viewModel.removeFromLibrary() }
        },
        onRemoveFromLibrary = {
            viewModel.removeFromLibrary()
            showSnackbar(removedMessage) { viewModel.addToLibrary() }
        },
        onToggleFavorite = viewModel::toggleFavorite,
        onFavoriteUnavailable = { showSnackbar(favoriteHint) },
        onProfileClick = onProfileClick,
        onSeeAllAchievements = { onAchievementsClick(viewModel.gameId) },
        onSeeAllReviews = { onReviewsClick(viewModel.gameId) },
        onRate = viewModel::openReview,
        onReviewScoreChange = viewModel::setReviewScore,
        onReviewTextChange = viewModel::setReviewText,
        onSubmitReview = {
            viewModel.submitReview()
            showSnackbar(submittedMessage)
        },
        onDismissReview = viewModel::dismissReview,
    )
}

@Composable
internal fun GameContent(
    uiState: GameUiState,
    accent: AccentColors,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onGameClick: (String) -> Unit,
    onShare: (Game) -> Unit,
    onAddToLibrary: () -> Unit,
    onRemoveFromLibrary: () -> Unit,
    onToggleFavorite: () -> Unit,
    onFavoriteUnavailable: () -> Unit,
    onProfileClick: (String) -> Unit,
    onSeeAllAchievements: () -> Unit,
    onSeeAllReviews: () -> Unit,
    onRate: (Int) -> Unit,
    onReviewScoreChange: (Int) -> Unit,
    onReviewTextChange: (String) -> Unit,
    onSubmitReview: () -> Unit,
    onDismissReview: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        when (uiState) {
            GameUiState.Loading -> {
                GameLoading()
                GameTopBar(title = "", collapsed = false, onBack = onBack, onShare = null)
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
                GameTopBar(title = "", collapsed = false, onBack = onBack, onShare = null)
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
                GameTopBar(title = "", collapsed = false, onBack = onBack, onShare = null)
            }

            is GameUiState.Success -> {
                val listState = rememberLazyListState()
                val threshold = with(LocalDensity.current) { HeroCollapse.toPx() }
                val collapsed by remember {
                    derivedStateOf {
                        listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > threshold
                    }
                }
                GameDetailsList(
                    state = uiState,
                    accent = accent,
                    listState = listState,
                    onAddToLibrary = onAddToLibrary,
                    onRemoveFromLibrary = onRemoveFromLibrary,
                    onToggleFavorite = onToggleFavorite,
                    onFavoriteUnavailable = onFavoriteUnavailable,
                    onProfileClick = onProfileClick,
                    onSeeAllAchievements = onSeeAllAchievements,
                    onSeeAllReviews = onSeeAllReviews,
                    onRate = onRate,
                    onGameClick = onGameClick,
                )
                GameTopBar(
                    title = uiState.details.game.title,
                    collapsed = collapsed,
                    onBack = onBack,
                    onShare = { onShare(uiState.details.game) },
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
            }
        }
    }
}

@Composable
private fun GameDetailsList(
    state: GameUiState.Success,
    accent: AccentColors,
    listState: androidx.compose.foundation.lazy.LazyListState,
    onAddToLibrary: () -> Unit,
    onRemoveFromLibrary: () -> Unit,
    onToggleFavorite: () -> Unit,
    onFavoriteUnavailable: () -> Unit,
    onProfileClick: (String) -> Unit,
    onSeeAllAchievements: () -> Unit,
    onSeeAllReviews: () -> Unit,
    onRate: (Int) -> Unit,
    onGameClick: (String) -> Unit,
) {
    val details = state.details
    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(bottom = 24.dp),
    ) {
        item(key = "hero") { GameHero(details.game, scrolled = { listState.firstItemScroll() }) }
        item(key = "title") { GameTitle(details.game) }
        item(key = "actions") {
            GameActions(
                details = details,
                accent = accent,
                onAddToLibrary = onAddToLibrary,
                onRemoveFromLibrary = onRemoveFromLibrary,
                onToggleFavorite = onToggleFavorite,
                onFavoriteUnavailable = onFavoriteUnavailable,
            )
        }
        if (details.media.isNotEmpty()) {
            item(key = "media") { MediaCarousel(details.media, Modifier.padding(top = 24.dp)) }
        }
        details.stats?.let { stats ->
            item(key = "stats") {
                StatsCard(
                    items = listOf(
                        StatItem(stringResource(R.string.game_stat_downloads), formatCompact(stats.downloads), HydraIcons.Download),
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
        details.game.description?.takeIf { it.isNotBlank() }?.let { description ->
            item(key = "about") { AboutSection(description) }
        }
        if (details.howLongToBeat.isNotEmpty()) {
            item(key = "hltb") { HowLongToBeatSection(details.howLongToBeat) }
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
        item(key = "reviews-header") {
            ReviewsHeader(
                summary = details.reviewSummary,
                onRate = onRate,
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
                    onHeaderClick = { onProfileClick(review.author.id) },
                    onMoreClick = {},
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
        item(key = "details") { DetailsSection(details.game) }
    }
}

@Composable
internal fun GameTopBar(
    title: String,
    collapsed: Boolean,
    onBack: () -> Unit,
    onShare: (() -> Unit)?,
) {
    val background by animateColorAsState(
        if (collapsed) HydraColors.Background else Color.Transparent,
        label = "game-top-bar",
    )
    val titleAlpha by animateFloatAsState(if (collapsed) 1f else 0f, label = "game-top-bar-title")
    val buttonStyle = if (collapsed) HydraIconButtonStyle.Plain else HydraIconButtonStyle.Scrim
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(background)
            .statusBarsPadding()
            .height(64.dp)
            .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        HydraIconButton(
            icon = HydraIcons.ArrowBack,
            contentDescription = stringResource(R.string.game_back),
            onClick = onBack,
            style = buttonStyle,
            size = 40.dp,
            iconSize = 22.dp,
            tint = HydraColors.Muted,
        )
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .weight(1f)
                .alpha(titleAlpha),
        )
        if (onShare != null) {
            HydraIconButton(
                icon = HydraIcons.Share,
                contentDescription = stringResource(R.string.game_share),
                onClick = onShare,
                style = buttonStyle,
                size = 40.dp,
                tint = HydraColors.Muted,
            )
        }
    }
}

/** Artwork pinned under the page, fading out as it scrolls; the logo scrolls with the content. */
@Composable
private fun GameHero(game: Game, scrolled: () -> Int) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight),
    ) {
        Box(Modifier.fillMaxSize().heroScrollFade(scrolled, HeroCollapse)) {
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
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .padding(start = 16.dp, bottom = 8.dp)
                    .size(width = 200.dp, height = 96.dp),
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun GameTitle(game: Game) {
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            game.title,
            style = MaterialTheme.typography.titleLarge,
            modifier = Modifier.semantics { heading() },
        )
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (game.byline.isNotEmpty()) {
                Text(
                    game.byline,
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    modifier = Modifier.align(Alignment.CenterVertically),
                )
            }
            game.genres.forEach { HydraTag(it, Modifier.align(Alignment.CenterVertically)) }
        }
    }
}

@Composable
private fun GameActions(
    details: GameDetails,
    accent: AccentColors,
    onAddToLibrary: () -> Unit,
    onRemoveFromLibrary: () -> Unit,
    onToggleFavorite: () -> Unit,
    onFavoriteUnavailable: () -> Unit,
) {
    Row(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (details.inLibrary) {
            HydraButton(
                text = stringResource(R.string.game_in_library),
                onClick = onRemoveFromLibrary,
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.Check,
                leadingIconTint = HydraColors.BrandTeal,
                modifier = Modifier.weight(1f),
            )
        } else {
            HydraButton(
                text = stringResource(R.string.game_add_to_library),
                onClick = onAddToLibrary,
                leadingIcon = HydraIcons.Plus,
                containerColor = accent.container,
                contentColor = accent.content,
                modifier = Modifier.weight(1f),
            )
        }
        val enabled = details.inLibrary
        HydraIconButton(
            icon = if (details.isFavorite) HydraIcons.HeartFilled else HydraIcons.Heart,
            contentDescription = stringResource(
                if (details.isFavorite) R.string.game_favorite_remove else R.string.game_favorite_add,
            ),
            onClick = if (enabled) onToggleFavorite else onFavoriteUnavailable,
            size = 48.dp,
            modifier = Modifier
                .alpha(if (enabled) 1f else 0.4f)
                .semantics { if (!enabled) disabled() },
        )
    }
}

@Composable
private fun AboutSection(description: String) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    var overflowing by remember { mutableStateOf(false) }
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp)) {
        SectionTitle(stringResource(R.string.game_about))
        Text(
            text = description,
            style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
            color = HydraColors.Body,
            maxLines = if (expanded) Int.MAX_VALUE else 4,
            overflow = TextOverflow.Ellipsis,
            onTextLayout = { if (!expanded) overflowing = it.hasVisualOverflow },
            modifier = Modifier.padding(top = 8.dp),
        )
        if (overflowing || expanded) {
            HydraTextButton(
                text = stringResource(if (expanded) R.string.game_show_less else R.string.game_read_more),
                onClick = { expanded = !expanded },
                color = HydraColors.Muted,
                modifier = Modifier.offset(x = (-12).dp),
            )
        }
    }
}

@Composable
private fun HowLongToBeatSection(entries: List<HowLongToBeatEntry>) {
    val uriHandler = LocalUriHandler.current
    val longest = entries.mapNotNull { it.hours }.maxOrNull()?.takeIf { it > 0 }
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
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
                } else {
                    stringResource(R.string.game_achievements_track_hint)
                },
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
            )
        }
        // Latest unlocks first when owned; spoilers stay on the full page.
        achievements
            .filterNot { it.hidden && !it.isUnlocked }
            .let { visible -> if (inLibrary) visible.sortedByDescending { it.unlockedAt ?: Long.MIN_VALUE } else visible }
            .take(PREVIEW_ACHIEVEMENTS)
            .forEach { AchievementRow(it, locked = inLibrary && !it.isUnlocked) }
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
private fun AchievementRow(achievement: Achievement, locked: Boolean) {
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
            if (locked) {
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .offset(x = 4.dp, y = 4.dp)
                        .size(18.dp)
                        .background(HydraColors.Background, RoundedCornerShape(4.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        HydraIcons.Lock,
                        contentDescription = stringResource(R.string.game_achievement_locked),
                        tint = HydraColors.Secondary,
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
private fun DetailsSection(game: Game) {
    val rows = listOf(
        stringResource(R.string.game_developer) to game.developer,
        stringResource(R.string.game_publisher) to game.publisher,
        stringResource(R.string.game_release_date) to game.releaseDate,
        stringResource(R.string.game_genres) to game.genres.takeIf { it.isNotEmpty() }?.joinToString(", "),
    ).mapNotNull { (label, value) -> value?.takeIf { it.isNotBlank() }?.let { label to it } }
    if (rows.isEmpty()) return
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
        }
    }
}

/** Horizontal row of 2:3 covers, like the desktop's "Similar games". */
@Composable
private fun SimilarGamesSection(games: List<Game>, onGameClick: (String) -> Unit) {
    Column(Modifier.padding(top = 16.dp)) {
        SectionHeader(title = stringResource(R.string.game_similar))
        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            items(games, key = { it.id }) { game ->
                Column(
                    modifier = Modifier
                        .width(SimilarCoverWidth)
                        .clip(RoundedCornerShape(6.dp))
                        .clickable(role = Role.Button, onClickLabel = game.title) { onGameClick(game.id) },
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    GameCover(url = game.coverUrl, width = SimilarCoverWidth)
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

@Composable
private fun SectionTitle(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleMedium,
        modifier = Modifier.semantics { heading() },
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
