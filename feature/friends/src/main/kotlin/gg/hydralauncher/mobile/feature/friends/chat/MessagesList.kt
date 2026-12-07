package gg.hydralauncher.mobile.feature.friends.chat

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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.CountBadgeMax
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.ExpandableSectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ChatConversation
import gg.hydralauncher.mobile.core.model.ConversationPaging
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.feature.friends.FriendName
import gg.hydralauncher.mobile.feature.friends.FriendStatus
import gg.hydralauncher.mobile.feature.friends.R
import gg.hydralauncher.mobile.feature.friends.SectionCount
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Date
import java.util.Locale
import javax.inject.Inject
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn

/** A Messages row: the conversation, plus what the friends list says about the friend now. */
internal data class ConversationItem(
    val conversation: ChatConversation,
    /** Null when they aren't (or are no longer) your friend. */
    val presence: Presence?,
    val typing: Boolean,
)

@HiltViewModel
internal class MessagesViewModel @Inject constructor(
    private val chat: ChatRepository,
    friends: FriendsRepository,
    officialChat: OfficialChatRepository,
) : ViewModel() {
    /** Null until the first list is ready, so the empty state doesn't flash. */
    val conversations: StateFlow<List<ConversationItem>?> =
        combine(chat.conversations, friends.friends, chat.typing) { conversations, friendList, typing ->
            val presence = friendList.associate { it.user.id to it.presence }
            conversations.map { ConversationItem(it, presence[it.friend.id], it.friend.id in typing) }
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val official: StateFlow<OfficialConversation?> =
        combine(officialChat.thread, officialChat.unreadCount) { thread, unread ->
            thread.messages.lastOrNull()?.let { OfficialConversation(it, unread) }
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val totalUnread: StateFlow<Int> = combine(chat.totalUnread, officialChat.unreadCount) { friends, official -> friends + official }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), chat.totalUnread.value + officialChat.unreadCount.value)

    val paging: StateFlow<ConversationPaging> = chat.conversationPaging

    fun loadMore() = chat.loadMoreConversations()
}

/** The Friends tab's Messages section: conversations, newest first. */
@Composable
internal fun MessagesList(
    conversations: List<ConversationItem>?,
    paging: ConversationPaging,
    listState: LazyListState,
    contentPadding: PaddingValues,
    onConversationClick: (UserSummary) -> Unit,
    onLoadMore: () -> Unit,
    official: OfficialConversation? = null,
    onOfficialClick: () -> Unit = {},
    query: String = "",
    friends: List<Friend> = emptyList(),
    onStartConversation: (UserSummary) -> Unit = {},
    showSearch: Boolean = false,
    focusSearch: Boolean = false,
    onSearchFocused: () -> Unit = {},
    onQueryChange: (String) -> Unit = {},
) {
    if (conversations == null) return
    var chatsExpanded by rememberSaveable { mutableStateOf(true) }
    var startExpanded by rememberSaveable { mutableStateOf(true) }
    val needle = query.trim()
    val startable = remember(friends, conversations, needle) {
        if (needle.isNotEmpty()) {
            emptyList()
        } else {
            val chatting = conversations.mapTo(HashSet()) { it.conversation.friend.id }
            friends.filterNot { it.user.id in chatting }.take((START_SUGGESTIONS - conversations.size).coerceAtLeast(0))
        }
    }
    val shown = if (needle.isEmpty()) conversations else conversations.filter { it.conversation.friend.displayName.contains(needle, ignoreCase = true) }
    val officialName = stringResource(R.string.chat_official_name)
    val shownOfficial = official?.takeIf { needle.isEmpty() || officialName.contains(needle, ignoreCase = true) }
    val rowCount by rememberUpdatedState(conversations.size)
    val shownCount by rememberUpdatedState(shown.size)
    // A failed page waits for Retry instead of refiring on every scroll.
    val autoLoad by rememberUpdatedState(paging.firstPageLoaded && !paging.olderFailed)
    LaunchedEffect(showSearch) { if (showSearch && focusSearch) listState.scrollToItem(0) }
    LaunchedEffect(listState) {
        snapshotFlow {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            if (autoLoad && rowCount > 0 && last >= shownCount - 5) rowCount else -1
        }.collect { nearEnd -> if (nearEnd >= 0) onLoadMore() }
    }
    if (conversations.isEmpty() && official == null && !(paging.firstPageLoaded && (startable.isNotEmpty() || showSearch))) {
        when {
            paging.firstPageLoaded -> Box(Modifier.fillMaxSize().padding(contentPadding), contentAlignment = Alignment.TopCenter) {
                EmptyState(
                    icon = HydraIcons.Message,
                    title = stringResource(R.string.messages_empty_title),
                    message = stringResource(R.string.messages_empty_text),
                )
            }
            paging.firstPageFailed -> Box(Modifier.fillMaxSize().padding(contentPadding), contentAlignment = Alignment.TopCenter) {
                EmptyState(
                    icon = HydraIcons.Message,
                    title = stringResource(R.string.messages_load_failed),
                    message = stringResource(R.string.messages_load_failed_text),
                    action = {
                        HydraButton(
                            text = stringResource(R.string.chat_retry),
                            onClick = onLoadMore,
                            style = HydraButtonStyle.Outline,
                        )
                    },
                )
            }
            else -> ConversationsPlaceholder(contentPadding)
        }
        return
    }
    LazyColumn(
        state = listState,
        contentPadding = contentPadding,
        modifier = Modifier.fillMaxSize(),
    ) {
        item(key = "top") { Box(Modifier.height(8.dp)) }
        if (showSearch) {
            item(key = "search") {
                val focusRequester = remember { FocusRequester() }
                LaunchedEffect(focusSearch) {
                    if (focusSearch) {
                        focusRequester.requestFocus()
                        onSearchFocused()
                    }
                }
                HydraSearchField(
                    value = query,
                    onValueChange = onQueryChange,
                    placeholder = stringResource(R.string.messages_search_placeholder),
                    modifier = Modifier
                        .padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 8.dp)
                        .focusRequester(focusRequester),
                )
            }
        }
        val stillSearching = needle.isNotEmpty() && paging.hasOlder && !paging.olderFailed
        if (shownOfficial != null) {
            item(key = OfficialChatRepository.SENDER_ID) {
                OfficialConversationRow(shownOfficial, listTime(shownOfficial.last.createdAt), onClick = onOfficialClick)
            }
        }
        if (shown.isEmpty() && shownOfficial == null && stillSearching && !paging.loadingOlder) {
            item(key = "older") { OlderLoading() }
        } else if (shown.isEmpty() && shownOfficial == null && !stillSearching && needle.isNotEmpty()) {
            item(key = "no-matches") {
                EmptyState(
                    icon = HydraIcons.Search,
                    title = stringResource(R.string.messages_no_results),
                    message = stringResource(R.string.friends_no_results_text),
                )
            }
        }
        if (shown.isNotEmpty()) {
            item(key = "chats-header") {
                ExpandableSectionHeader(
                    title = stringResource(R.string.messages_section_chats),
                    expanded = chatsExpanded,
                    onToggle = { chatsExpanded = !chatsExpanded },
                    badge = { SectionCount(shown.size) },
                )
            }
        }
        if (chatsExpanded) {
            items(shown, key = { it.conversation.friend.id }) { item ->
                ConversationRow(item, onClick = { onConversationClick(item.conversation.friend) })
            }
        }
        if (paging.loadingOlder) {
            item(key = "older") { OlderLoading() }
        } else if (paging.olderFailed) {
            item(key = "older") { OlderFailed(onRetry = onLoadMore) }
        }
        if (startable.isNotEmpty()) {
            item(key = "start-header") {
                HydraDivider()
                ExpandableSectionHeader(
                    title = stringResource(R.string.messages_section_start),
                    expanded = startExpanded,
                    onToggle = { startExpanded = !startExpanded },
                )
            }
            if (startExpanded) {
                items(startable, key = { "start-${it.user.id}" }) { friend ->
                    StartConversationRow(friend, onClick = { onStartConversation(friend.user) })
                }
            }
        }
        item(key = "bottom") { Box(Modifier.height(16.dp)) }
    }
}

/** Rows shaped like conversations while the first page loads with nothing saved on the device. */
@Composable
private fun ConversationsPlaceholder(contentPadding: PaddingValues) {
    val description = stringResource(R.string.messages_loading_cd)
    Column(
        Modifier
            .fillMaxSize()
            .padding(contentPadding)
            .padding(top = 8.dp)
            .clearAndSetSemantics { contentDescription = description },
    ) {
        for (widths in PLACEHOLDER_WIDTHS) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp, vertical = 2.dp)
                    .height(72.dp)
                    .padding(start = 8.dp, end = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Box(Modifier.size(40.dp).clip(CircleShape).background(HydraColors.SurfaceHighest))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.fillMaxWidth(widths.first).height(12.dp).clip(RoundedCornerShape(6.dp)).background(HydraColors.SurfaceHighest))
                    Box(Modifier.fillMaxWidth(widths.second).height(10.dp).clip(RoundedCornerShape(5.dp)).background(HydraColors.SurfaceHigh))
                }
                Box(Modifier.width(32.dp).height(10.dp).clip(RoundedCornerShape(5.dp)).background(HydraColors.SurfaceHigh))
            }
        }
    }
}

private val PLACEHOLDER_WIDTHS = listOf(0.42f to 0.7f, 0.3f to 0.56f, 0.5f to 0.64f, 0.36f to 0.48f, 0.46f to 0.72f, 0.28f to 0.52f)

@Composable
private fun OlderLoading() {
    val description = stringResource(R.string.messages_loading_older_cd)
    Box(
        Modifier
            .fillMaxWidth()
            .height(48.dp)
            .clearAndSetSemantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        CircularProgressIndicator(
            color = HydraColors.Muted,
            trackColor = HydraColors.BorderStrong,
            strokeWidth = 2.dp,
            modifier = Modifier.size(20.dp),
        )
    }
}

@Composable
private fun OlderFailed(onRetry: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(R.string.messages_older_failed),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
        )
        HydraTextButton(text = stringResource(R.string.chat_retry), onClick = onRetry, color = HydraColors.Muted)
    }
}

@Composable
private fun ConversationRow(item: ConversationItem, onClick: () -> Unit) {
    val conversation = item.conversation
    val unread = conversation.unreadCount
    val offline = item.presence == Presence.Offline || item.presence == null
    val preview = when {
        item.typing -> null
        conversation.lastMessage != null -> conversation.lastMessage!!.let { last ->
            val text = when {
                last.hidden -> stringResource(R.string.chat_message_removed)
                last.text.isEmpty() && last.imageCount > 0 -> pluralStringResource(R.plurals.chat_images, last.imageCount, last.imageCount)
                else -> last.text
            }
            if (last.fromMe) stringResource(R.string.messages_you_prefix, text) else text
        }
        else -> pluralStringResource(R.plurals.messages_new, unread, unread)
    }
    val name = conversation.friend.displayName
    val description = if (unread > 0) stringResource(R.string.messages_unread_cd, name, unread) else name
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .heightIn(min = 72.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClickLabel = description, onClick = onClick)
            .clearAndSetSemantics { contentDescription = listOfNotNull(description, preview).joinToString(". ") }
            .padding(start = 8.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        UserAvatar(user = conversation.friend, size = 40.dp, presence = item.presence, shared = true)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                name,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = if (unread > 0) FontWeight.Bold else FontWeight.SemiBold,
                color = HydraColors.Muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (preview == null) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    TypingDots(HydraColors.SuccessText)
                    Text(
                        stringResource(R.string.chat_typing_short),
                        style = MaterialTheme.typography.bodySmall,
                        fontWeight = FontWeight.Medium,
                        color = HydraColors.SuccessText,
                    )
                }
            } else {
                Text(
                    preview,
                    style = MaterialTheme.typography.bodySmall,
                    color = if (unread > 0) HydraColors.Body else HydraColors.Placeholder,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                listTime(conversation.lastMessageAt),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontWeight = if (unread > 0) FontWeight.SemiBold else FontWeight.Normal,
                color = if (unread > 0) HydraColors.Muted else HydraColors.Placeholder,
            )
            Box(Modifier.heightIn(min = 20.dp), contentAlignment = Alignment.Center) {
                if (unread > 0) CountBadge(count = unread.coerceAtMost(CountBadgeMax))
            }
        }
    }
}

@Composable
private fun StartConversationRow(friend: Friend, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .heightIn(min = 72.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 8.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        UserAvatar(user = friend.user, size = 40.dp, presence = friend.presence)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            FriendName(friend.user.displayName)
            FriendStatus(friend)
        }
        HydraIconButton(
            icon = HydraIcons.Message,
            contentDescription = stringResource(R.string.friends_message_cd, friend.user.displayName),
            onClick = onClick,
            style = HydraIconButtonStyle.Plain,
            size = 48.dp,
            iconSize = 20.dp,
            tint = HydraColors.Secondary,
        )
    }
}

private const val START_SUGGESTIONS = 8

/** Today: the time. Yesterday, this week's day names, then dates. */
@Composable
private fun listTime(millis: Long): String {
    val context = LocalContext.current
    val yesterday = stringResource(R.string.chat_yesterday)
    return remember(millis, yesterday) {
        val zone = ZoneId.systemDefault()
        val date = Instant.ofEpochMilli(millis).atZone(zone).toLocalDate()
        val today = LocalDate.now(zone)
        when {
            millis <= 0L -> ""
            date == today -> android.text.format.DateFormat.getTimeFormat(context).format(Date(millis))
            date == today.minusDays(1) -> yesterday
            date.isAfter(today.minusDays(7)) -> date.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())
            date.year == today.year -> date.format(DateTimeFormatter.ofPattern("MMM d"))
            else -> date.format(DateTimeFormatter.ofPattern("MMM d, yyyy"))
        }
    }
}
