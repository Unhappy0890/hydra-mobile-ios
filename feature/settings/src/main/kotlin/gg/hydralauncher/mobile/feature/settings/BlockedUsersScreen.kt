package gg.hydralauncher.mobile.feature.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.BlockedUser
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import java.text.DateFormat
import java.util.Date

@Composable
internal fun BlockedUsersScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    viewModel: BlockedUsersViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            snackbar.showSnackbar(
                when (event) {
                    is BlockedUsersEvent.Unblocked -> resources.getString(R.string.blocked_unblocked, event.displayName)
                    BlockedUsersEvent.UnblockFailed -> resources.getString(R.string.blocked_unblock_failed)
                },
            )
        }
    }
    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(R.string.settings_blocked_users),
            navigationIcon = {
                HydraIconButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.settings_back),
                    onClick = onBack,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 22.dp,
                    tint = HydraColors.Muted,
                )
            },
        )
        HydraDivider()
        when (val state = uiState) {
            BlockedUsersUiState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            BlockedUsersUiState.Error -> EmptyState(
                icon = HydraIcons.Info,
                title = stringResource(R.string.blocked_error_title),
                message = stringResource(R.string.blocked_error_message),
                action = {
                    HydraButton(
                        text = stringResource(R.string.settings_retry),
                        onClick = viewModel::load,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Sync,
                        height = 40.dp,
                    )
                },
            )
            is BlockedUsersUiState.Success -> if (state.users.isEmpty()) {
                EmptyState(
                    icon = HydraIcons.Ban,
                    title = stringResource(R.string.blocked_empty_title),
                    message = stringResource(R.string.blocked_empty_message),
                )
            } else {
                LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(vertical = 8.dp)) {
                    items(state.users, key = { it.user.id }) { blocked ->
                        BlockedUserRow(
                            blocked = blocked,
                            unblocking = blocked.user.id in state.unblocking,
                            onClick = { onProfileClick(blocked.user) },
                            onUnblock = { viewModel.unblock(blocked) },
                        )
                    }
                    item { Box(Modifier.navigationBarsPadding()) }
                }
            }
        }
    }
}

@Composable
private fun BlockedUserRow(blocked: BlockedUser, unblocking: Boolean, onClick: () -> Unit, onUnblock: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 16.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        UserAvatar(user = blocked.user, size = 40.dp)
        Column(Modifier.weight(1f)) {
            Text(blocked.user.displayName, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (blocked.blockedAt > 0) {
                Text(
                    stringResource(R.string.blocked_since, DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(blocked.blockedAt))),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
        }
        HydraButton(
            text = stringResource(R.string.blocked_unblock),
            onClick = onUnblock,
            enabled = !unblocking,
            style = HydraButtonStyle.Outline,
            height = 36.dp,
        )
    }
}
