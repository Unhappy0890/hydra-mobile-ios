package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import kotlinx.coroutines.launch

/**
 * ‹ › buttons that page a horizontal row by the items fully in view. Wide layouts size row items
 * so a page fills the width with nothing peeking in, so these show there is more; nothing shows
 * while the whole row fits.
 */
@Composable
fun RowPageButtons(state: LazyListState, modifier: Modifier = Modifier) {
    val canGoBack by remember(state) { derivedStateOf { state.canScrollBackward } }
    val canGoForward by remember(state) { derivedStateOf { state.canScrollForward } }
    if (!canGoBack && !canGoForward) return
    val scope = rememberCoroutineScope()
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        HydraIconButton(
            icon = HydraIcons.ChevronLeft,
            contentDescription = stringResource(R.string.core_ui_row_previous),
            onClick = {
                scope.launch { state.animateScrollToItem((state.firstVisibleItemIndex - state.itemsFullyInView()).coerceAtLeast(0)) }
            },
            enabled = canGoBack,
            size = 36.dp,
            iconSize = 18.dp,
        )
        HydraIconButton(
            icon = HydraIcons.ChevronRight,
            contentDescription = stringResource(R.string.core_ui_row_next),
            onClick = {
                scope.launch { state.animateScrollToItem(state.firstVisibleItemIndex + state.itemsFullyInView()) }
            },
            enabled = canGoForward,
            size = 36.dp,
            iconSize = 18.dp,
        )
    }
}

private fun LazyListState.itemsFullyInView(): Int {
    val info = layoutInfo
    val end = info.viewportEndOffset - info.afterContentPadding
    return info.visibleItemsInfo.count { it.offset >= 0 && it.offset + it.size <= end }.coerceAtLeast(1)
}
