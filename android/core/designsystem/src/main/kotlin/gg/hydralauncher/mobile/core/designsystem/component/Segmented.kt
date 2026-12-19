package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

private val SegmentedShape = RoundedCornerShape(8.dp)
private val SegmentShape = RoundedCornerShape(6.dp)
private val SelectedSegment = Color(0xFF262626)

@Composable
fun <T> HydraSegmented(
    options: List<T>,
    selected: T,
    label: @Composable (T) -> String,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    title: String? = null,
    icon: (T) -> ImageVector? = { null },
    equalWidths: Boolean = true,
    segmentHeight: Dp = 32.dp,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (title != null) {
            Text(title, style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
        }
        Row(
            modifier = Modifier
                .height(IntrinsicSize.Min)
                .clip(SegmentedShape)
                .border(1.dp, HydraColors.Border, SegmentedShape)
                .padding(2.dp)
                .selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            val haptics = rememberHydraHaptics()
            options.forEach { option ->
                val isSelected = option == selected
                Row(
                    modifier = Modifier
                        .then(if (equalWidths) Modifier.weight(1f) else Modifier)
                        .height(segmentHeight)
                        .clip(SegmentShape)
                        .background(if (isSelected) SelectedSegment else Color.Transparent)
                        .semantics { this.selected = isSelected }
                        .clickable(role = Role.Tab) {
                            if (!isSelected) {
                                haptics.tap()
                                onSelect(option)
                            }
                        }
                        .padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
                ) {
                    icon(option)?.let {
                        Icon(it, contentDescription = null, tint = if (isSelected) HydraColors.Muted else HydraColors.Body, modifier = Modifier.size(15.dp))
                    }
                    Text(
                        label(option),
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.Medium,
                        color = if (isSelected) HydraColors.Muted else HydraColors.Body,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
fun SideBySideOrStacked(modifier: Modifier = Modifier, spacing: Dp = 12.dp, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        val gap = spacing.roundToPx()
        val width = constraints.maxWidth
        val share = (width - gap * (measurables.size - 1)).coerceAtLeast(0) / measurables.size.coerceAtLeast(1)
        val sideBySide = measurables.all { it.maxIntrinsicWidth(constraints.maxHeight) <= share }
        val childWidth = if (sideBySide) share else width
        val placeables = measurables.map { it.measure(Constraints.fixedWidth(childWidth)) }
        val height = if (sideBySide) {
            placeables.maxOfOrNull { it.height } ?: 0
        } else {
            placeables.sumOf { it.height } + gap * (placeables.size - 1).coerceAtLeast(0)
        }
        layout(width, height) {
            var x = 0
            var y = 0
            placeables.forEach { placeable ->
                placeable.placeRelative(x, y)
                if (sideBySide) x += childWidth + gap else y += placeable.height + gap
            }
        }
    }
}
