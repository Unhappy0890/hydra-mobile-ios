@file:OptIn(ExperimentalMaterial3Api::class)

package gg.hydralauncher.mobile.feature.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReportReason
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.libraryPlaytime
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter

/** The API's limit on a report's description. */
private const val REPORT_DESCRIPTION_MAX = 255

/**
 * The profile's one overflow menu (LBX-1099): share and copy the friend code for anyone; report,
 * undo friendship and block for other users, as the relation allows.
 */
@Composable
internal fun ProfileMenuSheet(
    profile: UserProfile,
    onDismiss: () -> Unit,
    onShare: () -> Unit,
    onCopyFriendCode: () -> Unit,
    onReport: () -> Unit,
    onUndoFriendship: () -> Unit,
    onBlock: () -> Unit,
) {
    val isSelf = profile.relation == Relation.Self
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Row(
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(
                user = profile.user,
                size = 48.dp,
                presence = if (isSelf) null else profile.presence,
                ringColor = HydraColors.SurfaceLow,
            )
            Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                Text(profile.user.displayName, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                val currentGame = profile.currentGame
                if (currentGame != null) {
                    GameActivityLine(currentGame)
                } else if (profile.relation == Relation.Friends) {
                    Text(stringResource(R.string.profile_friends), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                }
            }
        }
        HydraDivider(Modifier.padding(horizontal = 16.dp), color = HydraColors.Border)
        Spacer(Modifier.height(8.dp))
        SheetActionItem(icon = HydraIcons.Share, label = stringResource(R.string.profile_share), onClick = onShare)
        SheetActionItem(
            icon = HydraIcons.Copy,
            label = stringResource(R.string.profile_copy_friend_code_action),
            onClick = onCopyFriendCode,
            trailing = {
                Text(
                    profile.user.id,
                    fontFamily = gg.hydralauncher.mobile.core.designsystem.theme.NotoSansMono,
                    fontWeight = FontWeight.SemiBold,
                    style = MaterialTheme.typography.labelLarge,
                    color = HydraColors.Secondary,
                )
            },
        )
        if (!isSelf) {
            HydraDivider(Modifier.padding(horizontal = 24.dp, vertical = 4.dp), color = HydraColors.Border)
            SheetActionItem(icon = HydraIcons.Flag, label = stringResource(R.string.profile_report), onClick = onReport)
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
        }
        Spacer(Modifier.navigationBarsPadding().height(16.dp))
    }
}

/** What can be reported: a whole profile, or one souvenir on it. */
internal enum class ReportTarget { Profile, Souvenir }

/**
 * The desktop's report form: a reason, then more detail (required for profiles, optional for
 * souvenirs, 255 characters at most).
 */
@Composable
internal fun ReportSheet(
    target: ReportTarget,
    onDismiss: () -> Unit,
    onSubmit: (ReportReason, String) -> Unit,
) {
    var reason by rememberSaveable { mutableStateOf(ReportReason.Hate) }
    var description by rememberSaveable { mutableStateOf("") }
    val descriptionRequired = target == ReportTarget.Profile
    val canSend = !descriptionRequired || description.isNotBlank()
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .padding(horizontal = 24.dp)
                .navigationBarsPadding()
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                stringResource(if (target == ReportTarget.Profile) R.string.profile_report_title else R.string.profile_report_souvenir_title),
                style = MaterialTheme.typography.titleLarge,
            )
            Text(
                stringResource(if (target == ReportTarget.Profile) R.string.profile_report_reason_label else R.string.profile_report_souvenir_reason_label),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
            )
            Column {
                ReportReason.entries.forEach { option ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .selectable(selected = option == reason, role = Role.RadioButton, onClick = { reason = option }),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(
                            selected = option == reason,
                            onClick = null,
                            colors = RadioButtonDefaults.colors(selectedColor = HydraColors.Muted, unselectedColor = HydraColors.Secondary),
                        )
                        Text(stringResource(option.label), style = MaterialTheme.typography.bodyLarge, color = HydraColors.Muted, modifier = Modifier.padding(start = 12.dp))
                    }
                }
            }
            ReportDescriptionField(
                value = description,
                onValueChange = { description = it.take(REPORT_DESCRIPTION_MAX) },
                placeholder = stringResource(if (descriptionRequired) R.string.profile_report_description else R.string.profile_report_description_optional),
            )
            Text(
                stringResource(R.string.profile_report_counter, description.length, REPORT_DESCRIPTION_MAX),
                style = MaterialTheme.typography.labelMedium,
                color = HydraColors.Placeholder,
                modifier = Modifier.align(Alignment.End),
            )
            HydraButton(
                text = stringResource(R.string.profile_report_send),
                onClick = { onSubmit(reason, description) },
                enabled = canSend,
                leadingIcon = HydraIcons.Flag,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

private val ReportReason.label: Int
    get() = when (this) {
        ReportReason.Hate -> R.string.profile_report_reason_hate
        ReportReason.SexualContent -> R.string.profile_report_reason_sexual_content
        ReportReason.Violence -> R.string.profile_report_reason_violence
        ReportReason.Spam -> R.string.profile_report_reason_spam
        ReportReason.Other -> R.string.profile_report_reason_other
    }

/** Hydra's multi-line text field (desktop components/text-area). */
@Composable
private fun ReportDescriptionField(value: String, onValueChange: (String) -> Unit, placeholder: String) {
    val shape = RoundedCornerShape(8.dp)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = Modifier.fillMaxWidth(),
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
        cursorBrush = SolidColor(HydraColors.Muted),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        minLines = 3,
        maxLines = 6,
        decorationBox = { inner ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(HydraColors.Background, shape)
                    .border(1.dp, HydraColors.BorderStrong, shape)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            ) {
                if (value.isEmpty()) {
                    Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                }
                inner()
            }
        },
    )
}

/** Everyone the user is friends with, a page at a time, like the desktop's "View all". */
@Composable
internal fun FriendsSheet(
    state: ProfileFriendsState,
    onLoadMore: () -> Unit,
    onFriendClick: (UserSummary) -> Unit,
    onDismiss: () -> Unit,
) {
    val listState = rememberLazyListState()
    val loadMore by rememberUpdatedState(onLoadMore)
    LaunchedEffect(listState) {
        snapshotFlow {
            val info = listState.layoutInfo
            (info.visibleItemsInfo.lastOrNull()?.index ?: 0) >= info.totalItemsCount - 3
        }
            .distinctUntilChanged()
            .filter { it }
            .collect { loadMore() }
    }
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Text(
            stringResource(R.string.profile_friends),
            style = MaterialTheme.typography.titleLarge,
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
        )
        LazyColumn(state = listState, modifier = Modifier.fillMaxWidth().heightIn(max = 560.dp)) {
            items(state.friends, key = { it.user.id }) { friend ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(role = Role.Button) { onFriendClick(friend.user) }
                        .padding(horizontal = 24.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    UserAvatar(friend.user, size = 40.dp, presence = friend.presence, ringColor = HydraColors.SurfaceLow)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(friend.user.displayName, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        friend.currentGame?.let { GameActivityLine(it, iconSize = 16.dp) }
                    }
                }
            }
            if (state.loading) {
                item(key = "loading") {
                    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
                    }
                }
            } else if (state.failed) {
                item(key = "failed") {
                    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                        HydraButton(text = stringResource(R.string.profile_retry), onClick = onLoadMore, style = HydraButtonStyle.Outline)
                    }
                }
            } else if (state.friends.isEmpty()) {
                item(key = "empty") {
                    Text(
                        stringResource(R.string.profile_friends_empty),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        modifier = Modifier.padding(horizontal = 24.dp, vertical = 16.dp),
                    )
                }
            }
        }
        Spacer(Modifier.navigationBarsPadding().height(16.dp))
    }
}

/** Long-press on a game in your own profile library: pin it, favourite it, or open it. */
@Composable
internal fun GameActionsSheet(
    game: LibraryGame,
    isFavorite: Boolean,
    onDismiss: () -> Unit,
    onTogglePinned: () -> Unit,
    onToggleFavorite: () -> Unit,
    onOpen: () -> Unit,
) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Row(
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            GameCover(game.game.coverUrl, width = 48.dp, cornerRadius = 4.dp)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(game.game.title, style = MaterialTheme.typography.titleMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(
                    libraryPlaytime(game.playtimeMinutes, short = false),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                )
            }
        }
        HydraDivider(Modifier.padding(horizontal = 16.dp), color = HydraColors.Border)
        Spacer(Modifier.height(8.dp))
        SheetActionItem(
            icon = HydraIcons.Pin,
            label = stringResource(if (game.isPinned) R.string.profile_unpin else R.string.profile_pin),
            onClick = onTogglePinned,
        )
        SheetActionItem(
            icon = if (isFavorite) HydraIcons.HeartFilled else HydraIcons.Heart,
            label = stringResource(if (isFavorite) R.string.profile_unfavorite else R.string.profile_favorite),
            onClick = onToggleFavorite,
        )
        SheetActionItem(icon = HydraIcons.Gamepad, label = stringResource(R.string.profile_game_details), onClick = onOpen)
        Spacer(Modifier.navigationBarsPadding().height(16.dp))
    }
}
