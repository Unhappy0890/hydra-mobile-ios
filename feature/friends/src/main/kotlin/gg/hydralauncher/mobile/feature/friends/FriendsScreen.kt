package gg.hydralauncher.mobile.feature.friends

import android.content.ClipData
import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FloatingActionButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.CountBadgeMax
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.ExpandableSectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.StatusDot
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ConversationPaging
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.SignInPrompt
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.rememberLaunchGuard
import gg.hydralauncher.mobile.feature.friends.chat.ConversationItem
import gg.hydralauncher.mobile.feature.friends.chat.MessagesList
import gg.hydralauncher.mobile.feature.friends.chat.MessagesViewModel
import gg.hydralauncher.mobile.feature.friends.chat.OfficialConversation
import kotlinx.coroutines.launch

@Composable
internal fun FriendsScreen(
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
    onOfficialChatClick: () -> Unit,
    viewModel: FriendsViewModel = hiltViewModel(),
    messagesViewModel: MessagesViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val conversations by messagesViewModel.conversations.collectAsStateWithLifecycle()
    val officialConversation by messagesViewModel.official.collectAsStateWithLifecycle()
    val conversationPaging by messagesViewModel.paging.collectAsStateWithLifecycle()
    val unreadMessages by messagesViewModel.totalUnread.collectAsStateWithLifecycle()
    val addFriendState by viewModel.addFriendState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val shareLaunches = rememberLaunchGuard()
    val clipboard = LocalClipboard.current

    val acceptedMessage = stringResource(R.string.friends_request_accepted)
    val refusedMessage = stringResource(R.string.friends_request_refused)
    val cancelledMessage = stringResource(R.string.friends_request_cancelled)
    val removedMessage = stringResource(R.string.friends_friendship_removed)
    val blockedMessage = stringResource(R.string.friends_user_blocked)
    val offlineMessage = stringResource(R.string.friends_action_offline)
    val copiedMessage = stringResource(R.string.add_friend_code_copied)
    val shareTemplate = stringResource(R.string.add_friend_share_text)
    fun notify(message: String) {
        scope.launch { snackbar.showSnackbar(message) }
    }
    val failedMessage = stringResource(R.string.friends_action_failed)
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            notify(
                when (event) {
                    FriendsEvent.Accepted -> acceptedMessage
                    FriendsEvent.Refused -> refusedMessage
                    FriendsEvent.Cancelled -> cancelledMessage
                    FriendsEvent.Removed -> removedMessage
                    FriendsEvent.Blocked -> blockedMessage
                    FriendsEvent.Failed -> failedMessage
                    FriendsEvent.Offline -> offlineMessage
                },
            )
        }
    }

    FriendsContent(
        uiState = uiState,
        query = viewModel.query,
        addFriendState = addFriendState,
        isRefreshing = refreshing,
        onRefresh = viewModel::pullToRefresh,
        onQueryChange = viewModel::onQueryChange,
        onMyProfileClick = onMyProfileClick,
        onProfileClick = onProfileClick,
        onGameClick = onGameClick,
        conversations = conversations,
        officialConversation = officialConversation,
        conversationPaging = conversationPaging,
        unreadMessages = unreadMessages,
        onMessageClick = onMessageClick,
        onOfficialChatClick = onOfficialChatClick,
        onMoreConversations = messagesViewModel::loadMore,
        onAccept = viewModel::acceptRequest,
        onRefuse = viewModel::refuseRequest,
        onCancelRequest = viewModel::cancelRequest,
        onUndoFriendship = viewModel::undoFriendship,
        onBlock = viewModel::blockUser,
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
            shareLaunches.launch {
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, shareTemplate.format(code))
                }
                context.startActivity(Intent.createChooser(send, null))
            }
        },
    )
}

@Composable
internal fun FriendsContent(
    uiState: FriendsUiState,
    query: String,
    addFriendState: AddFriendUiState,
    isRefreshing: Boolean,
    onRefresh: () -> Unit,
    onQueryChange: (String) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    conversations: List<ConversationItem>?,
    conversationPaging: ConversationPaging,
    unreadMessages: Int,
    onMessageClick: (UserSummary) -> Unit,
    officialConversation: OfficialConversation? = null,
    onOfficialChatClick: () -> Unit = {},
    onMoreConversations: () -> Unit,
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
    var section by rememberSaveable { mutableStateOf(FriendsSection.Friends) }
    val listState = rememberLazyListState()
    val messagesState = rememberLazyListState()
    ScrollToTopOnTabReselect(if (section == FriendsSection.Friends) listState else messagesState)
    val fabExpanded by remember { derivedStateOf { listState.firstVisibleItemIndex == 0 } }
    var showAddFriend by rememberSaveable { mutableStateOf(false) }
    var selectedFriendId by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmationType by rememberSaveable { mutableStateOf<ConfirmationType?>(null) }
    var confirmationUserId by rememberSaveable { mutableStateOf<String?>(null) }
    var pickingFriend by rememberSaveable { mutableStateOf(false) }

    val signedIn = LocalAccountAccess.current.signedIn
    val success = (uiState as? FriendsUiState.Success)?.takeIf { signedIn }
    val allFriends = success?.let { it.online + it.offline }.orEmpty()

    // Search opens from the top bar; restored open after rotation while it holds a query.
    var searchOpen by rememberSaveable { mutableStateOf(query.isNotEmpty()) }
    // Set when the user opens search, so the field takes focus (and the keyboard) once shown.
    var focusSearch by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val openSearch = {
        searchOpen = true
        focusSearch = true
        scope.launch { listState.scrollToItem(0) }
        Unit
    }
    val closeSearch = {
        focusManager.clearFocus()
        keyboardController?.hide()
        searchOpen = false
        focusSearch = false
        onQueryChange("")
    }
    val searchVisible = searchOpen && success != null && section == FriendsSection.Friends
    BackHandler(enabled = searchVisible, onBack = closeSearch)
    var messagesQuery by rememberSaveable { mutableStateOf("") }
    var messagesSearchOpen by rememberSaveable { mutableStateOf(false) }
    var focusMessagesSearch by remember { mutableStateOf(false) }
    val closeMessagesSearch = {
        focusManager.clearFocus()
        keyboardController?.hide()
        messagesSearchOpen = false
        focusMessagesSearch = false
        messagesQuery = ""
    }
    BackHandler(enabled = messagesSearchOpen && section == FriendsSection.Messages, onBack = closeMessagesSearch)

    Scaffold(
        modifier = modifier,
        containerColor = HydraColors.Background,
        contentWindowInsets = WindowInsets(0.dp),
        topBar = {
            Column {
                HydraTopAppBar(
                    title = stringResource(R.string.friends_title),
                    actions = {
                        if (success != null && section == FriendsSection.Friends) {
                            HydraIconButton(
                                icon = HydraIcons.Search,
                                contentDescription = stringResource(
                                    if (searchOpen) R.string.friends_close_search else R.string.friends_search_placeholder,
                                ),
                                onClick = { if (searchOpen) closeSearch() else openSearch() },
                                style = HydraIconButtonStyle.Plain,
                                size = 48.dp,
                                iconSize = 22.dp,
                            )
                        }
                        if (signedIn && section == FriendsSection.Messages) {
                            HydraIconButton(
                                icon = HydraIcons.Search,
                                contentDescription = stringResource(
                                    if (messagesSearchOpen) R.string.friends_close_search else R.string.messages_search_placeholder,
                                ),
                                onClick = {
                                    if (messagesSearchOpen) {
                                        closeMessagesSearch()
                                    } else {
                                        messagesSearchOpen = true
                                        focusMessagesSearch = true
                                        scope.launch { messagesState.scrollToItem(0) }
                                    }
                                },
                                style = HydraIconButtonStyle.Plain,
                                size = 48.dp,
                                iconSize = 22.dp,
                            )
                            HydraIconButton(
                                icon = HydraIcons.Pencil,
                                contentDescription = stringResource(R.string.messages_new_conversation),
                                onClick = { pickingFriend = true },
                                style = HydraIconButtonStyle.Plain,
                                size = 48.dp,
                                iconSize = 22.dp,
                                enabled = allFriends.isNotEmpty(),
                            )
                        }
                        if (success != null) {
                            MyAvatarButton(user = success.me, onClick = { onMyProfileClick(success.me) })
                        }
                    },
                )
                if (signedIn) {
                    HydraTabRow(
                        tabs = listOf(
                            HydraTab(stringResource(R.string.friends_tab_friends)),
                            HydraTab(stringResource(R.string.friends_tab_messages), count = unreadMessages.takeIf { it > 0 }),
                        ),
                        selectedIndex = section.ordinal,
                        onSelect = { section = FriendsSection.entries[it] },
                    )
                }
            }
        },
        floatingActionButton = {
            if (signedIn && section == FriendsSection.Friends) AddFriendFab(expanded = fabExpanded, onClick = { showAddFriend = true })
        },
    ) { padding ->
        when {
            // Friends, requests and friend codes all need a Hydra account.
            !signedIn -> Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                SignInPrompt(
                    icon = HydraIcons.Friends,
                    title = stringResource(R.string.friends_sign_in_title),
                    message = stringResource(R.string.friends_sign_in_message),
                )
            }
            section == FriendsSection.Messages -> MessagesList(
                conversations = conversations,
                paging = conversationPaging,
                listState = messagesState,
                contentPadding = padding,
                onConversationClick = onMessageClick,
                onLoadMore = onMoreConversations,
                official = officialConversation,
                onOfficialClick = onOfficialChatClick,
                query = messagesQuery,
                friends = allFriends,
                onStartConversation = onMessageClick,
                showSearch = messagesSearchOpen,
                focusSearch = focusMessagesSearch,
                onSearchFocused = { focusMessagesSearch = false },
                onQueryChange = { messagesQuery = it },
            )
            uiState == FriendsUiState.Loading -> Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            uiState is FriendsUiState.Success -> HydraPullToRefreshBox(
                isRefreshing = isRefreshing,
                onRefresh = onRefresh,
                modifier = Modifier.fillMaxSize(),
                indicatorModifier = Modifier.padding(top = padding.calculateTopPadding()),
            ) {
                FriendsList(
                    state = uiState,
                    query = query,
                    showSearch = searchOpen,
                    focusSearch = focusSearch,
                    onSearchFocused = { focusSearch = false },
                    listState = listState,
                    contentPadding = padding,
                    onQueryChange = onQueryChange,
                    onProfileClick = onProfileClick,
                    onAccept = onAccept,
                    onRefuse = onRefuse,
                    onCancelRequest = onCancelRequest,
                    onMoreClick = { selectedFriendId = it },
                    onMessageClick = onMessageClick,
                    onAddFriendClick = { showAddFriend = true },
                )
            }
        }
    }

    if (pickingFriend) {
        FriendPickerSheet(
            friends = allFriends,
            onPick = { friend ->
                pickingFriend = false
                onMessageClick(friend.user)
            },
            onDismiss = { pickingFriend = false },
        )
    }

    val selectedFriend = allFriends.firstOrNull { it.user.id == selectedFriendId }
    if (selectedFriend != null) {
        FriendActionsSheet(
            friend = selectedFriend,
            onDismiss = { selectedFriendId = null },
            onViewProfile = { onProfileClick(selectedFriend.user) },
            onSendMessage = { onMessageClick(selectedFriend.user) },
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
            onSeeProfile = { user ->
                showAddFriend = false
                onAddFriendDismissed()
                onProfileClick(user)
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
    showSearch: Boolean,
    focusSearch: Boolean,
    onSearchFocused: () -> Unit,
    listState: LazyListState,
    contentPadding: PaddingValues,
    onQueryChange: (String) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onAccept: (requestId: String) -> Unit,
    onRefuse: (requestId: String) -> Unit,
    onCancelRequest: (requestId: String) -> Unit,
    onMoreClick: (userId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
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
        if (showSearch) {
            item(key = "search") {
                val focusRequester = remember { FocusRequester() }
                // Opened from the top bar: straight to the keyboard.
                LaunchedEffect(focusSearch) {
                    if (focusSearch) {
                        focusRequester.requestFocus()
                        onSearchFocused()
                    }
                }
                HydraSearchField(
                    value = query,
                    onValueChange = onQueryChange,
                    placeholder = stringResource(R.string.friends_search_placeholder),
                    modifier = Modifier
                        .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp)
                        .focusRequester(focusRequester),
                )
            }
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
                        onProfileClick = { onProfileClick(request.user) },
                        onAccept = { onAccept(request.id) },
                        onRefuse = { onRefuse(request.id) },
                    )
                }
                items(state.sent, key = { "sent-${it.id}" }) { request ->
                    SentRequestRow(
                        request = request,
                        onProfileClick = { onProfileClick(request.user) },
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
                        onClick = { onProfileClick(friend.user) },
                        onMoreClick = { onMoreClick(friend.user.id) },
                        onMessageClick = { onMessageClick(friend.user) },
                        unread = state.unread[friend.user.id] ?: 0,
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
                        onClick = { onProfileClick(friend.user) },
                        onMoreClick = { onMoreClick(friend.user.id) },
                        onMessageClick = { onMessageClick(friend.user) },
                        unread = state.unread[friend.user.id] ?: 0,
                    )
                }
            }
        }

        // Keeps the last row clear of the extended FAB.
        item(key = "fab-spacer") { Spacer(Modifier.height(96.dp)) }
    }
}

@Composable
internal fun SectionCount(count: Int) {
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
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        UserAvatar(user = user, size = 40.dp, cornerRadius = 8.dp, shared = true)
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
            UserAvatar(user = request.user, size = 40.dp, shared = true)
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
            UserAvatar(user = request.user, size = 40.dp, shared = true)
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
    onMessageClick: () -> Unit,
    unread: Int = 0,
) {
    val offline = friend.presence == Presence.Offline
    val onBanner = friend.bannerUrl != null
    val unreadLabel = pluralStringResource(R.plurals.friends_unread_messages, unread, unread)
    // Every row is an inset card so banner and plain rows line up; plain cards stay transparent.
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .height(72.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClick = onClick),
    ) {
        friend.bannerUrl?.let { FriendBanner(it, muted = offline) }
        Row(
            modifier = Modifier
                .fillMaxSize()
                .padding(start = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            UserAvatar(user = friend.user, size = 40.dp, presence = friend.presence, shared = true)
            Column(
                modifier = Modifier
                    .weight(1f)
                    .padding(start = 16.dp, end = 8.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                FriendName(friend.user.displayName, muted = offline, onBanner = onBanner)
                FriendStatus(friend, onBanner = onBanner)
            }
            val actionTint = when {
                onBanner -> Color.White.copy(alpha = if (offline) 0.72f else 0.88f)
                offline -> HydraColors.Placeholder
                else -> HydraColors.Secondary
            }
            Box(contentAlignment = Alignment.TopEnd) {
                HydraIconButton(
                    icon = HydraIcons.Message,
                    contentDescription = if (unread > 0) {
                        stringResource(R.string.friends_message_cd, friend.user.displayName) + ", " + unreadLabel
                    } else {
                        stringResource(R.string.friends_message_cd, friend.user.displayName)
                    },
                    onClick = onMessageClick,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 20.dp,
                    tint = actionTint,
                )
                if (unread > 0) {
                    CountBadge(count = unread.coerceAtMost(CountBadgeMax), modifier = Modifier.padding(top = 4.dp, end = 2.dp))
                }
            }
            HydraIconButton(
                icon = HydraIcons.MoreVertical,
                contentDescription = stringResource(R.string.friends_more_cd, friend.user.displayName),
                onClick = onMoreClick,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                iconSize = 20.dp,
                tint = actionTint,
            )
        }
    }
}

/**
 * Hydra Cloud profile banner behind a friend row, as on desktop. The scrim is
 * darkest behind the text; offline banners go grey like offline avatars.
 */
@Composable
private fun BoxScope.FriendBanner(url: String, muted: Boolean) {
    NetworkImage(
        url = url,
        contentDescription = null,
        colorFilter = if (muted) OfflineBannerFilter else null,
        modifier = Modifier.matchParentSize(),
    )
    Box(
        Modifier
            .matchParentSize()
            .background(BannerScrim),
    )
}

private val BannerScrim = Brush.horizontalGradient(
    0f to HydraColors.SurfaceLowest.copy(alpha = 0.78f),
    0.55f to HydraColors.SurfaceLowest.copy(alpha = 0.45f),
    1f to HydraColors.SurfaceLowest.copy(alpha = 0.4f),
)

private val OfflineBannerFilter = ColorFilter.colorMatrix(
    ColorMatrix().apply {
        setToSaturation(0f)
        timesAssign(ColorMatrix().apply { setToScale(0.75f, 0.75f, 0.75f, 1f) })
    },
)

@Composable
private fun bannerTextShadow(): Shadow = with(LocalDensity.current) {
    Shadow(color = Color.Black.copy(alpha = 0.5f), offset = Offset(0f, 1.dp.toPx()), blurRadius = 2.dp.toPx())
}

@Composable
internal fun FriendName(name: String, muted: Boolean = false, onBanner: Boolean = false) {
    val style = MaterialTheme.typography.bodyLarge
    Text(
        text = name,
        style = if (onBanner) style.copy(shadow = bannerTextShadow()) else style,
        fontWeight = if (muted) FontWeight.Medium else FontWeight.SemiBold,
        color = when {
            onBanner && muted -> HydraColors.Body
            onBanner -> Color.White
            muted -> HydraColors.Body
            else -> HydraColors.Muted
        },
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** In game: game line with playtime; online: green label; offline: grey label; unknown: nothing. */
@Composable
internal fun FriendStatus(friend: Friend, onBanner: Boolean = false) {
    val currentGame = friend.currentGame
    val style = MaterialTheme.typography.bodySmall.let { if (onBanner) it.copy(shadow = bannerTextShadow()) else it }
    when {
        // From the offline copy, where whether they're online was true then, not now.
        friend.presence == Presence.Unknown -> Unit
        friend.presence == Presence.InGame && currentGame != null -> GameActivityLine(currentGame)
        friend.presence == Presence.Offline -> Text(
            text = stringResource(R.string.friends_offline),
            style = style,
            color = if (onBanner) HydraColors.Secondary else HydraColors.Placeholder,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        else -> Text(
            text = stringResource(R.string.friends_online),
            style = style,
            fontWeight = FontWeight.Medium,
            color = HydraColors.SuccessText,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FriendPickerSheet(friends: List<Friend>, onPick: (Friend) -> Unit, onDismiss: () -> Unit) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Text(
            stringResource(R.string.messages_new_conversation),
            style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
        )
        LazyColumn(Modifier.fillMaxWidth().heightIn(max = 480.dp), contentPadding = PaddingValues(bottom = 16.dp)) {
            items(friends, key = { it.user.id }) { friend ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 64.dp)
                        .clickable(role = Role.Button) { onPick(friend) }
                        .padding(horizontal = 24.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    UserAvatar(user = friend.user, size = 40.dp, presence = friend.presence)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        FriendName(friend.user.displayName)
                        FriendStatus(friend)
                    }
                    Icon(HydraIcons.Message, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(20.dp))
                }
            }
        }
    }
}

internal fun String.lowercaseFirst(): String = replaceFirstChar { it.lowercase() }

/** The Friends tab's two sections. */
private enum class FriendsSection { Friends, Messages }
