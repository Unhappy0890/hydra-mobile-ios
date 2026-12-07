package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.GameLanguage

@Composable
internal fun LanguagesSection(languages: List<GameLanguage>) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    val (audio, textOnly) = languages.partition { it.fullAudio }
    Column(Modifier.padding(top = SectionGap)) {
        SectionHeader(stringResource(R.string.game_languages))
        Column(Modifier.padding(horizontal = 16.dp)) {
            if (audio.isEmpty()) {
                Text(stringResource(R.string.game_languages_no_audio), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Secondary)
            } else {
                LanguageLine(stringResource(R.string.game_languages_audio), audio)
            }
            if (expanded) LanguageLine(stringResource(R.string.game_languages_text_only), textOnly, Modifier.padding(top = 8.dp))
            if (textOnly.isNotEmpty()) {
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
private fun LanguageLine(label: String, languages: List<GameLanguage>, modifier: Modifier = Modifier) {
    Text(
        buildAnnotatedString {
            withStyle(SpanStyle(color = HydraColors.Secondary)) { append(stringResource(R.string.game_languages_label, label)) }
            append(languages.joinToString(", ") { it.name })
        },
        style = MaterialTheme.typography.bodyMedium,
        color = HydraColors.Body,
        modifier = modifier,
    )
}
