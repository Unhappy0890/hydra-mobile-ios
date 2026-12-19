package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

object HydraTopBar {
    val Height = 64.dp
    val EdgePadding = 4.dp
    val ContentInset = 12.dp
    val TitlePadding = 4.dp
    val ButtonPadding = 4.dp
    val ButtonSize = 40.dp
    val IconSize = 24.dp
    val AvatarPadding = 8.dp
}

@Composable
fun HydraTopBarRow(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .height(HydraTopBar.Height)
            .padding(horizontal = HydraTopBar.EdgePadding),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

@Composable
fun HydraTopBarButton(
    icon: ImageVector,
    contentDescription: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: HydraIconButtonStyle = HydraIconButtonStyle.Plain,
    tint: Color = HydraColors.Muted,
    enabled: Boolean = true,
    badge: Int = 0,
    scrimAlpha: () -> Float = { 1f },
) {
    Box(contentAlignment = Alignment.TopEnd) {
        HydraIconButton(
            icon = icon,
            contentDescription = contentDescription,
            onClick = onClick,
            modifier = modifier.padding(HydraTopBar.ButtonPadding),
            style = style,
            size = HydraTopBar.ButtonSize,
            iconSize = HydraTopBar.IconSize,
            tint = tint,
            enabled = enabled,
            scrimAlpha = scrimAlpha,
        )
        if (badge > 0) {
            CountBadge(count = badge.coerceAtMost(CountBadgeMax), modifier = Modifier.padding(top = 6.dp, end = 6.dp))
        }
    }
}

@Composable
fun HydraTopBarLogo(contentDescription: String?) {
    Icon(
        imageVector = HydraIcons.HydraCreature,
        contentDescription = contentDescription,
        tint = HydraColors.Muted,
        modifier = Modifier.padding(start = HydraTopBar.ContentInset).size(width = 34.dp, height = 30.dp),
    )
}
