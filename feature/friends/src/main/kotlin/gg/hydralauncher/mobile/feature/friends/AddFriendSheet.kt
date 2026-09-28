package gg.hydralauncher.mobile.feature.friends

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.NotoSansMono
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.UserAvatar

/** Material 3 bottom sheet: look a friend code up, send a request, or share yours. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun AddFriendSheet(
    state: AddFriendUiState,
    myFriendCode: String,
    onDismiss: () -> Unit,
    onCodeChange: (String) -> Unit,
    onLookUp: () -> Unit,
    onPaste: () -> Unit,
    onSendRequest: () -> Unit,
    onSeeProfile: (userId: String) -> Unit,
    onCopyCode: () -> Unit,
    onShareCode: () -> Unit,
) {
    HydraBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .imePadding()
                .padding(start = 24.dp, end = 24.dp, bottom = 24.dp),
        ) {
            Text(
                text = stringResource(R.string.add_friend_title),
                style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
                modifier = Modifier.semantics { heading() },
            )
            Text(
                text = stringResource(R.string.add_friend_helper),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(top = 4.dp),
            )

            Text(
                text = stringResource(R.string.add_friend_code_label),
                style = MaterialTheme.typography.bodySmall,
                fontWeight = FontWeight.SemiBold,
                color = HydraColors.Body,
                modifier = Modifier.padding(top = 20.dp, bottom = 8.dp),
            )
            FriendCodeField(
                value = state.code,
                onValueChange = onCodeChange,
                onSearch = onLookUp,
                onPaste = onPaste,
            )

            LookupResult(
                lookup = state.lookup,
                onSeeProfile = onSeeProfile,
            )

            val found = state.lookup as? FriendLookup.Found
            if (found != null) {
                Spacer(Modifier.height(16.dp))
                when {
                    state.requestSent -> HydraButton(
                        text = stringResource(R.string.add_friend_request_sent),
                        onClick = {},
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Check,
                        leadingIconTint = HydraColors.SuccessText,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    found.relation == FoundRelation.Friends -> HydraButton(
                        text = stringResource(R.string.add_friend_already_friends),
                        onClick = {},
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Check,
                        leadingIconTint = HydraColors.SuccessText,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    found.relation == FoundRelation.Pending -> HydraButton(
                        text = stringResource(R.string.add_friend_pending),
                        onClick = {},
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Clock,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    else -> HydraButton(
                        text = stringResource(R.string.add_friend_send_request),
                        onClick = onSendRequest,
                        leadingIcon = HydraIcons.UserPlus,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }

            Row(
                modifier = Modifier.padding(top = 24.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                HydraDivider(Modifier.weight(1f), color = HydraColors.Border)
                Text(
                    text = stringResource(R.string.add_friend_or_share),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                )
                HydraDivider(Modifier.weight(1f), color = HydraColors.Border)
            }

            Row(
                modifier = Modifier.padding(top = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = stringResource(R.string.add_friend_your_code),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                    )
                    Text(
                        text = myFriendCode,
                        style = TextStyle(
                            fontFamily = NotoSansMono,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 18.sp,
                            lineHeight = 26.sp,
                            letterSpacing = 2.sp,
                        ),
                        color = HydraColors.Muted,
                    )
                }
                HydraIconButton(
                    icon = HydraIcons.Copy,
                    contentDescription = stringResource(R.string.add_friend_copy_cd),
                    onClick = onCopyCode,
                    size = 48.dp,
                )
                HydraIconButton(
                    icon = HydraIcons.Share,
                    contentDescription = stringResource(R.string.add_friend_share_cd),
                    onClick = onShareCode,
                    size = 48.dp,
                )
            }
        }
    }
}

/** Hydra-styled code input: monospace, case-sensitive, 8 characters, paste action. */
@Composable
private fun FriendCodeField(
    value: String,
    onValueChange: (String) -> Unit,
    onSearch: () -> Unit,
    onPaste: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    val shape = RoundedCornerShape(8.dp)
    val label = stringResource(R.string.add_friend_code_label)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        interactionSource = interaction,
        cursorBrush = SolidColor(HydraColors.Muted),
        textStyle = TextStyle(
            fontFamily = NotoSansMono,
            fontWeight = FontWeight.SemiBold,
            fontSize = 16.sp,
            letterSpacing = 2.sp,
            color = HydraColors.Muted,
        ),
        keyboardOptions = KeyboardOptions(
            capitalization = KeyboardCapitalization.None,
            autoCorrectEnabled = false,
            keyboardType = KeyboardType.Ascii,
            imeAction = ImeAction.Search,
        ),
        keyboardActions = KeyboardActions(onSearch = { onSearch() }),
        modifier = Modifier
            .fillMaxWidth()
            .semantics { contentDescription = label },
        decorationBox = { inner ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
                    .background(HydraColors.Background, shape)
                    .border(1.dp, if (focused) HydraColors.Muted else HydraColors.BorderStrong, shape)
                    .padding(start = 14.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.weight(1f)) {
                    if (value.isEmpty()) {
                        Text(
                            text = "XXXXXXXX",
                            style = TextStyle(fontFamily = NotoSansMono, fontSize = 16.sp, letterSpacing = 2.sp),
                            color = HydraColors.Disabled,
                        )
                    }
                    inner()
                }
                HydraIconButton(
                    icon = HydraIcons.Clipboard,
                    contentDescription = stringResource(R.string.add_friend_paste_cd),
                    onClick = onPaste,
                    style = HydraIconButtonStyle.Plain,
                    size = 40.dp,
                    iconSize = 18.dp,
                    tint = HydraColors.Secondary,
                )
            }
        },
    )
}

@Composable
private fun LookupResult(
    lookup: FriendLookup,
    onSeeProfile: (userId: String) -> Unit,
) {
    when (lookup) {
        FriendLookup.Idle -> Unit
        FriendLookup.Searching -> Row(
            modifier = Modifier.padding(top = 12.dp).heightIn(min = 24.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            CircularProgressIndicator(
                modifier = Modifier.size(16.dp),
                strokeWidth = 2.dp,
                color = HydraColors.Secondary,
            )
            Text(
                text = stringResource(R.string.add_friend_searching),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
            )
        }
        FriendLookup.NotFound -> Text(
            text = stringResource(R.string.add_friend_not_found),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.ErrorText,
            modifier = Modifier.padding(top = 12.dp),
        )
        FriendLookup.Self -> Text(
            text = stringResource(R.string.add_friend_self),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            modifier = Modifier.padding(top = 12.dp),
        )
        is FriendLookup.Found -> FoundUserCard(
            user = lookup.user,
            onClick = { onSeeProfile(lookup.user.id) },
        )
    }
}

@Composable
private fun FoundUserCard(user: UserSummary, onClick: () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .padding(top = 12.dp)
            .fillMaxWidth()
            .clip(shape)
            .background(HydraColors.Background)
            .border(1.dp, HydraColors.Border, shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        UserAvatar(user = user, size = 40.dp)
        Column(Modifier.weight(1f)) {
            Text(user.displayName, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
            Text(
                text = stringResource(R.string.add_friend_see_profile),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
            )
        }
        Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
    }
}
