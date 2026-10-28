package gg.hydralauncher.mobile.core.designsystem.theme

import androidx.compose.ui.graphics.Color

/**
 * Hydra desktop tokens (src/renderer/src/scss/globals.scss) plus the few
 * mobile-only additions. Material roles are mapped in [HydraColorScheme].
 */
object HydraColors {
    // Surfaces
    val Background = Color(0xFF151515) // Launcher/Dark Background
    val SurfaceLowest = Color(0xFF0D0D0D) // $dark-background-color
    val NavigationBar = Color(0xFF191919)
    val SurfaceLow = Color(0xFF1C1C1C) // cards, fields, chips, sheets
    val SurfaceHigh = Color(0xFF232323) // dialogs
    val SurfaceHighest = Color(0xFF2E2E30)

    // Content
    val Muted = Color(0xFFF0F1F7) // $muted-color: primary text + primary button
    val Body = Color(0xFFD0D1D7) // $body-color
    val Secondary = Color(0xFFA0A1A7) // secondary text, AA on SurfaceLow
    val Placeholder = Color(0xFF8B8C92)
    val Disabled = Color(0xFF6B6C72)

    // Lines & states
    val Border = Color(0x14FFFFFF) // $border-color (8%)
    val BorderStrong = Color(0x1FFFFFFF)
    val Divider = Color(0x0FFFFFFF)
    val Indicator = Color(0x24F0F1F7) // nav indicator, pressed

    // Brand & status
    val BrandTeal = Color(0xFF16B195)
    val BrandBlue = Color(0xFF3E62C0)
    val Success = Color(0xFF1C9749) // online presence orb
    val SuccessText = Color(0xFF34C06A)
    val Offline = Color(0xFF6D6D6D)
    val Error = Color(0xFFE11D48) // badges
    val ErrorText = Color(0xFFF43F5E) // destructive text, AA-lifted
    val Warning = Color(0xFFFFC107)
    val Favorite = Color(0xFFF40051) // liked heart + its particle burst

    // Hydra Cloud (button--cloud)
    val CloudStart = Color(0xFF14B9BB)
    val CloudEnd = Color(0xFF0A86D9)
    val CloudBorder = Color(0xFF3DD6E9)
    val CloudText = Color(0xFF5FE0EA)
    val CloudTint = Color(0xFF10292C)
    val CloudHighlight = Color(0xFFE9FDFF)

    // Achievements ($platinum-color, souvenir rarity)
    val Platinum = Color(0xFF30EDC5)
    val PlatinumBorder = Color(0xD90CF1CA)
    val PlatinumInk = Color(0xFF052D26) // text on the platinum gradient
    val Rare = Color(0xFFFFD36D)
    val RareBorder = Color(0xD9F4A510)
    val RareTint = Color(0xE0302004)

    // Scrims
    val Scrim = Color(0x99000000)
    val OverlayPill = Color(0xBF0D0D0D)
}
