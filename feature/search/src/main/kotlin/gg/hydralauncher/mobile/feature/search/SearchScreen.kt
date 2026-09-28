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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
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
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTag
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import kotlinx.coroutines.launch

@Composable
internal fun SearchScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    viewModel: SearchViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val resources = LocalResources.current

    SearchContent(
        uiState = uiState,
        onBack = onBack,
        onQueryChange = viewModel::onQueryChange,
        onClear = viewModel::clearQuery,
        onSubmit = viewModel::onSubmit,
        onRecentPick = viewModel::onRecentSearchPick,
        onClearRecents = viewModel::clearRecentSearches,
        onRetry = viewModel::retry,
        onResultClick = { entry ->
            viewModel.onResultOpened()
            onGameClick(entry.game.id)
        },
        onAddToLibrary = { entry ->
            viewModel.addToLibrary(entry.game)
            scope.launch {
                snackbar.showSnackbar(resources.getString(R.string.search_added_to_library, entry.game.title))
            }
        },
    )
}

@Composable
internal fun SearchContent(
    uiState: SearchUiState,
    onBack: () -> Unit,
    onQueryChange: (String) -> Unit,
    onClear: () -> Unit,
    onSubmit: () -> Unit,
    onRecentPick: (String) -> Unit,
    onClearRecents: () -> Unit,
    onRetry: () -> Unit,
    onResultClick: (CatalogueEntry) -> Unit,
    onAddToLibrary: (CatalogueEntry) -> Unit,
    modifier: Modifier = Modifier,
) {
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
            if (!uiState.hasQuery) {
                if (uiState.recentSearches.isEmpty()) {
                    item(key = "empty") {
                        EmptyState(
                            icon = HydraIcons.Search,
                            title = stringResource(R.string.search_empty_title),
                            message = stringResource(R.string.search_empty_message),
                        )
                    }
                } else {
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
                        RecentSearchRow(text = recent, onPick = { onRecentPick(recent) })
                    }
                }
            } else {
                items(uiState.recentSearches, key = { "recent-$it" }) { recent ->
                    RecentSearchRow(text = recent, onPick = { onRecentPick(recent) })
                }
                if (uiState.recentSearches.isNotEmpty()) {
                    item(key = "recent-divider") {
                        HydraDivider(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), color = HydraColors.Border)
                    }
                }
                item(key = "filters") { FilterChips() }
                when (val results = uiState.results) {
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
                    } else {
                        item(key = "count") {
                            Text(
                                text = pluralStringResource(R.plurals.search_results_count, results.entries.size, results.entries.size),
                                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                                color = HydraColors.Secondary,
                                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp),
                            )
                        }
                        items(results.entries, key = { "result-${it.game.id}" }) { entry ->
                            SearchResultRow(
                                entry = entry,
                                query = uiState.resultsQuery,
                                onClick = { onResultClick(entry) },
                                onAdd = { onAddToLibrary(entry) },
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

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(HydraColors.SurfaceLow)
            .drawBehind {
                val y = size.height - 0.5.dp.toPx()
                drawLine(HydraColors.Border, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
            }
            .statusBarsPadding()
            .height(72.dp)
            .padding(horizontal = 4.dp),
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
            value = query,
            onValueChange = onQueryChange,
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
private fun RecentSearchRow(text: String, onPick: () -> Unit) {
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
    }
}

@Composable
private fun FilterChips() {
    val filters = listOf(
        R.string.search_filter_genres,
        R.string.search_filter_tags,
        R.string.search_filter_developers,
        R.string.search_filter_publishers,
    )
    LazyRow(
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items(filters, key = { it }) { label ->
            // Filter pickers (genres/tags/developers/publishers endpoints) aren't wired yet.
            HydraChip(label = stringResource(label), onClick = {}, trailingIcon = HydraIcons.ChevronDown)
        }
    }
}

@Composable
private fun SearchResultRow(
    entry: CatalogueEntry,
    query: String,
    onClick: () -> Unit,
    onAdd: () -> Unit,
) {
    val game = entry.game
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GameCover(url = game.coverUrl, width = 56.dp, cornerRadius = 6.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                text = highlightMatch(game.title, query),
                style = MaterialTheme.typography.bodyLarge,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            // Search edges carry year and genres; developers only sometimes.
            val byline = game.byline
            val subtitle = byline.ifEmpty { game.genres.take(2).joinToString(" · ") }
            if (subtitle.isNotEmpty()) {
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (byline.isNotEmpty()) game.genres.firstOrNull()?.let { HydraTag(it) }
        }
        if (entry.inLibrary) {
            HydraIconButton(
                icon = HydraIcons.Check,
                contentDescription = stringResource(R.string.search_in_library, game.title),
                onClick = onClick,
                style = HydraIconButtonStyle.Success,
                size = 44.dp,
            )
        } else {
            HydraIconButton(
                icon = HydraIcons.Plus,
                contentDescription = stringResource(R.string.search_add_to_library, game.title),
                onClick = onAdd,
                style = HydraIconButtonStyle.Outline,
                size = 44.dp,
            )
        }
    }
}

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
