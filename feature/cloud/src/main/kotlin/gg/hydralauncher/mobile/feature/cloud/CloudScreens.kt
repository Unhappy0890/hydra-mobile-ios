package gg.hydralauncher.mobile.feature.cloud

import android.text.Html
import android.text.format.DateUtils
import android.text.format.Formatter
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.VerticalDivider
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.designsystem.component.CloudLogoTile
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CloudBackup
import gg.hydralauncher.mobile.core.model.CloudGame
import gg.hydralauncher.mobile.core.model.CloudGift
import gg.hydralauncher.mobile.core.model.CloudSnapshot
import gg.hydralauncher.mobile.core.model.CloudSnapshotFile
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.core.model.EmulatorSave
import gg.hydralauncher.mobile.core.model.SnapshotVariant
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalAppCoroutineScope
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import java.text.DateFormat
import java.util.Date
import kotlinx.coroutines.launch

private val CardShape = RoundedCornerShape(8.dp)
private const val DATE_FLAGS = DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_ABBREV_MONTH

@Composable
private fun bytes(value: Long): String = Formatter.formatShortFileSize(LocalContext.current, value)

@Composable
private fun dateTime(millis: Long): String = DateUtils.formatDateTime(LocalContext.current, millis, DATE_FLAGS)

@Composable
private fun BackTopBar(title: String, subtitle: String?, onBack: () -> Unit) {
    HydraTopAppBar(
        title = title,
        subtitle = subtitle,
        navigationIcon = {
            HydraIconButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.cloud_back),
                onClick = onBack,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                iconSize = 22.dp,
                tint = HydraColors.Muted,
            )
        },
    )
}

@Composable
private fun SectionTitle(title: String, count: String? = null, modifier: Modifier = Modifier) {
    Row(modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.semantics { heading() })
        if (count != null) {
            Text(
                count,
                style = MaterialTheme.typography.labelMedium,
                color = HydraColors.Body,
                modifier = Modifier
                    .clip(RoundedCornerShape(50))
                    .background(HydraColors.Border)
                    .padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }
    }
}

@Composable
private fun MetaLine(icon: ImageVector, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(14.dp))
        Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun PcNote(modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(HintFill)
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(HydraIcons.Monitor, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.cloud_pc_note), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
    }
}

private val HintFill = Color(0x0AFFFFFF)

@Composable
private fun subscriptionLine(subscription: CloudSubscription?): String? {
    subscription ?: return null
    val date = DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(subscription.expiresAt))
    return when {
        subscription.renewing -> stringResource(R.string.cloud_renews_on, date)
        subscription.active -> stringResource(R.string.cloud_active_until, date)
        else -> stringResource(R.string.cloud_expired_on, date)
    }
}

@Composable
private fun NotActive() {
    EmptyState(
        icon = HydraIcons.Cloud,
        title = stringResource(R.string.cloud_inactive_title),
        message = stringResource(R.string.cloud_inactive_message),
    )
}

@Composable
private fun LoadFailed(onRetry: () -> Unit, title: String = stringResource(R.string.cloud_error_title)) {
    EmptyState(
        icon = HydraIcons.Cloud,
        title = title,
        message = stringResource(R.string.cloud_error_message),
        action = { HydraButton(text = stringResource(R.string.cloud_retry), onClick = onRetry, style = HydraButtonStyle.Outline, height = 40.dp) },
    )
}

@Composable
internal fun CloudSavesScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String, title: String, recompilationSlug: String?) -> Unit,
    viewModel: CloudSavesViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.refreshFailures.collect { snackbar.showSnackbar(resources.getString(R.string.cloud_error_title)) }
    }
    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        BackTopBar(stringResource(R.string.cloud_saves_title), null, onBack)
        when {
            !state.active -> NotActive()
            else -> when (val games = state.games) {
                CloudLoad.Loading -> Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    repeat(4) { Box(Modifier.fillMaxWidth().height(92.dp).clip(CardShape).background(HydraColors.SurfaceLow)) }
                }
                CloudLoad.Failed -> LoadFailed(viewModel::refresh)
                is CloudLoad.Ready -> HydraPullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = viewModel::pullToRefresh,
                    modifier = Modifier.fillMaxSize(),
                ) {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        item(key = "summary") { CloudSummary(games.value, state.subscription) }
                        item(key = "pc-note") { PcNote() }
                        item(key = "title") { SectionTitle(stringResource(R.string.cloud_your_games), games.value.size.toString(), Modifier.padding(top = 12.dp)) }
                        if (games.value.isEmpty()) {
                            item(key = "empty") {
                                EmptyState(
                                    icon = HydraIcons.Cloud,
                                    title = stringResource(R.string.cloud_empty_title),
                                    message = stringResource(R.string.cloud_empty_message),
                                )
                            }
                        }
                        items(games.value, key = { it.gameId + (it.recompilationSlug ?: "") }) { game ->
                            CloudGameCard(game, onClick = { onGameClick(game.gameId, game.title, game.recompilationSlug) })
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CloudSummary(games: List<CloudGame>, subscription: CloudSubscription?) {
    val total = games.sumOf { (it.snapshot?.sizeBytes ?: 0L) + (it.backups?.sizeBytes ?: 0L) }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, CardShape),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 66.dp).padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(width = 22.dp, height = 20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Text(stringResource(R.string.cloud_hydra_cloud), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
                subscriptionLine(subscription)?.let { line ->
                    Text(line, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                }
            }
        }
        HydraDivider(Modifier.padding(horizontal = 14.dp), color = HydraColors.Border)
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(top = 12.dp, bottom = 14.dp)) {
            SummaryStat(
                value = games.size.toString(),
                label = pluralStringResource(R.plurals.cloud_games_with_saves, games.size),
                modifier = Modifier.weight(1f).padding(start = 14.dp),
            )
            VerticalDivider(color = HydraColors.Border)
            SummaryStat(
                value = bytes(total),
                label = stringResource(R.string.cloud_in_the_cloud),
                modifier = Modifier.weight(1f).padding(start = 16.dp),
            )
        }
    }
}

@Composable
private fun SummaryStat(value: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(1.dp)) {
        Text(value, style = MaterialTheme.typography.titleLarge.copy(fontSize = 18.sp), fontWeight = FontWeight.SemiBold)
        Text(label, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
    }
}

@Composable
private fun CloudGameCard(game: CloudGame, onClick: () -> Unit) {
    HydraCard(Modifier.fillMaxWidth(), onClick = onClick, contentPadding = PaddingValues(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            GameIcon(game.iconUrl)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        game.title,
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (game.backups != null) BackupsTag()
                }
                val snapshot = game.snapshot
                val backups = game.backups
                val detail = when {
                    snapshot != null -> listOf(
                        pluralStringResource(R.plurals.cloud_files, snapshot.fileCount, snapshot.fileCount),
                        bytes(snapshot.sizeBytes),
                        dateTime(snapshot.updatedAt),
                    )
                    backups != null -> listOf(
                        stringResource(R.string.cloud_backups_count, backups.count, CloudRepository.BACKUPS_PER_GAME),
                        bytes(backups.sizeBytes),
                    )
                    else -> emptyList()
                }
                Text(detail.joinToString(" • "), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body, maxLines = 1, overflow = TextOverflow.Ellipsis)
                snapshot?.hostname?.let { MetaLine(HydraIcons.Monitor, it) }
            }
            Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun GameIcon(url: String?) {
    Box(
        Modifier.size(48.dp).clip(RoundedCornerShape(6.dp)).background(HydraColors.SurfaceHighest),
        contentAlignment = Alignment.Center,
    ) {
        Icon(HydraIcons.Gamepad, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(22.dp))
        if (url != null) {
            NetworkImage(url = url, contentDescription = null, modifier = Modifier.matchParentSize(), placeholderColor = Color.Transparent)
        }
    }
}

@Composable
private fun BackupsTag() {
    Text(
        stringResource(R.string.cloud_backups_tag),
        style = MaterialTheme.typography.labelSmall,
        color = HydraColors.Muted,
        modifier = Modifier
            .clip(RoundedCornerShape(4.dp))
            .background(Brush.horizontalGradient(listOf(HydraColors.BrandBlue, HydraColors.BrandTeal)))
            .padding(horizontal = 6.dp, vertical = 1.dp),
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun GameCloudScreen(
    onBack: () -> Unit,
    viewModel: GameCloudViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event -> snackbar.showSnackbar(resources.getString(event.message)) }
    }
    var confirmDeleteSnapshot by rememberSaveable { mutableStateOf(false) }
    var optionsForId by rememberSaveable { mutableStateOf<String?>(null) }
    var renamingId by rememberSaveable { mutableStateOf<String?>(null) }
    var deletingId by rememberSaveable { mutableStateOf<String?>(null) }
    val loadedBackups = (state.backups as? CloudLoad.Ready)?.value.orEmpty()
    var saveOptionsId by rememberSaveable { mutableStateOf<String?>(null) }
    var saveRenamingId by rememberSaveable { mutableStateOf<String?>(null) }
    var saveDeletingId by rememberSaveable { mutableStateOf<String?>(null) }
    val loadedSaves = (state.emulatorSaves as? CloudLoad.Ready)?.value.orEmpty()

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        BackTopBar(state.title, stringResource(R.string.cloud_hydra_cloud), onBack)
        if (!state.active) {
            NotActive()
            return@Column
        }
        HydraPullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = viewModel::pullToRefresh,
            modifier = Modifier.fillMaxSize(),
        ) {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                (state.games as? CloudLoad.Ready)?.let { games ->
                    item(key = "summary") { CloudSummary(games.value, state.subscription) }
                }
                item(key = "snapshot-title") {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        SectionTitle(stringResource(R.string.cloud_saves_section), modifier = Modifier.weight(1f))
                        (state.snapshot as? CloudLoad.Ready)?.let { snapshot ->
                            SnapshotStatusPill(synced = snapshot.value != null)
                        }
                    }
                }
                item(key = "snapshot") {
                    when (val snapshot = state.snapshot) {
                        CloudLoad.Loading -> Box(Modifier.fillMaxWidth().height(120.dp).clip(CardShape).background(HydraColors.SurfaceLow))
                        CloudLoad.Failed -> LoadFailed(viewModel::refresh)
                        is CloudLoad.Ready -> SnapshotCard(
                            snapshot = snapshot.value,
                            gameTitle = state.title,
                            busy = state.busy,
                            onDelete = { confirmDeleteSnapshot = true },
                            onViewFiles = { snapshot.value?.let { viewModel.showFiles(it.id) } },
                        )
                    }
                }
                val backups = state.backups
                if (state.showsBackups && !(backups is CloudLoad.Ready && backups.value.isEmpty())) {
                    item(key = "backups-title") {
                        Column(Modifier.padding(top = 12.dp)) {
                            SectionTitle(
                                stringResource(R.string.cloud_backups_section),
                                (backups as? CloudLoad.Ready)?.let { "${it.value.size} / ${CloudRepository.BACKUPS_PER_GAME}" },
                            )
                            Text(stringResource(R.string.cloud_backups_description), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                        }
                    }
                    when (backups) {
                        CloudLoad.Loading -> item(key = "backups-loading") {
                            Box(Modifier.fillMaxWidth().height(112.dp).clip(CardShape).background(HydraColors.SurfaceLow))
                        }
                        CloudLoad.Failed -> item(key = "backups-failed") { LoadFailed(viewModel::refresh) }
                        is CloudLoad.Ready -> items(backups.value, key = { it.id }) { backup ->
                            BackupCard(backup, enabled = !state.busy, onOptions = { optionsForId = backup.id })
                        }
                    }
                }
                val saves = state.emulatorSaves
                if (!(saves is CloudLoad.Ready && saves.value.isEmpty())) {
                    item(key = "emulator-title") {
                        Column(Modifier.padding(top = 12.dp)) {
                            SectionTitle(stringResource(R.string.cloud_emulator_saves_section), (saves as? CloudLoad.Ready)?.value?.size?.toString())
                            Text(stringResource(R.string.cloud_emulator_saves_description), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                        }
                    }
                    when (saves) {
                        CloudLoad.Loading -> item(key = "emulator-loading") {
                            Box(Modifier.fillMaxWidth().height(96.dp).clip(CardShape).background(HydraColors.SurfaceLow))
                        }
                        CloudLoad.Failed -> item(key = "emulator-failed") { LoadFailed(viewModel::refresh) }
                        is CloudLoad.Ready -> items(saves.value, key = { "emulator-${it.id}" }) { save ->
                            EmulatorSaveCard(save, enabled = !state.busy, onOptions = { saveOptionsId = save.id })
                        }
                    }
                }
            }
        }
    }

    if (confirmDeleteSnapshot) {
        CloudConfirmDialog(
            title = stringResource(R.string.cloud_delete_snapshot_title),
            text = stringResource(R.string.cloud_delete_snapshot_message),
            confirm = stringResource(R.string.cloud_delete),
            onConfirm = {
                confirmDeleteSnapshot = false
                viewModel.deleteSnapshot()
            },
            onDismiss = { confirmDeleteSnapshot = false },
        )
    }
    state.files?.let { files ->
        SnapshotFilesSheet(files, onRetry = { (state.snapshot as? CloudLoad.Ready)?.value?.let { viewModel.showFiles(it.id) } }, onDismiss = viewModel::hideFiles)
    }
    loadedSaves.find { it.id == saveOptionsId }?.let { save ->
        HydraBottomSheet(onDismissRequest = { saveOptionsId = null }) {
            Column(Modifier.navigationBarsPadding().padding(bottom = 8.dp)) {
                SheetActionItem(
                    icon = HydraIcons.Pencil,
                    label = stringResource(R.string.cloud_emulator_save_rename),
                    onClick = {
                        saveOptionsId = null
                        saveRenamingId = save.id
                    },
                )
                SheetActionItem(
                    icon = HydraIcons.Trash,
                    label = stringResource(R.string.cloud_delete),
                    destructive = true,
                    onClick = {
                        saveOptionsId = null
                        saveDeletingId = save.id
                    },
                )
            }
        }
    }
    loadedSaves.find { it.id == saveRenamingId }?.let { save ->
        RenameSheet(
            initial = save.label ?: save.fileName.orEmpty(),
            onDismiss = { saveRenamingId = null },
            onSave = { label ->
                saveRenamingId = null
                viewModel.renameEmulatorSave(save, label)
            },
            title = stringResource(R.string.cloud_emulator_save_rename),
            message = stringResource(R.string.cloud_emulator_save_rename_message),
        )
    }
    loadedSaves.find { it.id == saveDeletingId }?.let { save ->
        CloudConfirmDialog(
            title = stringResource(R.string.cloud_emulator_save_delete_title),
            text = stringResource(R.string.cloud_emulator_save_delete_message, save.name),
            confirm = stringResource(R.string.cloud_delete),
            onConfirm = {
                saveDeletingId = null
                viewModel.deleteEmulatorSave(save)
            },
            onDismiss = { saveDeletingId = null },
        )
    }
    loadedBackups.find { it.id == optionsForId }?.let { backup ->
        HydraBottomSheet(onDismissRequest = { optionsForId = null }) {
            Column(Modifier.navigationBarsPadding().padding(bottom = 8.dp)) {
                SheetActionItem(
                    icon = HydraIcons.Pin,
                    label = stringResource(if (backup.isPinned) R.string.cloud_unpin else R.string.cloud_pin),
                    onClick = {
                        optionsForId = null
                        viewModel.setPinned(backup, !backup.isPinned)
                    },
                )
                SheetActionItem(
                    icon = HydraIcons.Pencil,
                    label = stringResource(R.string.cloud_rename),
                    onClick = {
                        optionsForId = null
                        renamingId = backup.id
                    },
                )
                if (!backup.isPinned) {
                    SheetActionItem(
                        icon = HydraIcons.Trash,
                        label = stringResource(R.string.cloud_delete),
                        destructive = true,
                        onClick = {
                            optionsForId = null
                            deletingId = backup.id
                        },
                    )
                }
            }
        }
    }
    loadedBackups.find { it.id == renamingId }?.let { backup ->
        RenameSheet(
            initial = backup.label.orEmpty(),
            onDismiss = { renamingId = null },
            onSave = { label ->
                renamingId = null
                viewModel.rename(backup, label)
            },
        )
    }
    loadedBackups.find { it.id == deletingId }?.let { backup ->
        CloudConfirmDialog(
            title = stringResource(R.string.cloud_delete_backup_title),
            text = stringResource(R.string.cloud_delete_backup_message),
            confirm = stringResource(R.string.cloud_delete),
            onConfirm = {
                deletingId = null
                viewModel.delete(backup)
            },
            onDismiss = { deletingId = null },
        )
    }
}

@Composable
private fun SnapshotStatusPill(synced: Boolean) {
    val shape = RoundedCornerShape(50)
    Text(
        stringResource(if (synced) R.string.cloud_status_synced else R.string.cloud_status_not_created),
        style = MaterialTheme.typography.labelSmall,
        color = if (synced) HydraColors.SuccessText else HydraColors.Body,
        maxLines = 1,
        modifier = Modifier
            .clip(shape)
            .background(if (synced) HydraColors.SuccessText.copy(alpha = 0.12f) else HydraColors.Divider)
            .border(1.dp, if (synced) HydraColors.SuccessText.copy(alpha = 0.35f) else HydraColors.BorderStrong, shape)
            .padding(horizontal = 10.dp, vertical = 3.dp),
    )
}

@Composable
private fun CardPcNote() {
    HydraDivider(color = HydraColors.Divider)
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(HydraIcons.Monitor, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.cloud_pc_note), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
    }
}

@Composable
private fun SnapshotCard(snapshot: CloudSnapshot?, gameTitle: String, busy: Boolean, onDelete: () -> Unit, onViewFiles: () -> Unit) {
    if (snapshot == null) {
        HydraCard(Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 14.dp),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Box(
                    Modifier.size(44.dp).clip(RoundedCornerShape(8.dp)).background(HydraColors.Border),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(HydraIcons.CloudOff, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
                }
                Column(Modifier.weight(1f).padding(top = 1.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        stringResource(R.string.cloud_no_snapshot_named, gameTitle),
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(stringResource(R.string.cloud_no_snapshot_message), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
                }
            }
            CardPcNote()
        }
        return
    }
    HydraCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp)) {
            SnapshotDetails(snapshot, busy, onDelete, onViewFiles)
        }
        CardPcNote()
    }
}

@Composable
private fun SnapshotDetails(snapshot: CloudSnapshot, busy: Boolean, onDelete: () -> Unit, onViewFiles: () -> Unit) {
    Column {
        Text(stringResource(R.string.cloud_active_snapshot), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
        Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            MetaLine(HydraIcons.Clock, dateTime(snapshot.updatedAt))
            MetaLine(HydraIcons.Folder, pluralStringResource(R.plurals.cloud_files, snapshot.fileCount, snapshot.fileCount) + " · " + bytes(snapshot.sizeBytes))
        }
        HydraButton(
            text = stringResource(R.string.cloud_view_files),
            onClick = onViewFiles,
            style = HydraButtonStyle.Outline,
            leadingIcon = HydraIcons.Folder,
            height = 44.dp,
            modifier = Modifier.fillMaxWidth().padding(top = 16.dp),
        )
        HydraButton(
            text = stringResource(R.string.cloud_delete_snapshot),
            onClick = onDelete,
            style = HydraButtonStyle.Danger,
            leadingIcon = HydraIcons.Trash,
            enabled = !busy,
            height = 44.dp,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
        )
    }
}

@Composable
private fun EmulatorSaveCard(save: EmulatorSave, enabled: Boolean, onOptions: () -> Unit) {
    HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 4.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f).padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        save.name,
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    save.sizeBytes?.let { Text(bytes(it), style = MaterialTheme.typography.labelSmall, color = HydraColors.Secondary) }
                }
                save.fileName?.takeIf { it != save.name }?.let { MetaLine(HydraIcons.Folder, it) }
                save.hostname?.let { MetaLine(HydraIcons.Monitor, it) }
                save.modifiedAt?.let { MetaLine(HydraIcons.Clock, dateTime(it)) }
            }
            HydraIconButton(
                icon = HydraIcons.MoreVertical,
                contentDescription = stringResource(R.string.cloud_emulator_save_options),
                onClick = onOptions,
                style = HydraIconButtonStyle.Plain,
                size = 44.dp,
                enabled = enabled,
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SnapshotFilesSheet(files: CloudLoad<List<CloudSnapshotFile>>, onRetry: () -> Unit, onDismiss: () -> Unit) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.navigationBarsPadding().padding(bottom = 16.dp)) {
            Text(
                stringResource(R.string.cloud_snapshot_files_title),
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.padding(horizontal = 24.dp),
            )
            when (files) {
                CloudLoad.Loading -> Box(Modifier.fillMaxWidth().height(160.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                }
                CloudLoad.Failed -> LoadFailed(onRetry, stringResource(R.string.cloud_snapshot_files_failed))
                is CloudLoad.Ready -> {
                    val roots = files.value.groupBy { it.variant to it.rawPath }
                    Text(
                        pluralStringResource(R.plurals.cloud_files, files.value.size, files.value.size) + " · " + bytes(files.value.sumOf { it.sizeBytes }),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                        modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 4.dp, bottom = 8.dp),
                    )
                    LazyColumn(Modifier.fillMaxWidth().heightIn(max = 520.dp)) {
                        roots.forEach { (root, rootFiles) ->
                            item(key = "root-${root.first}-${root.second}") {
                                Text(
                                    variantLabel(root.first) + " · " + root.second,
                                    style = MaterialTheme.typography.labelLarge,
                                    color = HydraColors.Muted,
                                    modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 12.dp, bottom = 4.dp),
                                )
                            }
                            items(rootFiles.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.relativePath }), key = { "file-${root.first}-${root.second}-${it.relativePath}" }) { file ->
                                Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 6.dp)) {
                                    Text(file.relativePath, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body)
                                    Text(
                                        listOfNotNull(bytes(file.sizeBytes), file.modifiedAt?.let { dateTime(it) }).joinToString(" · "),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = HydraColors.Secondary,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun variantLabel(variant: SnapshotVariant): String = when (variant) {
    SnapshotVariant.Default -> stringResource(R.string.cloud_variant_default)
    is SnapshotVariant.SteamAccount -> stringResource(R.string.cloud_variant_steam, variant.lastDigits)
    is SnapshotVariant.Profile -> stringResource(R.string.cloud_variant_profile, variant.lastDigits)
}

@Composable
private fun BackupCard(backup: CloudBackup, enabled: Boolean, onOptions: () -> Unit) {
    HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 4.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f).padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (backup.isPinned) Icon(HydraIcons.Pin, contentDescription = stringResource(R.string.cloud_pinned), tint = HydraColors.Body, modifier = Modifier.size(14.dp))
                    Text(
                        backup.label ?: stringResource(R.string.cloud_backup_from, DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(backup.createdAt))),
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Text(bytes(backup.sizeBytes), style = MaterialTheme.typography.labelSmall, color = HydraColors.Secondary)
                }
                backup.hostname?.let { MetaLine(HydraIcons.Monitor, it) }
                MetaLine(HydraIcons.Clock, dateTime(backup.createdAt))
            }
            HydraIconButton(
                icon = HydraIcons.MoreVertical,
                contentDescription = stringResource(R.string.cloud_backup_options),
                onClick = onOptions,
                style = HydraIconButtonStyle.Plain,
                size = 44.dp,
                enabled = enabled,
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RenameSheet(
    initial: String,
    onDismiss: () -> Unit,
    onSave: (String) -> Unit,
    title: String = stringResource(R.string.cloud_rename_title),
    message: String = stringResource(R.string.cloud_rename_message),
) {
    var name by rememberSaveable { mutableStateOf(initial) }
    val shape = RoundedCornerShape(8.dp)
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier.padding(horizontal = 24.dp).navigationBarsPadding().imePadding().padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(title, style = MaterialTheme.typography.titleLarge)
                Text(message, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            }
            val placeholder = stringResource(R.string.cloud_rename_placeholder)
            BasicTextField(
                value = name,
                onValueChange = { name = it.take(CloudRepository.BACKUP_LABEL_MAX) },
                singleLine = true,
                textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
                cursorBrush = SolidColor(HydraColors.Muted),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                modifier = Modifier.fillMaxWidth(),
                decorationBox = { inner ->
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .background(HydraColors.Background, shape)
                            .border(1.dp, HydraColors.BorderStrong, shape)
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                    ) {
                        if (name.isEmpty()) Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                        inner()
                    }
                },
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                HydraButton(text = stringResource(R.string.cloud_cancel), onClick = onDismiss, style = HydraButtonStyle.Outline, modifier = Modifier.weight(1f))
                HydraButton(
                    text = stringResource(R.string.cloud_save),
                    onClick = { onSave(name) },
                    enabled = name.isNotBlank() && name.trim() != initial,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
private fun CloudConfirmDialog(title: String, text: String, confirm: String, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = { TextButton(onClick = onConfirm) { Text(confirm, color = HydraColors.ErrorText) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cloud_cancel), color = HydraColors.Muted) } },
    )
}

private val GameCloudEvent.message: Int
    get() = when (this) {
        GameCloudEvent.SnapshotDeleted -> R.string.cloud_snapshot_deleted
        GameCloudEvent.SnapshotDeleteFailed -> R.string.cloud_snapshot_delete_failed
        GameCloudEvent.BackupRenamed -> R.string.cloud_backup_renamed
        GameCloudEvent.BackupPinned -> R.string.cloud_backup_pinned
        GameCloudEvent.BackupUnpinned -> R.string.cloud_backup_unpinned
        GameCloudEvent.BackupDeleted -> R.string.cloud_backup_deleted
        GameCloudEvent.EmulatorSaveRenamed -> R.string.cloud_emulator_save_renamed
        GameCloudEvent.EmulatorSaveDeleted -> R.string.cloud_emulator_save_deleted
        GameCloudEvent.PinLimitReached -> R.string.cloud_pin_limit
        GameCloudEvent.PinnedCannotBeDeleted -> R.string.cloud_pinned_undeletable
        GameCloudEvent.ActionFailed -> R.string.cloud_action_failed
        GameCloudEvent.RefreshFailed -> R.string.cloud_error_title
    }

@Composable
internal fun CloudGiftScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    viewModel: CloudGiftViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    val appScope = LocalAppCoroutineScope.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            when (event) {
                CloudGiftEvent.Accepted -> {
                    appScope.launch { snackbar.showSnackbar(resources.getString(R.string.cloud_gift_accepted)) }
                    onBack()
                }
                CloudGiftEvent.AcceptFailed -> snackbar.showSnackbar(resources.getString(R.string.cloud_gift_accept_failed))
            }
        }
    }
    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        BackTopBar(stringResource(R.string.cloud_hydra_cloud), null, onBack)
        when (val gift = state.gift) {
            CloudLoad.Loading -> GiftPlaceholder()
            CloudLoad.Failed -> LoadFailed(viewModel::load, stringResource(R.string.cloud_gift_error_title))
            is CloudLoad.Ready -> GiftContent(
                gift = gift.value,
                accepting = state.accepting,
                onAccept = viewModel::accept,
                onLater = onBack,
                onProfileClick = onProfileClick,
            )
        }
    }
}

@Composable
private fun GiftContent(
    gift: CloudGift,
    accepting: Boolean,
    onAccept: () -> Unit,
    onLater: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        GiftColumn(gift, accepting, onAccept, onLater, onProfileClick, Modifier.heightIn(min = maxHeight).verticalScroll(rememberScrollState()))
    }
}

@Composable
private fun GiftPlaceholder() {
    Column(
        modifier = Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
    ) {
        Box(Modifier.size(96.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        Box(Modifier.fillMaxWidth(0.7f).height(28.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        Box(Modifier.fillMaxWidth().height(96.dp).clip(CardShape).background(HydraColors.SurfaceLow))
        Box(Modifier.fillMaxWidth().height(48.dp).clip(CardShape).background(HydraColors.SurfaceLow))
    }
}

@Composable
internal fun GiftColumn(
    gift: CloudGift,
    accepting: Boolean,
    onAccept: () -> Unit,
    onLater: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    modifier: Modifier,
) {
    Column(
        modifier = modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
    ) {
        CloudLogoTile(subscribed = true, size = 96.dp)
        Text(
            pluralStringResource(R.plurals.cloud_gift_title, gift.months, gift.months),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
        )
        gift.messageHtml?.let { html ->
            HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
                Text(
                    "“" + remember(html) { Html.fromHtml(html, Html.FROM_HTML_MODE_COMPACT).toString().trim() } + "”",
                    style = MaterialTheme.typography.bodyMedium,
                    color = HydraColors.Body,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
        gift.buyer?.let { buyer ->
            Row(
                modifier = Modifier.clip(CardShape).padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                UserAvatar(user = buyer, size = 40.dp, modifier = Modifier.clip(RoundedCornerShape(4.dp)))
                TextButton(onClick = { onProfileClick(buyer) }) {
                    Text(buyer.displayName, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold, color = HydraColors.Body)
                }
            }
        }
        if (gift.pendingAcceptance) {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                HydraButton(
                    text = stringResource(R.string.cloud_gift_accept),
                    onClick = onAccept,
                    enabled = !accepting,
                    modifier = Modifier.fillMaxWidth(),
                )
                HydraButton(
                    text = stringResource(R.string.cloud_gift_later),
                    onClick = onLater,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        } else {
            Text(
                stringResource(R.string.cloud_gift_resolved),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Secondary,
                textAlign = TextAlign.Center,
            )
        }
    }
}
