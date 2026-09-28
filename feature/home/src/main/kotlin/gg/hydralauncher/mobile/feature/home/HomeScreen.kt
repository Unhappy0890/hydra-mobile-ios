package gg.hydralauncher.mobile.feature.home

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import kotlinx.coroutines.launch

internal val TopBarHeight = 64.dp

@Composable
internal fun HomeScreen(
    onSearchClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onMyProfileClick: () -> Unit,
    onSeeLibraryClick: () -> Unit,
    onSeeFriendsClick: () -> Unit,
    viewModel: HomeViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val resources = LocalResources.current

    HomeContent(
        uiState = uiState,
        onSearchClick = onSearchClick,
        onGameClick = onGameClick,
        onProfileClick = onProfileClick,
        onMyProfileClick = onMyProfileClick,
        onSeeLibraryClick = onSeeLibraryClick,
        onSeeFriendsClick = onSeeFriendsClick,
        onCategorySelect = viewModel::selectCategory,
        onRetry = viewModel::retry,
        onAddToLibrary = { game ->
            viewModel.addToLibrary(game)
            scope.launch {
                snackbar.showSnackbar(resources.getString(R.string.home_added_to_library, game.title))
            }
        },
    )
}

@Composable
internal fun HomeContent(
    uiState: HomeUiState,
    onSearchClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onMyProfileClick: () -> Unit,
    onSeeLibraryClick: () -> Unit,
    onSeeFriendsClick: () -> Unit,
    onCategorySelect: (CatalogueCategory) -> Unit,
    onRetry: () -> Unit,
    onAddToLibrary: (Game) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    val density = LocalDensity.current
    val heroPx = with(density) { HeroHeight.roundToPx() }
    val barPx = WindowInsets.statusBars.getTop(density) + with(density) { TopBarHeight.roundToPx() }
    val hasHero = uiState.featured != null || uiState.featuredLoading
    // Transparent over the artwork; solid once the hero slides under it.
    val solidBar by remember(hasHero, heroPx, barPx) {
        derivedStateOf {
            !hasHero || listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > heroPx - barPx
        }
    }
    val heroScroll = { if (listState.firstVisibleItemIndex == 0) listState.firstVisibleItemScrollOffset else heroPx }

    Box(modifier.fillMaxSize().background(HydraColors.Background)) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            val featured = uiState.featured
            when {
                featured != null -> item(key = "featured") {
                    FeaturedHero(
                        game = featured,
                        inLibrary = uiState.featuredInLibrary,
                        scrollOffset = heroScroll,
                        onOpen = { onGameClick(featured.id) },
                        onAdd = { onAddToLibrary(featured) },
                    )
                }
                uiState.featuredLoading -> item(key = "featured-loading") { FeaturedHeroPlaceholder() }
                // Featured is optional: on error or when nothing is featured, the page starts under the bar.
                else -> item(key = "top-bar-space") {
                    Spacer(Modifier.statusBarsPadding().height(TopBarHeight))
                }
            }
            if (uiState.recentlyPlayed.isNotEmpty()) {
                item(key = "recent-header") {
                    SectionHeader(
                        title = stringResource(R.string.home_recently_played),
                        modifier = Modifier.padding(top = if (hasHero) 28.dp else 8.dp),
                        action = { HydraTextButton(stringResource(R.string.home_see_library), onSeeLibraryClick) },
                    )
                }
                item(key = "recent-row") {
                    LazyRow(
                        contentPadding = PaddingValues(horizontal = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        items(uiState.recentlyPlayed, key = { it.game.id }) { entry ->
                            RecentGameCard(entry = entry, onClick = { onGameClick(entry.game.id) })
                        }
                    }
                }
            }
            if (uiState.friendsPlaying.isNotEmpty()) {
                item(key = "friends-header") {
                    SectionHeader(
                        title = stringResource(R.string.home_friends_playing),
                        modifier = Modifier.padding(top = 16.dp),
                        action = { HydraTextButton(stringResource(R.string.home_see_all), onSeeFriendsClick) },
                    )
                }
                item(key = "friends-row") {
                    LazyRow(
                        contentPadding = PaddingValues(horizontal = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        items(uiState.friendsPlaying, key = { it.user.id }) { friend ->
                            FriendPlayingCard(friend = friend, onClick = { onProfileClick(friend.user.id) })
                        }
                    }
                }
            }
            item(key = "catalogue-header") {
                SectionHeader(
                    title = stringResource(R.string.home_catalogue),
                    modifier = Modifier.padding(top = 16.dp),
                )
            }
            item(key = "catalogue-chips") {
                LazyRow(
                    contentPadding = PaddingValues(horizontal = 16.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(CatalogueCategory.entries, key = { it.name }) { category ->
                        HydraChip(
                            label = stringResource(category.labelRes()),
                            selected = category == uiState.category,
                            onClick = { onCategorySelect(category) },
                        )
                    }
                }
            }
            when (val catalogue = uiState.catalogue) {
                CatalogueUiState.Loading -> item(key = "catalogue-loading") {
                    Box(Modifier.fillMaxWidth().padding(vertical = 32.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                    }
                }
                CatalogueUiState.Error -> item(key = "catalogue-error") {
                    EmptyState(
                        icon = HydraIcons.Info,
                        title = stringResource(R.string.home_catalogue_error_title),
                        message = stringResource(R.string.home_catalogue_error_message),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.home_retry),
                                onClick = onRetry,
                                style = HydraButtonStyle.Outline,
                                leadingIcon = HydraIcons.Sync,
                                height = 40.dp,
                            )
                        },
                    )
                }
                is CatalogueUiState.Success -> if (catalogue.entries.isEmpty()) {
                    item(key = "catalogue-empty") {
                        EmptyState(
                            icon = HydraIcons.Search,
                            title = stringResource(R.string.home_catalogue_empty_title),
                            message = stringResource(R.string.home_catalogue_empty_message),
                        )
                    }
                } else {
                    items(catalogue.entries, key = { "catalogue-${it.game.id}" }) { entry ->
                        CatalogueRow(
                            entry = entry,
                            onClick = { onGameClick(entry.game.id) },
                            onAdd = { onAddToLibrary(entry.game) },
                            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
                        )
                    }
                }
            }
        }
        HomeTopBar(
            me = uiState.me,
            solid = solidBar,
            onSearchClick = onSearchClick,
            onMyProfileClick = onMyProfileClick,
        )
    }
}

/**
 * Floats over the hero: the Hydra mark, then search and your avatar as icon buttons.
 * Scrim buttons over the artwork, plain ones once the bar turns solid.
 */
@Composable
private fun HomeTopBar(
    me: UserSummary?,
    solid: Boolean,
    onSearchClick: () -> Unit,
    onMyProfileClick: () -> Unit,
) {
    val background by animateColorAsState(if (solid) HydraColors.Background else Color.Transparent, label = "home-bar")
    val divider by animateColorAsState(if (solid) HydraColors.Border else Color.Transparent, label = "home-bar-divider")
    Column(Modifier.fillMaxWidth().background(background)) {
        Row(
            modifier = Modifier
                .statusBarsPadding()
                .fillMaxWidth()
                .height(TopBarHeight)
                .padding(start = 20.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                imageVector = HydraIcons.HydraLogo,
                contentDescription = stringResource(R.string.home_title),
                tint = HydraColors.Muted,
                modifier = Modifier.size(width = 34.dp, height = 30.dp),
            )
            Spacer(Modifier.weight(1f))
            HydraIconButton(
                icon = HydraIcons.Search,
                contentDescription = stringResource(R.string.home_search),
                onClick = onSearchClick,
                style = if (solid) HydraIconButtonStyle.Plain else HydraIconButtonStyle.Scrim,
                size = 48.dp,
                iconSize = 22.dp,
                tint = HydraColors.Muted,
            )
            me?.let { MyAvatarButton(it, onMyProfileClick) }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(divider))
    }
}

@Composable
private fun MyAvatarButton(me: UserSummary, onClick: () -> Unit) {
    val description = stringResource(R.string.home_your_profile)
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        UserAvatar(user = me, size = 32.dp, showCloudRing = true)
    }
}

/** Catalogue lists only carry genres (and sometimes a year): "Action · Adventure · 2025". */
private fun catalogueSubtitle(game: Game): String =
    (game.genres.take(2) + listOfNotNull(game.releaseYear?.toString())).joinToString(" · ")

@Composable
private fun RecentGameCard(entry: LibraryGame, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .width(112.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        GameCover(url = entry.game.coverUrl, width = 112.dp, cornerRadius = 8.dp)
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = entry.game.title,
                style = MaterialTheme.typography.bodySmall,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = stringResource(R.string.home_played, formatPlaytime(entry.playtimeMinutes)),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
            )
        }
    }
}

@Composable
private fun FriendPlayingCard(friend: Friend, onClick: () -> Unit) {
    HydraCard(
        modifier = Modifier.width(220.dp).height(64.dp),
        onClick = onClick,
        contentPadding = PaddingValues(horizontal = 12.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxSize(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            UserAvatar(
                user = friend.user,
                size = 40.dp,
                presence = friend.presence,
                ringColor = HydraColors.SurfaceLow,
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = friend.user.displayName,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                friend.currentGame?.let { GameActivityLine(currentGame = it, iconSize = 16.dp) }
            }
        }
    }
}

@Composable
private fun CatalogueRow(
    entry: CatalogueEntry,
    onClick: () -> Unit,
    onAdd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val game = entry.game
    HydraCard(
        modifier = modifier.fillMaxWidth(),
        onClick = onClick,
        contentPadding = PaddingValues(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GameCover(url = game.coverUrl, width = 48.dp, cornerRadius = 6.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(game.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                val subtitle = catalogueSubtitle(game)
                if (subtitle.isNotEmpty()) {
                    Text(
                        text = subtitle,
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            if (entry.inLibrary) {
                HydraIconButton(
                    icon = HydraIcons.Check,
                    contentDescription = stringResource(R.string.home_in_library, game.title),
                    onClick = onClick,
                    style = HydraIconButtonStyle.Success,
                    size = 40.dp,
                )
            } else {
                HydraIconButton(
                    icon = HydraIcons.Plus,
                    contentDescription = stringResource(R.string.home_add_to_library, game.title),
                    onClick = onAdd,
                    style = HydraIconButtonStyle.Outline,
                    size = 40.dp,
                )
            }
        }
    }
}

private fun CatalogueCategory.labelRes(): Int = when (this) {
    CatalogueCategory.HotNow -> R.string.home_category_hot_now
    CatalogueCategory.TopOfTheWeek -> R.string.home_category_top_week
    CatalogueCategory.GamesToBeat -> R.string.home_category_games_to_beat
}
