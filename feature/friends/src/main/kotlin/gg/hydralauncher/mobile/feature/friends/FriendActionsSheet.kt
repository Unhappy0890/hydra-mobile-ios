package gg.hydralauncher.mobile.feature.friends

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.UserAvatar
import kotlinx.coroutines.launch

internal enum class ConfirmationType { UndoFriendship, Block }

/** Material 3 bottom sheet with the actions available for a friend (⋮ on a row). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FriendActionsSheet(
    friend: Friend,
    onDismiss: () -> Unit,
    onViewProfile: () -> Unit,
    onSendMessage: () -> Unit,
    onOpenGame: (gameId: String) -> Unit,
    onUndoFriendship: () -> Unit,
    onBlock: () -> Unit,
    showSendMessage: Boolean = true,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()

    // Animate the sheet away before running the action.
    fun dismissThen(action: () -> Unit) {
        scope.launch { sheetState.hide() }.invokeOnCompletion {
            onDismiss()
            action()
        }
    }

    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 24.dp, end = 24.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(
                user = friend.user,
                size = 48.dp,
                presence = friend.presence,
                ringColor = HydraColors.SurfaceLow,
                orbSize = 14.dp,
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    text = friend.user.displayName,
                    style = MaterialTheme.typography.titleMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                FriendStatus(friend)
            }
        }
        HydraDivider(Modifier.padding(horizontal = 16.dp), color = HydraColors.Border)
        Spacer(Modifier.height(8.dp))

        if (showSendMessage) {
            SheetActionItem(
                icon = HydraIcons.Message,
                label = stringResource(R.string.friends_send_message),
                onClick = { dismissThen(onSendMessage) },
            )
        }
        SheetActionItem(
            icon = HydraIcons.User,
            label = stringResource(R.string.friends_view_profile),
            onClick = { dismissThen(onViewProfile) },
        )
        val currentGame = friend.currentGame
        if (friend.presence == Presence.InGame && currentGame != null) {
            SheetActionItem(
                icon = HydraIcons.ExternalLink,
                label = stringResource(R.string.friends_open_game, currentGame.game.title),
                onClick = { dismissThen { onOpenGame(currentGame.game.id) } },
            )
        }

        HydraDivider(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), color = HydraColors.Border)

        SheetActionItem(
            icon = HydraIcons.UserMinus,
            label = stringResource(R.string.friends_undo_friendship),
            destructive = true,
            onClick = { dismissThen(onUndoFriendship) },
        )
        SheetActionItem(
            icon = HydraIcons.Ban,
            label = stringResource(R.string.friends_block_user),
            destructive = true,
            onClick = { dismissThen(onBlock) },
        )
        Spacer(Modifier.height(16.dp))
    }
}

/** Material 3 alert dialog confirming a destructive friend action. */
@Composable
internal fun ConfirmationDialog(
    type: ConfirmationType,
    user: UserSummary,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    val (title, text, confirmLabel) = when (type) {
        ConfirmationType.UndoFriendship -> Triple(
            stringResource(R.string.friends_undo_friendship_title),
            stringResource(R.string.friends_undo_friendship_text, user.displayName),
            stringResource(R.string.friends_undo_friendship),
        )
        ConfirmationType.Block -> Triple(
            stringResource(R.string.friends_block_title, user.displayName),
            stringResource(R.string.friends_block_text, user.displayName),
            stringResource(R.string.friends_block),
        )
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        icon = { UserAvatar(user = user, size = 56.dp) },
        title = { Text(title, textAlign = TextAlign.Center) },
        text = { Text(text, textAlign = TextAlign.Center, style = MaterialTheme.typography.bodyMedium) },
        confirmButton = {
            TextButton(
                onClick = onConfirm,
                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.ErrorText),
            ) { Text(confirmLabel, style = MaterialTheme.typography.labelLarge) }
        },
        dismissButton = {
            TextButton(
                onClick = onDismiss,
                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.Muted),
            ) { Text(stringResource(R.string.friends_cancel), style = MaterialTheme.typography.labelLarge) }
        },
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
        iconContentColor = HydraColors.Muted,
    )
}
