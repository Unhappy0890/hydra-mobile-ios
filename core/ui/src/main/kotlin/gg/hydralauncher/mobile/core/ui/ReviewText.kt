package gg.hydralauncher.mobile.core.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.fromHtml
import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

/**
 * A review or reply body. When it's a machine translation ([originalLanguage] set), desktop's
 * "Show original" button follows it and opens the author's own text underneath in secondary
 * grey, tagged with its language so TalkBack reads it with the right voice. Opening the original
 * also lifts [collapsedMaxLines], so both texts read in full. The choice survives recomposition
 * and configuration changes per [key].
 */
@Composable
fun TranslatableBody(
    key: String,
    content: String,
    originalContent: String,
    originalLanguage: String?,
    style: TextStyle,
    modifier: Modifier = Modifier,
    collapsedMaxLines: Int = Int.MAX_VALUE,
) {
    var showOriginal by rememberSaveable(key) { mutableStateOf(false) }
    val body = remember(content) { AnnotatedString.fromHtml(content.trim()).trimmed() }
    Column(modifier) {
        Text(
            text = body,
            style = style,
            color = HydraColors.Body,
            maxLines = if (showOriginal) Int.MAX_VALUE else collapsedMaxLines,
            overflow = TextOverflow.Ellipsis,
        )
        if (originalLanguage != null) {
            OriginalToggle(
                language = originalLanguage,
                showOriginal = showOriginal,
                onClick = { showOriginal = !showOriginal },
            )
            AnimatedVisibility(
                visible = showOriginal,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut(),
            ) {
                val original = remember(originalContent, originalLanguage) {
                    buildAnnotatedString {
                        withStyle(SpanStyle(localeList = LocaleList(originalLanguage))) {
                            append(AnnotatedString.fromHtml(originalContent.trim()).trimmed())
                        }
                    }
                }
                Text(
                    text = original,
                    style = style,
                    color = HydraColors.Secondary,
                    modifier = Modifier.padding(top = 4.dp),
                )
            }
        }
    }
}

/** "Show original (translated from Portuguese)" / "Hide original", with desktop's Languages icon. */
@Composable
private fun OriginalToggle(language: String, showOriginal: Boolean, onClick: () -> Unit) {
    val label = if (showOriginal) {
        stringResource(R.string.core_ui_review_hide_original)
    } else {
        stringResource(R.string.core_ui_review_show_original, languageName(language))
    }
    Row(
        modifier = Modifier
            // Text lines up with the body; the ripple and the 48dp target reach past it.
            .offset(x = (-12).dp)
            .padding(top = 4.dp)
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(20.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(
            HydraIcons.Languages,
            contentDescription = null,
            tint = if (showOriginal) HydraColors.Muted else HydraColors.Secondary,
            modifier = Modifier.size(16.dp),
        )
        Text(
            text = label,
            style = MaterialTheme.typography.labelMedium,
            color = if (showOriginal) HydraColors.Muted else HydraColors.Secondary,
        )
    }
}

private fun AnnotatedString.trimmed(): AnnotatedString {
    val start = text.indexOfFirst { !it.isWhitespace() }
    if (start < 0) return AnnotatedString("")
    val end = text.indexOfLast { !it.isWhitespace() } + 1
    return if (start == 0 && end == length) this else subSequence(start, end)
}
