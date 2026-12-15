package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.GameLanguage

private const val COLLAPSED_LANGUAGES = 6
private val SupportColumnWidth = 80.dp

@Composable
internal fun LanguagesSection(languages: List<GameLanguage>) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.padding(top = SectionGap)) {
        SectionHeader(stringResource(R.string.game_languages))
        Column(Modifier.padding(horizontal = 16.dp)) {
            HydraCard(Modifier.fillMaxWidth()) {
                LanguageRow {
                    HeaderCell(stringResource(R.string.game_language), Modifier.weight(1f))
                    HeaderCell(stringResource(R.string.game_languages_captions), Modifier.width(SupportColumnWidth), TextAlign.Center)
                    HeaderCell(stringResource(R.string.game_languages_audio), Modifier.width(SupportColumnWidth), TextAlign.Center)
                }
                (if (expanded) languages else languages.take(COLLAPSED_LANGUAGES)).forEach { language ->
                    HydraDivider(color = HydraColors.Border)
                    LanguageRow(Modifier.semantics(mergeDescendants = true) {}) {
                        Text(language.name, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body, modifier = Modifier.weight(1f))
                        SupportCell(supported = true, description = stringResource(R.string.game_languages_captions))
                        SupportCell(
                            supported = language.fullAudio,
                            description = stringResource(if (language.fullAudio) R.string.game_languages_audio else R.string.game_languages_no_audio),
                        )
                    }
                }
            }
            if (languages.size > COLLAPSED_LANGUAGES) {
                HydraTextButton(
                    text = stringResource(if (expanded) R.string.game_show_less else R.string.game_languages_show_more),
                    onClick = { expanded = !expanded },
                    color = HydraColors.Muted,
                    trailingIcon = if (expanded) HydraIcons.ChevronUp else HydraIcons.ChevronDown,
                    modifier = Modifier.offset(x = (-12).dp),
                )
            }
        }
    }
}

@Composable
private fun LanguageRow(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier = modifier.fillMaxWidth().heightIn(min = 44.dp).padding(start = 14.dp, end = 6.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

@Composable
private fun HeaderCell(text: String, modifier: Modifier, textAlign: TextAlign = TextAlign.Start) {
    Text(text, style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary, textAlign = textAlign, modifier = modifier)
}

@Composable
private fun SupportCell(supported: Boolean, description: String) {
    Box(Modifier.width(SupportColumnWidth), contentAlignment = Alignment.Center) {
        Icon(
            if (supported) HydraIcons.Check else HydraIcons.Close,
            contentDescription = description,
            tint = if (supported) HydraColors.Muted else HydraColors.Disabled,
            modifier = Modifier.size(18.dp),
        )
    }
}
