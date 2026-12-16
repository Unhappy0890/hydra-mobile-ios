package gg.hydralauncher.mobile.feature.search

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTag
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.CatalogueFilter
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueMode
import gg.hydralauncher.mobile.core.model.CatalogueSort
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.classicsBadgeLabel
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import gg.hydralauncher.mobile.core.ui.sharedSearchHeader
import java.text.NumberFormat
import kotlinx.coroutines.launch

@Composable
internal fun SearchScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onSurpriseGameClick: (gameId: String) -> Unit,
    viewModel: SearchViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val filterOptions by viewModel.filterOptions.collectAsStateWithLifecycle()
    var openFilter by rememberSaveable { mutableStateOf<CatalogueFilter?>(null) }
    var openSheet by rememberSaveable { mutableStateOf<SearchSheet?>(null) }
    LaunchedEffect(openFilter) { viewModel.openFilter(openFilter) }
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val resources = LocalResources.current
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()
    var surprising by remember { mutableStateOf(false) }
    val surpriseFailed = stringResource(R.string.search_surprise_failed)

    SearchContent(
        uiState = uiState,
        onBack = onBack,
        surprising = surprising,
        onSurpriseClick = surprise@{
            if (surprising) return@surprise
            surprising = true
            scope.launch {
                val gameId = viewModel.surpriseGameId()
                surprising = false
                if (gameId != null) onSurpriseGameClick(gameId) else snackbar.showSnackbar(surpriseFailed)
            }
        },
        onQueryChange = viewModel::onQueryChange,
        onModeChange = viewModel::onModeChange,
        onFilterClick = { openFilter = it },
        onSheetClick = { openSheet = it },
        onClearFilters = viewModel::clearFilters,
        onToggleRecompilations = viewModel::toggleRecompilations,
        onClear = viewModel::clearQuery,
        onSubmit = viewModel::onSubmit,
        onRecentPick = viewModel::onRecentSearchPick,
        onForgetRecent = viewModel::forgetRecentSearch,
        onClearRecents = viewModel::clearRecentSearches,
        onRetry = viewModel::retry,
        onLoadMore = viewModel::loadMore,
        onGenrePick = { viewModel.toggleFilter(CatalogueFilter.Genres, it) },
        onResultClick = { entry ->
            viewModel.onResultOpened()
            onGameClick(entry.game.id)
        },
        onAddToLibrary = add@{ entry ->
            if (!account.signedIn) return@add promptSignIn(resources.getString(R.string.search_sign_in_to_add))
            scope.launch {
                val added = viewModel.addToLibrary(entry.game)
                val message = if (added) R.string.search_added_to_library else R.string.search_add_to_library_failed
                snackbar.showSnackbar(resources.getString(message, entry.game.title))
            }
        },
    )

    // Switching mode drops a filter the other mode doesn't have (Tags, Platforms).
    openFilter?.takeIf { it in CatalogueFilter.of(uiState.mode) }?.let { filter ->
        FilterSheet(
            filter = filter,
            options = filterOptions,
            selected = uiState.filters[filter],
            onToggle = { viewModel.toggleFilter(filter, it) },
            onClear = { viewModel.clearFilter(filter) },
            onRetry = viewModel::retryFilterOptions,
            onDismiss = { openFilter = null },
        )
    }

    when (openSheet) {
        SearchSheet.Sort -> SortSheet(
            selected = uiState.filters.sort,
            onSelect = viewModel::setSort,
            onDismiss = { openSheet = null },
        )
        SearchSheet.ReleaseYear -> ReleaseYearSheet(
            selected = uiState.filters.releaseYears,
            onChange = viewModel::setReleaseYears,
            onDismiss = { openSheet = null },
        )
        null -> Unit
    }
}

@Composable
internal fun SearchContent(
    uiState: SearchUiState,
    onBack: () -> Unit,
    onQueryChange: (String) -> Unit,
    onModeChange: (CatalogueMode) -> Unit,
    onFilterClick: (CatalogueFilter) -> Unit,
    onSheetClick: (SearchSheet) -> Unit,
    onClearFilters: () -> Unit,
    onClear: () -> Unit,
    onToggleRecompilations: () -> Unit = {},
    onSubmit: () -> Unit,
    onRecentPick: (String) -> Unit,
    onForgetRecent: (String) -> Unit,
    onClearRecents: () -> Unit,
    onRetry: () -> Unit,
    onLoadMore: () -> Unit,
    onResultClick: (CatalogueEntry) -> Unit,
    onAddToLibrary: (CatalogueEntry) -> Unit,
    modifier: Modifier = Modifier,
    onGenrePick: (String) -> Unit = {},
    surprising: Boolean = false,
    onSurpriseClick: () -> Unit = {},
) {
    val keyboard = LocalSoftwareKeyboardController.current
    Column(
        modifier
            .fillMaxSize()
            .background(HydraColors.Background),
    ) {
        SearchBar(
            query = uiState.query,
            onBack = onBack,
            onQueryChange = onQueryChange,
            onClear = onClear,
            onSubmit = onSubmit,
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .imePadding(),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            // Mode and filters come before typing too: filters alone browse the catalogue, as on desktop.
            val filterChips: LazyListScope.() -> Unit = {
                item(key = "filters") {
                    FilterChips(
                        uiState.mode,
                        uiState.filters,
                        onModeChange,
                        onFilterClick,
                        onSheetClick,
                        onClearFilters,
                        showRecompilations = uiState.recompilationsEnabled && uiState.mode == CatalogueMode.Classics,
                        onToggleRecompilations = onToggleRecompilations,
                    )
                }
            }
            val successEntries = (uiState.results as? SearchResults.Success)?.entries.orEmpty()
            if (uiState.suggesting) {
                if (!uiState.filters.isEmpty) filterChips()
                items(uiState.recentSearches, key = { "recent-$it" }) { recent ->
                    RecentSearchRow(
                        text = recent,
                        onPick = {
                            keyboard?.hide()
                            onRecentPick(recent)
                        },
                        onForget = { onForgetRecent(recent) },
                    )
                }
                val titles = titleSuggestions(successEntries, uiState.query, exclude = uiState.recentSearches)
                    .take((SUGGESTION_COUNT - uiState.recentSearches.size).coerceAtLeast(0))
                items(titles, key = { "suggestion-$it" }) { title ->
                    SuggestionRow(
                        text = title,
                        query = uiState.query,
                        onPick = {
                            keyboard?.hide()
                            onRecentPick(title)
                        },
                        onFill = { onQueryChange(title) },
                    )
                }
            } else if (uiState.hasQuery) {
                items(uiState.recentSearches, key = { "recent-$it" }) { recent ->
                    RecentSearchRow(text = recent, onPick = { onRecentPick(recent) }, onForget = { onForgetRecent(recent) })
                }
                if (uiState.recentSearches.isNotEmpty()) {
                    item(key = "recent-divider") {
                        HydraDivider(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), color = HydraColors.Border)
                    }
                }
                filterChips()
            } else {
                filterChips()
                if (uiState.browsing) {
                    item(key = "surprise") { SurpriseCard(busy = surprising, onClick = onSurpriseClick) }
                }
                if (uiState.recentSearches.isNotEmpty()) {
                    item(key = "recent-header") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(48.dp)
                                .padding(start = 16.dp, end = 4.dp, top = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Overline(stringResource(R.string.search_recent), Modifier.weight(1f))
                            HydraTextButton(stringResource(R.string.search_clear_all), onClearRecents)
                        }
                    }
                    items(uiState.recentSearches, key = { "recent-$it" }) { recent ->
                        RecentSearchRow(text = recent, onPick = { onRecentPick(recent) }, onForget = { onForgetRecent(recent) })
                    }
                }
                if (uiState.browsing && uiState.mode == CatalogueMode.Modern) {
                    item(key = "genres") { GenreShortcuts(onPick = onGenrePick) }
                }
            }
            if (uiState.browsing && uiState.results is SearchResults.Success) {
                val trending = successEntries.take(TRENDING_COUNT)
                if (trending.isNotEmpty()) {
                    item(key = "trending-header") {
                        Overline(
                            stringResource(R.string.search_trending),
                            Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp),
                        )
                    }
                    items(trending, key = { "trending-${it.game.id}" }) { entry ->
                        TrendingRow(entry = entry, onClick = { onResultClick(entry) })
                    }
                }
            } else when (val results = uiState.results) {
                SearchResults.Idle -> Unit
                SearchResults.TooShort -> item(key = "too-short") {
                    Text(
                        text = pluralStringResource(
                            R.plurals.search_min_characters,
                            SearchViewModel.MIN_QUERY_LENGTH,
                            SearchViewModel.MIN_QUERY_LENGTH,
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                    )
                }
                SearchResults.Loading -> item(key = "loading") {
                    Box(Modifier.fillMaxWidth().padding(vertical = 32.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                    }
                }
                SearchResults.Error -> item(key = "error") {
                    EmptyState(
                        icon = HydraIcons.Info,
                        title = stringResource(R.string.search_error_title),
                        message = stringResource(R.string.search_error_message),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.search_retry),
                                onClick = onRetry,
                                style = HydraButtonStyle.Outline,
                                leadingIcon = HydraIcons.Sync,
                                height = 40.dp,
                            )
                        },
                    )
                }
                is SearchResults.Success -> if (results.entries.isEmpty()) {
                    item(key = "no-results") {
                        EmptyState(
                            icon = HydraIcons.Search,
                            title = stringResource(R.string.search_no_results_title),
                            message = stringResource(R.string.search_no_results_message),
                        )
                    }
                } else if (uiState.suggesting) {
                    item(key = "games-header") {
                        Overline(
                            stringResource(R.string.search_games),
                            Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp),
                        )
                    }
                    items(results.entries.take(TOP_MATCH_COUNT), key = { "match-${it.game.id}" }) { entry ->
                        SearchResultRow(
                            entry = entry,
                            query = uiState.resultsQuery,
                            onClick = { onResultClick(entry) },
                            onAdd = { onAddToLibrary(entry) },
                            showRecompBadge = uiState.recompilationsEnabled,
                            compact = true,
                        )
                    }
                    item(key = "see-all-results") {
                        SeeAllResultsRow(
                            total = results.total,
                            onClick = {
                                keyboard?.hide()
                                onSubmit()
                            },
                        )
                    }
                } else {
                    item(key = "count") {
                        ResultsHeader(
                            total = results.total,
                            sort = uiState.filters.sort,
                            onSortClick = { onSheetClick(SearchSheet.Sort) },
                        )
                    }
                    items(results.entries, key = { "result-${it.game.id}" }) { entry ->
                        SearchResultRow(
                            entry = entry,
                            query = uiState.resultsQuery,
                            onClick = { onResultClick(entry) },
                            onAdd = { onAddToLibrary(entry) },
                            showRecompBadge = uiState.recompilationsEnabled,
                        )
                    }
                    if (results.hasMore) {
                        item(key = "load-more") {
                            LoadMoreFooter(
                                failed = results.loadMoreFailed,
                                loaded = results.entries.size,
                                onLoadMore = onLoadMore,
                            )
                        }
                    }
                }
            }
            item(key = "nav-spacer") { Box(Modifier.navigationBarsPadding()) }
        }
    }
}

@Composable
private fun SearchBar(
    query: String,
    onBack: () -> Unit,
    onQueryChange: (String) -> Unit,
    onClear: () -> Unit,
    onSubmit: () -> Unit,
) {
    val focusRequester = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) { focusRequester.requestFocus() }
    var field by remember { mutableStateOf(TextFieldValue(query, TextRange(query.length))) }
    var lastQuery by remember { mutableStateOf(query) }
    if (query != lastQuery) {
        lastQuery = query
        if (query != field.text) field = TextFieldValue(query, TextRange(query.length))
    }

    Row(
        modifier = Modifier
            .sharedSearchHeader()
            .fillMaxWidth()
            .background(HydraColors.SurfaceLow)
            .drawBehind {
                val y = size.height - 0.5.dp.toPx()
                drawLine(HydraColors.Border, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
            }
            .statusBarsPadding()
            .height(64.dp)
            .padding(start = 4.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        HydraIconButton(
            icon = HydraIcons.ArrowBack,
            contentDescription = stringResource(R.string.search_back),
            onClick = onBack,
            style = HydraIconButtonStyle.Plain,
            size = 48.dp,
            iconSize = 24.dp,
            tint = HydraColors.Muted,
        )
        val placeholder = stringResource(R.string.search_placeholder)
        BasicTextField(
            value = field,
            onValueChange = {
                field = it
                if (it.text != query) onQueryChange(it.text)
            },
            singleLine = true,
            textStyle = MaterialTheme.typography.bodyLarge.copy(color = HydraColors.Muted, fontWeight = FontWeight.Normal),
            cursorBrush = SolidColor(HydraColors.Muted),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = {
                onSubmit()
                keyboard?.hide()
            }),
            modifier = Modifier
                .weight(1f)
                .focusRequester(focusRequester)
                .semantics { contentDescription = placeholder },
            decorationBox = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (query.isEmpty()) {
                        Text(
                            text = placeholder,
                            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Normal),
                            color = HydraColors.Placeholder,
                        )
                    }
                    inner()
                }
            },
        )
        if (query.isNotEmpty()) {
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = stringResource(R.string.search_clear),
                onClick = onClear,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                iconSize = 22.dp,
                tint = HydraColors.Secondary,
            )
        }
    }
}

@Composable
private fun RecentSearchRow(text: String, onPick: () -> Unit, onForget: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(56.dp)
            .clickable(role = Role.Button, onClick = onPick)
            .padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(HydraIcons.History, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(22.dp))
        Text(
            text = text,
            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Normal),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        HydraIconButton(
            icon = HydraIcons.ArrowUpLeft,
            contentDescription = stringResource(R.string.search_fill, text),
            onClick = onPick,
            style = HydraIconButtonStyle.Plain,
            size = 48.dp,
            tint = HydraColors.Secondary,
        )
        HydraIconButton(
            icon = HydraIcons.Close,
            contentDescription = stringResource(R.string.search_remove_from_history, text),
            onClick = onForget,
            style = HydraIconButtonStyle.Plain,
            size = 40.dp,
            iconSize = 16.dp,
            tint = HydraColors.Placeholder,
        )
    }
}

/** The desktop catalogue's mode switch (modern games or classics), then its filters. */
@Composable
private fun FilterChips(
    mode: CatalogueMode,
    filters: CatalogueFilters,
    onModeChange: (CatalogueMode) -> Unit,
    onFilterClick: (CatalogueFilter) -> Unit,
    onSheetClick: (SearchSheet) -> Unit,
    onClearFilters: () -> Unit,
    showRecompilations: Boolean = false,
    onToggleRecompilations: () -> Unit = {},
) {
    LazyRow(
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        item(key = "mode") {
            HydraSegmented(
                options = CatalogueMode.entries,
                selected = mode,
                label = { stringResource(it.labelRes) },
                onSelect = onModeChange,
                icon = { it.icon },
                equalWidths = false,
                segmentHeight = 30.dp,
            )
        }
        if (showRecompilations) {
            item(key = "recompilations") {
                HydraChip(
                    label = stringResource(R.string.search_filter_recomps),
                    onClick = onToggleRecompilations,
                    selected = filters.onlyRecompilations,
                    leadingIcon = HydraIcons.Monitor,
                )
            }
        }
        items(CatalogueFilter.of(mode), key = { it.name }) { filter ->
            val picked = filters[filter].size
            val name = stringResource(filter.labelRes)
            HydraChip(
                label = if (picked == 0) name else stringResource(R.string.search_filter_picked, name, picked),
                onClick = { onFilterClick(filter) },
                selected = picked > 0,
                trailingIcon = HydraIcons.ChevronDown,
            )
        }
        item(key = "release-year") {
            val years = filters.releaseYears
            HydraChip(
                label = years?.let { stringResource(R.string.search_release_year_range, it.first, it.last) }
                    ?: stringResource(R.string.search_filter_release_year),
                onClick = { onSheetClick(SearchSheet.ReleaseYear) },
                selected = years != null,
                trailingIcon = HydraIcons.ChevronDown,
            )
        }
        if (!filters.isEmpty) {
            item(key = "clear-filters") {
                HydraChip(
                    label = stringResource(R.string.search_filters_clear),
                    onClick = onClearFilters,
                    leadingIcon = HydraIcons.Close,
                )
            }
        }
    }
}

@Composable
private fun GenreShortcuts(onPick: (String) -> Unit) {
    Column(Modifier.padding(top = 16.dp)) {
        Overline(stringResource(R.string.search_browse_by_genre), Modifier.padding(horizontal = 16.dp))
        LazyRow(
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items(GenreShortcutValues, key = { it.first }) { (value, label) ->
                HydraChip(label = stringResource(label), onClick = { onPick(value) })
            }
        }
    }
}

private val GenreShortcutValues = listOf(
    "Action" to R.string.search_genre_action,
    "Adventure" to R.string.search_genre_adventure,
    "RPG" to R.string.search_genre_rpg,
    "Indie" to R.string.search_genre_indie,
    "Strategy" to R.string.search_genre_strategy,
    "Simulation" to R.string.search_genre_simulation,
)

@Composable
private fun ResultsHeader(total: Int, sort: CatalogueSort, onSortClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = pluralStringResource(R.plurals.search_results_count, total, NumberFormat.getIntegerInstance().format(total)),
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
            color = HydraColors.Secondary,
            modifier = Modifier.weight(1f),
        )
        HydraTextButton(
            text = stringResource(sort.labelRes),
            onClick = onSortClick,
            color = HydraColors.Muted,
            leadingIcon = HydraIcons.Sort,
        )
    }
}

internal val CatalogueFilter.labelRes: Int
    get() = when (this) {
        CatalogueFilter.Platforms -> R.string.search_filter_platforms
        CatalogueFilter.Genres -> R.string.search_filter_genres
        CatalogueFilter.Tags -> R.string.search_filter_tags
        CatalogueFilter.Developers -> R.string.search_filter_developers
        CatalogueFilter.Publishers -> R.string.search_filter_publishers
    }

/** Asks for the next page as soon as it shows; after a failed page it waits for a tap. */
@Composable
private fun LoadMoreFooter(failed: Boolean, loaded: Int, onLoadMore: () -> Unit) {
    if (failed) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 4.dp, top = 8.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.search_load_more_failed),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.weight(1f),
            )
            HydraTextButton(stringResource(R.string.search_retry), onLoadMore)
        }
    } else {
        LaunchedEffect(loaded) { onLoadMore() }
        Box(Modifier.fillMaxWidth().padding(vertical = 20.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
        }
    }
}

private val CatalogueMode.labelRes: Int
    get() = when (this) {
        CatalogueMode.Modern -> R.string.search_mode_modern
        CatalogueMode.Classics -> R.string.search_mode_classics
    }

private val CatalogueMode.icon: ImageVector
    get() = when (this) {
        CatalogueMode.Modern -> HydraIcons.Monitor
        CatalogueMode.Classics -> HydraIcons.Gamepad
    }

@Composable
private fun SearchResultRow(
    entry: CatalogueEntry,
    query: String,
    onClick: () -> Unit,
    onAdd: () -> Unit,
    showRecompBadge: Boolean = false,
    compact: Boolean = false,
) {
    val game = entry.game
    val buttonSize = if (compact) 40.dp else 44.dp
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GameCover(url = game.coverUrl, width = if (compact) 40.dp else 56.dp, cornerRadius = 6.dp, classic = game.isClassic)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                text = highlightMatch(game.title, query),
                style = if (compact) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyLarge,
                maxLines = if (compact) 1 else 2,
                overflow = TextOverflow.Ellipsis,
            )
            val kind = game.platform?.let { classicsBadgeLabel(it) ?: it } ?: game.genres.firstOrNull()
            val subtitle = listOfNotNull(game.releaseYear?.toString(), kind).joinToString(" · ")
            if (subtitle.isNotEmpty()) {
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (game.hasRecompilation && showRecompBadge) HydraTag(stringResource(R.string.search_recomp_badge))
        }
        if (entry.inLibrary) {
            HydraIconButton(
                icon = HydraIcons.Check,
                contentDescription = stringResource(R.string.search_in_library, game.title),
                onClick = onClick,
                style = HydraIconButtonStyle.Success,
                size = buttonSize,
            )
        } else {
            HydraIconButton(
                icon = HydraIcons.Plus,
                contentDescription = stringResource(R.string.search_add_to_library, game.title),
                onClick = onAdd,
                style = HydraIconButtonStyle.Outline,
                size = buttonSize,
            )
        }
    }
}

@Composable
private fun SurpriseCard(busy: Boolean, onClick: () -> Unit) {
    HydraCard(
        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp),
        onClick = onClick,
        contentPadding = PaddingValues(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Box(
                modifier = Modifier.size(40.dp).background(HydraColors.Muted.copy(alpha = 0.08f), RoundedCornerShape(8.dp)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.Shuffle, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(20.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(stringResource(R.string.search_surprise_me), style = MaterialTheme.typography.titleSmall)
                Text(
                    stringResource(R.string.search_surprise_me_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
            if (busy) {
                CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
            } else {
                Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(20.dp))
            }
        }
    }
}

@Composable
private fun TrendingRow(entry: CatalogueEntry, onClick: () -> Unit) {
    val game = entry.game
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(64.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GameCover(url = game.coverUrl, width = 32.dp, cornerRadius = 4.dp, classic = game.isClassic)
        Column(Modifier.weight(1f)) {
            Text(game.title, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val genres = game.genres.take(2).joinToString(" · ")
            if (genres.isNotEmpty()) {
                Text(
                    genres,
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun SuggestionRow(text: String, query: String, onPick: () -> Unit, onFill: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(56.dp)
            .clickable(role = Role.Button, onClick = onPick)
            .padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(HydraIcons.Search, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(22.dp))
        Text(
            text = highlightMatch(text, query),
            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Normal),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        HydraIconButton(
            icon = HydraIcons.ArrowUpLeft,
            contentDescription = stringResource(R.string.search_fill, text),
            onClick = onFill,
            style = HydraIconButtonStyle.Plain,
            size = 48.dp,
            tint = HydraColors.Secondary,
        )
    }
}

@Composable
private fun SeeAllResultsRow(total: Int, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(52.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            pluralStringResource(R.plurals.search_see_all_results, total, NumberFormat.getIntegerInstance().format(total)),
            style = MaterialTheme.typography.titleSmall,
        )
        Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp))
    }
}

internal fun titleSuggestions(entries: List<CatalogueEntry>, query: String, exclude: List<String>): List<String> {
    val q = query.trim().lowercase()
    return entries.asSequence()
        .map { it.game.title.lowercase() }
        .filter { it.contains(q) && it != q && it !in exclude }
        .distinct()
        .toList()
}

private const val SUGGESTION_COUNT = 3
private const val TOP_MATCH_COUNT = 2
private const val TRENDING_COUNT = 3

/** Bolds the first case-insensitive occurrence of [query] in [title]. */
private fun highlightMatch(title: String, query: String): AnnotatedString {
    val q = query.trim()
    val start = if (q.isEmpty()) -1 else title.indexOf(q, ignoreCase = true)
    if (start < 0) return AnnotatedString(title)
    return buildAnnotatedString {
        append(title.substring(0, start))
        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(title.substring(start, start + q.length)) }
        append(title.substring(start + q.length))
    }
}
