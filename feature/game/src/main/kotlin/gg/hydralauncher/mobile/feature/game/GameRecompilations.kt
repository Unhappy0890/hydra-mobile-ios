package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.RecompilationsRepository
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.RecompilationSummary
import gg.hydralauncher.mobile.core.ui.TestedMedal
import gg.hydralauncher.mobile.core.ui.testedLevelLabel
import gg.hydralauncher.mobile.feature.game.navigation.GameRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

@HiltViewModel
class GameRecompilationsViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    repository: RecompilationsRepository,
    networkMonitor: NetworkMonitor,
) : ViewModel() {

    private val gameId = savedStateHandle.toRoute<GameRoute>().gameId

    private val state = MutableStateFlow<List<RecompilationSummary>>(emptyList())
    val recompilations: StateFlow<List<RecompilationSummary>> = state.asStateFlow()

    private val reloads = MutableStateFlow(0)

    init {
        viewModelScope.launch {
            combine(repository.enabled, networkMonitor.isOnline, reloads) { enabled, _, _ -> enabled }.collectLatest { enabled ->
                if (!enabled) {
                    state.value = emptyList()
                    return@collectLatest
                }
                try {
                    state.value = repository.forGame(gameId)
                } catch (cancellation: CancellationException) {
                    throw cancellation
                } catch (_: Exception) {
                }
            }
        }
    }

    fun retry() = reloads.update { it + 1 }
}

@Composable
internal fun GameRecompilationsSection(
    recompilations: List<RecompilationSummary>,
    onClick: (RecompilationSummary) -> Unit,
) {
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.game_pc_versions), style = MaterialTheme.typography.titleMedium, modifier = Modifier.semantics { heading() })
        }
        recompilations.forEach { recompilation ->
            HydraCard(Modifier.fillMaxWidth(), onClick = { onClick(recompilation) }, contentPadding = PaddingValues(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    NetworkImage(
                        url = recompilation.iconUrl,
                        contentDescription = null,
                        modifier = Modifier.size(44.dp).clip(RoundedCornerShape(8.dp)),
                        placeholderColor = HydraColors.SurfaceHighest,
                    )
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            recompilation.name,
                            style = MaterialTheme.typography.bodyLarge,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            TestedMedal(recompilation.tested.level, size = 14.dp)
                            Text(
                                testedLevelLabel(recompilation.tested.level) + " · " + recompilation.author,
                                style = MaterialTheme.typography.bodySmall,
                                color = HydraColors.Secondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                    Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
                }
            }
        }
    }
}
