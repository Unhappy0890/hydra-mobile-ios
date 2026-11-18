package gg.hydralauncher.mobile.feature.screenshots

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ScreenshotCard
import gg.hydralauncher.mobile.core.ui.SignInPrompt
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar

@Composable
internal fun GameScreenshotsScreen(
    onBack: () -> Unit,
    onScreenshotClick: (ownerId: String, screenshotId: String) -> Unit,
    viewModel: GameScreenshotsViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val features by viewModel.features.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val signedIn = LocalAccountAccess.current.signedIn
    val promptSignIn = rememberSignInSnackbar()
    val signInToLike = stringResource(R.string.screenshots_sign_in_to_like)
    LaunchedEffect(viewModel) {
        viewModel.likeFailed.collect { snackbar.showSnackbar(resources.getString(R.string.screenshots_like_failed)) }
    }
    var showCommunityAnyway by rememberSaveable { mutableStateOf(false) }
    val communityHidden = state.tab == GameScreenshotsTab.Community &&
        LocalDisplayPreferences.current.hideCommunityScreenshots && !showCommunityAnyway
    val feed = if (state.tab == GameScreenshotsTab.Community) state.community else state.mine
    val shown = if (state.tab == GameScreenshotsTab.Community && state.hideSpoilers) {
        feed.screenshots.filterNot { it.isSpoiler }
    } else {
        feed.screenshots
    }
    val listState = rememberLazyListState()
    val nearEnd by remember {
        derivedStateOf {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            last >= listState.layoutInfo.totalItemsCount - 3
        }
    }
    LaunchedEffect(nearEnd, state.tab, feed.nextCursor, feed.loading, feed.failed, communityHidden) {
        if (nearEnd && !communityHidden && !feed.loading && !feed.failed) viewModel.loadMore()
    }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(R.string.screenshots_title),
            subtitle = state.title,
            navigationIcon = {
                HydraIconButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.screenshots_back),
                    onClick = onBack,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 22.dp,
                    tint = HydraColors.Muted,
                )
            },
        )
        HydraTabRow(
            tabs = listOf(
                HydraTab(stringResource(R.string.screenshots_tab_mine)),
                HydraTab(stringResource(R.string.screenshots_tab_community)),
            ),
            selectedIndex = state.tab.ordinal,
            onSelect = { viewModel.selectTab(GameScreenshotsTab.entries[it]) },
        )
        LazyColumn(
            state = listState,
            modifier = Modifier.weight(1f),
            contentPadding = PaddingValues(start = 16.dp, top = 16.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            if (state.tab == GameScreenshotsTab.Community && !communityHidden) {
                item(key = "toolbar") {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        HydraChip(
                            label = stringResource(R.string.screenshots_sort_recent),
                            onClick = { viewModel.setSort(ScreenshotSort.Recent) },
                            selected = state.sort == ScreenshotSort.Recent,
                            leadingIcon = HydraIcons.History,
                        )
                        HydraChip(
                            label = stringResource(R.string.screenshots_sort_top),
                            onClick = { viewModel.setSort(ScreenshotSort.Top) },
                            selected = state.sort == ScreenshotSort.Top,
                            leadingIcon = HydraIcons.StarFilled,
                        )
                        Box(Modifier.weight(1f))
                        Row(
                            modifier = Modifier
                                .heightIn(min = 48.dp)
                                .toggleable(value = state.hideSpoilers, role = Role.Checkbox, onValueChange = viewModel::setHideSpoilers),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Checkbox(
                                checked = state.hideSpoilers,
                                onCheckedChange = null,
                                colors = CheckboxDefaults.colors(checkedColor = HydraColors.Muted, checkmarkColor = HydraColors.Background, uncheckedColor = HydraColors.Secondary),
                            )
                            Text(stringResource(R.string.screenshots_hide_spoilers), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body, modifier = Modifier.padding(start = 6.dp))
                        }
                    }
                }
            }
            if (state.tab == GameScreenshotsTab.Mine && !signedIn) {
                item(key = "sign-in") {
                    SignInPrompt(
                        icon = HydraIcons.Image,
                        title = stringResource(R.string.screenshots_mine_sign_in),
                        message = stringResource(R.string.screenshots_mine_sign_in_message),
                    )
                }
            } else if (communityHidden) {
                item(key = "community-hidden") {
                    EmptyState(
                        icon = HydraIcons.EyeOff,
                        title = stringResource(R.string.screenshots_community_hidden),
                        message = stringResource(R.string.screenshots_community_hidden_message),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.screenshots_community_show_anyway),
                                onClick = { showCommunityAnyway = true },
                                style = HydraButtonStyle.Outline,
                                height = 40.dp,
                            )
                        },
                    )
                }
            } else {
                items(shown, key = { it.id }) { screenshot ->
                    ScreenshotCard(
                        screenshot = screenshot,
                        onClick = { onScreenshotClick(screenshot.owner.id, screenshot.id) },
                        showComments = features.comments,
                        showAuthor = state.tab == GameScreenshotsTab.Community,
                        onLike = { if (signedIn) viewModel.toggleLike(screenshot) else promptSignIn(signInToLike) },
                    )
                }
                item {
                    Box(Modifier.fillMaxWidth().padding(vertical = 16.dp).navigationBarsPadding(), contentAlignment = Alignment.Center) {
                        when {
                            feed.loading -> CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
                            feed.failed -> EmptyState(
                                icon = HydraIcons.WifiOff,
                                title = stringResource(R.string.screenshots_list_failed),
                                message = stringResource(R.string.screenshots_load_failed_message),
                                action = {
                                    HydraButton(
                                        text = stringResource(R.string.screenshots_retry),
                                        onClick = viewModel::retry,
                                        style = HydraButtonStyle.Outline,
                                        height = 40.dp,
                                    )
                                },
                            )
                            feed.loaded && feed.screenshots.isEmpty() -> EmptyState(
                                icon = HydraIcons.Image,
                                title = stringResource(
                                    if (state.tab == GameScreenshotsTab.Mine) R.string.screenshots_mine_empty else R.string.screenshots_community_empty,
                                ),
                                message = stringResource(
                                    if (state.tab == GameScreenshotsTab.Mine) R.string.screenshots_mine_empty_message else R.string.screenshots_community_empty_message,
                                ),
                            )
                            feed.loaded && shown.isEmpty() -> Text(
                                stringResource(R.string.screenshots_all_spoilers),
                                style = MaterialTheme.typography.bodyMedium,
                                color = HydraColors.Secondary,
                            )
                        }
                    }
                }
            }
        }
    }
}
