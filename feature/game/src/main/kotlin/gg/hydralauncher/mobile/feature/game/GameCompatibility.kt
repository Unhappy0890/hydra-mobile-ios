package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.GameLanguage

private const val LANGUAGES_PREVIEW = 6

@Composable
internal fun LanguagesSection(languages: List<GameLanguage>) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    val shown = if (expanded) languages else languages.take(LANGUAGES_PREVIEW)
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp)) {
        SectionTitle(stringResource(R.string.game_languages))
        HydraCard(Modifier.fillMaxWidth().padding(top = 8.dp)) {
            Row(Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
                Text(
                    stringResource(R.string.game_language),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Secondary,
                    modifier = Modifier.weight(1f),
                )
                Text(
                    stringResource(R.string.game_language_audio),
                    style = MaterialTheme.typography.labelMedium,
                    color = HydraColors.Secondary,
                )
            }
            shown.forEach { language ->
                HydraDivider()
                Row(
                    Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        language.name,
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Box(Modifier.width(40.dp), contentAlignment = Alignment.Center) {
                        Icon(
                            if (language.fullAudio) HydraIcons.Check else HydraIcons.Close,
                            contentDescription = stringResource(
                                if (language.fullAudio) R.string.game_language_audio_yes else R.string.game_language_audio_no,
                            ),
                            tint = if (language.fullAudio) HydraColors.Body else HydraColors.Disabled,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
            }
        }
        if (languages.size > LANGUAGES_PREVIEW) {
            HydraTextButton(
                text = if (expanded) {
                    stringResource(R.string.game_show_less)
                } else {
                    stringResource(R.string.game_languages_show_all, languages.size)
                },
                onClick = { expanded = !expanded },
                color = HydraColors.Muted,
            )
        }
    }
}
