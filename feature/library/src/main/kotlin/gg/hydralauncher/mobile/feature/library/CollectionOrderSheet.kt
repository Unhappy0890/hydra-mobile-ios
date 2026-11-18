package gg.hydralauncher.mobile.feature.library

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LibraryGame

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun CollectionOrderSheet(
    collectionName: String,
    games: List<LibraryGame>,
    onSave: (gameIds: List<String>) -> Unit,
    onDismiss: () -> Unit,
) {
    val memberIds = games.map { it.game.id }
    var order by remember(memberIds.toSet()) { mutableStateOf(games) }
    fun move(from: Int, to: Int) {
        if (from == to || to !in order.indices) return
        order = order.toMutableList().apply { add(to, removeAt(from)) }
    }
    val moveUp = stringResource(R.string.library_reorder_move_up)
    val moveDown = stringResource(R.string.library_reorder_move_down)
    var draggingId by remember { mutableStateOf<String?>(null) }
    var dragOffset by remember { mutableFloatStateOf(0f) }
    val listState = rememberLazyListState()
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.navigationBarsPadding()) {
            Text(
                stringResource(R.string.library_reorder_title),
                style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
                modifier = Modifier.padding(horizontal = 24.dp),
            )
            Text(
                stringResource(R.string.library_reorder_hint, collectionName),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 4.dp, bottom = 12.dp),
            )
            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxWidth().heightIn(max = 480.dp),
            ) {
                itemsIndexed(order, key = { _, game -> game.game.id }) { index, game ->
                    val dragging = game.game.id == draggingId
                    Row(
                        modifier = Modifier
                            .semantics {
                                customActions = listOf(
                                    CustomAccessibilityAction(moveUp) { (index > 0).also { if (it) move(index, index - 1) } },
                                    CustomAccessibilityAction(moveDown) { (index < order.lastIndex).also { if (it) move(index, index + 1) } },
                                )
                            }
                            .zIndex(if (dragging) 1f else 0f)
                            .graphicsLayer { translationY = if (dragging) dragOffset else 0f }
                            .then(if (dragging) Modifier else Modifier.animateItem())
                            .fillMaxWidth()
                            .background(if (dragging) HydraColors.SurfaceHigh else HydraColors.SurfaceLow)
                            .padding(start = 24.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        NetworkImage(
                            url = game.game.coverUrl,
                            contentDescription = null,
                            modifier = Modifier.width(36.dp).height(48.dp).clip(RoundedCornerShape(4.dp)),
                        )
                        Text(
                            game.game.title,
                            style = MaterialTheme.typography.bodyMedium,
                            color = HydraColors.Muted,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Icon(
                            HydraIcons.GripVertical,
                            contentDescription = stringResource(R.string.library_reorder_handle, game.game.title),
                            tint = HydraColors.Secondary,
                            modifier = Modifier
                                .size(48.dp)
                                .padding(12.dp)
                                .pointerInput(game.game.id) {
                                    detectDragGestures(
                                        onDragStart = {
                                            draggingId = game.game.id
                                            dragOffset = 0f
                                        },
                                        onDragEnd = {
                                            draggingId = null
                                            dragOffset = 0f
                                        },
                                        onDragCancel = {
                                            draggingId = null
                                            dragOffset = 0f
                                        },
                                    ) { change, amount ->
                                        change.consume()
                                        dragOffset += amount.y
                                        val visible = listState.layoutInfo.visibleItemsInfo
                                        val dragged = visible.firstOrNull { it.key == draggingId } ?: return@detectDragGestures
                                        val center = dragged.offset + dragOffset + dragged.size / 2f
                                        val target = visible.firstOrNull {
                                            it.key != draggingId && center >= it.offset && center <= it.offset + it.size
                                        } ?: return@detectDragGestures
                                        val from = order.indexOfFirst { it.game.id == draggingId }
                                        if (from < 0) return@detectDragGestures
                                        order = order.toMutableList().apply { add(target.index, removeAt(from)) }
                                        dragOffset += dragged.offset - target.offset
                                    }
                                },
                        )
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                HydraButton(
                    text = stringResource(R.string.library_reorder_cancel),
                    onClick = onDismiss,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier.weight(1f),
                )
                HydraButton(
                    text = stringResource(R.string.library_reorder_save),
                    onClick = { onSave(order.map { it.game.id }) },
                    enabled = order.map { it.game.id } != memberIds,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}
