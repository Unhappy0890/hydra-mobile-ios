package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ControllerSupport
import gg.hydralauncher.mobile.core.model.DeckCompatibility
import gg.hydralauncher.mobile.core.model.GameLanguage
import gg.hydralauncher.mobile.core.model.ProtonDbRating
import gg.hydralauncher.mobile.core.model.ProtonTier

private const val LANGUAGES_PREVIEW = 6

@Composable
internal fun ControllerSupportSection(support: ControllerSupport) {
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp)) {
        SectionTitle(stringResource(R.string.game_controller_support))
        HydraCard(Modifier.fillMaxWidth().padding(top = 8.dp)) {
            Row(
                Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Icon(HydraIcons.Gamepad, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(22.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        stringResource(
                            when (support) {
                                ControllerSupport.Full -> R.string.game_controller_full
                                ControllerSupport.Partial -> R.string.game_controller_partial
                            },
                        ),
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Text(
                        stringResource(
                            when (support) {
                                ControllerSupport.Full -> R.string.game_controller_full_description
                                ControllerSupport.Partial -> R.string.game_controller_partial_description
                            },
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Secondary,
                    )
                }
            }
        }
    }
}

@Composable
internal fun ProtonDbSection(rating: ProtonDbRating, steamAppId: String) {
    val uriHandler = LocalUriHandler.current
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp)) {
        Row(Modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            SectionTitle(stringResource(R.string.game_protondb), Modifier.weight(1f))
            Row(
                modifier = Modifier
                    .height(48.dp)
                    .clickable(role = Role.Button) { uriHandler.openUri("https://www.protondb.com/app/$steamAppId") }
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(stringResource(R.string.game_protondb_link), style = MaterialTheme.typography.labelMedium, color = HydraColors.Secondary)
                Icon(HydraIcons.ExternalLink, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(12.dp))
            }
        }
        HydraCard(Modifier.fillMaxWidth()) {
            Row(Modifier.height(IntrinsicSize.Min)) {
                CompatibilityCell(stringResource(R.string.game_protondb_tier)) {
                    val tier = rating.tier
                    if (tier == null) {
                        Text(stringResource(R.string.game_no_value), style = MaterialTheme.typography.bodySmall)
                    } else {
                        TierBadge(tier)
                    }
                }
                VerticalDivider(color = HydraColors.Divider)
                CompatibilityCell(stringResource(R.string.game_steam_deck)) {
                    Text(stringResource(rating.deck.labelRes), style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                VerticalDivider(color = HydraColors.Divider)
                CompatibilityCell(stringResource(R.string.game_protondb_score)) {
                    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        Text(
                            rating.scorePercent?.let { "$it%" } ?: stringResource(R.string.game_no_value),
                            style = MaterialTheme.typography.titleSmall,
                            maxLines = 1,
                        )
                        rating.reports?.takeIf { it > 0 }?.let { reports ->
                            Text(
                                pluralStringResource(R.plurals.game_protondb_reports_short, reports, reports),
                                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                                color = HydraColors.Secondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.padding(bottom = 1.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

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

@Composable
private fun RowScope.CompatibilityCell(label: String, value: @Composable () -> Unit) {
    Column(
        Modifier.weight(1f).padding(horizontal = 12.dp, vertical = 11.dp),
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Text(label, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Secondary, maxLines = 1)
        value()
    }
}

@Composable
private fun TierBadge(tier: ProtonTier) {
    val (background, content) = when (tier) {
        ProtonTier.Platinum -> Color(0xFFB4C7DC) to Color.Black
        ProtonTier.Gold -> Color(0xFFCFB53B) to Color.Black
        ProtonTier.Silver -> Color(0xFFA6A6A6) to Color.Black
        ProtonTier.Bronze -> Color(0xFFCD7F32) to Color.White
        ProtonTier.Borked -> Color(0xFFD72626) to Color.White
    }
    Text(
        stringResource(tier.labelRes),
        style = MaterialTheme.typography.labelMedium,
        color = content,
        modifier = Modifier
            .background(background, RoundedCornerShape(4.dp))
            .padding(horizontal = 8.dp, vertical = 2.dp),
    )
}

private val ProtonTier.labelRes: Int
    get() = when (this) {
        ProtonTier.Borked -> R.string.game_protondb_borked
        ProtonTier.Bronze -> R.string.game_protondb_bronze
        ProtonTier.Silver -> R.string.game_protondb_silver
        ProtonTier.Gold -> R.string.game_protondb_gold
        ProtonTier.Platinum -> R.string.game_protondb_platinum
    }

private val DeckCompatibility.labelRes: Int
    get() = when (this) {
        DeckCompatibility.Verified -> R.string.game_deck_verified
        DeckCompatibility.Playable -> R.string.game_deck_playable
        DeckCompatibility.Unsupported -> R.string.game_deck_unsupported
        DeckCompatibility.Unknown -> R.string.game_deck_unknown
    }
