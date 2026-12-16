package gg.hydralauncher.mobile.core.designsystem.component

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

internal val ButtonShape = RoundedCornerShape(8.dp)

enum class HydraButtonStyle { Primary, Outline, Danger }

/**
 * Hydra's button (desktop components/button): light primary, bordered outline,
 * or destructive. [containerColor] overrides the primary fill, e.g. the
 * artwork accent on the game page.
 */
@Composable
fun HydraButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: HydraButtonStyle = HydraButtonStyle.Primary,
    leadingIcon: ImageVector? = null,
    leadingIconTint: Color = Color.Unspecified,
    enabled: Boolean = true,
    height: Dp = 48.dp,
    containerColor: Color? = null,
    contentColor: Color? = null,
    borderColor: Color? = null,
    textStyle: TextStyle = MaterialTheme.typography.labelLarge,
) {
    val content: @Composable RowScope.() -> Unit = {
        if (leadingIcon != null) {
            Icon(
                imageVector = leadingIcon,
                contentDescription = null,
                modifier = Modifier.size(18.dp),
                tint = if (leadingIconTint == Color.Unspecified) LocalContentColor.current else leadingIconTint,
            )
            Spacer(Modifier.size(8.dp))
        }
        Text(text = text, style = textStyle)
    }
    val padding = PaddingValues(horizontal = 16.dp)
    val sized = modifier.height(height).defaultMinSize(minWidth = 48.dp)
    val haptics = rememberHydraHaptics()
    when (style) {
        // Main actions tap back; outlined and destructive ones stay quiet.
        HydraButtonStyle.Primary -> Button(
            onClick = {
                haptics.tap()
                onClick()
            },
            modifier = sized,
            enabled = enabled,
            shape = ButtonShape,
            contentPadding = padding,
            colors = ButtonDefaults.buttonColors(
                containerColor = containerColor ?: HydraColors.Muted,
                contentColor = contentColor ?: HydraColors.Background,
                disabledContainerColor = HydraColors.SurfaceHighest,
                disabledContentColor = HydraColors.Disabled,
            ),
            content = content,
        )
        HydraButtonStyle.Outline -> OutlinedButton(
            onClick = onClick,
            modifier = sized,
            enabled = enabled,
            shape = ButtonShape,
            contentPadding = padding,
            border = BorderStroke(1.dp, borderColor ?: HydraColors.Border),
            colors = ButtonDefaults.outlinedButtonColors(
                containerColor = containerColor ?: Color.Transparent,
                contentColor = contentColor ?: HydraColors.Muted,
            ),
            content = content,
        )
        HydraButtonStyle.Danger -> OutlinedButton(
            onClick = onClick,
            modifier = sized,
            enabled = enabled,
            shape = ButtonShape,
            contentPadding = padding,
            border = BorderStroke(1.dp, HydraColors.Border),
            colors = ButtonDefaults.outlinedButtonColors(contentColor = HydraColors.ErrorText),
            content = content,
        )
    }
}

/** Low-emphasis text action ("See all", "Manage", "Cancel"). */
@Composable
fun HydraTextButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    color: Color = HydraColors.Body,
    trailingIcon: ImageVector? = null,
    leadingIcon: ImageVector? = null,
) {
    TextButton(
        onClick = onClick,
        modifier = modifier,
        shape = ButtonShape,
        colors = ButtonDefaults.textButtonColors(contentColor = color),
        contentPadding = PaddingValues(horizontal = 12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (leadingIcon != null) Icon(leadingIcon, contentDescription = null, modifier = Modifier.size(16.dp))
            Text(text, style = MaterialTheme.typography.labelLarge.copy(fontSize = MaterialTheme.typography.bodySmall.fontSize))
            if (trailingIcon != null) Icon(trailingIcon, contentDescription = null, modifier = Modifier.size(14.dp))
        }
    }
}

enum class HydraIconButtonStyle { Outline, Plain, Scrim, Glass, Success }

/**
 * Square icon button (Hydra) or round scrim button over imagery. [scrimAlpha] fades the Scrim
 * backdrop and is read at draw time, so a top bar can hand it `1 - fill` and the button settles
 * into a plain one as the bar turns solid.
 */
@Composable
fun HydraIconButton(
    icon: ImageVector,
    contentDescription: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: HydraIconButtonStyle = HydraIconButtonStyle.Outline,
    size: Dp = 40.dp,
    iconSize: Dp = 20.dp,
    tint: Color = Color.Unspecified,
    enabled: Boolean = true,
    scrimAlpha: () -> Float = { 1f },
) {
    val shape = if (style == HydraIconButtonStyle.Scrim || style == HydraIconButtonStyle.Glass || style == HydraIconButtonStyle.Plain) {
        RoundedCornerShape(50)
    } else {
        ButtonShape
    }
    val (container, content, border) = when (style) {
        HydraIconButtonStyle.Outline -> Triple(HydraColors.SurfaceLow, HydraColors.Muted, HydraColors.Border)
        HydraIconButtonStyle.Plain -> Triple(Color.Transparent, HydraColors.Body, Color.Transparent)
        HydraIconButtonStyle.Scrim -> Triple(Color(0x990D0D0D), HydraColors.Muted, Color.Transparent)
        HydraIconButtonStyle.Glass -> Triple(Color(0x33000000), HydraColors.Muted, Color.Transparent)
        HydraIconButtonStyle.Success -> Triple(HydraColors.BrandTeal.copy(alpha = 0.14f), HydraColors.BrandTeal, HydraColors.BrandTeal.copy(alpha = 0.35f))
    }
    val scrim = style == HydraIconButtonStyle.Scrim || style == HydraIconButtonStyle.Glass
    Surface(
        onClick = onClick,
        modifier = modifier.size(size),
        enabled = enabled,
        shape = shape,
        // The scrim is drawn below, so fading it doesn't recompose.
        color = if (scrim) Color.Transparent else container,
        contentColor = when {
            !enabled -> HydraColors.Disabled
            tint == Color.Unspecified -> content
            else -> tint
        },
        border = if (border == Color.Transparent) null else BorderStroke(1.dp, border),
    ) {
        Box(
            modifier = if (scrim) Modifier.fillMaxSize().drawBehind { drawRect(container, alpha = scrimAlpha()) } else Modifier,
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = contentDescription, modifier = Modifier.size(iconSize))
        }
    }
}
