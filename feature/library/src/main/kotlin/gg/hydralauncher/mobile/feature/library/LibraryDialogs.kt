package gg.hydralauncher.mobile.feature.library

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CollectionResult
import gg.hydralauncher.mobile.core.model.LibraryGame

/**
 * Create or rename a collection, like the desktop's modal: 60 characters at most, "required"
 * and "already in use" shown under the field. [initialName] set means renaming, where an
 * unchanged name just closes.
 */
@Composable
internal fun CollectionNameDialog(
    title: String,
    description: String,
    confirmLabel: String,
    busyLabel: String,
    takenNames: List<String>,
    onSubmit: (name: String, onResult: (CollectionResult) -> Unit) -> Unit,
    onDismiss: () -> Unit,
    initialName: String = "",
) {
    var field by rememberSaveable(stateSaver = TextFieldValue.Saver) {
        mutableStateOf(TextFieldValue(initialName, selection = TextRange(initialName.length)))
    }
    var error by rememberSaveable { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { focusRequester.requestFocus() }

    fun submit() {
        if (busy) return
        val name = field.text.trim()
        when {
            name.isEmpty() -> error = R.string.library_collection_name_required
            initialName.isNotEmpty() && name == initialName.trim() -> onDismiss()
            takenNames.any { it.equals(name, ignoreCase = true) } -> error = R.string.library_collection_name_in_use
            else -> {
                busy = true
                onSubmit(name) { result ->
                    busy = false
                    if (result == CollectionResult.NameInUse) error = R.string.library_collection_name_in_use else onDismiss()
                }
            }
        }
    }

    LibraryDialog(
        onDismiss = onDismiss,
        title = title,
        confirmLabel = if (busy) busyLabel else confirmLabel,
        onConfirm = ::submit,
        confirmEnabled = field.text.isNotEmpty() && !busy,
        destructive = false,
    ) {
        Text(description, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Secondary)
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            FieldLabel(stringResource(R.string.library_collection_name))
            DialogTextField(
                value = field,
                onValueChange = {
                    field = if (it.text.length > CollectionNameMaxLength) it.copy(text = it.text.take(CollectionNameMaxLength)) else it
                    error = null
                },
                placeholder = stringResource(R.string.library_collection_name_placeholder),
                isError = error != null,
                onDone = ::submit,
                modifier = Modifier.focusRequester(focusRequester),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    error?.let { stringResource(it) }.orEmpty(),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Medium),
                    color = HydraColors.ErrorText,
                    modifier = Modifier.weight(1f),
                )
                Text(
                    stringResource(R.string.library_counter, field.text.length, CollectionNameMaxLength),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Placeholder,
                )
            }
        }
    }
}

/** A yes/no question; red confirm unless [destructive] is false. */
@Composable
internal fun ConfirmDialog(
    title: String,
    message: String,
    confirmLabel: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    icon: ImageVector? = null,
    destructive: Boolean = true,
    confirmEnabled: Boolean = true,
    extra: (@Composable ColumnScope.() -> Unit)? = null,
) {
    LibraryDialog(
        onDismiss = onDismiss,
        title = title,
        confirmLabel = confirmLabel,
        onConfirm = onConfirm,
        confirmEnabled = confirmEnabled,
        destructive = destructive,
        icon = icon,
    ) {
        Text(message, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Secondary)
        extra?.invoke(this)
    }
}

/**
 * The desktop's reset-achievements modal: classics need a RetroAchievements reset first, and
 * Steam's and Epic's own achievements stay.
 */
@Composable
internal fun ResetAchievementsDialog(game: LibraryGame, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    val isSteam = game.memberIds.any { it.startsWith("steam:") }
    val isEpic = game.memberIds.any { it.startsWith("${LibraryGame.EPIC_SHOP}:") }
    var resetOnRetroAchievements by rememberSaveable { mutableStateOf(false) }
    val uriHandler = LocalUriHandler.current
    ConfirmDialog(
        title = stringResource(R.string.library_are_you_sure),
        message = stringResource(
            if (isSteam || isEpic) R.string.library_reset_achievements_hydra_souvenirs else R.string.library_reset_achievements_souvenirs,
            game.game.title,
        ),
        confirmLabel = stringResource(R.string.library_reset_achievements),
        onConfirm = onConfirm,
        onDismiss = onDismiss,
        icon = HydraIcons.Trophy,
        confirmEnabled = !game.usesRetroAchievements || resetOnRetroAchievements,
    ) {
        if (game.usesRetroAchievements) {
            Text(stringResource(R.string.library_reset_achievements_ra_note), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
            HydraTextButton(
                text = stringResource(R.string.library_reset_achievements_ra_link),
                onClick = { uriHandler.openUri(RetroAchievementsResetUrl) },
                leadingIcon = HydraIcons.ExternalLink,
            )
            CheckRow(
                label = stringResource(R.string.library_reset_achievements_ra_confirm),
                checked = resetOnRetroAchievements,
                onToggle = { resetOnRetroAchievements = !resetOnRetroAchievements },
            )
        }
        if (isSteam) NoteBox(HydraIcons.Info, stringResource(R.string.library_reset_achievements_steam_note))
        if (isEpic) NoteBox(HydraIcons.Info, stringResource(R.string.library_reset_achievements_epic_note))
    }
}

@Composable
internal fun ResetPlaytimeDialog(game: LibraryGame, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    ConfirmDialog(
        title = stringResource(R.string.library_reset_playtime),
        message = stringResource(R.string.library_reset_playtime_message, game.game.title),
        confirmLabel = stringResource(R.string.library_reset_playtime),
        onConfirm = onConfirm,
        onDismiss = onDismiss,
        icon = HydraIcons.History,
    ) {
        if (game.importedPlaytimeMinutes > 0) {
            Text(
                stringResource(R.string.library_reset_playtime_store_note, hoursAndMinutes(game.hydraPlaytimeMinutes)),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Placeholder,
            )
            PlaytimeBreakdown(game, hydraMinutes = 0)
        }
    }
}

/** Hours and minutes of Hydra's share; Steam's and Epic's shares stay as the stores report them. */
@Composable
internal fun UpdatePlaytimeDialog(game: LibraryGame, onSubmit: (hydraMinutes: Int) -> Unit, onDismiss: () -> Unit) {
    val start = game.hydraPlaytimeMinutes
    var hours by rememberSaveable { mutableStateOf(if (start > 0) (start / 60).toString() else "") }
    var minutes by rememberSaveable { mutableStateOf(if (start > 0) (start % 60).toString() else "") }
    val h = hours.toIntOrNull() ?: 0
    val m = minutes.toIntOrNull() ?: 0
    val total = h * 60 + m
    LibraryDialog(
        onDismiss = onDismiss,
        title = stringResource(R.string.library_update_playtime),
        confirmLabel = stringResource(R.string.library_update_playtime),
        onConfirm = { onSubmit(total) },
        confirmEnabled = hours.isNotEmpty() || minutes.isNotEmpty(),
        destructive = false,
    ) {
        Text(
            stringResource(R.string.library_update_playtime_description, game.game.title),
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Secondary,
        )
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            NumberField(
                label = stringResource(R.string.library_hours),
                value = hours,
                // The desktop caps the total at 10,000 hours.
                onValueChange = { hours = it.filter(Char::isDigit).take(5).let { v -> if ((v.toIntOrNull() ?: 0) > MaxHours) "$MaxHours" else v } },
                modifier = Modifier.weight(1f),
            )
            NumberField(
                label = stringResource(R.string.library_minutes),
                value = minutes,
                onValueChange = { minutes = it.filter(Char::isDigit).take(2).let { v -> if ((v.toIntOrNull() ?: 0) > 59) "59" else v } },
                modifier = Modifier.weight(1f),
            )
        }
        if (game.importedPlaytimeMinutes > 0) {
            Text(
                stringResource(R.string.library_update_playtime_store_note),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
            )
            PlaytimeBreakdown(game, hydraMinutes = total)
        }
        NoteBox(HydraIcons.AlertTriangle, stringResource(R.string.library_manual_playtime_warning), tint = HydraColors.Warning)
    }
}

/**
 * The desktop's playtime breakdown: Hydra's time as it will be ([hydraMinutes]), each store's
 * time, which Hydra never changes, and the total they add up to.
 */
@Composable
private fun PlaytimeBreakdown(game: LibraryGame, hydraMinutes: Int) {
    val shape = RoundedCornerShape(12.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(HydraColors.SurfaceLow, shape)
            .border(1.dp, HydraColors.Border, shape),
    ) {
        BreakdownRow(HydraIcons.HydraLogo, stringResource(R.string.library_playtime_hydra), hydraMinutes)
        if (game.steamPlaytimeMinutes > 0) {
            BreakdownRow(HydraIcons.SteamLibrary, stringResource(R.string.library_playtime_steam), game.steamPlaytimeMinutes)
        }
        if (game.epicPlaytimeMinutes > 0) {
            BreakdownRow(HydraIcons.EpicLibrary, stringResource(R.string.library_playtime_epic), game.epicPlaytimeMinutes)
        }
        HydraDivider(color = HydraColors.BorderStrong)
        BreakdownRow(
            HydraIcons.Clock,
            stringResource(R.string.library_playtime_total),
            hydraMinutes + game.importedPlaytimeMinutes,
            total = true,
        )
    }
}

@Composable
private fun BreakdownRow(icon: ImageVector, label: String, minutes: Int, total: Boolean = false) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(icon, contentDescription = null, tint = if (total) HydraColors.Muted else HydraColors.Secondary, modifier = Modifier.size(16.dp))
        Text(
            label,
            style = MaterialTheme.typography.bodyMedium,
            color = if (total) HydraColors.Muted else HydraColors.Body,
            fontWeight = if (total) FontWeight.SemiBold else FontWeight.Normal,
            modifier = Modifier.weight(1f),
        )
        Text(
            stringResource(R.string.library_playtime_short, minutes / 60, minutes % 60),
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Muted,
            fontWeight = if (total) FontWeight.Bold else FontWeight.SemiBold,
        )
    }
}

@Composable
private fun hoursAndMinutes(totalMinutes: Int): String =
    stringResource(R.string.library_playtime_hours_minutes, totalMinutes / 60, totalMinutes % 60)

/** Hydra's dialog frame: title, content, then Cancel and the action as outline and filled buttons. */
@Composable
private fun LibraryDialog(
    onDismiss: () -> Unit,
    title: String,
    confirmLabel: String,
    onConfirm: () -> Unit,
    confirmEnabled: Boolean,
    destructive: Boolean,
    icon: ImageVector? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        icon = icon?.let { { Icon(it, contentDescription = null) } },
        title = { Text(title) },
        text = { Column(verticalArrangement = Arrangement.spacedBy(14.dp), content = content) },
        confirmButton = {
            HydraButton(
                text = confirmLabel,
                onClick = onConfirm,
                enabled = confirmEnabled,
                style = if (destructive) HydraButtonStyle.Danger else HydraButtonStyle.Primary,
                height = 44.dp,
            )
        },
        dismissButton = {
            HydraButton(
                text = stringResource(R.string.library_cancel),
                onClick = onDismiss,
                style = HydraButtonStyle.Outline,
                height = 44.dp,
            )
        },
        containerColor = HydraColors.SurfaceHigh,
        iconContentColor = if (destructive) HydraColors.ErrorText else HydraColors.Body,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
    )
}

@Composable
private fun FieldLabel(text: String) {
    Text(text, style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
}

/** Hydra text field (desktop components/text-field) sized for dialogs. */
@Composable
private fun DialogTextField(
    value: TextFieldValue,
    onValueChange: (TextFieldValue) -> Unit,
    placeholder: String,
    isError: Boolean,
    onDone: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(8.dp)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.fillMaxWidth(),
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
        cursorBrush = SolidColor(HydraColors.Muted),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { onDone() }),
        decorationBox = { inner ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
                    .background(HydraColors.Background, shape)
                    .border(1.dp, if (isError) HydraColors.ErrorText else HydraColors.BorderStrong, shape)
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (value.text.isEmpty()) {
                    Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                }
                inner()
            }
        },
    )
}

@Composable
private fun NumberField(label: String, value: String, onValueChange: (String) -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(8.dp)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        FieldLabel(label)
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            singleLine = true,
            textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
            cursorBrush = SolidColor(HydraColors.Muted),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Next),
            decorationBox = { inner ->
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .background(HydraColors.Background, shape)
                        .border(1.dp, HydraColors.BorderStrong, shape)
                        .padding(horizontal = 14.dp),
                    contentAlignment = Alignment.CenterStart,
                ) { inner() }
            },
        )
    }
}

@Composable
private fun NoteBox(icon: ImageVector, text: String, tint: androidx.compose.ui.graphics.Color = HydraColors.Secondary) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(tint.copy(alpha = 0.08f), shape)
            .border(1.dp, tint.copy(alpha = 0.3f), shape)
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(18.dp))
        Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
    }
}

@Composable
internal fun CheckRow(label: String, checked: Boolean, onToggle: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .toggleable(value = checked, role = Role.Checkbox, onValueChange = { onToggle() }),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Checkbox(
            checked = checked,
            onCheckedChange = null,
            colors = CheckboxDefaults.colors(
                checkedColor = HydraColors.Muted,
                uncheckedColor = HydraColors.Disabled,
                checkmarkColor = HydraColors.Background,
            ),
        )
        Text(label, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body, modifier = Modifier.weight(1f))
    }
}

private const val MaxHours = 10_000

private const val RetroAchievementsResetUrl = "https://retroachievements.org/settings#resettable-game-select"
