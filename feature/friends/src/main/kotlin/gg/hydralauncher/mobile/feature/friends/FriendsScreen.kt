package gg.hydralauncher.mobile.feature.friends

import android.content.ClipData
import android.content.Intent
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FloatingActionButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.ExpandableSectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.StatusDot
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import kotlinx.coroutines.launch

@Composable
internal fun FriendsScreen(
    onProfileClick: (userId: String) -> Unit,
    onMyProfileClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    viewModel: FriendsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val addFriendState by viewModel.addFriendState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val clipboard = LocalClipboard.current

    val acceptedMessage = stringResource(R.string.friends_request_accepted)
    val refusedMessage = stringResource(R.string.friends_request_refused)
    val cancelledMessage = stringResource(R.string.friends_request_cancelled)
    val removedMessage = stringResource(R.string.friends_friendship_removed)
    val blockedMessage = stringResource(R.string.friends_user_blocked)
    val copiedMessage = stringResource(R.string.add_friend_code_copied)
    val shareTemplate = stringResource(R.string.add_friend_share_text)
    fun notify(message: String) {
        scope.launch { snackbar.showSnackbar(message) }
    }

    FriendsContent(
        uiState = uiState,
        query = viewModel.query,
        addFriendState = addFriendState,
        onQueryChange = viewModel::onQueryChange,
        onMyProfileClick = onMyProfileClick,
        onProfileClick = onProfileClick,
        onGameClick = onGameClick,
        onAccept = {
            viewModel.acceptRequest(it)
            notify(acceptedMessage)
        },
        onRefuse = {
            viewModel.refuseRequest(it)
            notify(refusedMessage)
        },
        onCancelRequest = {
            viewModel.cancelRequest(it)
            notify(cancelledMessage)
        },
        onUndoFriendship = {
            viewModel.undoFriendship(it)
            notify(removedMessage)
        },
        onBlock = {
            viewModel.blockUser(it)
            notify(blockedMessage)
        },
        onFriendCodeChange = viewModel::onFriendCodeChange,
        onLookUpFriendCode = viewModel::lookUpFriendCode,
        onSendFriendRequest = viewModel::sendFriendRequest,
        onAddFriendDismissed = viewModel::resetAddFriend,
        onPasteFriendCode = {
            scope.launch {
                val text = clipboard.getClipEntry()?.clipData?.takeIf { it.itemCount > 0 }
                    ?.getItemAt(0)?.coerceToText(context)?.toString()
                if (!text.isNullOrBlank()) viewModel.onFriendCodeChange(text)
            }
        },
        onCopyFriendCode = { code ->
            scope.launch {
                clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Hydra friend code", code)))
                snackbar.showSnackbar(copiedMessage)
            }
        },
        onShareFriendCode = { code ->
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, shareTemplate.format(code))
            }
            context.startActivity(Intent.createChooser(send, null))
        },
    )
}

@Composable
internal fun FriendsContent(
    uiState: FriendsUiState,
    query: String,
    addFriendState: AddFriendUiState,
    onQueryChange: (String) -> Unit,
    onMyProfileClick: () -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onAccept: (requestId: String) -> Unit,
    onRefuse: (requestId: String) -> Unit,
    onCancelRequest: (requestId: String) -> Unit,
    onUndoFriendship: (userId: String) -> Unit,
    onBlock: (userId: String) -> Unit,
    onFriendCodeChange: (String) -> Unit,
    onLookUpFriendCode: () -> Unit,
    onSendFriendRequest: () -> Unit,
    onAddFriendDismissed: () -> Unit,
    onPasteFriendCode: () -> Unit,
    onCopyFriendCode: (String) -> Unit,
    onShareFriendCode: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    val fabExpanded by remember { derivedStateOf { listState.firstVisibleItemIndex == 0 } }
    var showAddFriend by rememberSaveable { mutableStateOf(false) }
    var selectedFriendId by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmationType by rememberSaveable { mutableStateOf<ConfirmationType?>(null) }
    var confirmationUserId by rememberSaveable { mutableStateOf<String?>(null) }

    val success = uiState as? FriendsUiState.Success
    val allFriends = success?.let { it.online + it.offline }.orEmpty()

    Scaffold(
        modifier = modifier,
        containerColor = HydraColors.Background,
        contentWindowInsets = WindowInsets(0.dp),
        topBar = {
            HydraTopAppBar(
                title = stringResource(R.string.friends_title),
                actions = {
                    if (success != null) {
                        MyAvatarButton(user = success.me, onClick = onMyProfileClick)
                    }
                },
            )
        },
        floatingActionButton = {
            AddFriendFab(expanded = fabExpanded, onClick = { showAddFriend = true })
        },
    ) { padding ->
        when (uiState) {
            FriendsUiState.Loading -> Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            is FriendsUiState.Success -> FriendsList(
                state = uiState,
                query = query,
                listState = listState,
                contentPadding = padding,
                onQueryChange = onQueryChange,
                onProfileClick = onProfileClick,
                onAccept = onAccept,
                onRefuse = onRefuse,
                onCancelRequest = onCancelRequest,
                onMoreClick = { selectedFriendId = it },
                onAddFriendClick = { showAddFriend = true },
            )
        }
    }

    val selectedFriend = allFriends.firstOrNull { it.user.id == selectedFriendId }
    if (selectedFriend != null) {
        FriendActionsSheet(
            friend = selectedFriend,
            onDismiss = { selectedFriendId = null },
            onViewProfile = { onProfileClick(selectedFriend.user.id) },
            onOpenGame = { gameId -> onGameClick(gameId) },
            onUndoFriendship = {
                confirmationType = ConfirmationType.UndoFriendship
                confirmationUserId = selectedFriend.user.id
            },
            onBlock = {
                confirmationType = ConfirmationType.Block
                confirmationUserId = selectedFriend.user.id
            },
        )
    }

    val type = confirmationType
    val confirmationUser = allFriends.firstOrNull { it.user.id == confirmationUserId }?.user
    if (type != null && confirmationUser != null) {
        ConfirmationDialog(
            type = type,
            user = confirmationUser,
            onDismiss = {
                confirmationType = null
                confirmationUserId = null
            },
            onConfirm = {
                confirmationType = null
                confirmationUserId = null
                when (type) {
                    ConfirmationType.UndoFriendship -> onUndoFriendship(confirmationUser.id)
                    ConfirmationType.Block -> onBlock(confirmationUser.id)
                }
            },
        )
    }

    if (showAddFriend && success != null) {
        AddFriendSheet(
            state = addFriendState,
            myFriendCode = success.myFriendCode,
            onDismiss = {
                showAddFriend = false
                onAddFriendDismissed()
            },
            onCodeChange = onFriendCodeChange,
            onLookUp = onLookUpFriendCode,
            onPaste = onPasteFriendCode,
            onSendRequest = onSendFriendRequest,
            onSeeProfile = { userId ->
                showAddFriend = false
                onAddFriendDismissed()
                onProfileClick(userId)
            },
            onCopyCode = { onCopyFriendCode(success.myFriendCode) },
            onShareCode = { onShareFriendCode(success.myFriendCode) },
        )
    }
}

@Composable
private fun FriendsList(
    state: FriendsUiState.Success,
    query: String,
    listState: LazyListState,
    contentPadding: PaddingValues,
    onQueryChange: (String) -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onAccept: (requestId: String) -> Unit,
    onRefuse: (requestId: String) -> Unit,
    onCancelRequest: (requestId: String) -> Unit,
    onMoreClick: (userId: String) -> Unit,
    onAddFriendClick: () -> Unit,
) {
    var requestsExpanded by rememberSaveable { mutableStateOf(true) }
    var onlineExpanded by rememberSaveable { mutableStateOf(true) }
    var offlineExpanded by rememberSaveable { mutableStateOf(true) }

    LazyColumn(
        state = listState,
        contentPadding = contentPadding,
        modifier = Modifier.fillMaxSize(),
    ) {
        item(key = "search") {
            HydraSearchField(
                value = query,
                onValueChange = onQueryChange,
                placeholder = stringResource(R.string.friends_search_placeholder),
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp),
            )
        }

        if (state.isEmpty) {
            item(key = "empty") {
                if (state.isFiltering) {
                    EmptyState(
                        icon = HydraIcons.Search,
                        title = stringResource(R.string.friends_no_results),
                        message = stringResource(R.string.friends_no_results_text),
                    )
                } else {
                    EmptyState(
                        icon = HydraIcons.Friends,
                        title = stringResource(R.string.friends_empty_title),
                        message = stringResource(R.string.friends_empty_text),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.friends_add_friend),
                                onClick = onAddFriendClick,
                                leadingIcon = HydraIcons.UserPlus,
                            )
                        },
                    )
                }
            }
            return@LazyColumn
        }

        if (state.hasRequests) {
            item(key = "requests-header") {
                ExpandableSectionHeader(
                    title = stringResource(R.string.friends_section_requests),
                    expanded = requestsExpanded,
                    onToggle = { requestsExpanded = !requestsExpanded },
                    badge = if (state.received.isNotEmpty()) {
                        { CountBadge(count = state.received.size) }
                    } else {
                        null
                    },
                )
            }
            if (requestsExpanded) {
                items(state.received, key = { "received-${it.id}" }) { request ->
                    ReceivedRequestRow(
                        request = request,
                        onProfileClick = { onProfileClick(request.user.id) },
                        onAccept = { onAccept(request.id) },
                        onRefuse = { onRefuse(request.id) },
                    )
                }
                items(state.sent, key = { "sent-${it.id}" }) { request ->
                    SentRequestRow(
                        request = request,
                        onProfileClick = { onProfileClick(request.user.id) },
                        onCancel = { onCancelRequest(request.id) },
                    )
                }
            }
        }

        if (state.online.isNotEmpty()) {
            item(key = "online-header") {
                if (state.hasRequests) HydraDivider()
                ExpandableSectionHeader(
                    title = stringResource(R.string.friends_section_online),
                    expanded = onlineExpanded,
                    onToggle = { onlineExpanded = !onlineExpanded },
                    leading = { StatusDot(HydraColors.Success) },
                    badge = { SectionCount(state.online.size) },
                )
            }
            if (onlineExpanded) {
                items(state.online, key = { "online-${it.user.id}" }) { friend ->
                    FriendRow(
                        friend = friend,
                        onClick = { onProfileClick(friend.user.id) },
                        onMoreClick = { onMoreClick(friend.user.id) },
                    )
                }
            }
        }

        if (state.offline.isNotEmpty()) {
            item(key = "offline-header") {
                if (state.hasRequests || state.online.isNotEmpty()) HydraDivider()
                ExpandableSectionHeader(
                    title = stringResource(R.string.friends_section_offline),
                    expanded = offlineExpanded,
                    onToggle = { offlineExpanded = !offlineExpanded },
                    leading = { StatusDot(HydraColors.Offline) },
                    badge = { SectionCount(state.offline.size) },
                )
            }
            if (offlineExpanded) {
                items(state.offline, key = { "offline-${it.user.id}" }) { friend ->
                    FriendRow(
                        friend = friend,
                        onClick = { onProfileClick(friend.user.id) },
                        onMoreClick = { onMoreClick(friend.user.id) },
                    )
                }
            }
        }

        // Keeps the last row clear of the extended FAB.
        item(key = "fab-spacer") { Spacer(Modifier.height(96.dp)) }
    }
}

@Composable
private fun SectionCount(count: Int) {
    Text(
        text = count.toString(),
        style = MaterialTheme.typography.titleSmall,
        fontWeight = FontWeight.Medium,
        color = HydraColors.Secondary,
    )
}

@Composable
private fun MyAvatarButton(user: UserSummary, onClick: () -> Unit) {
    val description = stringResource(R.string.friends_your_profile_cd)
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        UserAvatar(user = user, size = 30.dp, showCloudRing = true)
    }
}

@Composable
private fun AddFriendFab(expanded: Boolean, onClick: () -> Unit) {
    ExtendedFloatingActionButton(
        text = { Text(stringResource(R.string.friends_add_friend), style = MaterialTheme.typography.labelLarge) },
        icon = { Icon(HydraIcons.UserPlus, contentDescription = null) },
        onClick = onClick,
        expanded = expanded,
        shape = RoundedCornerShape(16.dp),
        containerColor = HydraColors.Muted,
        contentColor = HydraColors.Background,
        elevation = FloatingActionButtonDefaults.elevation(defaultElevation = 6.dp),
    )
}

@Composable
private fun ReceivedRequestRow(
    request: FriendRequest,
    onProfileClick: () -> Unit,
    onAccept: () -> Unit,
    onRefuse: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(72.dp)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier
                .weight(1f)
                .clickable(role = Role.Button, onClick = onProfileClick),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(user = request.user, size = 40.dp)
            Column(Modifier.weight(1f)) {
                FriendName(request.user.displayName)
                Text(
                    text = stringResource(R.string.friends_request_received, formatRelativeTime(request.createdAt).lowercaseFirst()),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        HydraIconButton(
            icon = HydraIcons.Close,
            contentDescription = stringResource(R.string.friends_refuse_cd, request.user.displayName),
            onClick = onRefuse,
            size = 40.dp,
            iconSize = 18.dp,
        )
        HydraButton(
            text = stringResource(R.string.friends_accept),
            onClick = onAccept,
            height = 40.dp,
        )
    }
}

@Composable
private fun SentRequestRow(
    request: FriendRequest,
    onProfileClick: () -> Unit,
    onCancel: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(72.dp)
            .padding(start = 16.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier
                .weight(1f)
                .clickable(role = Role.Button, onClick = onProfileClick),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(user = request.user, size = 40.dp)
            Column(Modifier.weight(1f)) {
                FriendName(request.user.displayName)
                Text(
                    text = stringResource(R.string.friends_request_sent),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
        }
        HydraTextButton(text = stringResource(R.string.friends_cancel), onClick = onCancel)
    }
}

@Composable
private fun FriendRow(
    friend: Friend,
    onClick: () -> Unit,
    onMoreClick: () -> Unit,
) {
    val offline = friend.presence == Presence.Offline
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(72.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        UserAvatar(user = friend.user, size = 40.dp, presence = friend.presence)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = 16.dp, end = 8.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            FriendName(friend.user.displayName, muted = offline)
            FriendStatus(friend)
        }
        HydraIconButton(
            icon = HydraIcons.MoreVertical,
            contentDescription = stringResource(R.string.friends_more_cd, friend.user.displayName),
            onClick = onMoreClick,
            style = HydraIconButtonStyle.Plain,
            size = 48.dp,
            iconSize = 20.dp,
            tint = if (offline) HydraColors.Placeholder else HydraColors.Secondary,
        )
    }
}

@Composable
private fun FriendName(name: String, muted: Boolean = false) {
    Text(
        text = name,
        style = MaterialTheme.typography.bodyLarge,
        fontWeight = if (muted) FontWeight.Medium else FontWeight.SemiBold,
        color = if (muted) HydraColors.Secondary else HydraColors.Muted,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** In game: game line with playtime; online: green label; otherwise offline. */
@Composable
internal fun FriendStatus(friend: Friend) {
    val currentGame = friend.currentGame
    when {
        friend.presence == Presence.InGame && currentGame != null -> GameActivityLine(currentGame)
        friend.presence == Presence.Offline -> Text(
            text = stringResource(R.string.friends_offline),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Placeholder,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        else -> Text(
            text = stringResource(R.string.friends_online),
            style = MaterialTheme.typography.bodySmall,
            fontWeight = FontWeight.Medium,
            color = HydraColors.SuccessText,
        )
    }
}

internal fun String.lowercaseFirst(): String = replaceFirstChar { it.lowercase() }
