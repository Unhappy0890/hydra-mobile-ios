package gg.hydralauncher.mobile.feature.notifications

import androidx.annotation.StringRes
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.graphics.vector.ImageVector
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
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.HydraNotification
import gg.hydralauncher.mobile.core.model.NotificationKind
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatRelativeTime

@Composable
internal fun NotificationsScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onCloudGiftClick: (giftId: String) -> Unit,
    onSouvenirClick: (ownerId: String, souvenirId: String) -> Unit = { _, _ -> onMyProfileClick() },
    viewModel: NotificationsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    var confirmClear by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = when (event) {
                NotificationsEvent.ActionFailed -> R.string.notifications_action_failed
                NotificationsEvent.RefreshFailed -> R.string.notifications_refresh_failed
                NotificationsEvent.AllRead -> R.string.notifications_all_read
                NotificationsEvent.Cleared -> R.string.notifications_cleared
                NotificationsEvent.RequestAccepted -> R.string.notifications_request_accepted
                NotificationsEvent.RequestRefused -> R.string.notifications_request_refused
            }
            snackbar.showSnackbar(resources.getString(message))
        }
    }

    fun openTarget(notification: HydraNotification) {
        viewModel.open(notification)
        when (val kind = notification.kind) {
            is NotificationKind.FriendRequestReceived -> onProfileClick(kind.user)
            is NotificationKind.FriendRequestAccepted -> onProfileClick(kind.user)
            is NotificationKind.ReviewUpvoted -> onReviewClick(kind.gameId, kind.reviewId)
            is NotificationKind.ReviewReplied -> onReviewClick(kind.gameId, kind.reviewId)
            is NotificationKind.ReplyUpvoted -> onReviewClick(kind.gameId, kind.reviewId)
            is NotificationKind.BadgeReceived -> onMyProfileClick()
            is NotificationKind.SouvenirLiked -> {
                val owner = kind.ownerId
                val souvenir = kind.souvenirId
                if (owner != null && souvenir != null) onSouvenirClick(owner, souvenir) else onMyProfileClick()
            }
            is NotificationKind.RetroAchievementsSyncFailed -> kind.gameId?.let(onGameClick)
            is NotificationKind.ScreenshotLiked -> kind.target?.let { onScreenshotClick(ScreenshotRef(it.ownerId, it.screenshotId), emptyList()) }
            is NotificationKind.ScreenshotCommented -> kind.target?.let { onScreenshotClick(ScreenshotRef(it.ownerId, it.screenshotId), emptyList()) }
            is NotificationKind.ScreenshotCommentUpvoted -> kind.target?.let { onScreenshotClick(ScreenshotRef(it.ownerId, it.screenshotId), emptyList()) }
            is NotificationKind.CloudGiftReceived -> kind.giftId?.let(onCloudGiftClick)
            else -> Unit
        }
    }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(R.string.notifications_title),
            navigationIcon = {
                HydraIconButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.notifications_back),
                    onClick = onBack,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 22.dp,
                    tint = HydraColors.Muted,
                )
            },
            actions = {
                if (uiState.notifications.isNotEmpty()) {
                    var menuOpen by remember { mutableStateOf(false) }
                    Box {
                        HydraIconButton(
                            icon = HydraIcons.MoreVertical,
                            contentDescription = stringResource(R.string.notifications_more),
                            onClick = { menuOpen = true },
                            style = HydraIconButtonStyle.Plain,
                            size = 48.dp,
                            iconSize = 22.dp,
                            tint = HydraColors.Muted,
                        )
                        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }, containerColor = HydraColors.SurfaceHigh) {
                            if (uiState.hasUnread) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.notifications_mark_all_read), color = HydraColors.Muted) },
                                    leadingIcon = { Icon(HydraIcons.CheckCircle, contentDescription = null, tint = HydraColors.Body) },
                                    onClick = {
                                        menuOpen = false
                                        viewModel.markAllRead()
                                    },
                                )
                            }
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.notifications_clear_all), color = HydraColors.ErrorText) },
                                leadingIcon = { Icon(HydraIcons.Trash, contentDescription = null, tint = HydraColors.ErrorText) },
                                onClick = {
                                    menuOpen = false
                                    confirmClear = true
                                },
                            )
                        }
                    }
                }
            },
        )
        HydraTabRow(
            tabs = listOf(
                HydraTab(stringResource(R.string.notifications_tab_all)),
                HydraTab(stringResource(R.string.notifications_tab_unread)),
            ),
            selectedIndex = if (uiState.unreadOnly) 1 else 0,
            onSelect = { viewModel.setUnreadOnly(it == 1) },
        )
        val state = uiState
        when {
            state.notifications.isEmpty() && state.loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            state.notifications.isEmpty() && state.failed -> EmptyState(
                icon = HydraIcons.Info,
                title = stringResource(R.string.notifications_error_title),
                message = stringResource(R.string.notifications_error_message),
                action = {
                    HydraButton(
                        text = stringResource(R.string.notifications_retry),
                        onClick = viewModel::reload,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Sync,
                        height = 40.dp,
                    )
                },
            )
            state.notifications.isEmpty() -> EmptyState(
                icon = HydraIcons.Bell,
                title = stringResource(R.string.notifications_empty_title),
                message = stringResource(if (state.unreadOnly) R.string.notifications_empty_unread else R.string.notifications_empty_message),
            )
            else -> LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(vertical = 4.dp)) {
                items(state.notifications, key = { it.id }) { notification ->
                    NotificationRow(
                        notification = notification,
                        requestStatus = state.requestStatus(notification),
                        onClick = { openTarget(notification) },
                        onAnswer = { accept -> viewModel.answerRequest(notification, accept) },
                        onDelete = { viewModel.delete(notification) },
                    )
                }
                if (state.nextSkip != null) {
                    item(key = "footer") {
                        if (state.failed) {
                            Row(
                                Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 8.dp, bottom = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    stringResource(R.string.notifications_load_more_failed),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = HydraColors.Secondary,
                                    modifier = Modifier.weight(1f),
                                )
                                HydraTextButton(stringResource(R.string.notifications_retry), viewModel::loadMore)
                            }
                        } else {
                            LaunchedEffect(state.notifications.size) { viewModel.loadMore() }
                            Box(Modifier.fillMaxWidth().padding(vertical = 20.dp), contentAlignment = Alignment.Center) {
                                CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                            }
                        }
                    }
                }
                item(key = "nav-spacer") { Box(Modifier.navigationBarsPadding()) }
            }
        }
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            containerColor = HydraColors.SurfaceHigh,
            titleContentColor = HydraColors.Muted,
            textContentColor = HydraColors.Body,
            title = { Text(stringResource(R.string.notifications_clear_title)) },
            text = { Text(stringResource(R.string.notifications_clear_text)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmClear = false
                    viewModel.clearAll()
                }) { Text(stringResource(R.string.notifications_clear_all), color = HydraColors.ErrorText) }
            },
            dismissButton = {
                TextButton(onClick = { confirmClear = false }) {
                    Text(stringResource(R.string.notifications_cancel), color = HydraColors.Muted)
                }
            },
        )
    }
}

@Composable
private fun NotificationRow(
    notification: HydraNotification,
    requestStatus: FriendRequestStatus?,
    onClick: () -> Unit,
    onAnswer: (accept: Boolean) -> Unit,
    onDelete: () -> Unit,
) {
    val kind = notification.kind
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .background(if (notification.isRead) HydraColors.Background else HydraColors.SurfaceLow)
            .padding(start = 16.dp, end = 4.dp, top = 12.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        NotificationPicture(notification)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                notificationText(kind),
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (notification.isRead) FontWeight.Normal else FontWeight.SemiBold),
                color = if (notification.isRead) HydraColors.Body else HydraColors.Muted,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
            if (notification.createdAt > 0) {
                Text(formatRelativeTime(notification.createdAt), style = MaterialTheme.typography.labelSmall, color = HydraColors.Secondary)
            }
            when (requestStatus) {
                null -> Unit
                FriendRequestStatus.Pending -> Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        HydraButton(
                            text = stringResource(R.string.notifications_accept),
                            onClick = { onAnswer(true) },
                            height = 34.dp,
                        )
                        HydraButton(
                            text = stringResource(R.string.notifications_refuse),
                            onClick = { onAnswer(false) },
                            style = HydraButtonStyle.Outline,
                            height = 34.dp,
                        )
                    }
                FriendRequestStatus.Accepted -> RequestStatusText(R.string.notifications_request_accepted)
                FriendRequestStatus.Refused -> RequestStatusText(R.string.notifications_request_refused)
                FriendRequestStatus.Answered -> RequestStatusText(R.string.notifications_request_answered)
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            var menuOpen by remember { mutableStateOf(false) }
            Box {
                HydraIconButton(
                    icon = HydraIcons.MoreVertical,
                    contentDescription = stringResource(R.string.notifications_more),
                    onClick = { menuOpen = true },
                    style = HydraIconButtonStyle.Plain,
                    size = 36.dp,
                    iconSize = 18.dp,
                    tint = HydraColors.Secondary,
                )
                DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }, containerColor = HydraColors.SurfaceHigh) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.notifications_dismiss), color = HydraColors.Muted) },
                        leadingIcon = { Icon(HydraIcons.Close, contentDescription = null, tint = HydraColors.Body) },
                        onClick = {
                            menuOpen = false
                            onDelete()
                        },
                    )
                }
            }
            if (!notification.isRead) {
                Box(
                    Modifier
                        .padding(top = 4.dp)
                        .size(8.dp)
                        .background(HydraColors.Error, CircleShape),
                )
            }
        }
    }
}

@Composable
private fun NotificationPicture(notification: HydraNotification) {
    val kind = notification.kind
    val user = when (kind) {
        is NotificationKind.FriendRequestReceived -> kind.user
        is NotificationKind.FriendRequestAccepted -> kind.user
        else -> null
    }
    when {
        user != null -> UserAvatar(user = user, size = 40.dp)
        notification.pictureUrl != null -> NetworkImage(
            url = notification.pictureUrl,
            contentDescription = null,
            modifier = Modifier.size(40.dp).clip(RoundedCornerShape(8.dp)),
        )
        else -> Box(
            Modifier
                .size(40.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(HydraColors.SurfaceHigh),
            contentAlignment = Alignment.Center,
        ) {
            Icon(kind.icon, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
        }
    }
}

private val NotificationKind.icon: ImageVector
    get() = when (this) {
        is NotificationKind.FriendRequestReceived, is NotificationKind.FriendRequestAccepted -> HydraIcons.UserPlus
        is NotificationKind.BadgeReceived -> HydraIcons.Trophy
        is NotificationKind.ReviewUpvoted, is NotificationKind.ReplyUpvoted, is NotificationKind.ScreenshotCommentUpvoted -> HydraIcons.ThumbsUp
        is NotificationKind.ReviewReplied, is NotificationKind.ScreenshotCommented -> HydraIcons.Message
        is NotificationKind.SouvenirLiked, is NotificationKind.ScreenshotLiked -> HydraIcons.Heart
        is NotificationKind.CloudGiftReceived -> HydraIcons.HydraLogo
        is NotificationKind.RetroAchievementsSyncFailed, NotificationKind.RetroAchievementsCredentialsInvalid -> HydraIcons.AlertTriangle
        NotificationKind.RetroAchievementsCredentialsRestored -> HydraIcons.CheckCircle
        is NotificationKind.Other -> HydraIcons.Bell
    }

@Composable
private fun notificationText(kind: NotificationKind): String = when (kind) {
    is NotificationKind.FriendRequestReceived -> stringResource(R.string.notifications_friend_request_received, kind.user.displayName)
    is NotificationKind.FriendRequestAccepted -> stringResource(R.string.notifications_friend_request_accepted, kind.user.displayName)
    is NotificationKind.BadgeReceived -> stringResource(R.string.notifications_badge_received, kind.badgeTitle)
    is NotificationKind.ReviewUpvoted -> pluralStringResource(R.plurals.notifications_review_upvoted, kind.count, kind.count, kind.gameTitle)
    is NotificationKind.ReviewReplied -> stringResource(R.string.notifications_review_replied, kind.authorName, kind.gameTitle)
    is NotificationKind.ReplyUpvoted -> pluralStringResource(R.plurals.notifications_reply_upvoted, kind.count, kind.count, kind.gameTitle)
    is NotificationKind.SouvenirLiked -> pluralStringResource(
        R.plurals.notifications_souvenir_liked,
        kind.count,
        kind.count,
        kind.achievementName ?: kind.gameTitle,
    )
    is NotificationKind.ScreenshotLiked -> pluralStringResource(R.plurals.notifications_screenshot_liked, kind.count, kind.count)
    is NotificationKind.ScreenshotCommented -> stringResource(R.string.notifications_screenshot_commented, kind.commenterName)
    is NotificationKind.ScreenshotCommentUpvoted -> pluralStringResource(R.plurals.notifications_screenshot_comment_upvoted, kind.count, kind.count)
    is NotificationKind.CloudGiftReceived -> pluralStringResource(R.plurals.notifications_cloud_gift, kind.months, kind.buyerName, kind.months)
    is NotificationKind.RetroAchievementsSyncFailed -> stringResource(R.string.notifications_ra_sync_failed, kind.gameTitle)
    NotificationKind.RetroAchievementsCredentialsInvalid -> stringResource(R.string.notifications_ra_credentials_invalid)
    NotificationKind.RetroAchievementsCredentialsRestored -> stringResource(R.string.notifications_ra_credentials_restored)
    is NotificationKind.Other -> stringResource(R.string.notifications_other)
}

@Composable
private fun RequestStatusText(@StringRes text: Int) {
    Text(stringResource(text), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
}
