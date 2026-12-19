package gg.hydralauncher.mobile.feature.screenshots

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSwitch
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotEdit
import gg.hydralauncher.mobile.core.model.ScreenshotReportReason

private const val DESCRIPTION_MAX = 200
private const val GAME_TITLE_MAX = 100
private const val REPORT_DESCRIPTION_MAX = 255

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ScreenshotSettingsSheet(
    screenshot: Screenshot,
    commentsFeature: Boolean,
    onDismiss: () -> Unit,
    onSave: (ScreenshotEdit) -> Unit,
) {
    var description by rememberSaveable { mutableStateOf(screenshot.description.orEmpty()) }
    var gameTitle by rememberSaveable { mutableStateOf(screenshot.game.title.orEmpty()) }
    var visibility by rememberSaveable { mutableStateOf(screenshot.visibility ?: ProfileVisibility.Public) }
    var spoiler by rememberSaveable { mutableStateOf(screenshot.isSpoiler) }
    var comments by rememberSaveable { mutableStateOf(screenshot.commentsEnabled) }
    val edit = ScreenshotEdit(
        description = description.trim().takeIf { it != screenshot.description.orEmpty() },
        visibility = visibility.takeIf { it != (screenshot.visibility ?: ProfileVisibility.Public) },
        isSpoiler = spoiler.takeIf { it != screenshot.isSpoiler },
        commentsEnabled = comments.takeIf { commentsFeature && it != screenshot.commentsEnabled },
        customGameTitle = gameTitle.trim().takeIf { screenshot.game.isCustom && it != screenshot.game.title.orEmpty() },
    )
    val changed = edit != ScreenshotEdit()
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp)
                .navigationBarsPadding()
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(stringResource(R.string.screenshots_settings), style = MaterialTheme.typography.titleLarge)
            if (screenshot.game.isCustom) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.screenshots_game_title), style = MaterialTheme.typography.labelLarge, color = HydraColors.Secondary)
                    SheetTextField(
                        value = gameTitle,
                        onValueChange = { gameTitle = it.replace("\n", " ").take(GAME_TITLE_MAX) },
                        placeholder = stringResource(R.string.screenshots_custom_game),
                        singleLine = true,
                    )
                    Text(
                        stringResource(R.string.screenshots_counter, gameTitle.length, GAME_TITLE_MAX),
                        style = MaterialTheme.typography.labelMedium,
                        color = HydraColors.Placeholder,
                        modifier = Modifier.align(Alignment.End),
                    )
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stringResource(R.string.screenshots_description), style = MaterialTheme.typography.labelLarge, color = HydraColors.Secondary)
                SheetTextField(
                    value = description,
                    onValueChange = { description = it.replace("\n", " ").take(DESCRIPTION_MAX) },
                    placeholder = stringResource(R.string.screenshots_add_description),
                    singleLine = true,
                )
                Text(
                    stringResource(R.string.screenshots_counter, description.length, DESCRIPTION_MAX),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Placeholder,
                    modifier = Modifier.align(Alignment.End),
                )
            }
            Column {
                Text(stringResource(R.string.screenshots_visibility), style = MaterialTheme.typography.labelLarge, color = HydraColors.Secondary)
                ProfileVisibility.entries.forEach { option ->
                    RadioRow(
                        label = stringResource(option.labelRes),
                        selected = option == visibility,
                        onClick = { visibility = option },
                    )
                }
            }
            SwitchRow(
                title = stringResource(R.string.screenshots_mark_spoiler),
                subtitle = stringResource(R.string.screenshots_mark_spoiler_hint),
                checked = spoiler,
                onChange = { spoiler = it },
            )
            if (commentsFeature) {
                SwitchRow(
                    title = stringResource(R.string.screenshots_allow_comments),
                    subtitle = null,
                    checked = comments,
                    onChange = { comments = it },
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                HydraButton(
                    text = stringResource(R.string.screenshots_cancel),
                    onClick = onDismiss,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier.weight(1f),
                )
                HydraButton(
                    text = stringResource(R.string.screenshots_save),
                    onClick = { onSave(edit) },
                    enabled = changed,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ScreenshotReportSheet(
    forComment: Boolean,
    onDismiss: () -> Unit,
    onSubmit: (ScreenshotReportReason, String) -> Unit,
) {
    val reasons = if (forComment) {
        ScreenshotReportReason.entries.filterNot { it == ScreenshotReportReason.NotGameScreenshot }
    } else {
        ScreenshotReportReason.entries
    }
    var reason by rememberSaveable { mutableStateOf(reasons.first()) }
    var description by rememberSaveable { mutableStateOf("") }
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp)
                .navigationBarsPadding()
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                stringResource(if (forComment) R.string.screenshots_comment_report else R.string.screenshots_report),
                style = MaterialTheme.typography.titleLarge,
            )
            Text(
                stringResource(if (forComment) R.string.screenshots_report_comment_reason else R.string.screenshots_report_reason),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
            )
            Column {
                reasons.forEach { option ->
                    RadioRow(label = stringResource(option.label), selected = option == reason, onClick = { reason = option })
                }
            }
            SheetTextField(
                value = description,
                onValueChange = { description = it.take(REPORT_DESCRIPTION_MAX) },
                placeholder = stringResource(R.string.screenshots_report_details),
                singleLine = false,
            )
            Text(
                stringResource(R.string.screenshots_counter, description.length, REPORT_DESCRIPTION_MAX),
                style = MaterialTheme.typography.labelMedium,
                color = HydraColors.Placeholder,
                modifier = Modifier.align(Alignment.End),
            )
            HydraButton(
                text = stringResource(R.string.screenshots_report_send),
                onClick = { onSubmit(reason, description) },
                leadingIcon = HydraIcons.Flag,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
private fun RadioRow(label: String, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(selectedColor = HydraColors.Muted, unselectedColor = HydraColors.Secondary),
        )
        Text(label, style = MaterialTheme.typography.bodyLarge, color = HydraColors.Muted, modifier = Modifier.padding(start = 12.dp))
    }
}

@Composable
private fun SwitchRow(title: String, subtitle: String?, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = HydraColors.Muted)
            if (subtitle != null) Text(subtitle, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        HydraSwitch(checked = checked, onCheckedChange = onChange)
    }
}

@Composable
private fun SheetTextField(value: String, onValueChange: (String) -> Unit, placeholder: String, singleLine: Boolean) {
    val shape = RoundedCornerShape(8.dp)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = Modifier.fillMaxWidth(),
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
        cursorBrush = SolidColor(HydraColors.Muted),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        singleLine = singleLine,
        minLines = if (singleLine) 1 else 3,
        maxLines = if (singleLine) 1 else 6,
        decorationBox = { inner ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(HydraColors.Background, shape)
                    .border(1.dp, HydraColors.BorderStrong, shape)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            ) {
                if (value.isEmpty()) Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                inner()
            }
        },
    )
}

private val ProfileVisibility.labelRes: Int
    get() = when (this) {
        ProfileVisibility.Public -> R.string.screenshots_visibility_everyone
        ProfileVisibility.FriendsOnly -> R.string.screenshots_visibility_friends
        ProfileVisibility.Private -> R.string.screenshots_visibility_only_me
    }

private val ScreenshotReportReason.label: Int
    get() = when (this) {
        ScreenshotReportReason.Hate -> R.string.screenshots_reason_hate
        ScreenshotReportReason.NotGameScreenshot -> R.string.screenshots_reason_not_game
        ScreenshotReportReason.PersonalInformation -> R.string.screenshots_reason_personal
        ScreenshotReportReason.SexualContent -> R.string.screenshots_reason_sexual
        ScreenshotReportReason.Spam -> R.string.screenshots_reason_spam
        ScreenshotReportReason.Violence -> R.string.screenshots_reason_violence
        ScreenshotReportReason.Other -> R.string.screenshots_reason_other
    }
