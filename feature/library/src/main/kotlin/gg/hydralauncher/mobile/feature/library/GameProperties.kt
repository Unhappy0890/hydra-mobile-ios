package gg.hydralauncher.mobile.feature.library

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.component.StatusBadge
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ArtworkKind
import gg.hydralauncher.mobile.core.model.ArtworkOption
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.hasClassicCover
import gg.hydralauncher.mobile.core.ui.libraryPlaytime
import gg.hydralauncher.mobile.core.ui.rememberLaunchGuard
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun GamePropertiesPage(
    game: LibraryGame,
    onBack: () -> Unit,
    onRemove: () -> Unit,
    onResetAchievements: () -> Unit,
    onUpdatePlaytime: () -> Unit,
    onResetPlaytime: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: GamePropertiesViewModel = hiltViewModel(key = "properties:${game.game.id}"),
) {
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    BackHandler(onBack = onBack)
    LaunchedEffect(viewModel) {
        viewModel.messages.collect { snackbar.showSnackbar(resources.getString(it.text)) }
    }

    Column(modifier.fillMaxSize().background(HydraColors.Background).pointerInput(Unit) {}.statusBarsPadding()) {
        Row(
            modifier = Modifier.fillMaxWidth().height(64.dp).padding(start = 4.dp, end = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            HydraIconButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.library_back),
                onClick = onBack,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                iconSize = 22.dp,
            )
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.library_action_properties), style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.SemiBold))
                Text(game.game.title, style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary, maxLines = 1)
            }
        }
        HydraDivider(color = HydraColors.Border)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            Column(
                modifier = Modifier
                    .widthIn(max = 720.dp)
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                PropertiesSectionTitle(stringResource(R.string.library_artwork))
                ArtworkSection(game, viewModel)
                Spacer(Modifier.height(4.dp))
                DangerZoneSection(game, onRemove, onResetAchievements, onUpdatePlaytime, onResetPlaytime)
                Spacer(Modifier.navigationBarsPadding())
            }
        }
    }
}

@Composable
private fun PropertiesSectionTitle(title: String, description: String? = null) {
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.semantics { heading() })
        if (description != null) {
            Text(description, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
    }
}

@Composable
private fun ArtworkSection(game: LibraryGame, viewModel: GamePropertiesViewModel) {
    var kind by rememberSaveable { mutableStateOf(ArtworkKind.Cover) }
    var showAll by rememberSaveable(kind) { mutableStateOf(false) }
    val options by viewModel.options.collectAsStateWithLifecycle()
    val canSave by viewModel.canSaveArtwork.collectAsStateWithLifecycle()
    val busy by viewModel.isBusy.collectAsStateWithLifecycle()
    val gameId = game.game.id
    LaunchedEffect(gameId, kind) { viewModel.load(gameId, kind) }

    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val launches = rememberLaunchGuard()
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { uri ->
        launches.release()
        if (uri == null) return@rememberLauncherForActivityResult
        val target = kind
        scope.launch {
            val resolver = context.contentResolver
            val mimeType = resolver.getType(uri) ?: return@launch
            val bytes = withContext(Dispatchers.IO) {
                try {
                    resolver.openInputStream(uri)?.use { it.readBytes() }
                } catch (_: IOException) {
                    null
                } catch (_: SecurityException) {
                    null
                }
            }
            if (bytes == null) viewModel.reportUploadFailed() else viewModel.upload(gameId, target, bytes, mimeType)
        }
    }

    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        ArtworkKind.entries.forEach { each ->
            HydraChip(label = stringResource(each.labelRes()), onClick = { kind = each }, selected = each == kind)
        }
    }

    val custom = game.customArtwork[kind]
    val current = custom ?: game.defaultArtwork[kind]
    val shape = RoundedCornerShape(8.dp)
    val card = Modifier
        .fillMaxWidth()
        .background(HydraColors.SurfaceLow, shape)
        .border(1.dp, HydraColors.Border, shape)
        .padding(14.dp)
    val preview: @Composable (Modifier) -> Unit = { slot ->
        Box(slot, contentAlignment = Alignment.Center) {
            ArtworkPreview(kind, current, game.hasClassicCover)
            if (busy) CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(28.dp))
        }
    }
    val details: @Composable (Modifier, Boolean) -> Unit = { slot, pushButtonsDown ->
        ArtworkDetails(
            kind = kind,
            custom = custom != null,
            canBrowse = canSave && !busy && !launches.busy,
            onBrowse = { launches.launch { picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly)) } },
            onUseDefault = { viewModel.reset(gameId, kind) },
            pushButtonsDown = pushButtonsDown,
            modifier = slot,
        )
    }
    if (kind == ArtworkKind.Hero) {
        Column(card, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            preview(Modifier.fillMaxWidth())
            details(Modifier.fillMaxWidth(), false)
        }
    } else {
        Row(card.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            preview(Modifier.width(PreviewWidth).height(PreviewHeight))
            details(Modifier.weight(1f).fillMaxHeight(), true)
        }
    }
    if (!canSave) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(HydraColors.CloudTint, RoundedCornerShape(8.dp))
                .border(1.dp, HydraColors.CloudBorder.copy(alpha = 0.4f), RoundedCornerShape(8.dp))
                .padding(12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(HydraIcons.Info, contentDescription = null, tint = HydraColors.CloudText, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.library_artwork_cloud_only), style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
        }
    }

    val state = options[kind]
    val loaded = (state as? ArtworkOptionsState.Loaded)?.options.orEmpty()
    val columns = kind.gridColumns
    Row(verticalAlignment = Alignment.CenterVertically) {
        Overline(stringResource(R.string.library_steamgriddb), Modifier.weight(1f))
        HydraIconButton(
            icon = HydraIcons.Sync,
            contentDescription = stringResource(R.string.library_steamgriddb_refresh),
            onClick = { viewModel.load(gameId, kind, refresh = true) },
            style = HydraIconButtonStyle.Plain,
            size = 40.dp,
            iconSize = 18.dp,
        )
        if (loaded.size > columns) {
            HydraTextButton(
                text = stringResource(if (showAll) R.string.library_steamgriddb_show_less else R.string.library_steamgriddb_see_all),
                onClick = { showAll = !showAll },
                trailingIcon = if (showAll) HydraIcons.ChevronUp else HydraIcons.ChevronRight,
            )
        }
    }
    when (state) {
        is ArtworkOptionsState.Loaded -> if (state.options.isEmpty()) {
            Text(stringResource(R.string.library_steamgriddb_no_results), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        } else {
            ArtworkGrid(
                kind = kind,
                options = state.options,
                visible = if (showAll) state.options.size else columns,
                selectedUrl = custom,
                enabled = canSave && !busy,
            ) { option -> viewModel.select(gameId, kind, option) }
        }
        ArtworkOptionsState.Failed -> Text(
            stringResource(R.string.library_steamgriddb_failed),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.ErrorText,
        )
        ArtworkOptionsState.Loading, null -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = HydraColors.Body, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
        }
    }
}

@Composable
private fun ArtworkDetails(
    kind: ArtworkKind,
    custom: Boolean,
    canBrowse: Boolean,
    onBrowse: () -> Unit,
    onUseDefault: () -> Unit,
    pushButtonsDown: Boolean,
    modifier: Modifier = Modifier,
) {
    Column(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(kind.labelRes()), style = MaterialTheme.typography.titleSmall)
            if (custom) {
                StatusBadge(stringResource(R.string.library_artwork_custom), tone = HydraColors.BrandTeal)
            } else {
                StatusBadge(stringResource(R.string.library_artwork_default), tone = HydraColors.Secondary)
            }
        }
        Text(
            stringResource(kind.resolutionRes()),
            style = MaterialTheme.typography.labelSmall,
            color = HydraColors.Secondary,
            modifier = Modifier.padding(top = 4.dp),
        )
        Spacer(if (pushButtonsDown) Modifier.weight(1f).heightIn(min = 12.dp) else Modifier.height(12.dp))
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            HydraButton(
                text = stringResource(R.string.library_artwork_browse),
                onClick = onBrowse,
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.Image,
                enabled = canBrowse,
                height = 44.dp,
                modifier = Modifier.fillMaxWidth(),
            )
            HydraButton(
                text = stringResource(R.string.library_artwork_use_default),
                onClick = onUseDefault,
                style = HydraButtonStyle.Outline,
                enabled = canBrowse && custom,
                height = 44.dp,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

private val PreviewWidth = 98.dp
private val PreviewHeight = 147.dp

@Composable
private fun ArtworkPreview(kind: ArtworkKind, url: String?, classicCover: Boolean) {
    val shape = RoundedCornerShape(if (kind == ArtworkKind.Icon) 16.dp else 4.dp)
    val sized = when (kind) {
        ArtworkKind.Cover -> Modifier.fillMaxSize()
        ArtworkKind.Hero -> Modifier.fillMaxWidth().aspectRatio(1920f / 620f)
        ArtworkKind.Logo -> Modifier.fillMaxWidth().aspectRatio(16f / 9f)
        ArtworkKind.Icon -> Modifier.size(72.dp)
    }
    if (kind == ArtworkKind.Cover && classicCover) {
        GameCover(url = url.orEmpty(), width = PreviewWidth, cornerRadius = 4.dp, classic = true)
        return
    }
    NetworkImage(
        url = url,
        contentDescription = null,
        contentScale = if (kind == ArtworkKind.Logo) ContentScale.Fit else ContentScale.Crop,
        placeholderColor = if (kind == ArtworkKind.Logo) Color.Transparent else HydraColors.SurfaceHigh,
        modifier = sized.clip(shape).border(1.dp, HydraColors.Border, shape),
    )
}

private val ArtworkKind.gridColumns: Int
    get() = when (this) {
        ArtworkKind.Cover -> 3
        ArtworkKind.Hero, ArtworkKind.Logo -> 2
        ArtworkKind.Icon -> 4
    }

@Composable
private fun ArtworkGrid(
    kind: ArtworkKind,
    options: List<ArtworkOption>,
    visible: Int,
    selectedUrl: String?,
    enabled: Boolean,
    onSelect: (ArtworkOption) -> Unit,
) {
    val columns = kind.gridColumns
    val ratio = when (kind) {
        ArtworkKind.Cover -> 2f / 3f
        ArtworkKind.Hero -> 1920f / 620f
        ArtworkKind.Logo -> 16f / 9f
        ArtworkKind.Icon -> 1f
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        options.take(visible).chunked(columns).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                row.forEachIndexed { index, option ->
                    val selected = option.url == selectedUrl
                    val shape = RoundedCornerShape(6.dp)
                    val label = stringResource(R.string.library_artwork_option, options.indexOf(option) + 1)
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .aspectRatio(ratio)
                            .clip(shape)
                            .background(if (kind == ArtworkKind.Logo) HydraColors.SurfaceHigh else HydraColors.SurfaceLow)
                            .border(2.dp, if (selected) HydraColors.Muted else HydraColors.Border, shape)
                            .clickable(enabled = enabled, role = Role.Button) { onSelect(option) }
                            .semantics {
                                contentDescription = label
                                this.selected = selected
                            },
                    ) {
                        NetworkImage(
                            url = option.thumbnailUrl,
                            contentDescription = null,
                            contentScale = if (kind == ArtworkKind.Logo) ContentScale.Fit else ContentScale.Crop,
                            modifier = Modifier.fillMaxSize(),
                        )
                        if (selected) {
                            Box(
                                modifier = Modifier.align(Alignment.TopEnd).padding(5.dp).size(20.dp).background(HydraColors.Muted, CircleShape),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Background, modifier = Modifier.size(12.dp))
                            }
                        }
                    }
                    if (index == row.lastIndex) repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun DangerZoneSection(
    game: LibraryGame,
    onRemove: () -> Unit,
    onResetAchievements: () -> Unit,
    onUpdatePlaytime: () -> Unit,
    onResetPlaytime: () -> Unit,
) {
    PropertiesSectionTitle(
        title = stringResource(R.string.library_tab_danger_zone),
        description = stringResource(R.string.library_danger_zone_description),
    )
    Column {
        DangerRow(
            label = stringResource(R.string.library_danger_playtime),
            description = stringResource(R.string.library_danger_playtime_description, libraryPlaytime(game.playtimeMinutes, short = false)),
            action = stringResource(R.string.library_danger_change),
            onClick = onUpdatePlaytime,
            tone = HydraColors.Warning,
            first = true,
        )
        DangerRow(
            label = stringResource(R.string.library_reset_playtime),
            description = stringResource(R.string.library_danger_reset_playtime_description),
            action = stringResource(R.string.library_danger_reset),
            onClick = onResetPlaytime,
        )
        DangerRow(
            label = stringResource(R.string.library_danger_achievements),
            description = stringResource(R.string.library_danger_achievements_description),
            action = stringResource(R.string.library_danger_reset),
            onClick = onResetAchievements,
        )
        DangerRow(
            label = stringResource(R.string.library_danger_library),
            description = stringResource(R.string.library_danger_library_description),
            action = stringResource(R.string.library_danger_remove),
            onClick = onRemove,
        )
    }
}

@Composable
private fun DangerRow(
    label: String,
    description: String,
    action: String,
    onClick: () -> Unit,
    tone: Color = HydraColors.ErrorText,
    first: Boolean = false,
) {
    if (!first) HydraDivider(color = HydraColors.Divider)
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(label, style = MaterialTheme.typography.titleSmall)
            Text(description, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        HydraButton(
            text = action,
            onClick = onClick,
            style = HydraButtonStyle.Outline,
            height = 36.dp,
            containerColor = if (tone == HydraColors.Warning) tone.copy(alpha = 0.1f) else null,
            borderColor = if (tone == HydraColors.Warning) tone.copy(alpha = 0.3f) else null,
            contentColor = tone,
        )
    }
}

@StringRes
private fun ArtworkKind.labelRes(): Int = when (this) {
    ArtworkKind.Cover -> R.string.library_artwork_cover
    ArtworkKind.Hero -> R.string.library_artwork_hero
    ArtworkKind.Logo -> R.string.library_artwork_logo
    ArtworkKind.Icon -> R.string.library_artwork_icon
}

@StringRes
private fun ArtworkKind.resolutionRes(): Int = when (this) {
    ArtworkKind.Cover -> R.string.library_artwork_cover_resolution
    ArtworkKind.Hero -> R.string.library_artwork_hero_resolution
    ArtworkKind.Logo -> R.string.library_artwork_logo_resolution
    ArtworkKind.Icon -> R.string.library_artwork_icon_resolution
}
