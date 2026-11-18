package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.CloudLogoTile
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

@Composable
internal fun GameCloudEntry(onClick: () -> Unit) {
    HydraCard(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp).fillMaxWidth(),
        onClick = onClick,
        contentPadding = PaddingValues(16.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            CloudLogoTile(subscribed = true)
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.game_cloud_title), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
                Text(stringResource(R.string.game_cloud_subtitle), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            }
            Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
        }
    }
}
