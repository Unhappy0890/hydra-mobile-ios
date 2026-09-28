package gg.hydralauncher.mobile.feature.profile

import gg.hydralauncher.mobile.core.designsystem.component.FullscreenImageViewer
import androidx.compose.runtime.remember
import androidx.compose.runtime.derivedStateOf
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.animation.animateColorAsState
import android.content.ClipData
import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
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
import gg.hydralauncher.mobile.core.designsystem.component.Avatar
import gg.hydralauncher.mobile.core.designsystem.component.CloudBadge
import gg.hydralauncher.mobile.core.designsystem.component.CloudRing
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.firstItemScroll
import gg.hydralauncher.mobile.core.designsystem.component.heroScrollFade
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.component.StatItem
import gg.hydralauncher.mobile.core.designsystem.component.StatsCard
import gg.hydralauncher.mobile.core.designsystem.component.WithPresence
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.NotoSansMono
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.RecentGame
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ReviewCard
import gg.hydralauncher.mobile.core.ui.ReviewHeader
import gg.hydralauncher.mobile.core.ui.SouvenirCard
import gg.hydralauncher.mobile.core.ui.SouvenirViewer
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.avatarColor
import gg.hydralauncher.mobile.core.ui.avatarImageUrl
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import kotlinx.coroutines.launch

private val HeroHeight = 176.dp
private val AvatarOverlap = 44.dp

/** Scroll at which the banner is under the top bar and has faded out. */
private val BannerFadeDistance = HeroHeight - 96.dp

private enum class ProfileTab { Library, Reviews, Souvenirs }

private enum class ProfileDialog { UndoFriendship, Block }

@Composable
internal fun ProfileScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFriendsClick: () -> Unit,
    viewModel: ProfileViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current

    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = when (event) {
                ProfileEvent.RequestSent -> R.string.profile_friend_request_sent
                ProfileEvent.RequestCancelled -> R.string.profile_request_cancelled
                ProfileEvent.RequestAccepted -> R.string.profile_request_accepted
                ProfileEvent.RequestRefused -> R.string.profile_request_refused
                ProfileEvent.FriendshipRemoved -> R.string.profile_friendship_removed
                ProfileEvent.UserBlocked -> R.string.profile_user_blocked
            }
            snackbar.showSnackbar(resources.getString(message))
        }
    }

    ProfileContent(
        uiState = uiState,
        onBack = onBack,
        onGameClick = onGameClick,
        onFriendsClick = onFriendsClick,
        onSendRequest = viewModel::sendRequest,
        onCancelRequest = viewModel::cancelRequest,
        onAcceptRequest = viewModel::acceptRequest,
        onRefuseRequest = viewModel::refuseRequest,
        onUndoFriendship = viewModel::undoFriendship,
        onBlock = viewModel::blockUser,
        onRetry = viewModel::retry,
    )
}

@Composable
internal fun ProfileContent(
    uiState: ProfileUiState,
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFriendsClick: () -> Unit,
    onSendRequest: () -> Unit,
    onCancelRequest: () -> Unit,
    onAcceptRequest: () -> Unit,
    onRefuseRequest: () -> Unit,
    onUndoFriendship: () -> Unit,
    onBlock: () -> Unit,
    onRetry: () -> Unit,
) {
    val context = LocalContext.current
    var showActions by rememberSaveable { mutableStateOf(false) }
    var dialog by rememberSaveable { mutableStateOf<ProfileDialog?>(null) }
    val listState = rememberLazyListState()

    Box(Modifier.fillMaxSize().background(HydraColors.Background)) {
        when (uiState) {
            ProfileUiState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            ProfileUiState.NotFound -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                EmptyState(
                    icon = HydraIcons.User,
                    title = stringResource(R.string.profile_not_found),
                    message = stringResource(R.string.profile_not_found_message),
                )
            }
            ProfileUiState.Error -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                EmptyState(
                    icon = HydraIcons.Globe,
                    title = stringResource(R.string.profile_error_title),
                    message = stringResource(R.string.profile_error_message),
                    action = {
                        HydraButton(
                            text = stringResource(R.string.profile_retry),
                            onClick = onRetry,
                            style = HydraButtonStyle.Outline,
                            leadingIcon = HydraIcons.Sync,
                            height = 40.dp,
                        )
                    },
                )
            }
            is ProfileUiState.Success -> ProfileBody(
                profile = uiState.profile,
                listState = listState,
                onGameClick = onGameClick,
                onFriendsClick = onFriendsClick,
                onOpenActions = { showActions = true },
                onSendRequest = onSendRequest,
                onCancelRequest = onCancelRequest,
                onAcceptRequest = onAcceptRequest,
                onRefuseRequest = onRefuseRequest,
            )
        }

        // Scrim buttons float over the hero; once it scrolls away the bar fills in
        // and shows the name, like the game page.
        val collapsed by remember {
            derivedStateOf { listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 320 }
        }
        val barColor by animateColorAsState(
            targetValue = if (collapsed) HydraColors.Background else Color.Transparent,
            label = "profile-bar",
        )
        val buttonStyle = if (collapsed) HydraIconButtonStyle.Plain else HydraIconButtonStyle.Scrim
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(barColor)
                .statusBarsPadding()
                .padding(horizontal = 8.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HydraIconButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.profile_back),
                onClick = onBack,
                style = buttonStyle,
                size = 40.dp,
                iconSize = 22.dp,
                tint = HydraColors.Muted,
            )
            val title = (uiState as? ProfileUiState.Success)?.profile?.user?.displayName
            Text(
                text = if (collapsed && title != null) title else "",
                style = MaterialTheme.typography.titleLarge,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).padding(start = 12.dp),
            )
            val profile = (uiState as? ProfileUiState.Success)?.profile
            if (profile != null) {
                val friendCode = profile.friendCode
                if (profile.relation == Relation.Self && friendCode != null) {
                    val shareText = stringResource(R.string.profile_share_text, friendCode)
                    HydraIconButton(
                        icon = HydraIcons.Share,
                        contentDescription = stringResource(R.string.profile_share),
                        onClick = {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, shareText)
                            }
                            context.startActivity(Intent.createChooser(send, null))
                        },
                        style = buttonStyle,
                        size = 40.dp,
                        tint = HydraColors.Muted,
                    )
                } else if (profile.relation != Relation.Self && profile.relation != Relation.Unknown) {
                    HydraIconButton(
                        icon = HydraIcons.MoreVertical,
                        contentDescription = stringResource(R.string.profile_more),
                        onClick = { showActions = true },
                        style = buttonStyle,
                        size = 40.dp,
                        tint = HydraColors.Muted,
                    )
                }
            }
        }
    }

    val profile = (uiState as? ProfileUiState.Success)?.profile
    if (showActions && profile != null && profile.relation != Relation.Self) {
        ProfileActionsSheet(
            profile = profile,
            onDismiss = { showActions = false },
            onUndoFriendship = {
                showActions = false
                dialog = ProfileDialog.UndoFriendship
            },
            onBlock = {
                showActions = false
                dialog = ProfileDialog.Block
            },
        )
    }

    if (dialog != null && profile != null) {
        val name = profile.user.displayName
        val isBlock = dialog == ProfileDialog.Block
        AlertDialog(
            onDismissRequest = { dialog = null },
            containerColor = HydraColors.SurfaceHigh,
            titleContentColor = HydraColors.Muted,
            textContentColor = HydraColors.Body,
            title = {
                Text(
                    if (isBlock) stringResource(R.string.profile_block_title, name) else stringResource(R.string.profile_undo_friendship_title),
                )
            },
            text = {
                Text(
                    if (isBlock) stringResource(R.string.profile_block_text, name) else stringResource(R.string.profile_undo_friendship_text, name),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    dialog = null
                    if (isBlock) onBlock() else onUndoFriendship()
                }) {
                    Text(
                        if (isBlock) stringResource(R.string.profile_block_user) else stringResource(R.string.profile_undo_friendship),
                        color = HydraColors.ErrorText,
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { dialog = null }) {
                    Text(stringResource(R.string.profile_cancel), color = HydraColors.Muted)
                }
            },
        )
    }
}

@Composable
private fun ProfileBody(
    profile: UserProfile,
    listState: LazyListState,
    onGameClick: (gameId: String) -> Unit,
    onFriendsClick: () -> Unit,
    onOpenActions: () -> Unit,
    onSendRequest: () -> Unit,
    onCancelRequest: () -> Unit,
    onAcceptRequest: () -> Unit,
    onRefuseRequest: () -> Unit,
) {
    val isSelf = profile.relation == Relation.Self
    var tabIndex by rememberSaveable { mutableIntStateOf(ProfileTab.Library.ordinal) }
    var oldestFirst by rememberSaveable { mutableStateOf(false) }
    var groupByGame by rememberSaveable { mutableStateOf(false) }
    var viewingSouvenirId by rememberSaveable { mutableStateOf<String?>(null) }
    var viewingAvatar by rememberSaveable { mutableStateOf(false) }
    val avatarUrl = profile.user.avatarUrl
    if (viewingAvatar && avatarUrl != null) {
        FullscreenImageViewer(
            url = avatarUrl,
            contentDescription = stringResource(R.string.profile_avatar_of, profile.user.displayName),
            onDismiss = { viewingAvatar = false },
            closeLabel = stringResource(R.string.profile_close),
        )
    }
    viewingSouvenirId?.let { id ->
        // Page through souvenirs in the order the tab shows them.
        val ordered = profile.souvenirs.inDisplayOrder(oldestFirst, groupByGame)
        SouvenirViewer(
            souvenirs = ordered,
            initialIndex = ordered.indexOfFirst { it.id == id }.coerceAtLeast(0),
            onDismiss = { viewingSouvenirId = null },
        )
    }

    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(bottom = 24.dp),
    ) {
        item(key = "hero") {
            ProfileHero(
                profile = profile,
                scrolled = { listState.firstItemScroll() },
                onAvatarClick = { viewingAvatar = true },
                onOpenActions = onOpenActions,
                onSendRequest = onSendRequest,
                onCancelRequest = onCancelRequest,
                onAcceptRequest = onAcceptRequest,
                onRefuseRequest = onRefuseRequest,
            )
        }
        item(key = "identity") { ProfileIdentity(profile) }
        item(key = "stats") {
            StatsCard(
                items = listOf(
                    StatItem(stringResource(R.string.profile_stat_games), profile.stats.games.toString()),
                    StatItem(stringResource(R.string.profile_stat_playtime), String.format(LocalConfiguration.current.locales[0], "%,dh", profile.stats.playtimeHours)),
                    StatItem(stringResource(R.string.profile_stat_friends), profile.stats.friends.toString()),
                ),
                onItemClick = if (isSelf) { index -> if (index == 2) onFriendsClick() } else null,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
            )
        }
        if (profile.isPrivate) {
            item(key = "locked") { LockedProfile() }
            return@LazyColumn
        }
        item(key = "tabs") {
            ProfileTabs(
                selected = ProfileTab.entries[tabIndex],
                reviewCount = profile.reviews.size,
                souvenirCount = profile.souvenirs.size,
                onSelect = { tabIndex = it.ordinal },
                modifier = Modifier.padding(top = 16.dp),
            )
        }
        when (ProfileTab.entries[tabIndex]) {
            ProfileTab.Library -> libraryTab(profile.recentGames, onGameClick)
            ProfileTab.Reviews -> reviewsTab(profile, onGameClick)
            ProfileTab.Souvenirs -> souvenirsTab(
                souvenirs = profile.souvenirs,
                isSelf = isSelf,
                isRemote = profile.relation == Relation.Unknown,
                oldestFirst = oldestFirst,
                groupByGame = groupByGame,
                onToggleSort = { oldestFirst = !oldestFirst },
                onToggleGroup = { groupByGame = !groupByGame },
                onSouvenirClick = { viewingSouvenirId = it.id },
            )
        }
    }
}

@Composable
private fun ProfileHero(
    profile: UserProfile,
    scrolled: () -> Int,
    onAvatarClick: () -> Unit,
    onOpenActions: () -> Unit,
    onSendRequest: () -> Unit,
    onCancelRequest: () -> Unit,
    onAcceptRequest: () -> Unit,
    onRefuseRequest: () -> Unit,
) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeroHeight + AvatarOverlap),
    ) {
        // The banner stays pinned and fades out while the page scrolls over it.
        Box(Modifier.fillMaxWidth().height(HeroHeight)) {
            if (profile.backgroundUrl != null) {
                Box(Modifier.fillMaxSize().heroScrollFade(scrolled, BannerFadeDistance)) {
                    NetworkImage(
                        url = profile.backgroundUrl,
                        contentDescription = null,
                        modifier = Modifier.fillMaxSize(),
                    )
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    0f to HydraColors.Background.copy(alpha = 0.5f),
                                    0.4f to Color.Transparent,
                                ),
                            ),
                    )
                }
                // Rides with the item, so the banner always melts into the page.
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(
                            Brush.verticalGradient(
                                0.4f to Color.Transparent,
                                0.7f to HydraColors.Background.copy(alpha = 0.2f),
                                1f to HydraColors.Background,
                            ),
                        ),
                )
            } else {
                // Only Cloud subscribers have a banner; everyone else gets a flat surface.
                Box(
                    Modifier
                        .fillMaxSize()
                        .heroScrollFade(scrolled, BannerFadeDistance)
                        .background(HydraColors.SurfaceLowest),
                )
            }
        }
        Row(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            ProfileAvatar(profile, onClick = onAvatarClick)
            Spacer(Modifier.weight(1f))
            RelationActions(
                relation = profile.relation,
                onOpenActions = onOpenActions,
                onSendRequest = onSendRequest,
                onCancelRequest = onCancelRequest,
                onAcceptRequest = onAcceptRequest,
                onRefuseRequest = onRefuseRequest,
            )
        }
    }
}

@Composable
private fun ProfileAvatar(profile: UserProfile, onClick: () -> Unit) {
    val user = profile.user
    val clickLabel = stringResource(R.string.profile_view_avatar)
    val presence = if (profile.relation == Relation.Self) null else profile.presence
    WithPresence(
        online = when (presence) {
            null, Presence.Unknown -> null
            Presence.Offline -> false
            Presence.InGame, Presence.Online -> true
        },
        orbSize = 18.dp,
        ringColor = HydraColors.Background,
        modifier = Modifier.clickable(
            enabled = user.avatarUrl != null,
            role = Role.Button,
            onClickLabel = clickLabel,
            onClick = onClick,
        ),
    ) {
        if (user.isCloudSubscriber) {
            CloudRing(cornerRadius = 10.dp) { FramedAvatar(profile) }
        } else {
            FramedAvatar(profile)
        }
    }
}

/** 88dp square avatar with a 4dp border in the page colour, overlapping the hero. */
@Composable
private fun FramedAvatar(profile: UserProfile) {
    Box(
        Modifier
            .size(88.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(HydraColors.Background)
            .padding(4.dp),
    ) {
        Avatar(
            name = profile.user.displayName,
            background = avatarColor(profile.user),
            imageUrl = profile.user.avatarImageUrl,
            size = 80.dp,
            cornerRadius = 5.dp,
        )
    }
}

@Composable
private fun RelationActions(
    relation: Relation,
    onOpenActions: () -> Unit,
    onSendRequest: () -> Unit,
    onCancelRequest: () -> Unit,
    onAcceptRequest: () -> Unit,
    onRefuseRequest: () -> Unit,
) {
    when (relation) {
        Relation.Friends -> OutlinedButton(
            onClick = onOpenActions,
            modifier = Modifier.height(40.dp),
            shape = RoundedCornerShape(8.dp),
            border = BorderStroke(1.dp, HydraColors.Border),
            contentPadding = PaddingValues(start = 12.dp, end = 10.dp),
            colors = ButtonDefaults.outlinedButtonColors(containerColor = HydraColors.SurfaceLow, contentColor = HydraColors.Muted),
        ) {
            Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.BrandTeal, modifier = Modifier.size(16.dp))
            Text(
                stringResource(R.string.profile_friends),
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.padding(horizontal = 6.dp),
            )
            Icon(HydraIcons.ChevronDown, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
        }
        Relation.None -> HydraButton(
            text = stringResource(R.string.profile_add_friend),
            onClick = onSendRequest,
            leadingIcon = HydraIcons.UserPlus,
            height = 40.dp,
        )
        Relation.RequestSent -> HydraButton(
            text = stringResource(R.string.profile_cancel_request),
            onClick = onCancelRequest,
            style = HydraButtonStyle.Outline,
            leadingIcon = HydraIcons.Clock,
            height = 40.dp,
            containerColor = HydraColors.SurfaceLow,
        )
        // Your own profile has nothing to do here; signed out, there's no account to befriend them from.
        Relation.Self, Relation.Unknown -> Unit
        Relation.RequestReceived -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = stringResource(R.string.profile_ignore_request),
                onClick = onRefuseRequest,
                size = 40.dp,
                iconSize = 18.dp,
            )
            HydraButton(
                text = stringResource(R.string.profile_accept_request),
                onClick = onAcceptRequest,
                height = 40.dp,
            )
        }
    }
}

@Composable
private fun ProfileIdentity(profile: UserProfile) {
    val isSelf = profile.relation == Relation.Self
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                profile.user.displayName,
                style = MaterialTheme.typography.titleLarge,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            // The Cloud pill is your own status; visited profiles only get the ring.
            if (isSelf && profile.user.isCloudSubscriber) CloudBadge()
        }
        val friendCode = profile.friendCode
        if (isSelf && friendCode != null) {
            FriendCodeChip(friendCode)
        } else if (!isSelf) {
            profile.currentGame?.let { GameActivityLine(it) }
        }
        if (profile.bio.isNotBlank()) {
            Text(
                profile.bio.trim(),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun LockedProfile() {
    Column(Modifier.padding(top = 16.dp)) {
        HydraDivider(color = HydraColors.Border)
        EmptyState(
            icon = HydraIcons.Lock,
            title = stringResource(R.string.profile_locked),
            message = stringResource(R.string.profile_locked_message),
        )
    }
}

@Composable
private fun FriendCodeChip(code: String) {
    val clipboard = LocalClipboard.current
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val copied = stringResource(R.string.profile_friend_code_copied)
    val label = stringResource(R.string.profile_friend_code)
    val description = stringResource(R.string.profile_copy_friend_code, code)
    Surface(
        onClick = {
            scope.launch {
                clipboard.setClipEntry(ClipEntry(ClipData.newPlainText(label, code)))
                snackbar.showSnackbar(copied)
            }
        },
        modifier = Modifier.semantics { contentDescription = description },
        shape = RoundedCornerShape(6.dp),
        color = HydraColors.SurfaceLow,
        border = BorderStroke(1.dp, HydraColors.Border),
    ) {
        Row(
            modifier = Modifier.height(32.dp).padding(horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(label, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Secondary)
            Text(code, fontFamily = NotoSansMono, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, letterSpacing = 1.sp, color = HydraColors.Muted)
            Icon(HydraIcons.Copy, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(14.dp))
        }
    }
}

@Composable
private fun ProfileTabs(
    selected: ProfileTab,
    reviewCount: Int,
    souvenirCount: Int,
    onSelect: (ProfileTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabs = ProfileTab.entries.map { tab ->
        when (tab) {
            ProfileTab.Library -> HydraTab(stringResource(R.string.profile_tab_library))
            ProfileTab.Reviews -> HydraTab(stringResource(R.string.profile_tab_reviews), count = reviewCount)
            ProfileTab.Souvenirs -> HydraTab(stringResource(R.string.profile_tab_souvenirs), count = souvenirCount)
        }
    }
    HydraTabRow(
        tabs = tabs,
        selectedIndex = selected.ordinal,
        onSelect = { onSelect(ProfileTab.entries[it]) },
        modifier = modifier,
    )
}

private fun LazyListScope.libraryTab(
    recentGames: List<RecentGame>,
    onGameClick: (gameId: String) -> Unit,
) {
    item(key = "recent-title") {
        Overline(
            stringResource(R.string.profile_recently_played),
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp),
        )
    }
    if (recentGames.isEmpty()) {
        item(key = "recent-empty") {
            EmptyState(
                icon = HydraIcons.Clock,
                title = stringResource(R.string.profile_no_recent_title),
                message = stringResource(R.string.profile_no_recent_message),
            )
        }
    } else {
        items(recentGames, key = { "recent-${it.game.id}" }) { recent ->
            RecentGameRow(recent, onClick = { onGameClick(recent.game.id) })
        }
    }
}

@Composable
private fun RecentGameRow(recent: RecentGame, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GameCover(recent.game.coverUrl, width = 48.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    recent.game.title,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                if (recent.isPlayingNow) {
                    Text(stringResource(R.string.profile_now), style = MaterialTheme.typography.labelMedium, color = HydraColors.SuccessText)
                } else if (recent.lastPlayedAt > 0L) {
                    Text(
                        formatRelativeTime(recent.lastPlayedAt),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                    )
                }
            }
            Row {
                Text(
                    stringResource(R.string.profile_played, formatPlaytime(recent.playtimeMinutes)),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                    modifier = Modifier.weight(1f),
                )
                if (recent.achievementsTotal > 0) {
                    Text(
                        "${recent.achievementsUnlocked}/${recent.achievementsTotal}",
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                    )
                }
            }
            if (recent.achievementsTotal > 0) {
                HydraProgressBar(
                    progress = recent.achievementsUnlocked.toFloat() / recent.achievementsTotal,
                    trackColor = Color(0x1FFFFFFF),
                )
            }
        }
    }
}

private fun LazyListScope.reviewsTab(
    profile: UserProfile,
    onGameClick: (gameId: String) -> Unit,
) {
    if (profile.reviews.isEmpty()) {
        item(key = "reviews-empty") {
            EmptyState(
                icon = HydraIcons.Star,
                title = stringResource(R.string.profile_no_reviews),
                message = stringResource(R.string.profile_no_reviews_message),
            )
        }
        return
    }
    item(key = "reviews-top") { Spacer(Modifier.height(12.dp)) }
    items(profile.reviews, key = { "review-${it.id}" }) { review ->
        ReviewCard(
            review = review,
            header = ReviewHeader.Game,
            onHeaderClick = { onGameClick(review.game.id) },
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
        )
    }
}

private fun LazyListScope.souvenirsTab(
    souvenirs: List<Souvenir>,
    isSelf: Boolean,
    isRemote: Boolean,
    oldestFirst: Boolean,
    groupByGame: Boolean,
    onToggleSort: () -> Unit,
    onToggleGroup: () -> Unit,
    onSouvenirClick: (Souvenir) -> Unit,
) {
    if (souvenirs.isEmpty()) {
        item(key = "souvenirs-empty") {
            val (title, message) = when {
                isSelf -> R.string.profile_no_souvenirs to R.string.profile_no_souvenirs_message
                isRemote -> R.string.profile_no_public_souvenirs to R.string.profile_no_public_souvenirs_message
                else -> R.string.profile_no_user_souvenirs to R.string.profile_no_user_souvenirs_message
            }
            EmptyState(
                icon = HydraIcons.Trophy,
                title = stringResource(title),
                message = stringResource(message),
            )
        }
        return
    }
    item(key = "souvenir-filters") {
        Row(
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            HydraChip(
                label = stringResource(if (oldestFirst) R.string.profile_sort_oldest else R.string.profile_sort_recent),
                onClick = onToggleSort,
                trailingIcon = HydraIcons.ChevronDown,
            )
            HydraChip(
                label = stringResource(R.string.profile_group_by_game),
                onClick = onToggleGroup,
                selected = groupByGame,
                trailingIcon = HydraIcons.ChevronDown,
            )
        }
    }
    val sorted = souvenirs.inDisplayOrder(oldestFirst, groupByGame = false)
    if (groupByGame) {
        sorted.groupBy { it.game.id }.forEach { (gameId, group) ->
            item(key = "souvenir-group-$gameId") {
                Overline(group.first().game.title, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp))
            }
            souvenirRows(group, keyPrefix = gameId, onSouvenirClick = onSouvenirClick)
        }
    } else {
        souvenirRows(sorted, keyPrefix = "all", onSouvenirClick = onSouvenirClick)
    }
}

/** Capture order, then (when grouping) each game's souvenirs together, in the order the games first appear. */
private fun List<Souvenir>.inDisplayOrder(oldestFirst: Boolean, groupByGame: Boolean): List<Souvenir> {
    val sorted = if (oldestFirst) sortedBy { it.capturedAt } else sortedByDescending { it.capturedAt }
    return if (groupByGame) sorted.groupBy { it.game.id }.values.flatten() else sorted
}

private fun LazyListScope.souvenirRows(
    souvenirs: List<Souvenir>,
    keyPrefix: String,
    onSouvenirClick: (Souvenir) -> Unit,
) {
    val rows = souvenirs.chunked(2)
    items(rows, key = { row -> "souvenir-$keyPrefix-${row.first().id}" }) { row ->
        Row(
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            row.forEach { souvenir ->
                SouvenirCard(souvenir, onClick = { onSouvenirClick(souvenir) }, modifier = Modifier.weight(1f))
            }
            if (row.size == 1) Spacer(Modifier.weight(1f))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ProfileActionsSheet(
    profile: UserProfile,
    onDismiss: () -> Unit,
    onUndoFriendship: () -> Unit,
    onBlock: () -> Unit,
) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Row(
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(
                user = profile.user,
                size = 48.dp,
                presence = profile.presence,
                ringColor = HydraColors.SurfaceLow,
            )
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(profile.user.displayName, style = MaterialTheme.typography.titleMedium)
                profile.currentGame?.let { GameActivityLine(it) }
            }
        }
        HydraDivider(Modifier.padding(horizontal = 16.dp), color = HydraColors.Border)
        Spacer(Modifier.height(8.dp))
        if (profile.relation == Relation.Friends) {
            SheetActionItem(
                icon = HydraIcons.UserMinus,
                label = stringResource(R.string.profile_undo_friendship),
                onClick = onUndoFriendship,
                destructive = true,
            )
        }
        if (profile.relation != Relation.Unknown) {
            SheetActionItem(
                icon = HydraIcons.Ban,
                label = stringResource(R.string.profile_block_user),
                onClick = onBlock,
                destructive = true,
            )
        }
        Spacer(Modifier.navigationBarsPadding().height(16.dp))
    }
}
