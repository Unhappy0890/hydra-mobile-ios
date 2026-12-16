package gg.hydralauncher.mobile.feature.library

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.hasClassicCover
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface HiddenGamesUiState {
    data object Loading : HiddenGamesUiState
    data object Error : HiddenGamesUiState
    data class Success(val games: List<LibraryGame>, val restoring: Set<String> = emptySet()) : HiddenGamesUiState
}

sealed interface HiddenGamesEvent {
    data class Restored(val title: String) : HiddenGamesEvent
    data object RestoreFailed : HiddenGamesEvent
}

@HiltViewModel
class HiddenGamesViewModel @Inject constructor(
    private val libraryRepository: LibraryRepository,
) : ViewModel() {

    private val state = MutableStateFlow<HiddenGamesUiState>(HiddenGamesUiState.Loading)
    val uiState: StateFlow<HiddenGamesUiState> = state.asStateFlow()

    private val eventFlow = MutableSharedFlow<HiddenGamesEvent>(extraBufferCapacity = 4)
    val events: SharedFlow<HiddenGamesEvent> = eventFlow.asSharedFlow()

    init {
        load()
    }

    fun load() {
        state.value = HiddenGamesUiState.Loading
        viewModelScope.launch {
            state.value = try {
                HiddenGamesUiState.Success(libraryRepository.hiddenGames().sortedBy { it.game.title.lowercase() })
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                HiddenGamesUiState.Error
            }
        }
    }

    fun restore(game: LibraryGame) {
        val id = game.game.id
        val current = state.value as? HiddenGamesUiState.Success ?: return
        if (id in current.restoring) return
        state.value = current.copy(restoring = current.restoring + id)
        viewModelScope.launch {
            val restored = libraryRepository.restoreFromHiddenGames(game)
            state.update { latest ->
                if (latest !is HiddenGamesUiState.Success) return@update latest
                latest.copy(
                    games = if (restored) latest.games.filterNot { it.game.id == id } else latest.games,
                    restoring = latest.restoring - id,
                )
            }
            eventFlow.emit(if (restored) HiddenGamesEvent.Restored(game.game.title) else HiddenGamesEvent.RestoreFailed)
        }
    }
}

@Composable
internal fun HiddenGamesScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    viewModel: HiddenGamesViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            snackbar.showSnackbar(
                when (event) {
                    is HiddenGamesEvent.Restored -> resources.getString(R.string.library_unhidden, event.title)
                    HiddenGamesEvent.RestoreFailed -> resources.getString(R.string.library_hide_failed)
                },
            )
        }
    }
    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(R.string.library_hidden_games),
            navigationIcon = {
                HydraIconButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.library_back),
                    onClick = onBack,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                    iconSize = 22.dp,
                    tint = HydraColors.Muted,
                )
            },
        )
        HydraDivider()
        when (val state = uiState) {
            HiddenGamesUiState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            HiddenGamesUiState.Error -> EmptyState(
                icon = HydraIcons.Info,
                title = stringResource(R.string.library_hidden_games_error_title),
                message = stringResource(R.string.library_hidden_games_error_message),
                action = {
                    HydraButton(
                        text = stringResource(R.string.library_retry),
                        onClick = viewModel::load,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Sync,
                        height = 40.dp,
                    )
                },
            )
            is HiddenGamesUiState.Success -> if (state.games.isEmpty()) {
                EmptyState(
                    icon = HydraIcons.Lock,
                    title = stringResource(R.string.library_hidden_games_empty_title),
                    message = stringResource(R.string.library_hidden_games_empty_message),
                )
            } else {
                LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(vertical = 8.dp)) {
                    items(state.games, key = { it.game.id }) { game ->
                        HiddenGameRow(
                            game = game,
                            restoring = game.game.id in state.restoring,
                            onClick = { onGameClick(game.game.id) },
                            onRestore = { viewModel.restore(game) },
                        )
                    }
                    item { Box(Modifier.navigationBarsPadding()) }
                }
            }
        }
    }
}

@Composable
private fun HiddenGameRow(game: LibraryGame, restoring: Boolean, onClick: () -> Unit, onRestore: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GameCover(url = game.game.coverUrl, width = 44.dp, cornerRadius = 6.dp, classic = game.hasClassicCover)
        Text(
            game.game.title,
            style = MaterialTheme.typography.bodyLarge,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        HydraButton(
            text = stringResource(R.string.library_unhide),
            onClick = onRestore,
            enabled = !restoring,
            style = HydraButtonStyle.Outline,
            height = 36.dp,
        )
    }
}
