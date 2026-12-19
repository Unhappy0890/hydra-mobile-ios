package gg.hydralauncher.mobile.core.designsystem.theme

import androidx.compose.material3.Typography
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.R

val NotoSans = FontFamily(
    Font(R.font.noto_sans_light, FontWeight.Light),
    Font(R.font.noto_sans_regular, FontWeight.Normal),
    Font(R.font.noto_sans_medium, FontWeight.Medium),
    Font(R.font.noto_sans_semibold, FontWeight.SemiBold),
    Font(R.font.noto_sans_bold, FontWeight.Bold),
)

val NotoSansMono = FontFamily(
    Font(R.font.noto_sans_mono_semibold, FontWeight.SemiBold),
)

private fun style(size: Int, line: Int, weight: FontWeight, tracking: Double = 0.0) = TextStyle(
    fontFamily = NotoSans,
    fontSize = size.sp,
    lineHeight = line.sp,
    fontWeight = weight,
    letterSpacing = tracking.em,
)

/** Type scale from the Foundations board, mapped onto Material 3 roles. */
val HydraTypography = Typography(
    displaySmall = style(40, 44, FontWeight.Bold),
    headlineMedium = style(28, 36, FontWeight.SemiBold, -0.01),
    headlineSmall = style(22, 28, FontWeight.SemiBold, -0.01),
    titleLarge = style(22, 28, FontWeight.SemiBold, -0.01),
    titleMedium = style(16, 24, FontWeight.SemiBold),
    titleSmall = style(14, 20, FontWeight.SemiBold),
    bodyLarge = style(15, 22, FontWeight.Medium),
    bodyMedium = style(14, 20, FontWeight.Normal),
    bodySmall = style(13, 18, FontWeight.Normal),
    labelLarge = style(14, 20, FontWeight.SemiBold),
    labelMedium = style(12, 16, FontWeight.SemiBold),
    labelSmall = style(11, 16, FontWeight.SemiBold),
)

/** Uppercase section overline ("ONLINE", "RECENTLY PLAYED"). */
val OverlineStyle = style(12, 16, FontWeight.SemiBold, 0.05)
