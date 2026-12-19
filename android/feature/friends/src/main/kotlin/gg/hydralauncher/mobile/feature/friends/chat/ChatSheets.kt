package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatReportReason
import gg.hydralauncher.mobile.core.model.ChatReportResult
import gg.hydralauncher.mobile.feature.friends.R

/**
 * Long-press on a message: quick reactions, then Reply and Copy text, and Report for the friend's
 * messages, which works after an unfriend too.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun MessageActionsSheet(
    message: ChatMessage,
    friendName: String,
    canSend: Boolean,
    onReact: (String) -> Unit,
    onMoreReactions: () -> Unit,
    onReply: () -> Unit,
    onCopy: () -> Unit,
    onReport: () -> Unit,
    onDismiss: () -> Unit,
) {
    val mine = message.reactions.firstOrNull { it.fromMe }?.emoji
    val summary = message.text.ifEmpty { pluralStringResource(R.plurals.chat_images, message.images.size, message.images.size) }
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Text(
            text = buildAnnotatedString {
                withStyle(SpanStyle(color = HydraColors.Body, fontWeight = FontWeight.SemiBold)) {
                    append(if (message.fromMe) stringResource(R.string.chat_you) else friendName)
                }
                append(" · ")
                append(summary)
            },
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 12.dp),
        )
        if (canSend) {
            val quickLabel = stringResource(R.string.chat_quick_reactions)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 16.dp)
                    .semantics { contentDescription = quickLabel },
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                QuickReactions.forEach { emoji ->
                    val selected = emoji == mine
                    val label = stringResource(R.string.chat_react_with, emoji)
                    Box(
                        modifier = Modifier
                            .size(44.dp)
                            .clip(CircleShape)
                            .background(if (selected) SelectedFill else HydraColors.SurfaceHigh)
                            .then(if (selected) Modifier.border(1.dp, HydraColors.Muted.copy(alpha = 0.4f), CircleShape) else Modifier)
                            .clickable(role = Role.Button, onClick = { onReact(emoji) })
                            .semantics {
                                contentDescription = label
                                this.selected = selected
                            },
                        contentAlignment = Alignment.Center,
                    ) { Text(emoji, fontSize = 24.sp) }
                }
                HydraIconButton(
                    icon = HydraIcons.SmilePlus,
                    contentDescription = stringResource(R.string.chat_more_reactions),
                    onClick = onMoreReactions,
                    style = HydraIconButtonStyle.Plain,
                    size = 44.dp,
                    iconSize = 22.dp,
                    tint = HydraColors.Body,
                    modifier = Modifier.background(HydraColors.SurfaceHigh, CircleShape),
                )
            }
            HydraDivider(Modifier.padding(horizontal = 16.dp), color = HydraColors.Border)
            Spacer(Modifier.height(8.dp))
            SheetActionItem(icon = HydraIcons.Reply, label = stringResource(R.string.chat_reply), onClick = onReply)
        }
        if (message.text.isNotEmpty()) {
            SheetActionItem(icon = HydraIcons.Copy, label = stringResource(R.string.chat_copy_text), onClick = onCopy)
        }
        if (!message.fromMe) {
            SheetActionItem(icon = HydraIcons.Flag, label = stringResource(R.string.chat_report_message), onClick = onReport)
        }
        Spacer(Modifier.height(16.dp))
    }
}

/** Asks why a friend's message is being reported, then sends the report. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ReportMessageSheet(
    sending: Boolean,
    error: ChatReportResult?,
    onSend: (ChatReportReason, String) -> Unit,
    onEdit: () -> Unit,
    onDismiss: () -> Unit,
) {
    var reason by rememberSaveable { mutableStateOf<ChatReportReason?>(null) }
    var details by rememberSaveable { mutableStateOf("") }
    // Typed details would be lost to a stray swipe, so it only closes from its buttons and Back.
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { it != SheetValue.Hidden || !sending })
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Text(
            stringResource(R.string.chat_report_message),
            style = MaterialTheme.typography.titleLarge,
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 4.dp),
        )
        Text(
            stringResource(R.string.chat_report_reason_label),
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Secondary,
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
        )
        Column(Modifier.selectableGroup().padding(horizontal = 12.dp)) {
            ChatReportReason.entries.forEach { option ->
                val selected = option == reason
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .selectable(
                            selected = selected,
                            enabled = !sending,
                            role = Role.RadioButton,
                            onClick = {
                                reason = option
                                onEdit()
                            },
                        )
                        .padding(horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RadioButton(
                        selected = selected,
                        onClick = null,
                        colors = RadioButtonDefaults.colors(selectedColor = HydraColors.Muted, unselectedColor = HydraColors.Secondary),
                        modifier = Modifier.padding(horizontal = 8.dp),
                    )
                    Text(reasonLabel(option), style = MaterialTheme.typography.bodyLarge, color = HydraColors.Body)
                }
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 24.dp, end = 24.dp, top = 12.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(stringResource(R.string.chat_report_details), style = MaterialTheme.typography.labelLarge, color = HydraColors.Body, modifier = Modifier.weight(1f))
            Text(
                stringResource(R.string.chat_counter, details.length.toString(), REPORT_DETAILS_MAX_LENGTH.toString()),
                fontSize = 12.sp,
                color = HydraColors.Secondary,
                modifier = Modifier.clearAndSetSemantics {},
            )
        }
        val placeholder = stringResource(R.string.chat_report_details_placeholder)
        BasicTextField(
            value = details,
            onValueChange = {
                details = it.take(REPORT_DETAILS_MAX_LENGTH)
                onEdit()
            },
            enabled = !sending,
            minLines = 3,
            maxLines = 6,
            textStyle = TextStyle(color = HydraColors.Muted, fontSize = 15.sp, lineHeight = 21.sp),
            cursorBrush = SolidColor(HydraColors.Muted),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .semantics { contentDescription = placeholder },
            decorationBox = { field ->
                Box(
                    modifier = Modifier
                        .background(HydraColors.SurfaceLowest, RoundedCornerShape(8.dp))
                        .border(1.dp, HydraColors.Border, RoundedCornerShape(8.dp))
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                ) {
                    if (details.isEmpty()) Text(placeholder, color = HydraColors.Placeholder, fontSize = 15.sp)
                    field()
                }
            },
        )
        if (error != null) {
            Row(
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(HydraIcons.AlertCircle, contentDescription = null, tint = HydraColors.ErrorText, modifier = Modifier.size(14.dp))
                Text(
                    stringResource(if (error == ChatReportResult.RateLimited) R.string.chat_report_rate_limited else R.string.chat_report_failed),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.ErrorText,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            HydraButton(
                text = stringResource(R.string.chat_cancel),
                onClick = onDismiss,
                style = HydraButtonStyle.Outline,
                enabled = !sending,
                modifier = Modifier.weight(1f),
            )
            HydraButton(
                text = stringResource(R.string.chat_report_send),
                onClick = { reason?.let { onSend(it, details) } },
                enabled = reason != null && !sending && error != ChatReportResult.RateLimited,
                leadingIcon = HydraIcons.Flag,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

private const val REPORT_DETAILS_MAX_LENGTH = 500

@Composable
private fun reasonLabel(reason: ChatReportReason): String = stringResource(
    when (reason) {
        ChatReportReason.Harassment -> R.string.chat_report_reason_harassment
        ChatReportReason.Scam -> R.string.chat_report_reason_scam
        ChatReportReason.SexualContent -> R.string.chat_report_reason_sexual_content
        ChatReportReason.Hate -> R.string.chat_report_reason_hate
        ChatReportReason.SelfHarm -> R.string.chat_report_reason_self_harm
        ChatReportReason.PersonalInformation -> R.string.chat_report_reason_personal_information
        ChatReportReason.Other -> R.string.chat_report_reason_other
    },
)

/** The full emoji picker, for a reaction or for the message being written. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun EmojiPickerSheet(
    title: String,
    recent: List<String>,
    selected: String?,
    onPick: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 24.dp, end = 8.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = stringResource(R.string.chat_go_back),
                onClick = onDismiss,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                tint = HydraColors.Secondary,
            )
        }
        EmojiPicker(recent, selected, onPick, searchable = true, gridModifier = Modifier.height(320.dp))
        Spacer(Modifier.height(16.dp))
    }
}

@Composable
internal fun EmojiPanel(recent: List<String>, onPick: (String) -> Unit, modifier: Modifier = Modifier) {
    Column(modifier.background(HydraColors.SurfaceLow).navigationBarsPadding()) {
        EmojiPicker(recent, selected = null, onPick = onPick, searchable = false, gridModifier = Modifier.weight(1f))
    }
}

@Composable
private fun ColumnScope.EmojiPicker(
    recent: List<String>,
    selected: String?,
    onPick: (String) -> Unit,
    searchable: Boolean,
    gridModifier: Modifier,
) {
    var query by rememberSaveable { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf(EmojiCategory.Recent) }
    val search = query.trim().lowercase()
    val shown = when {
        search.isNotEmpty() -> AllEmoji.filter { search in it.name }
        category == EmojiCategory.Recent -> recent.map(::emojiEntry)
        else -> EmojiCatalog.getValue(category)
    }
    if (searchable) SearchBox(query = query, onQueryChange = { query = it })
    if (search.isEmpty()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp),
        ) {
            val haptics = rememberHydraHaptics()
            EmojiCategory.entries.forEach { entry ->
                val active = entry == category
                val label = categoryLabel(entry)
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(44.dp)
                        .clickable(role = Role.Tab) {
                            if (!active) haptics.tap()
                            category = entry
                        }
                        .semantics {
                            contentDescription = label
                            this.selected = active
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        categoryIcon(entry),
                        contentDescription = null,
                        tint = if (active) HydraColors.Muted else HydraColors.Placeholder,
                        modifier = Modifier.size(20.dp),
                    )
                    if (active) {
                        Box(
                            Modifier
                                .align(Alignment.BottomCenter)
                                .fillMaxWidth()
                                .height(2.dp)
                                .background(HydraColors.Muted),
                        )
                    }
                }
            }
        }
        HydraDivider(color = HydraColors.Border)
    }
    LazyVerticalGrid(
        columns = GridCells.Fixed(8),
        modifier = gridModifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }, key = "title") {
            Text(
                text = if (search.isEmpty()) categoryLabel(category).uppercase() else stringResource(R.string.chat_emoji_search_results).uppercase(),
                style = OverlineStyle,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(start = 6.dp, top = 12.dp, bottom = 8.dp),
            )
        }
        if (shown.isEmpty()) {
            item(span = { GridItemSpan(maxLineSpan) }, key = "none") {
                Column(
                    modifier = Modifier.padding(vertical = 48.dp, horizontal = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(stringResource(R.string.chat_emoji_no_results_title), style = MaterialTheme.typography.titleSmall)
                    Text(
                        stringResource(R.string.chat_emoji_no_results_description, query.trim()),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
        items(shown, key = { it.char }) { entry ->
            Box(
                modifier = Modifier
                    .height(44.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (entry.char == selected) SelectedFill else Color.Transparent)
                    .clickable(role = Role.Button, onClick = { onPick(entry.char) })
                    .semantics { contentDescription = entry.name },
                contentAlignment = Alignment.Center,
            ) { Text(entry.char, fontSize = 26.sp) }
        }
    }
}

@Composable
private fun SearchBox(query: String, onQueryChange: (String) -> Unit) {
    val placeholder = stringResource(R.string.chat_emoji_search)
    BasicTextField(
        value = query,
        onValueChange = onQueryChange,
        singleLine = true,
        textStyle = TextStyle(color = HydraColors.Muted, fontSize = 15.sp),
        cursorBrush = SolidColor(HydraColors.Muted),
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 16.dp, bottom = 8.dp)
            .semantics { contentDescription = placeholder },
        decorationBox = { field ->
            Row(
                modifier = Modifier
                    .height(44.dp)
                    .background(HydraColors.SurfaceLowest, RoundedCornerShape(8.dp))
                    .border(1.dp, HydraColors.Border, RoundedCornerShape(8.dp))
                    .padding(start = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(HydraIcons.Search, contentDescription = null, tint = HydraColors.Placeholder, modifier = Modifier.size(18.dp))
                Box(Modifier.weight(1f)) {
                    if (query.isEmpty()) Text(placeholder, color = HydraColors.Placeholder, fontSize = 15.sp)
                    field()
                }
                if (query.isNotEmpty()) {
                    HydraIconButton(
                        icon = HydraIcons.Close,
                        contentDescription = stringResource(R.string.chat_emoji_clear_search),
                        onClick = { onQueryChange("") },
                        style = HydraIconButtonStyle.Plain,
                        size = 44.dp,
                        iconSize = 16.dp,
                        tint = HydraColors.Secondary,
                    )
                }
            }
        },
    )
}

@Composable
private fun categoryLabel(category: EmojiCategory): String = stringResource(
    when (category) {
        EmojiCategory.Recent -> R.string.chat_emoji_category_recent
        EmojiCategory.People -> R.string.chat_emoji_category_people
        EmojiCategory.Nature -> R.string.chat_emoji_category_nature
        EmojiCategory.Activity -> R.string.chat_emoji_category_activity
        EmojiCategory.Travel -> R.string.chat_emoji_category_travel
        EmojiCategory.Objects -> R.string.chat_emoji_category_objects
        EmojiCategory.Symbols -> R.string.chat_emoji_category_symbols
    },
)

private fun categoryIcon(category: EmojiCategory): ImageVector = when (category) {
    EmojiCategory.Recent -> HydraIcons.Clock
    EmojiCategory.People -> HydraIcons.Smile
    EmojiCategory.Nature -> HydraIcons.Globe
    EmojiCategory.Activity -> HydraIcons.Gamepad
    EmojiCategory.Travel -> HydraIcons.Pin
    EmojiCategory.Objects -> HydraIcons.Image
    EmojiCategory.Symbols -> HydraIcons.Heart
}

/** "You're leaving Hydra" before a friend's link opens in the browser, as on desktop. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LeavingHydraSheet(
    url: String,
    onOpen: (trustHost: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val host = linkHost(url)
    val secure = url.startsWith("https://", ignoreCase = true)
    var trust by rememberSaveable { mutableStateOf(false) }
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.size(62.dp)) {
                Box(
                    modifier = Modifier
                        .size(56.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(HydraColors.SurfaceHigh)
                        .border(1.dp, HydraColors.Border, RoundedCornerShape(14.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(34.dp, 30.dp))
                }
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .size(24.dp)
                        .background(HydraColors.SurfaceLow, CircleShape)
                        .padding(2.dp)
                        .background(if (secure) HydraColors.Muted else HydraColors.Warning, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(HydraIcons.AlertTriangle, contentDescription = null, tint = HydraColors.Background, modifier = Modifier.size(12.dp))
                }
            }
            Text(
                stringResource(R.string.chat_leaving_title),
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.padding(top = 16.dp, bottom = 4.dp),
            )
            Text(
                stringResource(R.string.chat_leaving_description),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Secondary,
                textAlign = TextAlign.Center,
            )
        }
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 20.dp)
                .background(HydraColors.SurfaceLowest, RoundedCornerShape(8.dp))
                .border(1.dp, HydraColors.Border, RoundedCornerShape(8.dp))
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(
                    if (secure) HydraIcons.Lock else HydraIcons.Unlock,
                    contentDescription = null,
                    tint = if (secure) HydraColors.SuccessText else HydraColors.Warning,
                    modifier = Modifier.size(14.dp),
                )
                Text(
                    stringResource(if (secure) R.string.chat_leaving_secure_connection else R.string.chat_leaving_not_secure),
                    style = MaterialTheme.typography.labelMedium,
                    color = if (secure) HydraColors.SuccessText else HydraColors.Warning,
                )
            }
            Text(host, style = MaterialTheme.typography.titleSmall, fontSize = 15.sp)
            Text(url, style = MaterialTheme.typography.bodySmall, fontSize = 12.sp, color = HydraColors.Placeholder, maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
        Text(
            stringResource(if (secure) R.string.chat_leaving_warning else R.string.chat_leaving_insecure_warning),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 12.dp),
        )
        if (secure) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 4.dp)
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Checkbox, onClick = { trust = !trust })
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(
                    checked = trust,
                    onCheckedChange = null,
                    colors = CheckboxDefaults.colors(
                        checkedColor = HydraColors.Muted,
                        checkmarkColor = HydraColors.Background,
                        uncheckedColor = HydraColors.Secondary,
                    ),
                    modifier = Modifier.padding(horizontal = 8.dp),
                )
                Text(trustLabel(stringResource(R.string.chat_leaving_trust_host, host), host), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body)
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            HydraButton(
                text = stringResource(R.string.chat_go_back),
                onClick = onDismiss,
                style = HydraButtonStyle.Outline,
                modifier = Modifier.weight(1f),
            )
            HydraButton(
                text = stringResource(if (secure) R.string.chat_open_link else R.string.chat_open_anyway),
                onClick = { onOpen(secure && trust) },
                leadingIcon = HydraIcons.ExternalLink,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/** The string resource's `<b>` is dropped by `stringResource`, so the host is bolded here. */
private fun trustLabel(text: String, host: String): AnnotatedString = buildAnnotatedString {
    val start = text.indexOf(host)
    if (start < 0) {
        append(text)
        return@buildAnnotatedString
    }
    append(text.substring(0, start))
    withStyle(SpanStyle(fontWeight = FontWeight.Bold, color = HydraColors.Muted)) { append(host) }
    append(text.substring(start + host.length))
}

internal val SelectedFill = Color(0x24F0F1F7)
