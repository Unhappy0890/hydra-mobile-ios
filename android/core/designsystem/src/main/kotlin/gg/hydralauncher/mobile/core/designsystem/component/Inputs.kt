package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

private val FieldShape = RoundedCornerShape(8.dp)

/** Hydra search field: 48dp, filled, hairline border (desktop header search). */
@Composable
fun HydraSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    onSearch: (String) -> Unit = {},
) {
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.fillMaxWidth().height(48.dp),
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
        cursorBrush = SolidColor(HydraColors.Muted),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { onSearch(value) }),
        decorationBox = { inner ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
                    .background(HydraColors.SurfaceLow, FieldShape)
                    .border(BorderStroke(1.dp, HydraColors.Border), FieldShape)
                    .padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(HydraIcons.Search, contentDescription = null, tint = HydraColors.Placeholder, modifier = Modifier.size(20.dp))
                Box(Modifier.weight(1f)) {
                    if (value.isEmpty()) {
                        Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                    }
                    inner()
                }
            }
        },
    )
}

/** Looks like [HydraSearchField] but opens a dedicated search screen. */
@Composable
fun HydraSearchLauncher(
    placeholder: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    leadingIcon: ImageVector = HydraIcons.Search,
) {
    Surface(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().height(48.dp),
        shape = FieldShape,
        color = HydraColors.SurfaceLow,
        border = BorderStroke(1.dp, HydraColors.Border),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(leadingIcon, contentDescription = null, tint = HydraColors.Placeholder, modifier = Modifier.size(20.dp))
            Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
        }
    }
}

/** Material 3 switch in Hydra colours (white track when on). */
@Composable
fun HydraSwitch(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
) {
    Switch(
        checked = checked,
        onCheckedChange = onCheckedChange,
        modifier = modifier,
        colors = SwitchDefaults.colors(
            checkedThumbColor = HydraColors.Background,
            checkedTrackColor = HydraColors.Muted,
            checkedBorderColor = HydraColors.Muted,
            uncheckedThumbColor = HydraColors.Placeholder,
            uncheckedTrackColor = HydraColors.SurfaceHigh,
            uncheckedBorderColor = HydraColors.Disabled,
        ),
    )
}
