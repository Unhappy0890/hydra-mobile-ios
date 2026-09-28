package gg.hydralauncher.mobile.feature.library

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import kotlinx.coroutines.launch

/**
 * Wraps [HydraBottomSheet] and hands content a `dismiss(then)` that animates the
 * sheet away before running the follow-up action (navigate, open another sheet…).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LibrarySheetHost(
    onDismiss: () -> Unit,
    content: @Composable ColumnScope.(dismiss: (then: () -> Unit) -> Unit) -> Unit,
) {
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    val dismiss: (() -> Unit) -> Unit = { then ->
        scope.launch { state.hide() }.invokeOnCompletion {
            onDismiss()
            then()
        }
    }
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = state) {
        content(dismiss)
        Spacer(Modifier.height(16.dp))
    }
}

@Composable
private fun SheetTitle(title: String, subtitle: String? = null) {
    Column(Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 12.dp)) {
        Text(title, style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp))
        if (subtitle != null) {
            Text(
                subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
internal fun GameActionsSheet(
    game: LibraryGame,
    onDismiss: () -> Unit,
    onOpenGame: () -> Unit,
    onToggleFavorite: () -> Unit,
    onAddToCollection: () -> Unit,
    onShare: () -> Unit,
    onRemove: () -> Unit,
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            GameCover(url = game.game.coverUrl, width = 44.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    game.game.title,
                    style = MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(gameMeta(game), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            }
        }
        HydraDivider(Modifier.padding(horizontal = 16.dp).padding(bottom = 8.dp), color = HydraColors.Border)

        SheetActionItem(
            icon = HydraIcons.ExternalLink,
            label = stringResource(R.string.library_action_open),
            onClick = { dismiss(onOpenGame) },
        )
        SheetActionItem(
            icon = if (game.isFavorite) HydraIcons.HeartFilled else HydraIcons.Heart,
            label = stringResource(
                if (game.isFavorite) R.string.library_action_favorite_remove else R.string.library_action_favorite_add,
            ),
            onClick = { dismiss(onToggleFavorite) },
        )
        SheetActionItem(
            icon = HydraIcons.Folder,
            label = stringResource(R.string.library_action_add_to_collection),
            onClick = { dismiss(onAddToCollection) },
            trailing = {
                Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
            },
        )
        if (game.achievementsTotal > 0) {
            SheetActionItem(
                icon = HydraIcons.Trophy,
                label = stringResource(R.string.library_action_achievements),
                onClick = { dismiss(onOpenGame) },
                trailing = {
                    Text(
                        "${game.achievementsUnlocked}/${game.achievementsTotal}",
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                    )
                },
            )
        }
        SheetActionItem(
            icon = HydraIcons.Share,
            label = stringResource(R.string.library_action_share),
            onClick = { dismiss(onShare) },
        )
        HydraDivider(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), color = HydraColors.Border)
        SheetActionItem(
            icon = HydraIcons.Trash,
            label = stringResource(R.string.library_action_remove),
            onClick = { dismiss(onRemove) },
            destructive = true,
        )
    }
}

@Composable
private fun gameMeta(game: LibraryGame): String {
    val lastPlayed = game.lastPlayedAt
    return if (game.playtimeMinutes == 0 && lastPlayed == null) {
        stringResource(R.string.library_not_played)
    } else {
        val played = stringResource(R.string.library_played, formatPlaytime(game.playtimeMinutes))
        if (lastPlayed == null) {
            played
        } else {
            val last = stringResource(R.string.library_last_played, formatRelativeTime(lastPlayed).lowercase())
            stringResource(R.string.library_meta_separator, played, last)
        }
    }
}

@Composable
internal fun AddToCollectionSheet(
    game: LibraryGame,
    collections: List<GameCollection>,
    onDismiss: () -> Unit,
    onToggleFavorite: () -> Unit,
    onToggleCollection: (collectionId: String) -> Unit,
    onNewCollection: () -> Unit,
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        SheetTitle(stringResource(R.string.library_action_add_to_collection), subtitle = game.game.title)
        Column(Modifier.verticalScroll(rememberScrollState())) {
            CheckRow(
                label = stringResource(R.string.library_favorites),
                checked = game.isFavorite,
                onToggle = onToggleFavorite,
            )
            collections.forEach { collection ->
                CheckRow(
                    label = collection.name,
                    checked = collection.id in game.collectionIds,
                    onToggle = { onToggleCollection(collection.id) },
                )
            }
            SheetActionItem(
                icon = HydraIcons.Plus,
                label = stringResource(R.string.library_new_collection),
                onClick = { dismiss(onNewCollection) },
            )
        }
        HydraButton(
            text = stringResource(R.string.library_done),
            onClick = { dismiss {} },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        )
    }
}

@Composable
private fun CheckRow(label: String, checked: Boolean, onToggle: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .toggleable(value = checked, role = Role.Checkbox, onValueChange = { onToggle() })
            .padding(horizontal = 20.dp),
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
        Text(label, style = MaterialTheme.typography.bodyMedium)
    }
}

@Composable
internal fun CollectionsSheet(
    games: List<LibraryGame>,
    collections: List<GameCollection>,
    selected: CollectionFilter,
    onSelect: (CollectionFilter) -> Unit,
    onCreate: () -> Unit,
    onDismiss: () -> Unit,
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        SheetTitle(stringResource(R.string.library_collections))
        Column(Modifier.verticalScroll(rememberScrollState())) {
            FilterRow(
                icon = HydraIcons.Library,
                label = stringResource(R.string.library_all_games),
                count = games.size,
                selected = selected == CollectionFilter.All,
                onClick = { dismiss { onSelect(CollectionFilter.All) } },
            )
            FilterRow(
                icon = HydraIcons.Heart,
                label = stringResource(R.string.library_favorites),
                count = games.count { it.isFavorite },
                selected = selected == CollectionFilter.Favorites,
                onClick = { dismiss { onSelect(CollectionFilter.Favorites) } },
            )
            if (collections.isNotEmpty()) {
                Overline(
                    stringResource(R.string.library_your_collections),
                    Modifier.padding(start = 28.dp, top = 16.dp, bottom = 8.dp),
                )
            }
            collections.forEach { collection ->
                val filter = CollectionFilter.Custom(collection.id, collection.name)
                FilterRow(
                    icon = HydraIcons.Folder,
                    label = collection.name,
                    count = games.count { collection.id in it.collectionIds },
                    selected = selected == filter,
                    onClick = { dismiss { onSelect(filter) } },
                )
            }
            Text(
                stringResource(R.string.library_collections_hint),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                modifier = Modifier.padding(horizontal = 28.dp, vertical = 12.dp),
            )
        }
        HydraButton(
            text = stringResource(R.string.library_create_collection),
            onClick = { dismiss(onCreate) },
            style = HydraButtonStyle.Outline,
            leadingIcon = HydraIcons.Plus,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
        )
    }
}

@Composable
private fun FilterRow(
    icon: ImageVector,
    label: String,
    count: Int?,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .padding(horizontal = 16.dp, vertical = 1.dp)
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clip(shape)
            .background(if (selected) HydraColors.SurfaceHigh else Color.Transparent)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
        Text(label, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
        if (count != null) {
            Text(count.toString(), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
        }
        if (selected) {
            Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
internal fun SortSheet(
    selected: LibrarySort,
    onSelect: (LibrarySort) -> Unit,
    onDismiss: () -> Unit,
) {
    LibrarySheetHost(onDismiss = onDismiss) { dismiss ->
        SheetTitle(stringResource(R.string.library_sort_by))
        LibrarySort.entries.forEach { sort ->
            FilterRow(
                icon = HydraIcons.Sort,
                label = sort.label,
                count = null,
                selected = sort == selected,
                onClick = { dismiss { onSelect(sort) } },
            )
        }
    }
}

@Composable
internal fun RemoveGameDialog(
    title: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        icon = { Icon(HydraIcons.Trash, contentDescription = null) },
        title = { Text(stringResource(R.string.library_remove_title)) },
        text = { Text(stringResource(R.string.library_remove_message, title)) },
        confirmButton = {
            TextButton(onClick = onConfirm) {
                Text(stringResource(R.string.library_remove_confirm), color = HydraColors.ErrorText)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.library_cancel), color = HydraColors.Muted)
            }
        },
        containerColor = HydraColors.SurfaceHigh,
        iconContentColor = HydraColors.ErrorText,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
    )
}

@Composable
internal fun NewCollectionDialog(
    onCreate: (name: String) -> Unit,
    onDismiss: () -> Unit,
) {
    var name by rememberSaveable { mutableStateOf("") }
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { focusRequester.requestFocus() }
    val canCreate = name.isNotBlank()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.library_new_collection)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(stringResource(R.string.library_new_collection_description))
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        stringResource(R.string.library_collection_name),
                        style = MaterialTheme.typography.bodySmall,
                        fontWeight = FontWeight.SemiBold,
                        color = HydraColors.Body,
                    )
                    CollectionNameField(
                        value = name,
                        onValueChange = { name = it.take(40) },
                        placeholder = stringResource(R.string.library_collection_name_placeholder),
                        onDone = { if (canCreate) onCreate(name) },
                        modifier = Modifier.focusRequester(focusRequester),
                    )
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onCreate(name) }, enabled = canCreate) {
                Text(
                    stringResource(R.string.library_create),
                    color = if (canCreate) HydraColors.Muted else HydraColors.Disabled,
                )
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.library_cancel), color = HydraColors.Body)
            }
        },
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
    )
}

/** Hydra text field (desktop components/text-field) sized for dialogs. */
@Composable
private fun CollectionNameField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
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
                    .border(1.dp, HydraColors.BorderStrong, shape)
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (value.isEmpty()) {
                    Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                }
                inner()
            }
        },
    )
}
