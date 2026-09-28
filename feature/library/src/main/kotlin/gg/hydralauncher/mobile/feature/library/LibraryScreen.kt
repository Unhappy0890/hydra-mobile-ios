package gg.hydralauncher.mobile.feature.library

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.HydraTheme
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySource
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LibraryGameCard
import gg.hydralauncher.mobile.core.ui.LibraryGameRow
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import kotlinx.coroutines.launch

/** Bottom sheets the Library tab can show; one at a time. */
private sealed interface LibrarySheet {
    data class GameActions(val gameId: String) : LibrarySheet
    data class AddToCollection(val gameId: String) : LibrarySheet
    data object Collections : LibrarySheet
    data object Sort : LibrarySheet
}

/** Open "New collection" dialog; [gameId] gets added to the new collection when set. */
private data class NewCollectionRequest(val gameId: String?)

@Composable
internal fun LibraryScreen(
    onGameClick: (gameId: String) -> Unit,
    onMyProfileClick: () -> Unit,
    viewModel: LibraryViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val context = LocalContext.current
    val resources = LocalResources.current
    val scope = rememberCoroutineScope()

    var sheet by remember { mutableStateOf<LibrarySheet?>(null) }
    var confirmRemoval by remember { mutableStateOf<LibraryGame?>(null) }
    var newCollection by remember { mutableStateOf<NewCollectionRequest?>(null) }

    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = when (event) {
                LibraryEvent.Synced -> resources.getString(R.string.library_synced)
                is LibraryEvent.FavoriteToggled -> resources.getString(
                    if (event.isFavorite) R.string.library_favorite_added else R.string.library_favorite_removed,
                )
                is LibraryEvent.CollectionCreated -> resources.getString(R.string.library_collection_created, event.name)
            }
            snackbar.showSnackbar(message)
        }
    }

    fun removeWithUndo(game: LibraryGame) {
        val gameId = game.game.id
        viewModel.requestRemove(gameId)
        scope.launch {
            var undone = false
            try {
                val result = snackbar.showSnackbar(
                    message = resources.getString(R.string.library_removed, game.game.title),
                    actionLabel = resources.getString(R.string.library_undo),
                    duration = SnackbarDuration.Short,
                )
                undone = result == SnackbarResult.ActionPerformed
            } finally {
                // Commit even if the screen leaves before the snackbar times out.
                if (undone) viewModel.undoRemove(gameId) else viewModel.commitRemove(gameId)
            }
        }
    }

    LibraryContent(
        uiState = uiState,
        onQueryChange = viewModel::onQueryChange,
        onSourceSelect = viewModel::onSourceSelect,
        onCollectionsClick = { sheet = LibrarySheet.Collections },
        onSortClick = { sheet = LibrarySheet.Sort },
        onToggleViewMode = viewModel::onToggleViewMode,
        onClearFilters = viewModel::clearFilters,
        onGameClick = onGameClick,
        onGameActions = { sheet = LibrarySheet.GameActions(it) },
        onSyncClick = viewModel::sync,
        onMyProfileClick = onMyProfileClick,
    )

    fun gameFor(id: String) = uiState.allGames.firstOrNull { it.game.id == id }

    when (val current = sheet) {
        is LibrarySheet.GameActions -> {
            val game = gameFor(current.gameId)
            if (game == null) {
                LaunchedEffect(current) { sheet = null }
            } else {
                GameActionsSheet(
                    game = game,
                    onDismiss = { sheet = null },
                    onOpenGame = { onGameClick(game.game.id) },
                    onToggleFavorite = { viewModel.toggleFavorite(game.game.id) },
                    onAddToCollection = { sheet = LibrarySheet.AddToCollection(game.game.id) },
                    onShare = { shareGame(context, game.game.title) },
                    onRemove = { confirmRemoval = game },
                )
            }
        }
        is LibrarySheet.AddToCollection -> {
            val game = gameFor(current.gameId)
            if (game == null) {
                LaunchedEffect(current) { sheet = null }
            } else {
                AddToCollectionSheet(
                    game = game,
                    collections = uiState.collections,
                    onDismiss = { sheet = null },
                    onToggleFavorite = { viewModel.toggleFavorite(game.game.id, notify = false) },
                    onToggleCollection = { viewModel.toggleCollection(game.game.id, it) },
                    onNewCollection = { newCollection = NewCollectionRequest(game.game.id) },
                )
            }
        }
        LibrarySheet.Collections -> CollectionsSheet(
            games = uiState.allGames,
            collections = uiState.collections,
            selected = uiState.collectionFilter,
            onSelect = viewModel::onCollectionSelect,
            onCreate = { newCollection = NewCollectionRequest(gameId = null) },
            onDismiss = { sheet = null },
        )
        LibrarySheet.Sort -> SortSheet(
            selected = uiState.sort,
            onSelect = viewModel::onSortSelect,
            onDismiss = { sheet = null },
        )
        null -> Unit
    }

    confirmRemoval?.let { game ->
        RemoveGameDialog(
            title = game.game.title,
            onConfirm = {
                confirmRemoval = null
                removeWithUndo(game)
            },
            onDismiss = { confirmRemoval = null },
        )
    }

    newCollection?.let { request ->
        NewCollectionDialog(
            onCreate = { name ->
                newCollection = null
                viewModel.createCollection(name, request.gameId)
            },
            onDismiss = { newCollection = null },
        )
    }
}

@Composable
internal fun LibraryContent(
    uiState: LibraryUiState,
    onQueryChange: (String) -> Unit,
    onSourceSelect: (LibrarySource?) -> Unit,
    onCollectionsClick: () -> Unit,
    onSortClick: () -> Unit,
    onToggleViewMode: () -> Unit,
    onClearFilters: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onGameActions: (gameId: String) -> Unit,
    onSyncClick: () -> Unit,
    onMyProfileClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxSize()) {
        HydraTopAppBar(
            title = stringResource(R.string.library_title),
            actions = {
                SyncAction(isSyncing = uiState.isSyncing, onClick = onSyncClick)
                uiState.me?.let { me -> ProfileAction(me, onMyProfileClick) }
            },
        )

        if (uiState.isLoading) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Body, strokeWidth = 2.dp, modifier = Modifier.size(28.dp))
            }
            return@Column
        }

        val isGrid = uiState.viewMode == LibraryViewMode.Grid
        LazyVerticalGrid(
            columns = GridCells.Fixed(if (isGrid) 2 else 1),
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            fullWidthItem("search") {
                HydraSearchField(
                    value = uiState.query,
                    onValueChange = onQueryChange,
                    placeholder = stringResource(R.string.library_search_placeholder),
                )
            }
            fullWidthItem("sources") {
                SourceChips(
                    selected = uiState.source,
                    onSelect = onSourceSelect,
                    modifier = Modifier.bleed(16.dp),
                )
            }
            fullWidthItem("toolbar") {
                Toolbar(
                    uiState = uiState,
                    onCollectionsClick = onCollectionsClick,
                    onSortClick = onSortClick,
                    onToggleViewMode = onToggleViewMode,
                )
            }
            fullWidthItem("count") {
                Text(
                    text = pluralStringResource(R.plurals.library_game_count, uiState.games.size, uiState.games.size),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Secondary,
                )
            }

            if (uiState.games.isEmpty()) {
                fullWidthItem("empty") {
                    val filtered = uiState.hasActiveFilters
                    EmptyState(
                        icon = if (filtered) HydraIcons.Search else HydraIcons.Library,
                        title = stringResource(if (filtered) R.string.library_empty_title else R.string.library_empty_library_title),
                        message = stringResource(if (filtered) R.string.library_empty_message else R.string.library_empty_library_message),
                        action = if (filtered) {
                            {
                                HydraButton(
                                    text = stringResource(R.string.library_clear_filters),
                                    onClick = onClearFilters,
                                    style = HydraButtonStyle.Outline,
                                    height = 44.dp,
                                )
                            }
                        } else {
                            null
                        },
                    )
                }
            } else {
                items(uiState.games, key = { it.game.id }) { entry ->
                    if (isGrid) {
                        LibraryGameCard(
                            entry = entry,
                            onClick = { onGameClick(entry.game.id) },
                            onLongClick = { onGameActions(entry.game.id) },
                            modifier = Modifier.animateItem(),
                        )
                    } else {
                        LibraryGameRow(
                            entry = entry,
                            onClick = { onGameClick(entry.game.id) },
                            onMoreClick = { onGameActions(entry.game.id) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
            }
        }
    }
}

private fun androidx.compose.foundation.lazy.grid.LazyGridScope.fullWidthItem(
    key: String,
    content: @Composable () -> Unit,
) {
    item(key = key, span = { GridItemSpan(maxLineSpan) }) { content() }
}

@Composable
private fun SyncAction(isSyncing: Boolean, onClick: () -> Unit) {
    if (isSyncing) {
        Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = HydraColors.Body, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
        }
    } else {
        HydraIconButton(
            icon = HydraIcons.Sync,
            contentDescription = stringResource(R.string.library_sync),
            onClick = onClick,
            style = HydraIconButtonStyle.Plain,
            size = 48.dp,
            iconSize = 22.dp,
        )
    }
}

@Composable
private fun ProfileAction(me: UserSummary, onClick: () -> Unit) {
    val label = stringResource(R.string.library_your_profile)
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        UserAvatar(user = me, size = 32.dp, showCloudRing = true)
    }
}

@Composable
private fun SourceChips(
    selected: LibrarySource?,
    onSelect: (LibrarySource?) -> Unit,
    modifier: Modifier = Modifier,
) {
    LazyRow(
        modifier = modifier,
        contentPadding = PaddingValues(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item(key = "all") {
            HydraChip(
                label = stringResource(R.string.library_filter_all),
                selected = selected == null,
                onClick = { onSelect(null) },
            )
        }
        items(LibrarySource.entries, key = { it.name }) { source ->
            HydraChip(
                label = source.label,
                selected = selected == source,
                onClick = { onSelect(if (selected == source) null else source) },
            )
        }
    }
}

@Composable
private fun Toolbar(
    uiState: LibraryUiState,
    onCollectionsClick: () -> Unit,
    onSortClick: () -> Unit,
    onToggleViewMode: () -> Unit,
) {
    val collectionLabel = when (val filter = uiState.collectionFilter) {
        CollectionFilter.All -> stringResource(R.string.library_collections)
        CollectionFilter.Favorites -> stringResource(R.string.library_favorites)
        is CollectionFilter.Custom -> filter.name
    }
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        HydraChip(
            label = collectionLabel,
            onClick = onCollectionsClick,
            selected = uiState.collectionFilter != CollectionFilter.All,
            leadingIcon = HydraIcons.Folder,
            trailingIcon = HydraIcons.ChevronDown,
            modifier = Modifier.weight(1f, fill = false),
        )
        HydraChip(
            label = uiState.sort.label,
            onClick = onSortClick,
            leadingIcon = HydraIcons.Sort,
            trailingIcon = HydraIcons.ChevronDown,
        )
        Spacer(Modifier.weight(0.01f))
        val isGrid = uiState.viewMode == LibraryViewMode.Grid
        HydraIconButton(
            icon = if (isGrid) HydraIcons.ListView else HydraIcons.Grid,
            contentDescription = stringResource(if (isGrid) R.string.library_switch_to_list else R.string.library_switch_to_grid),
            onClick = onToggleViewMode,
            size = 36.dp,
            iconSize = 16.dp,
        )
    }
}

/** Lets a full-width child (a horizontally scrolling row) ignore the grid's side padding. */
private fun Modifier.bleed(horizontal: Dp): Modifier = layout { measurable, constraints ->
    val extra = horizontal.roundToPx() * 2
    val placeable = measurable.measure(
        constraints.copy(
            minWidth = constraints.minWidth + extra,
            maxWidth = constraints.maxWidth + extra,
        ),
    )
    layout(placeable.width - extra, placeable.height) {
        placeable.place(-horizontal.roundToPx(), 0)
    }
}

private fun shareGame(context: Context, title: String) {
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, context.getString(R.string.library_share_text, title))
    }
    context.startActivity(Intent.createChooser(send, null))
}

@Preview(showBackground = true, backgroundColor = 0xFF151515, widthDp = 412, heightDp = 915)
@Composable
private fun LibraryContentPreview() {
    fun game(id: Int, title: String) = Game(
        id = "steam:$id",
        title = title,
        developer = "",
        publisher = "",
        releaseDate = "",
        releaseYear = 2025,
        genres = emptyList(),
        coverUrl = "",
        heroUrl = "",
        logoUrl = null,
        description = "",
    )
    val games = listOf(
        LibraryGame(game(1, "Elden Ring"), LibrarySource.Steam, 1080, null, 21, 42, true, emptySet()),
        LibraryGame(game(2, "Kingdom Come: Deliverance II"), LibrarySource.Steam, 120, null, 10, 67, false, emptySet()),
    )
    HydraTheme {
        LibraryContent(
            uiState = LibraryUiState(
                isLoading = false,
                me = UserSummary("me", "nightowl", null, isCloudSubscriber = true),
                games = games,
                allGames = games,
            ),
            onQueryChange = {},
            onSourceSelect = {},
            onCollectionsClick = {},
            onSortClick = {},
            onToggleViewMode = {},
            onClearFilters = {},
            onGameClick = {},
            onGameActions = {},
            onSyncClick = {},
            onMyProfileClick = {},
        )
    }
}
