package gg.hydralauncher.mobile.feature.search

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RangeSlider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueSort
import java.time.Year
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

enum class SearchSheet { Sort, ReleaseYear }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SortSheet(
    selected: CatalogueSort,
    onSelect: (CatalogueSort) -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        SheetTitle(stringResource(R.string.search_sort))
        Column(Modifier.selectableGroup().padding(bottom = 16.dp)) {
            CatalogueSort.entries.forEach { sort ->
                val isSelected = sort == selected
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 52.dp)
                        .selectable(
                            selected = isSelected,
                            role = Role.RadioButton,
                            onClick = {
                                onSelect(sort)
                                scope.launch { sheetState.hide() }.invokeOnCompletion { onDismiss() }
                            },
                        )
                        .padding(horizontal = 24.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        stringResource(sort.labelRes),
                        style = MaterialTheme.typography.bodyLarge,
                        color = if (isSelected) HydraColors.Muted else HydraColors.Body,
                        modifier = Modifier.weight(1f),
                    )
                    if (isSelected) {
                        Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(20.dp))
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ReleaseYearSheet(
    selected: IntRange?,
    onChange: (IntRange?) -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    val minYear = CatalogueFilters.MIN_RELEASE_YEAR
    val maxYear = remember { Year.now().value }
    val initial = selected ?: minYear..maxYear
    var range by remember(selected) { mutableStateOf(initial.first.toFloat()..initial.last.toFloat()) }
    val first = range.start.roundToInt()
    val last = range.endInclusive.roundToInt()

    fun apply() {
        onChange(if (first <= minYear && last >= maxYear) null else first..last)
    }

    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .padding(start = 24.dp, end = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.search_filter_release_year),
                style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
                modifier = Modifier.weight(1f),
            )
            if (selected != null) {
                HydraTextButton(
                    text = stringResource(R.string.search_filter_clear, 1),
                    onClick = {
                        range = minYear.toFloat()..maxYear.toFloat()
                        onChange(null)
                    },
                )
            }
        }
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(first.toString(), style = MaterialTheme.typography.titleMedium)
            Text(last.toString(), style = MaterialTheme.typography.titleMedium)
        }
        RangeSlider(
            value = range,
            onValueChange = { range = it },
            onValueChangeFinished = ::apply,
            valueRange = minYear.toFloat()..maxYear.toFloat(),
            steps = (maxYear - minYear - 1).coerceAtLeast(0),
            colors = SliderDefaults.colors(
                thumbColor = HydraColors.Muted,
                activeTrackColor = HydraColors.Muted,
                inactiveTrackColor = HydraColors.Border,
                activeTickColor = HydraColors.Muted.copy(alpha = 0f),
                inactiveTickColor = HydraColors.Border.copy(alpha = 0f),
            ),
            modifier = Modifier.padding(horizontal = 24.dp).systemGestureExclusion(),
        )
        HydraButton(
            text = stringResource(R.string.search_filter_done),
            onClick = {
                apply()
                scope.launch { sheetState.hide() }.invokeOnCompletion { onDismiss() }
            },
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 16.dp),
        )
    }
}

@Composable
private fun SheetTitle(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .padding(horizontal = 24.dp, vertical = 10.dp),
    )
}

@get:StringRes
internal val CatalogueSort.labelRes: Int
    get() = when (this) {
        CatalogueSort.Popularity -> R.string.search_sort_popularity
        CatalogueSort.Newest -> R.string.search_sort_newest
        CatalogueSort.Oldest -> R.string.search_sort_oldest
        CatalogueSort.TitleAscending -> R.string.search_sort_title_asc
        CatalogueSort.TitleDescending -> R.string.search_sort_title_desc
        CatalogueSort.HighestRated -> R.string.search_sort_highest_rated
        CatalogueSort.LowestRated -> R.string.search_sort_lowest_rated
    }
