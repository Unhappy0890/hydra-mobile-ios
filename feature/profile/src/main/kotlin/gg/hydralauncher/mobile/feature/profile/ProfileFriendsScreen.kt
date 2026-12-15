package gg.hydralauncher.mobile.feature.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar

@Composable
internal fun ProfileFriendsScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    viewModel: ProfileFriendsViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val unaddable by viewModel.unaddable.collectAsStateWithLifecycle()
    val signedIn = LocalAccountAccess.current.signedIn
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    var query by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = when (event) {
                ProfileFriendsEvent.RequestSent -> R.string.profile_friend_request_sent
                ProfileFriendsEvent.RequestFailed -> R.string.profile_friend_action_failed
            }
            snackbar.showSnackbar(resources.getString(message))
        }
    }
    val shown = remember(state.friends, query) { state.friends.matching(query) }
    val listState = rememberLazyListState()
    remember(shown) {
        if (listState.firstVisibleItemIndex == 0 && listState.firstVisibleItemScrollOffset == 0) listState.requestScrollToItem(0)
    }
    val canAdd: (Friend) -> Boolean = { friend -> signedIn && unaddable?.contains(friend.user.id) == false }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(R.string.profile_friends),
            subtitle = stringResource(R.string.profile_friends_of, viewModel.ownerName, state.total),
            navigationIcon = {
                HydraIconButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.profile_back),
                    onClick = onBack,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 22.dp,
                    tint = HydraColors.Muted,
                )
            },
        )
        HydraSearchField(
            value = query,
            onValueChange = { query = it },
            placeholder = pluralStringResource(R.plurals.profile_search_friends, state.total, state.total),
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp),
        )
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 16.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
        ) {
            items(shown, key = { it.user.id }) { friend ->
                ProfileFriendRow(
                    friend = friend,
                    onClick = { onProfileClick(friend.user) },
                    onAdd = if (canAdd(friend)) ({ viewModel.sendRequest(friend) }) else null,
                )
            }
            when {
                state.loading -> item(key = "loading") {
                    Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
                    }
                }
                state.failed -> item(key = "failed") {
                    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                        HydraButton(
                            text = stringResource(R.string.profile_retry),
                            onClick = viewModel::load,
                            style = HydraButtonStyle.Outline,
                            leadingIcon = HydraIcons.Sync,
                            height = 40.dp,
                        )
                    }
                }
                shown.isEmpty() -> item(key = "empty") {
                    EmptyState(
                        icon = HydraIcons.Friends,
                        title = stringResource(if (query.isBlank()) R.string.profile_friends_empty else R.string.profile_friends_no_match),
                        message = "",
                    )
                }
            }
        }
    }
}

@Composable
private fun ProfileFriendRow(friend: Friend, onClick: () -> Unit, onAdd: (() -> Unit)?) {
    val onBanner = friend.bannerUrl != null
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .height(72.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClick = onClick),
    ) {
        friend.bannerUrl?.let { RowBanner(it) }
        Row(
            modifier = Modifier.fillMaxSize().padding(start = 8.dp, end = if (onAdd == null) 16.dp else 0.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(user = friend.user, size = 40.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    friend.user.displayName,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.SemiBold,
                    color = if (onBanner) Color.White else HydraColors.Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                friend.currentGame?.let { current ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        NetworkImage(
                            url = current.iconUrl ?: current.game.coverUrl,
                            contentDescription = null,
                            alignment = Alignment.TopCenter,
                            modifier = Modifier.size(16.dp).clip(RoundedCornerShape(GameIconRadius)),
                        )
                        Text(
                            current.game.title,
                            style = MaterialTheme.typography.bodySmall,
                            fontWeight = FontWeight.Medium,
                            color = HydraColors.Body,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
            if (onAdd != null) {
                HydraIconButton(
                    icon = HydraIcons.UserPlus,
                    contentDescription = stringResource(R.string.profile_add_friend_named, friend.user.displayName),
                    onClick = onAdd,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 20.dp,
                    tint = if (onBanner) Color.White.copy(alpha = 0.88f) else HydraColors.Secondary,
                )
            }
        }
    }
}

@Composable
private fun BoxScope.RowBanner(url: String) {
    NetworkImage(
        url = url,
        contentDescription = null,
        modifier = Modifier.matchParentSize(),
    )
    Box(Modifier.matchParentSize().background(BannerScrim))
}

private val BannerScrim = Brush.horizontalGradient(
    0f to HydraColors.SurfaceLowest.copy(alpha = 0.78f),
    0.55f to HydraColors.SurfaceLowest.copy(alpha = 0.45f),
    1f to HydraColors.SurfaceLowest.copy(alpha = 0.4f),
)

private val GameIconRadius = 3.dp
