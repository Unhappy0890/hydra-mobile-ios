package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** Windows at least this wide (tablets, unfolded foldables) size rows and grids from column counts. */
val WideLayoutMinWidth = 600.dp

/** Windows at least this wide fit a toolbar's search, filters and sort on one line. */
val ExpandedLayoutMinWidth = 840.dp

/** Narrowest 2:3 cover in grids and cover rows: 2 columns on a phone, 8 on an 11" tablet in landscape. */
val MinCoverWidth = 136.dp

/**
 * Width of each column when as many columns at least [minWidth] wide as fit share [available],
 * [spacing] apart. Same math as GridCells.Adaptive, so cover rows line up with the library grid.
 */
fun adaptiveColumnWidth(available: Dp, minWidth: Dp, spacing: Dp): Dp {
    val columns = ((available + spacing) / (minWidth + spacing)).toInt().coerceAtLeast(1)
    return (available - spacing * (columns - 1)) / columns
}

/**
 * Item width for a horizontal row [rowWidth] wide with [edgePadding] on each side. Phones keep
 * [compactWidth] so the next item peeks in; wide windows get a column width, so a page of items
 * fills the row edge to edge.
 */
fun rowItemWidth(rowWidth: Dp, compactWidth: Dp, minWidth: Dp, edgePadding: Dp, spacing: Dp): Dp =
    if (rowWidth < WideLayoutMinWidth) {
        compactWidth
    } else {
        adaptiveColumnWidth(rowWidth - edgePadding * 2, minWidth, spacing)
    }

internal const val LARGE_TEXT_SCALE = 1.3f

@Composable
fun isLargeText(): Boolean = LocalDensity.current.fontScale > LARGE_TEXT_SCALE
