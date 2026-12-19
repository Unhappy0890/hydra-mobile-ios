package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SecondaryScrollableTabRow
import androidx.compose.material3.SecondaryTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.TabIndicatorScope
import androidx.compose.material3.TabRowDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/**
 * One tab of a [HydraTabRow]. [count] adds a badge; [icon] trails the label on the
 * selected tab only (e.g. a sort direction arrow), rotated by [iconRotation] degrees.
 */
data class HydraTab(
    val label: String,
    val count: Int? = null,
    val icon: ImageVector? = null,
    val iconRotation: Float = 0f,
    /** Overrides the spoken label, e.g. to add the sort direction. */
    val contentDescription: String? = null,
)

/**
 * Material 3 secondary tabs in Hydra colours: full-width indicator, optional count badges.
 * Fixed by default; [scrollable] sizes tabs to their labels from the start edge, for labels
 * too long to share the width evenly.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HydraTabRow(
    tabs: List<HydraTab>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    scrollable: Boolean = false,
    fitContent: Boolean = false,
) {
    val haptics = rememberHydraHaptics()
    val currentOnSelect by rememberUpdatedState(onSelect)
    // Taps on every press: picking the open tab again can act too, like flipping a sort direction.
    val select: (Int) -> Unit = remember(haptics) {
        { index ->
            haptics.tap()
            currentOnSelect(index)
        }
    }
    if (fitContent) {
        FittedTabRow(tabs, selectedIndex, select, modifier)
        return
    }
    val indicator: @Composable TabIndicatorScope.() -> Unit = {
        TabRowDefaults.SecondaryIndicator(
            modifier = Modifier.tabIndicatorOffset(selectedIndex, matchContentSize = false),
            color = HydraColors.Muted,
        )
    }
    val divider = @Composable { HydraDivider(color = HydraColors.Border) }
    val content = @Composable { HydraTabs(tabs, selectedIndex, select) }
    if (scrollable) {
        SecondaryScrollableTabRow(
            selectedTabIndex = selectedIndex,
            modifier = modifier,
            containerColor = HydraColors.Background,
            contentColor = HydraColors.Muted,
            edgePadding = 16.dp,
            indicator = indicator,
            divider = divider,
            tabs = content,
        )
    } else {
        SecondaryTabRow(
            selectedTabIndex = selectedIndex,
            modifier = modifier,
            containerColor = HydraColors.Background,
            contentColor = HydraColors.Muted,
            indicator = indicator,
            divider = divider,
            tabs = content,
        )
    }
}

@Composable
private fun FittedTabRow(tabs: List<HydraTab>, selectedIndex: Int, onSelect: (Int) -> Unit, modifier: Modifier) {
    Column(modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .horizontalScroll(rememberScrollState())
                .height(48.dp)
                .padding(horizontal = 8.dp)
                .selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            tabs.forEachIndexed { index, tab ->
                val selected = index == selectedIndex
                val color = if (selected) HydraColors.Muted else HydraColors.Secondary
                Box(
                    modifier = Modifier
                        .fillMaxHeight()
                        .drawBehind {
                            if (selected) {
                                val thickness = 2.dp.toPx()
                                drawRect(HydraColors.Muted, topLeft = Offset(0f, size.height - thickness), size = Size(size.width, thickness))
                            }
                        }
                        .selectable(selected = selected, role = Role.Tab, onClick = { onSelect(index) })
                        .then(if (tab.contentDescription != null) Modifier.semantics { contentDescription = tab.contentDescription } else Modifier)
                        .padding(horizontal = 8.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            tab.label,
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            color = color,
                            maxLines = 1,
                        )
                        if (tab.count != null) {
                            CountBadge(count = tab.count, container = Color(0x1FF0F1F7), content = color)
                        }
                    }
                }
            }
        }
        HydraDivider(color = HydraColors.Border)
    }
}

@Composable
private fun HydraTabs(tabs: List<HydraTab>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    tabs.forEachIndexed { index, tab ->
        val selected = index == selectedIndex
        Tab(
            selected = selected,
            onClick = { onSelect(index) },
            selectedContentColor = HydraColors.Muted,
            unselectedContentColor = HydraColors.Secondary,
            modifier = if (tab.contentDescription != null) {
                Modifier.semantics { contentDescription = tab.contentDescription }
            } else {
                Modifier
            },
            text = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        tab.label,
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        // Measured last, so a long label gives way to the badge instead of pushing it out.
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (tab.count != null) {
                        CountBadge(
                            count = tab.count,
                            container = Color(0x1FF0F1F7),
                            content = if (selected) HydraColors.Muted else HydraColors.Secondary,
                        )
                    }
                    if (selected && tab.icon != null) {
                        Icon(
                            tab.icon,
                            contentDescription = null,
                            modifier = Modifier
                                .size(14.dp)
                                .rotate(tab.iconRotation),
                        )
                    }
                }
            },
        )
    }
}
