package gg.hydralauncher.mobile.core.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult

private const val REPORT_DESCRIPTION_MAX = 255
private const val DETAILS_MIN_LINES = 3
private const val DETAILS_MAX_LINES = 6
private val ReasonRowMinHeight = 48.dp
private val DetailsFieldCorner = 8.dp

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReviewReportSheet(
    forReply: Boolean,
    onDismiss: () -> Unit,
    onSubmit: (ReviewReportReason, String) -> Unit,
) {
    var reason by rememberSaveable { mutableStateOf(ReviewReportReason.entries.first()) }
    var description by rememberSaveable { mutableStateOf("") }
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp)
                .navigationBarsPadding()
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                stringResource(if (forReply) R.string.core_ui_report_reply else R.string.core_ui_report_review),
                style = MaterialTheme.typography.titleLarge,
            )
            Text(
                stringResource(if (forReply) R.string.core_ui_report_reply_reason else R.string.core_ui_report_review_reason),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
            )
            Column(Modifier.selectableGroup()) {
                ReviewReportReason.entries.forEach { option ->
                    ReasonRow(label = stringResource(option.label), selected = option == reason, onClick = { reason = option })
                }
            }
            DetailsField(
                value = description,
                onValueChange = { description = it.take(REPORT_DESCRIPTION_MAX) },
                placeholder = stringResource(R.string.core_ui_report_details),
            )
            Text(
                stringResource(R.string.core_ui_report_counter, description.length, REPORT_DESCRIPTION_MAX),
                style = MaterialTheme.typography.labelMedium,
                color = HydraColors.Placeholder,
                modifier = Modifier.align(Alignment.End),
            )
            HydraButton(
                text = stringResource(R.string.core_ui_report_send),
                onClick = { onSubmit(reason, description) },
                leadingIcon = HydraIcons.Flag,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

val ReviewReportResult.messageRes: Int
    @StringRes get() = when (this) {
        ReviewReportResult.Sent -> R.string.core_ui_report_sent
        ReviewReportResult.AlreadyReported -> R.string.core_ui_report_already
        ReviewReportResult.RateLimited -> R.string.core_ui_report_rate_limited
        ReviewReportResult.Gone -> R.string.core_ui_report_gone
        ReviewReportResult.Failed -> R.string.core_ui_report_failed
    }

@Composable
private fun ReasonRow(label: String, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = ReasonRowMinHeight)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(selectedColor = HydraColors.Muted, unselectedColor = HydraColors.Secondary),
        )
        Text(label, style = MaterialTheme.typography.bodyLarge, color = HydraColors.Muted, modifier = Modifier.padding(start = 12.dp))
    }
}

@Composable
private fun DetailsField(value: String, onValueChange: (String) -> Unit, placeholder: String) {
    val shape = RoundedCornerShape(DetailsFieldCorner)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = Modifier.fillMaxWidth(),
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = HydraColors.Muted),
        cursorBrush = SolidColor(HydraColors.Muted),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        minLines = DETAILS_MIN_LINES,
        maxLines = DETAILS_MAX_LINES,
        decorationBox = { inner ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(HydraColors.Background, shape)
                    .border(1.dp, HydraColors.BorderStrong, shape)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            ) {
                if (value.isEmpty()) Text(placeholder, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Placeholder)
                inner()
            }
        },
    )
}

private val ReviewReportReason.label: Int
    @StringRes get() = when (this) {
        ReviewReportReason.Hate -> R.string.core_ui_report_reason_hate
        ReviewReportReason.SexualContent -> R.string.core_ui_report_reason_sexual
        ReviewReportReason.Violence -> R.string.core_ui_report_reason_violence
        ReviewReportReason.Spam -> R.string.core_ui_report_reason_spam
        ReviewReportReason.PersonalInformation -> R.string.core_ui_report_reason_personal
        ReviewReportReason.Other -> R.string.core_ui_report_reason_other
    }
