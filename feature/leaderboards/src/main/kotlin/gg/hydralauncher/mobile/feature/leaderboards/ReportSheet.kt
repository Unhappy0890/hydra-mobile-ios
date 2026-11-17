package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportResult
import kotlinx.coroutines.flow.Flow
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.leaderboardValue

private const val REPORT_DETAILS_MAX = 255
private val FieldShape = RoundedCornerShape(8.dp)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ReportCheaterSheet(
    entry: LeaderboardEntry,
    metric: LeaderboardMetric,
    period: LeaderboardPeriod,
    onDismiss: () -> Unit,
    onReport: (description: String) -> Unit,
) {
    var details by rememberSaveable { mutableStateOf("") }
    val value = leaderboardValue(metric.kind, entry.value)
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .padding(horizontal = 24.dp)
                .navigationBarsPadding()
                .imePadding()
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(stringResource(R.string.leaderboards_report_title), style = MaterialTheme.typography.titleLarge)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(4.dp))
                    .background(HydraColors.SurfaceLowest)
                    .padding(12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                UserAvatar(user = entry.user.toSummary(), size = 40.dp)
                Column(Modifier.weight(1f)) {
                    Text(entry.user.displayName, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold)
                    Text(
                        stringResource(R.string.leaderboards_report_context, metricTitle(metric), periodLabel(period), entry.rank, value),
                        style = MaterialTheme.typography.labelSmall,
                        color = HydraColors.Body,
                    )
                }
            }
            Text(
                stringResource(R.string.leaderboards_report_message, entry.user.displayName, entry.rank, value),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Body,
            )
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stringResource(R.string.leaderboards_report_details), style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
                val placeholder = stringResource(R.string.leaderboards_report_placeholder)
                BasicTextField(
                    value = details,
                    onValueChange = { details = it.take(REPORT_DETAILS_MAX) },
                    modifier = Modifier.fillMaxWidth(),
                    textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
                    cursorBrush = SolidColor(HydraColors.Muted),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    minLines = 3,
                    maxLines = 6,
                    decorationBox = { inner ->
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(HydraColors.Background, FieldShape)
                                .border(1.dp, HydraColors.BorderStrong, FieldShape)
                                .padding(horizontal = 14.dp, vertical = 12.dp),
                        ) {
                            if (details.isEmpty()) Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                            inner()
                        }
                    },
                )
                Text(
                    "${details.length}/$REPORT_DETAILS_MAX",
                    style = MaterialTheme.typography.labelSmall,
                    color = HydraColors.Placeholder,
                    modifier = Modifier.align(Alignment.End),
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                HydraButton(
                    text = stringResource(R.string.leaderboards_report_cancel),
                    onClick = onDismiss,
                    style = HydraButtonStyle.Outline,
                    modifier = Modifier.weight(1f),
                )
                HydraButton(
                    text = stringResource(R.string.leaderboards_report_submit),
                    onClick = { onReport(details) },
                    leadingIcon = HydraIcons.Flag,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
internal fun ReportOutcomeSnackbars(outcomes: Flow<LeaderboardReportResult>) {
    val snackbar = LocalSnackbarHostState.current
    val sent = stringResource(R.string.leaderboards_report_sent)
    val rateLimited = stringResource(R.string.leaderboards_report_rate_limited)
    val failed = stringResource(R.string.leaderboards_report_failed)
    LaunchedEffect(outcomes) {
        outcomes.collect { outcome ->
            snackbar.showSnackbar(
                when (outcome) {
                    LeaderboardReportResult.Sent -> sent
                    LeaderboardReportResult.RateLimited -> rateLimited
                    LeaderboardReportResult.Failed -> failed
                },
            )
        }
    }
}
