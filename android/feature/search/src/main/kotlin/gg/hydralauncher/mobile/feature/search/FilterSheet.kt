package gg.hydralauncher.mobile.feature.search

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CatalogueFilter
import gg.hydralauncher.mobile.core.model.CatalogueFilterOption
import kotlinx.coroutines.launch

/** Longer lists get a search box, as every section of the desktop sidebar has. */
private const val SEARCHABLE_FROM = 13

private enum class PlatformGroup(val labelRes: Int) {
    Sony(R.string.search_platform_group_sony),
    Nintendo(R.string.search_platform_group_nintendo),
    Other(R.string.search_platform_group_other),
}

private fun platformGroupOf(name: String): PlatformGroup {
    val lower = name.lowercase()
    return when {
        lower.startsWith("sony ") -> PlatformGroup.Sony
        "nintendo" in lower -> PlatformGroup.Nintendo
        else -> PlatformGroup.Other
    }
}

/**
 * One section of the desktop catalogue's filter sidebar: a checkbox per choice, a search box over
 * long lists, and Clear. Picks apply at once, so the results behind the sheet follow along.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FilterSheet(
    filter: CatalogueFilter,
    options: LoadState<List<CatalogueFilterOption>>,
    selected: Set<String>,
    onToggle: (value: String) -> Unit,
    onClear: () -> Unit,
    onRetry: () -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    val done = { scope.launch { sheetState.hide() }.invokeOnCompletion { onDismiss() } }
    val list = (options as? LoadState.Success)?.data
    HydraBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        // Long lists take the whole height, so the sheet doesn't jump while searching.
        val tall = list == null || list.size >= SEARCHABLE_FROM
        Column(if (tall) Modifier.fillMaxHeight() else Modifier) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .padding(start = 24.dp, end = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    stringResource(filter.labelRes),
                    style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
                    modifier = Modifier.weight(1f),
                )
                if (selected.isNotEmpty()) {
                    HydraTextButton(stringResource(R.string.search_filter_clear, selected.size), onClear)
                }
            }
            when (options) {
                LoadState.Loading -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                }
                is LoadState.Error -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    EmptyState(
                        icon = HydraIcons.Info,
                        title = stringResource(R.string.search_filter_error),
                        message = stringResource(R.string.search_error_message),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.search_retry),
                                onClick = onRetry,
                                style = HydraButtonStyle.Outline,
                                leadingIcon = HydraIcons.Sync,
                                height = 40.dp,
                            )
                        },
                    )
                }
                is LoadState.Success -> {
                    val groups = remember(filter, options.data) {
                        if (filter == CatalogueFilter.Platforms) {
                            options.data.groupBy { platformGroupOf(it.label) }.toSortedMap()
                        } else {
                            sortedMapOf()
                        }
                    }
                    if (groups.size > 1) {
                        var group by rememberSaveable {
                            mutableStateOf(groups.keys.firstOrNull { key -> groups.getValue(key).any { it.value in selected } } ?: groups.firstKey())
                        }
                        val active = group.takeIf { it in groups } ?: groups.firstKey()
                        HydraSegmented(
                            options = groups.keys.toList(),
                            selected = active,
                            label = { key ->
                                val picked = groups.getValue(key).count { it.value in selected }
                                val name = stringResource(key.labelRes)
                                if (picked > 0) "$name · $picked" else name
                            },
                            onSelect = { group = it },
                            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp),
                        )
                        val shown = groups.getValue(active)
                        key(active) { OptionList(shown, selected, onToggle, searchable = shown.size >= SEARCHABLE_FROM) }
                    } else {
                        OptionList(options.data, selected, onToggle, searchable = options.data.size >= SEARCHABLE_FROM)
                    }
                }
            }
            HydraButton(
                text = stringResource(R.string.search_filter_done),
                onClick = { done() },
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp),
            )
        }
    }
}

@Composable
private fun ColumnScope.OptionList(
    options: List<CatalogueFilterOption>,
    selected: Set<String>,
    onToggle: (String) -> Unit,
    searchable: Boolean,
) {
    var query by rememberSaveable { mutableStateOf("") }
    // Picks made before opening come first; ones made now stay put, so rows don't jump under a tap.
    val pinned = remember { selected }
    val shown = remember(options, query, pinned) {
        val q = query.trim()
        when {
            q.isNotEmpty() -> options.filter { it.label.contains(q, ignoreCase = true) }
            pinned.isEmpty() -> options
            else -> options.filter { it.value in pinned } + options.filterNot { it.value in pinned }
        }
    }
    if (searchable) {
        HydraSearchField(
            value = query,
            onValueChange = { query = it },
            placeholder = stringResource(R.string.search_filter_search),
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp),
        )
    }
    if (shown.isEmpty()) {
        Box(Modifier.fillMaxWidth().weight(1f).padding(top = 24.dp), contentAlignment = Alignment.TopCenter) {
            Text(stringResource(R.string.search_filter_no_matches), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Secondary)
        }
    } else {
        LazyColumn(Modifier.fillMaxWidth().weight(1f, fill = searchable)) {
            items(shown, key = { it.value }) { option ->
                OptionRow(option.label, checked = option.value in selected, onToggle = { onToggle(option.value) })
            }
        }
    }
    if (!searchable) Spacer(Modifier.height(4.dp))
}

@Composable
private fun OptionRow(label: String, checked: Boolean, onToggle: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .toggleable(value = checked, role = Role.Checkbox, onValueChange = { onToggle() })
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Checkbox(
            checked = checked,
            onCheckedChange = null,
            modifier = Modifier.padding(12.dp),
            colors = CheckboxDefaults.colors(
                checkedColor = HydraColors.Muted,
                uncheckedColor = HydraColors.Disabled,
                checkmarkColor = HydraColors.Background,
            ),
        )
        Text(
            label,
            style = MaterialTheme.typography.bodyMedium,
            color = HydraColors.Body,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}
